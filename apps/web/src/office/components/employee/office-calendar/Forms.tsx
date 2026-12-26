'use client'

/**
 * 할 일 · 일정 폼 — 아래에서 화면 전체로 올라오는 시트(닫으면 다시 내려감). 녹화 실측:
 *   머리 = 왼쪽 X 유리 동그라미 44 · 오른쪽 '저장' 유리 알약 60×44(못 저장이면 회색) — 앱이면 네이티브 유리(useNativeGlass 쌓기: 폼이 위)
 *   제목 줄 = (할 일) 빈 동그라미 / (일정) 색 점 + '…입력해 주세요.' 16 + 밑줄 · 줄 높이 52 · 아이콘 20 칸 · 글자 15 · 줄 사이 옅은 선
 *   일정: 시작/끝(날짜 + 오른쪽 시각) · 하루 종일 · 옵션 더보기(반복·대략 일정) | 내 캘린더 · 장소 · 참석자 초대 · 알림 · 카테고리 칩 · 설명 추가
 *   할 일: 날짜 · 알림 시각 · 반복
 * 날짜·시각은 바퀴 시트(노랑 확인). 채팅에서 AI 가 올린 일정은 원문 링크 · 고치면 손 일정이 된다(다시 분석해도 안 덮임).
 */
import { useCallback, useEffect, useState, type ReactNode } from 'react'
import Link from 'next/link'
import { toast } from 'sonner'
import type { OfficeAttendee, OfficeEvent, OfficeEventCategory, OfficeEventKind, OfficeEventRepeat, OfficeStaff } from '@/office/lib/office-chat/contract'
import { OFFICE_EVENT_CATEGORIES, OFFICE_EVENT_CATEGORY_LABEL } from '@/office/lib/office-chat/contract'
import { officeCall } from '@/office/lib/office-chat/client'
import { addDays, diffDays, fullDateLabel, hmToMin, minToHm, REPEAT_LABEL, timeLabel } from '@/office/lib/office-chat/calendar'
import { useNativeGlass } from '@/office/lib/native-glass/useNativeGlass'
import { useOcClass } from '@/office/components/employee/office-chat/officeKit'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import { EVENT_COLORS, KIND_COLOR, KIND_LABEL } from './items'
import { useEnterExit, useLatest, useModalLock } from './motion'
import { BSheet, ChoiceSheet, DatePickerSheet, Layer, Switch, TimePickerSheet } from './Sheets'
import { chatLink } from './DaySheet'

export type FormInit = { type: 'event' | 'todo'; event?: OfficeEvent | null; date: string; time?: string | null }

const REMINDS: Array<{ value: number | null; label: string }> = [
  { value: null, label: '알림 없음' }, { value: 0, label: '정시' }, { value: 5, label: '5분 전' }, { value: 10, label: '10분 전' }, { value: 15, label: '15분 전' },
  { value: 30, label: '30분 전' }, { value: 60, label: '1시간 전' }, { value: 1440, label: '1일 전' },
]
export const remindLabel = (m: number | null) => REMINDS.find((r) => r.value === m)?.label ?? (m == null ? '알림 없음' : `${m}분 전`)
const REPEATS: OfficeEventRepeat[] = ['none', 'daily', 'weekly', 'monthly', 'yearly']

type Sub =
  | { t: 'date'; which: 'start' | 'end' } | { t: 'time'; which: 'start' | 'end' } | { t: 'kind' } | { t: 'remind' } | { t: 'repeat' } | { t: 'color' }
  | { t: 'staff' } | { t: 'delete' } | null

/** 폼 껍데기 — 슬라이드 · 머리(웹 유리 또는 네이티브) · 모달 잠금 */
function FormShell({ title, canSave, busy, onSave, onClose, sub, children }: {
  title: string; canSave: boolean; busy: boolean; onSave: (close: () => void) => void; onClose: () => void; sub: boolean; children: (close: () => void) => ReactNode
}) {
  const cls = useOcClass()
  const dark = cls.includes('oc-night')
  const [on, close] = useEnterExit(onClose, 430)
  useModalLock()
  const saveRef = useLatest(onSave)
  const ok = canSave && !busy
  const glass = useNativeGlass({
    dark, hidden: false, dim: sub, floating: null,
    top: { leading: [{ id: 'form.close', icon: 'close', label: '닫기' }], trailing: [{ id: 'form.save', text: '저장', label: '저장', enabled: ok, foreground: ok ? undefined : '#8E8E93' }], align: 'center', fade: false },
  }, (e) => {
    if (e.type !== 'tap') return
    if (e.id === 'form.close') close()
    else if (e.id === 'form.save' && ok) saveRef.current(close)
  })
  return (
    <Layer z={148}>
      <section aria-label={title} className={`cal-form${on ? ' on' : ''}`}>
        {/* 앱: layout.top = 화면 맨 위 → 알약 아래 끝(ack 뒤 layout 전엔 0 → 상태바 + 웹 머리 높이로 버팀) · 녹화상 알약 아래 9pt 띄움 */}
        {glass.active ? <div style={{ height: glass.top > 0 ? glass.top + 9 : 'calc(var(--cal-sat, env(safe-area-inset-top, 0px)) + 60px)', flexShrink: 0 }} /> : (
          <>
            <div style={{ height: 'var(--cal-sat, env(safe-area-inset-top, 0px))', flexShrink: 0 }} />
            <div className="cal-form-head">
              <button type="button" className="cal-gbtn cal-glass" aria-label="닫기" onClick={close}><TossIcon name="close" size={22} /></button>
              <button type="button" className={`cal-save cal-glass${ok ? ' ok' : ''}`} disabled={!ok} onClick={() => saveRef.current(close)}>{busy ? '저장 중' : '저장'}</button>
            </div>
          </>
        )}
        <div className="cal-form-body">{children(close)}</div>
      </section>
    </Layer>
  )
}

function Row({ icon, children, onClick, right, noline, className, label }: { icon?: ReactNode; children: ReactNode; onClick?: () => void; right?: ReactNode; noline?: boolean; className?: string; label?: string }) {
  const cls = `cal-frow${noline ? ' noline' : ''}${onClick ? '' : ' static'}${className ? ` ${className}` : ''}`
  const body = (<><span className="ic">{icon}</span>{children}{right}</>)
  return onClick
    ? <button type="button" className={cls} onClick={onClick} aria-label={label}>{body}</button>
    : <div className={cls}>{body}</div>
}

async function saveEvent(employeeId: string, ev: Record<string, unknown>): Promise<boolean> {
  const r = await officeCall<{ event: OfficeEvent }>(employeeId, 'event_save', { event: ev })
  if (r.data?.ok) return true
  toast.error(r.data?.code === 'NOT_READY_370' ? '할 일·반복·장소는 준비 중이에요(00370)' : r.data?.error ?? '저장하지 못했어요')
  return false
}
async function deleteEvent(employeeId: string, id: string): Promise<boolean> {
  const r = await officeCall(employeeId, 'event_delete', { id })
  if (r.data?.ok) return true
  toast.error(r.data?.error ?? '지우지 못했어요')
  return false
}

// ── 할 일 ───────────────────────────────────────────────────────────────────

export function TodoForm({ employeeId, init, onClose, onSaved }: { employeeId: string; init: FormInit; onClose: () => void; onSaved: () => void }) {
  const e0 = init.event ?? null
  const [title, setTitle] = useState(e0?.title ?? '')
  const [date, setDate] = useState(e0?.start_date ?? init.date)
  const [time, setTime] = useState<string | null>(e0 ? e0.start_time : null)
  const [repeat, setRepeat] = useState<OfficeEventRepeat>(e0?.repeat ?? 'none')
  const [done, setDone] = useState(e0?.done ?? false)
  const [note, setNote] = useState(e0?.note ?? '')
  const [busy, setBusy] = useState(false)
  const [sub, setSub] = useState<Sub>(null)
  const canSave = title.trim().length > 0

  const save = async (close: () => void) => {
    if (!canSave || busy) return
    setBusy(true)
    // 반복 할 일의 완료는 날마다(done_dates · todo_done) — 시리즈 done 은 의미가 없어 false 로 둔다
    const ok = await saveEvent(employeeId, { id: e0?.id, item_type: 'todo', title: title.trim(), start_date: date, end_date: date, start_time: time, repeat, done: repeat === 'none' ? done : false, note, remind_minutes: time ? 0 : null })
    setBusy(false)
    if (ok) { toast.success(e0 ? '할 일을 고쳤어요' : '할 일을 추가했어요'); onSaved(); close() }
  }
  return (
    <FormShell title={e0 ? '할 일 고치기' : '새 할 일'} canSave={canSave} busy={busy} onSave={(c) => void save(c)} onClose={onClose} sub={!!sub}>
      {(close) => (
        <>
          <div className="cal-ftitle">
            {repeat === 'none' ? (
              <button type="button" aria-label={done ? '안 한 일로' : '한 일로'} className={`cal-tcheck${done ? ' on' : ''}`} onClick={() => setDone(!done)}>
                {done && <TossIcon name="check" size={13} color="#FFFFFF" />}
              </button>
            ) : (
              // 반복 할 일은 그 날 칸(목록·날 시트)에서 체크 — 여기선 반복 표시만
              <span title="반복 할 일 — 날마다 목록에서 체크해요" style={{ width: 22, height: 22, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--c-teal)', flexShrink: 0 }}>
                <TossIcon name="repeat" size={18} />
              </span>
            )}
            <input value={title} onChange={(e) => setTitle(e.target.value)} maxLength={120} placeholder="할 일을 입력해 주세요." enterKeyHint="done" aria-label="할 일" />
          </div>
          <Row icon={<TossIcon name="clock" size={19} />} onClick={() => setSub({ t: 'date', which: 'start' })}><span className="grow">{fullDateLabel(date)}</span></Row>
          <Row icon={<TossIcon name="bell" size={19} />} onClick={() => setSub({ t: 'time', which: 'start' })}>
            <span className={`grow${time ? '' : ' dim'}`}>{time ? timeLabel(time) : '알림 없음'}</span>
          </Row>
          <Row icon={<TossIcon name="repeat" size={19} />} onClick={() => setSub({ t: 'repeat' })}><span className="grow">{REPEAT_LABEL[repeat]}</span></Row>
          <Row icon={<TossIcon name="listLines" size={18} />} className="static">
            <textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder="메모 추가" rows={Math.min(6, Math.max(1, note.split('\n').length))} maxLength={2000} aria-label="메모" />
          </Row>
          {e0 && <button type="button" className="cal-del" onClick={() => setSub({ t: 'delete' })}>할 일 삭제</button>}
          {sub?.t === 'date' && <DatePickerSheet value={date} onPick={setDate} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'time' && <TimePickerSheet value={time ?? '09:00'} clearLabel="알림 없음" onPick={setTime} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'repeat' && <ChoiceSheet title="반복" value={repeat} options={REPEATS.map((r) => ({ value: r, label: REPEAT_LABEL[r] }))} onPick={(v) => setRepeat(v as never)} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'delete' && e0 && <ConfirmDelete what="할 일" onClose={() => setSub(null)} onYes={async () => { if (await deleteEvent(employeeId, e0.id)) { toast.success('할 일을 지웠어요'); onSaved(); close() } }} />}
        </>
      )}
    </FormShell>
  )
}

// ── 일정 ────────────────────────────────────────────────────────────────────

/** 지금 다음 정각(23시 넘으면 23:00) */
export function nextHour(): string {
  const now = new Date(Date.now() + 9 * 3600_000)
  return minToHm(Math.min(23 * 60, (now.getUTCHours() + 1) * 60))
}

export function EventForm({ employeeId, init, onClose, onSaved }: { employeeId: string; init: FormInit; onClose: () => void; onSaved: () => void }) {
  const e0 = init.event ?? null
  const t0 = e0 ? e0.start_time : init.time ?? nextHour()
  const [title, setTitle] = useState(e0?.title ?? '')
  const [color, setColor] = useState<string | null>(e0?.color ?? null)
  const [kind, setKind] = useState<OfficeEventKind>(e0?.kind ?? 'manual')
  const [start, setStart] = useState(e0?.start_date ?? init.date)
  const [end, setEnd] = useState(e0?.end_date ?? init.date)
  const [allDay, setAllDay] = useState(e0 ? !e0.start_time : false)
  const [sTime, setSTime] = useState(t0 ?? '09:00')
  const [eTime, setETime] = useState(e0?.end_time ?? minToHm(Math.min(hmToMin(t0 ?? '09:00') + 60, 23 * 60 + 55)))
  const [approx, setApprox] = useState(e0?.approximate ?? false)
  const [repeat, setRepeat] = useState<OfficeEventRepeat>(e0?.repeat ?? 'none')
  const [more, setMore] = useState(!!e0 && (e0.approximate || e0.repeat !== 'none'))
  const [location, setLocation] = useState(e0?.location ?? '')
  const [attendees, setAttendees] = useState<OfficeAttendee[]>(e0?.attendees ?? [])
  const [remind, setRemind] = useState<number | null>(e0?.remind_minutes ?? null)
  const [category, setCategory] = useState<OfficeEventCategory | null>(e0?.category ?? null)
  const [note, setNote] = useState(e0?.note ?? '')
  const [busy, setBusy] = useState(false)
  const [sub, setSub] = useState<Sub>(null)
  const dotColor = color ?? KIND_COLOR[kind]
  const timeBad = !allDay && start === end && eTime < sTime
  const canSave = title.trim().length > 0 && end >= start && !timeBad

  const pickStart = (d: string) => {
    const span = diffDays(start, end)
    setStart(d)
    setEnd(addDays(d, Math.max(0, span)))
  }
  const pickSTime = (t: string | null) => {
    if (!t) return
    const dur = hmToMin(eTime) - hmToMin(sTime)
    setSTime(t)
    if (start === end) setETime(minToHm(Math.min(hmToMin(t) + Math.max(0, dur), 23 * 60 + 55)))
  }

  const save = async (close: () => void) => {
    if (!canSave || busy) return
    setBusy(true)
    const ok = await saveEvent(employeeId, {
      id: e0?.id, item_type: 'event', title: title.trim(), kind, start_date: start, end_date: end,
      start_time: allDay ? null : sTime, end_time: allDay ? null : eTime, approximate: approx, repeat,
      location: location.trim() || null, attendees, remind_minutes: remind, category, color, note,
    })
    setBusy(false)
    if (ok) { toast.success(e0 ? '일정을 고쳤어요' : '일정을 추가했어요'); onSaved(); close() }
  }

  return (
    <FormShell title={e0 ? '일정 고치기' : '새 일정'} canSave={canSave} busy={busy} onSave={(c) => void save(c)} onClose={onClose} sub={!!sub}>
      {(close) => (
        <>
          <div className="cal-ftitle">
            <button type="button" aria-label="색 고르기" onClick={() => setSub({ t: 'color' })} style={{ width: 20, height: 20, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
              <span style={{ width: 12, height: 12, borderRadius: 6, background: dotColor, transition: 'background-color .2s ease' }} />
            </button>
            <input value={title} onChange={(e) => setTitle(e.target.value)} maxLength={120} placeholder="일정 제목을 입력해 주세요." enterKeyHint="done" aria-label="일정 제목" />
          </div>
          <Row icon={<TossIcon name="clock" size={19} />} className="static" noline={false}>
            <button type="button" className="grow" style={{ textAlign: 'left', height: 52 }} onClick={() => setSub({ t: 'date', which: 'start' })}>{fullDateLabel(start)}</button>
            {!allDay && <button type="button" className="right" style={{ height: 52 }} onClick={() => setSub({ t: 'time', which: 'start' })}>{timeLabel(sTime)}</button>}
          </Row>
          <Row className="static">
            <button type="button" className="grow" style={{ textAlign: 'left', height: 52, color: end < start ? 'var(--c-red)' : undefined }} onClick={() => setSub({ t: 'date', which: 'end' })}>{fullDateLabel(end)}</button>
            {!allDay && <button type="button" className="right" style={{ height: 52, color: timeBad ? 'var(--c-red)' : undefined }} onClick={() => setSub({ t: 'time', which: 'end' })}>{timeLabel(eTime)}</button>}
          </Row>
          <Row className="static" right={<Switch on={allDay} onChange={setAllDay} label="하루 종일" />}><span className="grow">하루 종일</span></Row>
          <Row onClick={() => setMore(!more)} noline={!more} label="옵션 더보기">
            <span className="grow dim">{more ? '옵션 접기' : '옵션 더보기'}</span>
          </Row>
          <div className={`cal-sec-body${more ? '' : ' closed'}`}>
            <div>
              <Row icon={<TossIcon name="repeat" size={19} />} onClick={() => setSub({ t: 'repeat' })}><span className="grow">{REPEAT_LABEL[repeat]}</span></Row>
              <Row className="static" noline right={<Switch on={approx} onChange={setApprox} label="대략 일정" />}>
                <span className="grow">대략 일정<small style={{ display: 'block', fontSize: 12, color: 'var(--c-t3)', marginTop: 2 }}>‘다음 주 중’처럼 날짜가 정확하지 않을 때 빗금으로</small></span>
              </Row>
            </div>
          </div>
          <div className="cal-fsep" />
          <Row icon={<TossIcon name="calendarLine" size={19} />} onClick={() => setSub({ t: 'kind' })}><span className="grow">{KIND_LABEL[kind]}</span></Row>
          <Row icon={<TossIcon name="pin" size={19} />} className="static">
            <input value={location} onChange={(e) => setLocation(e.target.value)} placeholder="장소" maxLength={200} aria-label="장소" />
          </Row>
          <Row icon={<TossIcon name="user" size={19} />} onClick={() => setSub({ t: 'staff' })}>
            <span className="grow">{attendees.length ? attendees.map((a) => a.name).join(', ') : '참석자 초대'}</span>
          </Row>
          <Row icon={<TossIcon name="bell" size={19} />} onClick={() => setSub({ t: 'remind' })}
            right={remind != null ? <span role="button" aria-label="알림 지우기" onClick={(e) => { e.stopPropagation(); setRemind(null) }} style={{ color: 'var(--c-t3)', display: 'flex', padding: 6 }}><TossIcon name="close" size={16} /></span> : undefined}>
            <span className="grow">{remind != null ? remindLabel(remind) : '알림 추가'}</span>
          </Row>
          <Row icon={<TossIcon name="tag" size={19} />} noline className="static"><span className="grow">카테고리</span></Row>
          <div className="cal-chips" style={{ marginLeft: 0, paddingLeft: 50 }}>
            {OFFICE_EVENT_CATEGORIES.map((c) => (
              <button key={c} type="button" className={`cal-chip${category === c ? ' on' : ''}`} aria-pressed={category === c} onClick={() => setCategory(category === c ? null : c)}>
                {OFFICE_EVENT_CATEGORY_LABEL[c]}
              </button>
            ))}
          </div>
          <Row icon={<TossIcon name="listLines" size={18} />} className="static" noline>
            <textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder="설명 추가" rows={Math.min(8, Math.max(1, note.split('\n').length))} maxLength={2000} aria-label="설명" />
          </Row>
          <div style={{ height: 1, background: 'var(--c-field-line)', margin: '0 16px' }} />
          {e0?.source_message_id && (
            <Link href={chatLink(e0.source_message_id)} className="cal-src">
              <TossIcon name="twinkle" size={16} color="var(--c-blue)" />
              <span style={{ flex: 1 }}>{e0.source === 'manual' ? '채팅에서 온 일정이에요(손으로 고침)' : '채팅에서 푸리링이 추가한 일정이에요 · 고치면 손 일정이 돼요'}</span>
              <span style={{ color: 'var(--c-t3)', display: 'flex', alignItems: 'center', gap: 2 }}>원문<TossIcon name="arrowRight" size={14} /></span>
            </Link>
          )}
          {e0 && <button type="button" className="cal-del" onClick={() => setSub({ t: 'delete' })}>일정 삭제</button>}

          {sub?.t === 'date' && <DatePickerSheet value={sub.which === 'start' ? start : end} onPick={sub.which === 'start' ? pickStart : setEnd} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'time' && <TimePickerSheet value={sub.which === 'start' ? sTime : eTime} onPick={sub.which === 'start' ? pickSTime : (t) => { if (t) setETime(t) }} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'repeat' && <ChoiceSheet title="반복" value={repeat} options={REPEATS.map((r) => ({ value: r, label: REPEAT_LABEL[r] }))} onPick={(v) => setRepeat(v as never)} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'kind' && (
            <ChoiceSheet title="캘린더" value={kind} onPick={(v) => setKind(v as never)} onClose={() => setSub(null)} z={160} options={[
              { value: 'manual', label: '내 캘린더', sub: '사내 캘린더 · 손으로 만든 일정', color: KIND_COLOR.manual },
              { value: 'meeting', label: '미팅', sub: '채팅에서 온 일정과 같은 칸', color: KIND_COLOR.meeting },
              { value: 'eta', label: '개발 일정', sub: '완료 예상·배포 같은 개발 일정', color: KIND_COLOR.eta },
            ]} />
          )}
          {sub?.t === 'remind' && <ChoiceSheet title="알림" value={remind} options={REMINDS.map((r) => ({ value: r.value, label: r.label }))} onPick={(v) => setRemind(v as never)} onClose={() => setSub(null)} z={160} />}
          {sub?.t === 'color' && (
            <ChoiceSheet title="색" value={color} onPick={(v) => setColor(v as never)} onClose={() => setSub(null)} z={160}
              options={[{ value: null, label: `기본 (${KIND_LABEL[kind]})`, color: KIND_COLOR[kind] }, ...EVENT_COLORS.map((c) => ({ value: c.hex, label: c.name, color: c.hex }))]} />
          )}
          {sub?.t === 'staff' && <StaffSheet employeeId={employeeId} value={attendees} onPick={setAttendees} onClose={() => setSub(null)} />}
          {sub?.t === 'delete' && e0 && <ConfirmDelete what="일정" onClose={() => setSub(null)} onYes={async () => { if (await deleteEvent(employeeId, e0.id)) { toast.success('일정을 지웠어요'); onSaved(); close() } }} />}
        </>
      )}
    </FormShell>
  )
}

function ConfirmDelete({ what, onYes, onClose }: { what: string; onYes: () => Promise<void>; onClose: () => void }) {
  const [busy, setBusy] = useState(false)
  return (
    <BSheet onClose={onClose} z={162}>
      {(close) => (
        <div style={{ padding: '4px 20px 20px' }}>
          <div style={{ fontSize: 19, fontWeight: 700, color: 'var(--c-t1)' }}>이 {what}을 지울까요?</div>
          <div style={{ marginTop: 6, fontSize: 14.5, color: 'var(--c-t3)' }}>지운 {what}은 캘린더에서 사라져요.</div>
          <div style={{ display: 'flex', gap: 8, marginTop: 22 }}>
            <button type="button" className="cal-sub-btn" style={{ margin: 0, flex: 1, width: 'auto' }} onClick={close}>취소</button>
            <button type="button" className="cal-sub-btn" disabled={busy} style={{ margin: 0, flex: 1, width: 'auto', color: '#FFFFFF', background: 'var(--c-red)' }}
              onClick={async () => { setBusy(true); await onYes(); setBusy(false); close() }}>지우기</button>
          </div>
        </div>
      )}
    </BSheet>
  )
}

let staffCache: OfficeStaff[] | null = null
function StaffSheet({ employeeId, value, onPick, onClose }: { employeeId: string; value: OfficeAttendee[]; onPick: (v: OfficeAttendee[]) => void; onClose: () => void }) {
  const [staff, setStaff] = useState<OfficeStaff[] | null>(staffCache)
  const [sel, setSel] = useState<OfficeAttendee[]>(value)
  const load = useCallback(async () => {
    const r = await officeCall<{ staff: OfficeStaff[] }>(employeeId, 'event_staff')
    if (r.data?.ok) { staffCache = r.data.staff; setStaff(r.data.staff) } else setStaff((s) => s ?? [])
  }, [employeeId])
  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 서버에서 읽기(응답 뒤 setState)
    void load()
  }, [load])
  const has = (id: string) => sel.some((a) => a.id === id)
  return (
    <BSheet onClose={onClose} z={160} maxHeight="78%">
      {(close) => (
        <>
          <div className="cal-sheet-title" style={{ paddingTop: 4 }}>참석자 초대</div>
          <div style={{ flex: 1, minHeight: 0, overflowY: 'auto' }}>
            {staff === null ? <div style={{ padding: '24px 20px', color: 'var(--c-t3)', fontSize: 14 }}>불러오는 중…</div>
              : staff.length === 0 ? <div style={{ padding: '24px 20px', color: 'var(--c-t3)', fontSize: 14 }}>초대할 사내 계정이 없어요</div>
              : staff.map((s) => (
                <button key={s.id} type="button" className="cal-list-row" role="checkbox" aria-checked={has(s.id)}
                  onClick={() => setSel(has(s.id) ? sel.filter((a) => a.id !== s.id) : [...sel, { id: s.id, name: s.name }])}>
                  <span style={{ width: 34, height: 34, borderRadius: 17, background: 'var(--c-band)', color: 'var(--c-t2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><TossIcon name="user" size={18} /></span>
                  <span style={{ flex: 1, minWidth: 0 }}>
                    <span style={{ display: 'block', fontWeight: 600 }}>{s.name}</span>
                    <span style={{ display: 'block', fontSize: 12.5, color: 'var(--c-t3)', marginTop: 1 }}>{s.login}</span>
                  </span>
                  <span className="cal-box" style={{ background: has(s.id) ? 'var(--c-blue)' : 'transparent', boxShadow: has(s.id) ? 'none' : 'inset 0 0 0 2px var(--c-t4)', borderRadius: 11 }}>
                    {has(s.id) && <TossIcon name="check" size={14} color="#FFFFFF" />}
                  </span>
                </button>
              ))}
          </div>
          <button type="button" className="cal-confirm" style={{ marginTop: 12 }} onClick={() => { onPick(sel); close() }}>확인{sel.length ? ` (${sel.length})` : ''}</button>
        </>
      )}
    </BSheet>
  )
}
