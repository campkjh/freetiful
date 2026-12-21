'use client'

/**
 * 메시지 예약(카톡 녹화 f0077~f0087) — 아래에서 올라오는 판: 머리 [X] '메시지 예약' [예약 알약] · 도구줄(☺ 사진 동영상 파일) · '예약 메시지를 입력해 주세요.'
 * 아래 칸: 🕘 날짜·시각(누르면 바퀴) · 👤 방 사진 + 방 이름 · 🔔 미리 알림 받지 않음 · ⓘ 안내 · [예약 목록 보기].
 * 기본 시각 = 지금에서 10분 단위로 올림(5분 미만이면 한 칸 더) — 녹화 1:52 → 오전 2:00.
 * 서버 = send{scheduled_at}(1분 뒤 ~ 1년 안) · 예약 목록 = scheduled · 고치기 = schedule_update · 취소 = schedule_cancel.
 * 예약 글은 그 시각 전엔 아무도(보낸 사람도) 채팅방에서 못 본다 — 목록에서만.
 */
import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { newClientId, officeCall, uploadOfficeFile, fileSizeLabel } from '@/office/lib/office-chat/client'
import { OFFICE_SCHEDULE_MAX_MS, OFFICE_SCHEDULE_MIN_MS, OFFICE_TEXT_MAX, type OfficeAttachment, type OfficeMember } from '@/office/lib/office-chat/contract'
import { scheduleLabel, shortDay } from '@/office/lib/office-chat/room-logic'
import { EmojiGrid } from './ContextMenu'
import type { Msg } from './useRoomFeed'
import { KPage, KSheet, RoomCollage, Spinner, TossIcon, useKToast } from './chatKit'
import { isVideoAttachment } from '@/office/lib/office-chat/video'

const KST = 9 * 3600_000
const DAY = 86_400_000

/** 기본 예약 시각 — 10분 단위 올림 · 5분 안 남으면 다음 칸 */
export function defaultScheduleAt(now = Date.now()): number {
  const step = 10 * 60_000
  let t = Math.ceil(now / step) * step
  if (t - now < 5 * 60_000) t += step
  return t
}

// ── 바퀴 ────────────────────────────────────────────────────────────────────
const ITEM = 40
function Wheel({ items, index, onChange, width }: { items: string[]; index: number; onChange: (i: number) => void; width: number | string }) {
  const ref = useRef<HTMLDivElement | null>(null)
  const timer = useRef<number | null>(null)
  const [cur, setCur] = useState(index)
  useLayoutEffect(() => { if (ref.current) ref.current.scrollTop = index * ITEM }, [index])
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  return (
    <div ref={ref} role="listbox" tabIndex={0}
      onScroll={(e) => {
        const i = Math.max(0, Math.min(items.length - 1, Math.round(e.currentTarget.scrollTop / ITEM)))
        if (i !== cur) { setCur(i); try { navigator.vibrate?.(3) } catch { /* 없음 */ } }
        if (timer.current) window.clearTimeout(timer.current)
        timer.current = window.setTimeout(() => onChange(i), 120)
      }}
      onKeyDown={(e) => {
        if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return
        e.preventDefault()
        const i = Math.max(0, Math.min(items.length - 1, cur + (e.key === 'ArrowDown' ? 1 : -1)))
        ref.current?.scrollTo({ top: i * ITEM, behavior: 'smooth' })
      }}
      // 가로 밀림 막기(261221 사장 "시간 피커 모달에 좌우 횡스크롤") — overflow-y:auto 면 x 도 auto 가 되어 긴 날짜 글자에 칸이 옆으로 밀렸다
      style={{ width, height: ITEM * 5, overflowY: 'auto', overflowX: 'hidden', overscrollBehaviorX: 'none', touchAction: 'pan-y', scrollSnapType: 'y mandatory', WebkitOverflowScrolling: 'touch', position: 'relative', zIndex: 1, outline: 'none',
        maskImage: 'linear-gradient(transparent, #000 32%, #000 68%, transparent)', WebkitMaskImage: 'linear-gradient(transparent, #000 32%, #000 68%, transparent)' }}>
      <div style={{ height: ITEM * 2 }} />
      {items.map((t, i) => (
        <div key={i} role="option" aria-selected={i === cur} onClick={() => ref.current?.scrollTo({ top: i * ITEM, behavior: 'smooth' })}
          style={{ height: ITEM, scrollSnapAlign: 'center', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: i === cur ? 19 : 17, fontWeight: i === cur ? 600 : 400,
            color: i === cur ? 'var(--k-t1)' : 'var(--k-t3)', transition: 'font-size .15s ease, color .15s ease', cursor: 'pointer', whiteSpace: 'nowrap', letterSpacing: 0 }}>{t}</div>
      ))}
      <div style={{ height: ITEM * 2 }} />
    </div>
  )
}

/** 날짜(오늘부터 1년) · 오전/오후 · 시 · 분(5분) 바퀴 시트 */
export function TimeWheelSheet({ at, onPick, onClose }: { at: number; onPick: (t: number) => void; onClose: () => void }) {
  const [now] = useState(() => Date.now())
  const today0 = Math.floor((now + KST) / DAY) * DAY - KST
  const k = new Date(at + KST)
  const [day, setDay] = useState(Math.max(0, Math.floor((at - today0) / DAY)))
  const [ap, setAp] = useState(k.getUTCHours() < 12 ? 0 : 1)
  const [hour, setHour] = useState((k.getUTCHours() % 12 || 12) - 1)
  const [min, setMin] = useState(Math.floor(k.getUTCMinutes() / 5))
  const days = Array.from({ length: 366 }, (_, i) => (i === 0 ? '오늘' : shortDay(today0 + i * DAY + 12 * 3600_000)))
  const pickedAt = () => {
    const h = ((hour + 1) % 12) + ap * 12
    return today0 + day * DAY + h * 3600_000 + min * 5 * 60_000
  }
  const t = pickedAt()
  const tooSoon = t < now + OFFICE_SCHEDULE_MIN_MS
  return (
    <KSheet onClose={onClose} title="예약 시간" z={170}>
      {(close) => (
        <div style={{ padding: '4px 16px 16px' }}>
          <div style={{ position: 'relative', display: 'flex', justifyContent: 'center', gap: 2, overflow: 'hidden' }}>
            <div aria-hidden style={{ position: 'absolute', left: 4, right: 4, top: ITEM * 2, height: ITEM, borderRadius: 10, background: 'var(--k-card2)' }} />
            <Wheel items={days} index={day} onChange={setDay} width="40%" />
            <Wheel items={['오전', '오후']} index={ap} onChange={setAp} width="18%" />
            <Wheel items={Array.from({ length: 12 }, (_, i) => String(i + 1))} index={hour} onChange={setHour} width="18%" />
            <Wheel items={Array.from({ length: 12 }, (_, i) => String(i * 5).padStart(2, '0'))} index={min} onChange={setMin} width="18%" />
          </div>
          <div style={{ textAlign: 'center', fontSize: 12.5, color: tooSoon ? 'var(--k-red)' : 'var(--k-t3)', marginTop: 10, minHeight: 18 }}>
            {tooSoon ? '지금부터 1분 뒤부터 예약할 수 있어요' : scheduleLabel(t)}
          </div>
          <button type="button" className="k-press" disabled={tooSoon} onClick={() => { onPick(pickedAt()); close() }}
            style={{ width: '100%', height: 56, marginTop: 12, borderRadius: 17, border: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)', fontSize: 17, fontWeight: 600, opacity: tooSoon ? 0.45 : 1 }}>확인</button>
        </div>
      )}
    </KSheet>
  )
}

/** 예약 보내기 결과(가게 채팅 어댑터 — onSubmit) */
export type ScheduleResult = { ok: boolean; error?: string; message?: Msg | null }

// ── 예약 판 ─────────────────────────────────────────────────────────────────
export function SchedulePage({ employeeId, roomId, roomName, members, edit, onDone, onClose, onOpenList, onSubmit, attachments = true, note }: {
  employeeId: string
  roomId: string
  roomName: string
  members: OfficeMember[]
  /** 고치기(예약 목록에서) */
  edit?: Msg | null
  onDone: (m: Msg | null, msg: string) => void
  onClose: () => void
  onOpenList?: () => void
  /** 가게 채팅(261119 사장 "예약메세지ui도 똑같이") — 제 서버로 예약한다(직원앱 send_chat{scheduled_at}). 없으면 사내 채팅 send · schedule_update 그대로 */
  onSubmit?: (input: { text: string; at: number; iso: string; edit: Msg | null }) => Promise<ScheduleResult>
  /** 사진·동영상·파일 단추 — 가게 서버가 예약 첨부를 안 받으면 false(이모지만) */
  attachments?: boolean
  /** ⓘ 안내 글 — 없으면 사내 채팅 글(고치기·취소) */
  note?: string
}) {
  const [text, setText] = useState(edit?.body ?? '')
  const [at, setAt] = useState(() => (edit?.scheduled_at ? new Date(edit.scheduled_at).getTime() : defaultScheduleAt()))
  const [att, setAtt] = useState<OfficeAttachment | null>(edit?.attachment ?? null)
  const [wheel, setWheel] = useState(false)
  const [emoji, setEmoji] = useState(false)
  const [busy, setBusy] = useState<string | null>(null)
  const [toastNode, toast] = useKToast()
  const taRef = useRef<HTMLTextAreaElement | null>(null)
  // '예약 시간' 휠 시트가 뜨는 순간 글 칸 포커스를 내린다(261116 — 덮개 규칙 lib/native-glass/cover.ts). 시간 줄은 단추라 iOS 는 눌러도
  // 포커스가 안 빠져 키보드가 휠 시트를 가렸다(안드 WebView 는 키보드가 떠도 fixed 시트가 그 뒤로 숨는다). 예약 단추의 시간 확인(submit)도 같은 길.
  useEffect(() => { if (wheel) taRef.current?.blur() }, [wheel])
  const fileRef = useRef<HTMLInputElement | null>(null)
  const [accept, setAccept] = useState('*/*')
  const can = !busy && (text.trim() !== '' || (!!att && !edit))
  const pick = (a: string) => { setAccept(a); window.setTimeout(() => fileRef.current?.click(), 0) }
  const upload = async (f: File | undefined) => {
    if (fileRef.current) fileRef.current.value = ''
    if (!f) return
    setBusy('올리는 중')
    try { setAtt(await uploadOfficeFile(employeeId, f)) } catch (e) { toast(e instanceof Error ? e.message : '파일을 올리지 못했어요') } finally { setBusy(null) }
  }
  const submit = async (close: () => void) => {
    if (!can) return
    if (at < Date.now() + OFFICE_SCHEDULE_MIN_MS || at > Date.now() + OFFICE_SCHEDULE_MAX_MS) { toast('예약은 1분 뒤부터 1년 안으로 정해 주세요'); setWheel(true); return }
    setBusy('예약하는 중')
    const iso = new Date(at).toISOString()
    if (onSubmit) {
      const s = await onSubmit({ text: text.trim(), at, iso, edit: edit ?? null }).catch((): ScheduleResult => ({ ok: false }))
      setBusy(null)
      if (!s.ok) { toast(s.error ?? '예약하지 못했어요'); return }
      onDone(s.message ?? null, `${scheduleLabel(at)}에\n보내도록 예약했어요`)
      close()
      return
    }
    const r = edit
      ? await officeCall<{ message: Msg }>(employeeId, 'schedule_update', { id: edit.id, ...(text.trim() ? { text } : {}), scheduled_at: iso })
      : await officeCall<{ message: Msg }>(employeeId, 'send', {
        room_id: roomId, text: text.trim(), category: 'free', category_source: 'auto', client_id: newClientId(), scheduled_at: iso, ...(att ? { attachment: att } : {}),
      })
    setBusy(null)
    if (!r.data?.ok) { toast(r.data?.error ?? '예약하지 못했어요'); return }
    onDone(r.data.message ?? null, `${scheduleLabel(at)}에\n보내도록 예약했어요`)
    close()
  }
  return (
    <KPage title="메시지 예약" from="bottom" closeIcon="close" onClose={onClose} z={150}
      right={<button type="button" className="k-press" disabled={!can} onClick={() => document.getElementById('k-schedule-submit')?.click()}
        style={{ height: 36, padding: '0 14px', borderRadius: 18, border: 0, fontSize: 14, fontWeight: 700, background: can ? 'var(--k-mine)' : 'var(--k-glass-solid)', color: can ? 'var(--k-on-mine)' : 'var(--k-t4)', transition: 'background-color .2s ease, color .2s ease' }}>{edit ? '저장' : '예약'}</button>}
      rightGlass={[{ id: 'schedule.submit', label: edit ? '저장' : '예약', text: edit ? '저장' : '예약', enabled: can, ...(can ? { tint: '#3182F6', foreground: '#FFFFFF' } : {}) }]}
      onTap={(id) => { if (id === 'schedule.submit') document.getElementById('k-schedule-submit')?.click() }}
      dim={wheel}>
      {(close, pad) => (
        <div style={{ minHeight: '100%', display: 'flex', flexDirection: 'column', paddingTop: pad.top }}>
          <button id="k-schedule-submit" type="button" hidden onClick={() => void submit(close)} />
          <div style={{ display: 'flex', gap: 4, padding: '2px 10px 0' }}>
            {([['emoji', '이모티콘', () => { setEmoji((v) => !v); taRef.current?.blur() }], ['picture', '사진', () => pick('image/*')], ['video', '동영상', () => pick('video/*')], ['file', '파일', () => pick('*/*')]] as const).filter(([icon]) => attachments || icon === 'emoji').map(([icon, label, run]) => (
              <button key={icon} type="button" aria-label={label} onMouseDown={(e) => e.preventDefault()} onClick={run} disabled={!!edit && icon !== 'emoji'}
                style={{ width: 40, height: 40, border: 0, borderRadius: 20, background: icon === 'emoji' && emoji ? 'var(--k-glass-press)' : 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', opacity: !!edit && icon !== 'emoji' ? 0.3 : 1 }}>
                <TossIcon name={icon} size={20} />
              </button>
            ))}
          </div>
          {att && (
            <div className="k-rise" style={{ margin: '8px 16px 0', display: 'flex', alignItems: 'center', gap: 10, padding: '10px 12px', borderRadius: 12, background: 'var(--k-card2)' }}>
              <TossIcon name={att.kind === 'image' ? 'picture' : isVideoAttachment(att) ? 'video' : 'file'} size={18} />
              <span style={{ flex: 1, minWidth: 0, fontSize: 13.5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{att.name}</span>
              <span style={{ fontSize: 12, color: 'var(--k-t3)' }}>{fileSizeLabel(att.size)}</span>
              {!edit && <button type="button" aria-label="첨부 빼기" onClick={() => setAtt(null)} style={{ width: 22, height: 22, borderRadius: 11, border: 0, background: 'var(--k-emoji-bg)', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', padding: 0 }}><TossIcon name="close" size={11} /></button>}
            </div>
          )}
          <textarea ref={taRef} value={text} onChange={(e) => setText(e.target.value)} maxLength={OFFICE_TEXT_MAX} aria-label="예약 메시지" placeholder="예약 메시지를 입력해 주세요."
            onFocus={() => setEmoji(false)}
            style={{ flex: 1, minHeight: 160, margin: '10px 0 0', padding: '4px 18px', border: 0, outline: 'none', resize: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16, lineHeight: 1.55 }} />
          {busy && <div className="k-fade" style={{ display: 'flex', alignItems: 'center', gap: 8, justifyContent: 'center', fontSize: 13, color: 'var(--k-t3)', padding: 8 }}><Spinner size={13} />{busy}</div>}
          {emoji ? (
            <div className="k-rise" style={{ borderTop: '.5px solid var(--k-line)', paddingBottom: pad.bottom, background: 'var(--k-card)' }}>
              <EmojiGrid height={280} onPick={(e) => setText((t) => t + e)} />
            </div>
          ) : (
            <div style={{ paddingBottom: `calc(${typeof pad.bottom === 'number' ? `${pad.bottom}px` : pad.bottom} + 12px)` }}>
              <div style={{ borderTop: '.5px solid var(--k-line)' }}>
                <button type="button" className="k-row" onClick={() => setWheel(true)} style={{ height: 50, gap: 12, padding: '0 20px' }}>
                  <span style={{ display: 'flex', color: 'var(--k-t2)' }}><TossIcon name="clock" size={19} /></span>
                  <span style={{ flex: 1, fontSize: 15, letterSpacing: 0 }}>{scheduleLabel(at)}</span>
                </button>
                <div style={{ height: 50, display: 'flex', alignItems: 'center', gap: 12, padding: '0 20px', borderTop: '.5px solid var(--k-line2)' }}>
                  <span style={{ display: 'flex', color: 'var(--k-t2)' }}><TossIcon name="user" size={19} /></span>
                  {/* 대화상대 얼굴 — 없으면(가게 채팅) 칸째 빼서 방 이름이 시각 줄과 같은 자리에 선다 */}
                  {members.length > 0 && <span style={{ display: 'flex', marginRight: -4 }}>{members.slice(0, 4).map((m, i) => <span key={m.id} style={{ marginLeft: i ? -6 : 0, borderRadius: 8, boxShadow: '0 0 0 1.5px var(--k-bg)', display: 'flex' }}><RoomCollage people={[m]} size={22} /></span>)}</span>}
                  <span style={{ flex: 1, minWidth: 0, fontSize: 15, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{roomName}</span>
                </div>
                <div style={{ height: 50, display: 'flex', alignItems: 'center', gap: 12, padding: '0 20px', borderTop: '.5px solid var(--k-line2)' }}>
                  <span style={{ display: 'flex', color: 'var(--k-t2)' }}><TossIcon name="bell" size={19} /></span>
                  <span style={{ flex: 1, fontSize: 15 }}>미리 알림 받지 않음</span>
                </div>
              </div>
              <div style={{ display: 'flex', gap: 6, padding: '10px 20px 14px', fontSize: 11.5, color: 'var(--k-t3)', lineHeight: 1.5 }}>
                <span style={{ display: 'flex', marginTop: 1 }}><TossIcon name="info" size={13} /></span>
                <span>{note ?? '예약한 시각이 되면 대화방에 보여요. 그 전까지는 예약 목록에서만 보이고, 고치거나 취소할 수 있어요.'}</span>
              </div>
              {onOpenList && (
                <div style={{ padding: '0 16px' }}>
                  <button type="button" className="k-press" onClick={onOpenList}
                    style={{ width: '100%', height: 46, borderRadius: 10, border: '.5px solid var(--k-line)', background: 'transparent', color: 'var(--k-t1)', fontSize: 14, fontWeight: 600 }}>예약 목록 보기</button>
                </div>
              )}
            </div>
          )}
          <input ref={fileRef} type="file" hidden accept={accept} onChange={(e) => void upload(e.target.files?.[0])} />
          {wheel && <TimeWheelSheet at={at} onPick={setAt} onClose={() => setWheel(false)} />}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

// ── 예약 목록 ──────────────────────────────────────────────────────────────
export function ScheduledList({ employeeId, roomId, onEdit, onClose, reloadKey, items, onCancel, swipeCancel = false }: {
  employeeId: string; roomId: string
  /** 없으면 '고치기' 단추 없음(가게 서버에 예약 고치기가 없을 때) */
  onEdit?: (m: Msg) => void
  onClose: () => void; reloadKey: number
  /** 가게 채팅 — 부모가 들고 있는 내 예약 글(주면 서버 scheduled 를 안 읽는다) */
  items?: Msg[] | null
  /** 가게 채팅 — 제 서버로 취소(직원앱 delete_scheduled_chat). 없으면 사내 채팅 schedule_cancel */
  onCancel?: (m: Msg) => Promise<{ ok: boolean; error?: string }>
  /** 카드를 왼쪽으로 밀어 취소(옛 가게 예약 줄 — 120px 넘게 밀면 바로) */
  swipeCancel?: boolean
}) {
  const [fetched, setList] = useState<Msg[] | null>(null)
  const list = items !== undefined ? items : fetched
  const [toastNode, toast] = useKToast()
  const [confirm, setConfirm] = useState<Msg | null>(null)
  const ownList = items === undefined
  useEffect(() => {
    if (!ownList) return
    let alive = true
    void officeCall<{ messages: Msg[] }>(employeeId, 'scheduled', { room_id: roomId }).then((r) => { if (alive) setList(r.data?.ok ? r.data.messages : []) })
    return () => { alive = false }
  }, [employeeId, roomId, reloadKey, ownList])
  const cancel = async (m: Msg) => {
    if (onCancel) {
      const s = await onCancel(m).catch(() => ({ ok: false, error: undefined }))
      if (!s.ok) { toast(s.error ?? '취소하지 못했어요'); return }
    } else {
      const r = await officeCall(employeeId, 'schedule_cancel', { id: m.id })
      if (!r.data?.ok) { toast(r.data?.error ?? '취소하지 못했어요'); return }
    }
    setList((l) => (l ?? []).filter((x) => x.id !== m.id))
    toast('예약을 취소했어요')
  }
  return (
    <KPage title="예약 메시지" onClose={onClose} z={160} bg="var(--k-page)" dim={!!confirm}>
      {(_close, pad) => (
        <div style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
          {list === null ? <div style={{ display: 'flex', justifyContent: 'center', padding: 40 }}><Spinner size={18} /></div>
            : list.length === 0 ? (
              <div style={{ padding: '80px 24px', textAlign: 'center' }}>
                <div style={{ width: 56, height: 56, borderRadius: 28, margin: '0 auto', background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#A970FF' }}><TossIcon name="calendarClock" size={26} /></div>
                <div style={{ fontSize: 16, fontWeight: 700, marginTop: 14 }}>예약한 메시지가 없어요</div>
                <div style={{ fontSize: 13.5, color: 'var(--k-t3)', marginTop: 6 }}>+ › 예약메시지에서 보낼 시각을 정해 보세요</div>
              </div>
            ) : (
              <div style={{ padding: '6px 12px' }}>
                {swipeCancel && <div style={{ padding: '0 4px 8px', fontSize: 12, color: 'var(--k-t3)' }}>왼쪽으로 밀면 예약이 바로 취소돼요</div>}
                {list.map((m, i) => {
                  const card = (
                    <div key={swipeCancel ? undefined : m.id} className="k-card k-rise" style={{ marginBottom: swipeCancel ? 0 : 10, padding: '14px 14px 12px', animationDelay: `${Math.min(i, 10) * 30}ms` }}>
                      <div style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12.5, color: '#A970FF', fontWeight: 600 }}><TossIcon name="clock" size={13} />{scheduleLabel(new Date(m.scheduled_at ?? m.created_at).getTime())}</div>
                      {m.body && <div style={{ marginTop: 8, fontSize: 15, lineHeight: 1.55, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>{m.body}</div>}
                      {m.attachment && <div style={{ marginTop: 8, display: 'flex', alignItems: 'center', gap: 6, fontSize: 13, color: 'var(--k-t2)' }}><TossIcon name={m.attachment.kind === 'image' ? 'picture' : isVideoAttachment(m.attachment) ? 'video' : 'file'} size={15} />{m.attachment.name}</div>}
                      <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
                        {onEdit && <button type="button" className="k-press" onClick={() => onEdit(m)} style={{ flex: 1, height: 38, borderRadius: 10, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 13.5, fontWeight: 600 }}>고치기</button>}
                        <button type="button" className="k-press" onClick={() => setConfirm(m)} style={{ flex: 1, height: 38, borderRadius: 10, border: 0, background: 'var(--k-red2-bg)', color: 'var(--k-red2-ink)', fontSize: 13.5, fontWeight: 600 }}>예약 취소</button>
                      </div>
                    </div>
                  )
                  return swipeCancel ? <SwipeToCancel key={m.id} onCancel={() => void cancel(m)}>{card}</SwipeToCancel> : card
                })}
              </div>
            )}
          {confirm && (
            <KSheet onClose={() => setConfirm(null)} z={170}>
              {(close) => (
                <div style={{ padding: '6px 22px 16px', textAlign: 'center' }}>
                  <div style={{ fontSize: 17, fontWeight: 700, marginTop: 6 }}>예약을 취소할까요?</div>
                  <div style={{ fontSize: 14, color: 'var(--k-t3)', marginTop: 6 }}>취소하면 이 메시지는 보내지 않아요.</div>
                  <div style={{ display: 'flex', gap: 8, marginTop: 18 }}>
                    <button type="button" className="k-press" onClick={close} style={{ flex: 1, height: 56, borderRadius: 17, border: 0, background: 'var(--k-btn2)', color: 'var(--k-on-btn2)', fontSize: 17, fontWeight: 600 }}>그대로 두기</button>
                    <button type="button" className="k-press" onClick={() => { const m = confirm; close(); void cancel(m) }} style={{ flex: 1, height: 56, borderRadius: 17, border: 0, background: '#F04452', color: '#FFFFFF', fontSize: 17, fontWeight: 600 }}>예약 취소</button>
                  </div>
                </div>
              )}
            </KSheet>
          )}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

/** 왼쪽으로 밀어 취소(가게 채팅 swipeCancel — 옛 직원앱 예약 줄: 120px 넘게 밀고 놓으면 바로 취소). 세로로 굴리는 손짓은 건드리지 않는다 */
export const SWIPE_CANCEL_PX = 120
function SwipeToCancel({ onCancel, children }: { onCancel: () => void; children: ReactNode }) {
  const start = useRef<{ x: number; y: number; lock: 'x' | 'y' | null } | null>(null)
  const [dx, setDxState] = useState(0)
  // 놓을 때 판정은 마지막으로 민 거리(ref) — touchmove 는 연속 이벤트라 그림이 늦게 따라와 state 로 읽으면 앞 값이다
  const dxRef = useRef(0)
  const setDx = (v: number) => { dxRef.current = v; setDxState(v) }
  const [dragging, setDragging] = useState(false) // 미는 동안 = 손가락 그대로(애니 없음) · 놓으면 제자리로 미끄러진다
  return (
    <div data-swipe-cancel style={{ position: 'relative', marginBottom: 10, borderRadius: 16, overflow: 'hidden' }}>
      <div aria-hidden style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'flex-end', padding: '0 18px', background: 'var(--k-red)', color: '#FFFFFF', fontSize: 13.5, fontWeight: 700, opacity: dx > 0 ? 1 : 0 }}>
        {dx > SWIPE_CANCEL_PX ? '놓으면 취소' : '예약 취소'}
      </div>
      <div style={{ position: 'relative', transform: `translateX(${-dx}px)`, transition: dragging ? 'none' : 'transform .18s ease', touchAction: 'pan-y' }}
        onTouchStart={(e) => { const t = e.touches[0]; start.current = { x: t.clientX, y: t.clientY, lock: null } }}
        onTouchMove={(e) => {
          const s = start.current
          if (!s) return
          const t = e.touches[0]
          const mx = s.x - t.clientX, my = Math.abs(t.clientY - s.y)
          if (!s.lock && (Math.abs(mx) > 8 || my > 8)) s.lock = Math.abs(mx) > my ? 'x' : 'y'
          if (s.lock === 'x') { setDragging(true); setDx(Math.max(0, mx)) }
        }}
        onTouchEnd={() => {
          const fire = dxRef.current > SWIPE_CANCEL_PX
          start.current = null
          setDragging(false)
          setDx(0)
          if (fire) onCancel()
        }}
        onTouchCancel={() => { start.current = null; setDragging(false); setDx(0) }}>
        {children}
      </div>
    </div>
  )
}
