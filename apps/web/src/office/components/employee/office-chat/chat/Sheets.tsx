'use client'

/**
 * 채팅방 위에 뜨는 시트·판 모음 — AI 에게 묻기(카톡 'ChatGPT' 자리) · AI 정리(카톡 '챗봇 beta' 자리) · 날짜로 이동 · 공감한 사람 · 선택 복사 ·
 * 캡처 미리보기 · 사진 보기 · 공지 띠 · 책갈피 · 입력창 잠금 풀기 · 다른 공감 고르기.
 */
import { useEffect, useMemo, useRef, useState, type CSSProperties } from 'react'
import { copyToClipboard, kstTime, officeCall, shareImage } from '@/office/lib/office-chat/client'
import type { OfficeMember, OfficeMessage } from '@/office/lib/office-chat/contract'
import { dayLabel, monthDay } from '@/office/lib/office-chat/room-logic'
import { gifSources, gifViewerSources, gifViewerWidth, stableSrc } from '@/office/lib/office-chat/media'
import type { ParsedSummary } from '@/office/lib/office-chat/ai-tools'
import { KEmoji } from '../store/kakao/KakaoChat'
import { YM_EMOJI_CHIPS, YM_EMOJI_GROUPS, ymEmojiName, ymEmojiSearch, ymRecentReactions, ymRememberReaction, type YmEmojiRow } from '@/office/lib/ym-talk/ym-emoji'
import type { Msg } from './useRoomFeed'
import { ChatStyles, GlassCircle, KAvatar, KPage, KSheet, Spinner, TossIcon, useBackHandler, useChatTheme, useChatZLift, useKToast, useLeave } from './chatKit'
import { useFileActions } from './fileActions'
import { useViewerZoom } from './viewerZoom'
import { createPortal } from 'react-dom'
import { useNativeGlass } from '@/office/lib/native-glass/useNativeGlass'
import { isVideoAttachment } from '@/office/lib/office-chat/video'

const quoteOf = (m: Msg) => m.body || (m.attachment?.kind === 'image' ? '사진' : m.attachment?.kind === 'gif' ? 'GIF' : isVideoAttachment(m.attachment) ? '동영상' : m.attachment ? `파일 · ${m.attachment.name}` : '')

function SheetButtons({ children }: { children: React.ReactNode }) {
  return <div style={{ display: 'flex', gap: 8, padding: '14px 20px 16px' }}>{children}</div>
}
const btn = (primary: boolean): React.CSSProperties => ({
  flex: 1, height: 50, borderRadius: 14, border: 0, fontSize: 15.5, fontWeight: 700, cursor: 'pointer',
  background: primary ? 'var(--k-mine)' : 'var(--k-card2)', color: primary ? 'var(--k-on-mine)' : 'var(--k-t1)',
})

export function AiAnswerSheet({ employeeId, m, onClose, toast }: { employeeId: string; m: Msg; onClose: () => void; toast: (t: string) => void }) {
  const [answer, setAnswer] = useState<string | null>(null)
  const [err, setErr] = useState<string | null>(null)
  useEffect(() => {
    let alive = true
    void officeCall<{ answer: string }>(employeeId, 'ask_ai', { id: m.id }, 20_000).then((r) => {
      if (!alive) return
      if (r.data?.ok) setAnswer(r.data.answer)
      else setErr(r.data?.error ?? 'AI 가 잠깐 바빠요')
    })
    return () => { alive = false }
  }, [employeeId, m.id])
  return (
    <KSheet onClose={onClose} height={0.62} expandable title={<span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}><TossIcon name="twinkle" size={16} color="var(--k-blue)" />AI 에게 묻기</span>}>
      {(close) => (
        <div>
          <div style={{ margin: '6px 20px 0', padding: '10px 12px', borderRadius: 12, background: 'var(--k-card2)', fontSize: 13, color: 'var(--k-t2)', lineHeight: 1.5 }}>
            <div style={{ fontWeight: 700, color: 'var(--k-t1)', marginBottom: 3 }}>{m.sender_name} · {kstTime(m.created_at)}</div>
            <div style={{ display: '-webkit-box', WebkitLineClamp: 4, WebkitBoxOrient: 'vertical', overflow: 'hidden', whiteSpace: 'pre-wrap' }}>{quoteOf(m)}</div>
          </div>
          <div style={{ padding: '16px 22px 4px', fontSize: 15, lineHeight: 1.7, whiteSpace: 'pre-wrap', minHeight: 120 }}>
            {err ? <span style={{ color: 'var(--k-t3)' }}>{err}</span> : answer ?? (
              <span style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {[92, 80, 86, 54].map((w, i) => <span key={i} className="k-skel" style={{ width: `${w}%`, height: 14, borderRadius: 7 }} />)}
              </span>
            )}
          </div>
          <SheetButtons>
            <button type="button" className="k-press" style={btn(false)} onClick={close}>닫기</button>
            <button type="button" className="k-press" style={{ ...btn(true), opacity: answer ? 1 : 0.4 }} disabled={!answer}
              onClick={async () => { if (answer && await copyToClipboard(answer)) toast('복사했어요') }}>복사</button>
          </SheetButtons>
        </div>
      )}
    </KSheet>
  )
}

export function SummarySheet({ employeeId, roomId, onClose, onSend, toast }: { employeeId: string; roomId: string; onClose: () => void; onSend: (text: string) => void; toast: (t: string) => void }) {
  const [res, setRes] = useState<{ s: ParsedSummary; count: number } | null>(null)
  const [err, setErr] = useState<string | null>(null)
  useEffect(() => {
    let alive = true
    void officeCall<{ summary: ParsedSummary; count: number }>(employeeId, 'summarize', { room_id: roomId }, 32_000).then((r) => {
      if (!alive) return
      if (r.data?.ok) setRes({ s: r.data.summary, count: r.data.count })
      else setErr(r.data?.error ?? 'AI 가 잠깐 바빠요')
    })
    return () => { alive = false }
  }, [employeeId, roomId])
  const asText = (s: ParsedSummary) => [
    '[AI 정리]', s.summary,
    s.decisions.length ? `\n정해진 일\n${s.decisions.map((x) => `• ${x}`).join('\n')}` : '',
    s.todos.length ? `\n할 일\n${s.todos.map((x) => `• ${x}`).join('\n')}` : '',
    s.schedule.length ? `\n일정\n${s.schedule.map((x) => `• ${x}`).join('\n')}` : '',
  ].filter(Boolean).join('\n')
  const section = (title: string, list: string[], icon: 'checkCircle' | 'listLines' | 'calendarCheck', color: string) => list.length > 0 && (
    <div className="k-rise" style={{ marginTop: 18 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 13, fontWeight: 700, color }}><TossIcon name={icon} size={15} />{title}</div>
      {list.map((x, i) => <div key={i} style={{ marginTop: 7, fontSize: 14.5, lineHeight: 1.55, paddingLeft: 21, color: 'var(--k-t1)' }}>{x}</div>)}
    </div>
  )
  return (
    <KSheet onClose={onClose} height={0.7} expandable title={<span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}><TossIcon name="robot" size={16} />AI 정리 <i style={{ fontSize: 11, fontWeight: 600, color: 'var(--k-t3)' }}>beta</i></span>}>
      {(close) => (
        <div>
          <div style={{ padding: '8px 22px 4px', minHeight: 160 }}>
            {err ? <div style={{ color: 'var(--k-t3)', fontSize: 15, paddingTop: 20 }}>{err}</div> : !res ? (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 9, paddingTop: 6 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 13, color: 'var(--k-t3)', marginBottom: 4 }}><Spinner size={13} />최근 대화를 읽고 있어요</div>
                {[90, 76, 84, 60, 70].map((w, i) => <span key={i} className="k-skel" style={{ width: `${w}%`, height: 14, borderRadius: 7 }} />)}
              </div>
            ) : (
              <>
                <div style={{ fontSize: 12, color: 'var(--k-t3)' }}>최근 글 {res.count}개를 정리했어요</div>
                <div className="k-rise" style={{ marginTop: 8, fontSize: 15, lineHeight: 1.7, whiteSpace: 'pre-wrap' }}>{res.s.summary}</div>
                {section('정해진 일', res.s.decisions, 'checkCircle', '#2FCB6E')}
                {section('할 일', res.s.todos, 'listLines', 'var(--k-blue)')}
                {section('일정', res.s.schedule, 'calendarCheck', '#B48CF2')}
              </>
            )}
          </div>
          <SheetButtons>
            <button type="button" className="k-press" style={{ ...btn(false), opacity: res ? 1 : 0.4 }} disabled={!res} onClick={async () => { if (res && await copyToClipboard(asText(res.s))) toast('복사했어요') }}>복사</button>
            <button type="button" className="k-press" style={{ ...btn(true), opacity: res ? 1 : 0.4 }} disabled={!res} onClick={() => { if (res) { onSend(asText(res.s)); close() } }}>채팅방에 보내기</button>
          </SheetButtons>
        </div>
      )}
    </KSheet>
  )
}

export function DayJumpSheet({ employeeId, roomId, onPick, onClose }: { employeeId: string; roomId: string; onPick: (iso: string, day: string) => void; onClose: () => void }) {
  const [days, setDays] = useState<Array<{ day: string; first: string; count: number }> | null>(null)
  useEffect(() => {
    let alive = true
    void officeCall<{ days: Array<{ day: string; first: string; count: number }> }>(employeeId, 'days', { room_id: roomId }).then((r) => { if (alive) setDays(r.data?.ok ? r.data.days : []) })
    return () => { alive = false }
  }, [employeeId, roomId])
  return (
    <KSheet onClose={onClose} height={0.6} expandable title="날짜로 이동">
      {(close) => (
        <div style={{ padding: '4px 0 12px' }}>
          {!days ? <div style={{ display: 'flex', justifyContent: 'center', padding: 30 }}><Spinner size={18} /></div> : days.map((d, i) => (
            <button key={d.day} type="button" className="k-row k-rise" style={{ height: 52, animationDelay: `${Math.min(i, 10) * 20}ms` }} onClick={() => { close(); window.setTimeout(() => onPick(d.first, d.day), 200) }}>
              <span style={{ display: 'flex', color: 'var(--k-t3)' }}><TossIcon name="calendar31" size={19} /></span>
              <span style={{ flex: 1, fontSize: 15 }}>{dayLabel(d.day)}</span>
              <span style={{ fontSize: 13, color: 'var(--k-t3)' }}>{d.count}개</span>
            </button>
          ))}
        </div>
      )}
    </KSheet>
  )
}

export function ReactorsSheet({ m, members, onClose }: { m: Msg; members: OfficeMember[]; onClose: () => void }) {
  const byId = new Map(members.map((x) => [x.id, x]))
  const entries = Object.entries(m.reactions ?? {}).filter(([, ids]) => ids.length)
  return (
    <KSheet onClose={onClose} title="공감한 사람">
      {() => (
        <div style={{ padding: '4px 0 14px' }}>
          {entries.flatMap(([emoji, ids]) => ids.map((id) => {
            const p = byId.get(id)
            return (
              <div key={`${emoji}-${id}`} style={{ display: 'flex', alignItems: 'center', gap: 12, height: 52, padding: '0 20px' }}>
                <KAvatar name={p?.name ?? '?'} seed={p?.login ?? id} size={36} />
                <span style={{ flex: 1, fontSize: 15 }}>{p?.name ?? '나간 사람'}</span>
                <KEmoji e={emoji} size={26} />
              </div>
            )
          }))}
        </div>
      )}
    </KSheet>
  )
}

/**
 * 공감 고르기(⊕) — 원라인 자체 이모지 그림 판(public/ym-emoji · 261208 사장 "원라인에 만든 이모지 넣어줘 — 공감표시").
 * 찾기 칸 + 낱말 칩 + 최근사용 + 묶음(기본·동물·하트·손·음식·사물·문방구). 서버에는 이모지 글자만 남는다(그림은 화면에서만).
 */
export function MoreReactionSheet({ onPick, onClose, onLeave }: { onPick: (e: string) => void; onClose: () => void; onLeave?: () => void }) {
  return (
    <KSheet onClose={onClose} onLeave={onLeave} title="공감 고르기" height={0.62} expandable>
      {(close) => <YmReactGrid onPick={(e) => { try { ymRememberReaction(e) } catch { /* 최근 목록 못 적음 — 공감은 그대로 */ } onPick(e); close() }} />}
    </KSheet>
  )
}

function YmReactGrid({ onPick }: { onPick: (e: string) => void }) {
  const [q, setQ] = useState('')
  const [recent] = useState<string[]>(() => (typeof window === 'undefined' ? [] : ymRecentReactions()))
  const results = useMemo(() => (q.trim() ? ymEmojiSearch(q) : null), [q])
  const cell = (row: YmEmojiRow | string, key: string) => {
    const e = typeof row === 'string' ? row : row[0]
    const name = typeof row === 'string' ? ymEmojiName(e) ?? e : row[2]
    return (
      <button key={key} type="button" aria-label={`공감 ${name}`} className="k-press" onClick={() => onPick(e)}
        style={{ height: 52, border: 0, padding: 0, background: 'transparent', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
        <KEmoji e={e} size={34} />
      </button>
    )
  }
  const grid = (list: ReadonlyArray<YmEmojiRow | string>, key: string) => (
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(6, 1fr)', padding: '0 10px' }}>{list.map((r, i) => cell(r, `${key}-${i}`))}</div>
  )
  const head = (t: string) => <div style={{ padding: '14px 20px 4px', fontSize: 13, fontWeight: 600, color: 'var(--k-t3)' }}>{t}</div>
  return (
    <div style={{ paddingBottom: 14 }}>
      <div style={{ position: 'sticky', top: 0, zIndex: 1, background: 'var(--k-sheet)', padding: '4px 16px 8px' }}>
        <label style={{ height: 38, borderRadius: 19, background: 'var(--k-card2)', display: 'flex', alignItems: 'center', gap: 7, padding: '0 14px', color: 'var(--k-t3)' }}>
          <TossIcon name="search" size={16} />
          <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="찾고 싶은 공감 검색" aria-label="찾고 싶은 공감 검색" enterKeyHint="search"
            style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16, padding: 0 }} />
          {q && <button type="button" aria-label="지우기" onClick={() => setQ('')} style={{ width: 18, height: 18, borderRadius: 9, border: 0, padding: 0, background: 'var(--k-t3)', color: 'var(--k-sheet)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}><TossIcon name="close" size={10} /></button>}
        </label>
        <div role="group" aria-label="공감 찾기 낱말" style={{ display: 'flex', gap: 6, overflowX: 'auto', scrollbarWidth: 'none', marginTop: 10 }}>
          {YM_EMOJI_CHIPS.map((t) => {
            const on = q.trim() === t
            return (
              <button key={t} type="button" aria-pressed={on} onClick={() => setQ(on ? '' : t)}
                style={{ flexShrink: 0, height: 30, padding: '0 12px', borderRadius: 15, border: 0, background: on ? 'var(--k-t1)' : 'var(--k-card2)', color: on ? 'var(--k-sheet)' : 'var(--k-t2)', fontSize: 13.5, fontWeight: 600, cursor: 'pointer', whiteSpace: 'nowrap' }}>
                {t}
              </button>
            )
          })}
        </div>
      </div>
      {results ? (
        results.length ? <>{head('검색 결과')}{grid(results, 'q')}</>
          : <div style={{ padding: '40px 20px', textAlign: 'center', fontSize: 14, color: 'var(--k-t3)' }}>찾는 공감이 없어요</div>
      ) : (
        <>
          {recent.length > 0 && <>{head('최근 사용')}{grid(recent, 'recent')}</>}
          {YM_EMOJI_GROUPS.map((g) => <div key={g.key}>{head(g.title)}{grid(g.items, g.key)}</div>)}
        </>
      )}
    </div>
  )
}

export function SelectCopyPage({ m, onClose, toast }: { m: Msg; onClose: () => void; toast: (t: string) => void }) {
  return (
    <KPage title="선택 복사" onClose={onClose} z={160}>
      {(close, pad) => (
        <div style={{ padding: `0 20px`, paddingTop: pad.top, paddingBottom: `calc(${typeof pad.bottom === 'number' ? `${pad.bottom}px` : pad.bottom} + 90px)` }}>
          <div style={{ fontSize: 13, color: 'var(--k-t3)', margin: '6px 0 12px' }}>{m.sender_name} · {kstTime(m.created_at)} · 길게 눌러 필요한 만큼 고르세요</div>
          <div style={{ fontSize: 17, lineHeight: 1.7, whiteSpace: 'pre-wrap', wordBreak: 'break-word', userSelect: 'text', WebkitUserSelect: 'text', WebkitTouchCallout: 'default' }}>{m.body}</div>
          <div style={{ position: 'fixed', left: 16, right: 16, bottom: 'calc(var(--k-sb) + 12px)' }}>
            <button type="button" className="k-press" style={{ ...btn(true), width: '100%' }} onClick={async () => { if (await copyToClipboard(m.body)) { toast('전체 복사했어요'); close() } }}>전체 복사</button>
          </div>
        </div>
      )}
    </KPage>
  )
}

export function CapturePreview({ dataUrl, onClose, toast }: { dataUrl: string; onClose: () => void; toast: (t: string) => void }) {
  return (
    <KSheet onClose={onClose} title="캡처" height={0.72} expandable>
      {(close) => (
        <div>
          <div style={{ padding: '6px 20px', display: 'flex', justifyContent: 'center' }}>
            {/* eslint-disable-next-line @next/next/no-img-element -- 화면에서 막 만든 data URL */}
            <img src={dataUrl} alt="캡처한 말풍선" style={{ maxWidth: '100%', maxHeight: '48vh', borderRadius: 14, boxShadow: 'var(--k-shadow)' }} />
          </div>
          <SheetButtons>
            <button type="button" className="k-press" style={btn(false)} onClick={close}>닫기</button>
            <button type="button" className="k-press" style={btn(true)} onClick={async () => {
              const r = await shareImage(dataUrl, `사내채팅_캡처_${Date.now()}.png`)
              if (r === 'downloaded') toast('이미지를 저장했어요')
              if (r !== 'failed') close()
            }}>공유 · 저장</button>
          </SheetButtons>
        </div>
      )}
    </KSheet>
  )
}

const noGlassEvent = () => {}

/**
 * 크게 보기 그림 주소 — 처음부터 말풍선이 이미 받아 둔 주소로(빈 화면 뒤 '뚝' 금지, 리뷰).
 *  · 사진: 말풍선과 같은 stableSrc(경로별 첫 서명 주소) — 다시 들어온 뒤·폴 뒤 새 서명으로 원본을 처음부터 다시 받지 않는다
 *  · GIF: 말풍선의 200w.webp 를 먼저 그리고, 큰 giphy.webp(안 되면 원래 주소)를 미리 받아 다 받으면 바꾼다
 */
function useViewerSrc(m: Msg): { src: string; onError?: () => void } {
  const att = m.attachment
  const raw = m.attachment_url ?? ''
  const isGif = att?.kind === 'gif'
  const gifUrl = isGif ? att?.url ?? raw : ''
  // 그릴 차례(말풍선과 같음: 200w.webp → 200w.gif → 원래) · 바꿔 낄 큰 것(giphy.webp → 원래)
  const chain = useMemo(() => (gifUrl ? gifSources(gifUrl) : []), [gifUrl])
  const upgrades = useMemo(() => (gifUrl ? gifViewerSources(gifUrl).upgrades : []), [gifUrl])
  const [fail, setFail] = useState<{ url: string; n: number }>({ url: gifUrl, n: 0 })
  const [upgraded, setUpgraded] = useState<{ url: string; src: string } | null>(null)
  useEffect(() => {
    if (!upgrades.length) return
    let alive = true
    let i = 0
    let img: HTMLImageElement | null = null
    const next = () => {
      if (!alive || i >= upgrades.length) return
      const url = upgrades[i++]
      img = new Image()
      img.onload = () => { if (alive) setUpgraded({ url: gifUrl, src: url }) }
      img.onerror = next
      img.src = url
    }
    next()
    return () => { alive = false; if (img) { img.onload = null; img.onerror = null } }
  }, [upgrades, gifUrl])
  if (isGif) {
    if (upgraded && upgraded.url === gifUrl) return { src: upgraded.src }
    const n = fail.url === gifUrl ? fail.n : 0
    return { src: chain[Math.min(n, chain.length - 1)] ?? raw, onError: () => setFail((f) => ({ url: gifUrl, n: (f.url === gifUrl ? f.n : 0) + 1 })) }
  }
  if (att?.kind === 'image' && att.path && raw) return { src: stableSrc(att.path, raw) }
  return { src: raw }
}

/** ownGlass=false — 띄운 쪽(채팅방)이 자기 spec 에 hidden 을 얹어 앱 크롬을 숨긴다(W1). 기본은 맨몸 {hidden} 을 직접 */
/**
 * 사진 크게 보기 — [저장] = fileActions(앱 = 공유 시트로 사진 저장 · 브라우저 = 내려받기). 예전엔 location.href = 받기 주소라 앱에서 조용히 안 받아졌다(261116 사장)
 */
/**
 * staticUrl = 공개 주소 사진(가게 채팅 chat-images 등 — 사내 서명 주소가 아님, 261118): 받기·공유를 그 주소로 바로(사내 file_url 을 부르지 않는다).
 */
export function ImageViewer({ employeeId, m, onClose, onLeave, ownGlass = true, staticUrl, hideTime = false, noSave = false, gallery }: {
  employeeId: string; m: Msg | OfficeMessage; onClose: () => void; onLeave?: () => void; ownGlass?: boolean; staticUrl?: string
  /** 날짜·시각 줄 숨김(가게 채팅 hideTimes — 아가씨 앱 초이스톡은 시각을 안 보인다). 사내 채팅은 안 넘긴다 */
  hideTime?: boolean
  /** 사진 저장 막은 방(톡방 보안 설정 save — 00418 · 261204) — [저장] 단추 없음 · 사진 꾹 눌러 저장(iOS 미리보기 메뉴) 막음 */
  noSave?: boolean
  /** 한 말풍선 사진 묶음(카톡 판 바둑판 · 공개 주소) — 옆으로 밀어 같은 묶음 사진을 넘긴다 · 머리에 'n / N'(261206 PDF 2번).
   *  처음·끝에서 더 안 간다 · 다른 말풍선 사진으로 안 넘어간다. 2장 미만이면 종전 한 장 보기 */
  gallery?: { urls: readonly string[]; index: number }
}) {
  const { cls, dark } = useChatTheme()
  const zLift = useChatZLift()
  const [toastNode, toast] = useKToast()
  const urls = gallery && gallery.urls.length > 1 ? gallery.urls : null
  const [idx, setIdx] = useState(() => (urls ? Math.min(Math.max(0, gallery?.index ?? 0), urls.length - 1) : 0))
  // 지금 보는 장 — 저장·이름 줄은 이 장으로(StoreChatRoom onOpenPhoto 와 같은 모양)
  const cur = (urls ? { ...m, attachment_url: urls[idx], attachment: m.attachment ? { ...m.attachment, path: urls[idx] } : null } : m) as Msg
  const curStatic = urls ? urls[idx] : staticUrl
  const isGif = m.attachment?.kind === 'gif'
  const [out, leave] = useLeave(onClose, 220, onLeave)
  const [dy, setDy] = useState(0)
  const [dx, setDx] = useState(0)
  const [dragging, setDragging] = useState(false)
  /** 손가락 — 처음 8px 로 방향을 정한다(옆 = 넘기기 · 아래 = 닫기) */
  const start = useRef<{ x: number; y: number; axis: 'x' | 'y' | null } | null>(null)
  useBackHandler(!out, leave)
  // 사진 보기는 화면 전체 — 네이티브 유리(방 머리·입력창)를 숨긴다. 안 그러면 닫기 자리를 앱 '뒤로'가 받아 방을 나갔다(리뷰 K)
  useNativeGlass(ownGlass ? { dark, hidden: true } : null, noGlassEvent)
  const view = useViewerSrc(cur)
  const last = urls ? urls.length - 1 : 0
  const go = (d: -1 | 1) => setIdx((i) => Math.min(last, Math.max(0, i + d)))
  // 확대(두 손가락 · 두 번 톡 · 휠 — 261207 워라벨 "사진방 사진 확대 가능하게") · 넘기면 1배로
  const zoom = useViewerZoom(urls ? idx : (cur.attachment_url ?? ''))
  const zoomStyle = (extraY = 0, extraS = 1): CSSProperties => ({
    transform: `translate(${zoom.z.x}px, ${zoom.z.y + extraY}px) scale(${zoom.z.s * extraS})`,
    transition: dragging || zoom.live ? 'none' : 'transform .26s cubic-bezier(.2,.9,.3,1)', willChange: 'transform',
  })
  // PC = ← → 키 · 양옆 단추(마우스 있는 기기만)
  useEffect(() => {
    if (!urls) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'ArrowLeft') { e.preventDefault(); setIdx((i) => Math.max(0, i - 1)) }
      else if (e.key === 'ArrowRight') { e.preventDefault(); setIdx((i) => Math.min(urls.length - 1, i + 1)) }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [urls])
  const [finePointer] = useState(() => typeof window !== 'undefined' && !!window.matchMedia?.('(hover: hover) and (pointer: fine)').matches)
  // GIF — 작은 200w 로 시작해 큰 것으로 바꿔 끼우므로 그림 크기와 상관없이 같은 자리(화면에 맞춘 비율 상자 · 긴 변 480 까지)에 — 바꿀 때 커지며 들썩이지 않게.
  // max 100% 는 cq 단위를 모르는 브라우저(iOS 15 · 크롬 105 전)용 — 그땐 폭 식이 통째로 버려져 큰 원본이 화면 밖으로 넘쳤다(리뷰)
  const ga = m.attachment?.kind === 'gif' ? m.attachment : null
  const gifW = ga ? gifViewerWidth(ga.w, ga.h) : null
  const gifFit: CSSProperties | null = ga && gifW ? { width: gifW, aspectRatio: `${ga.w} / ${ga.h}`, height: 'auto', maxWidth: '100%', maxHeight: '100%' } : null
  const guard: CSSProperties | null = noSave ? { WebkitTouchCallout: 'none', WebkitUserSelect: 'none', userSelect: 'none' } as CSSProperties : null
  const sideBtn = (d: -1 | 1): CSSProperties => ({ position: 'absolute', top: '50%', [d < 0 ? 'left' : 'right']: 12, transform: 'translateY(-50%)', display: 'flex' })
  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={cls} role="dialog" aria-modal="true" data-pull-refresh-ignore data-native-nav-blocked="true"
      onTouchStart={(e) => {
        // 확대 중이거나 두 손가락 = 사진 칸(useViewerZoom)이 맡는다 — 밀어 닫기·넘기기 안 함
        if (e.touches.length > 1 || zoom.busy()) { start.current = null; setDragging(false); setDx(0); setDy(0); return }
        start.current = { x: e.touches[0].clientX, y: e.touches[0].clientY, axis: null }; setDragging(true)
      }}
      onTouchMove={(e) => {
        const g = start.current
        if (!g) return
        if (zoom.busy()) { start.current = null; setDragging(false); setDx(0); setDy(0); return }
        const mx = e.touches[0].clientX - g.x
        const my = e.touches[0].clientY - g.y
        if (g.axis === null) {
          if (Math.abs(mx) < 8 && Math.abs(my) < 8) return
          g.axis = urls && Math.abs(mx) > Math.abs(my) ? 'x' : 'y'
        }
        if (g.axis === 'y') setDy(Math.max(0, my))
        else setDx((idx === 0 && mx > 0) || (idx === last && mx < 0) ? 0 : mx) // 처음·끝 = 더 안 간다
      }}
      onTouchEnd={() => {
        const g = start.current
        start.current = null
        setDragging(false)
        if (g?.axis === 'x') {
          const far = Math.min(60, window.innerWidth * 0.18)
          if (dx <= -far) go(1)
          else if (dx >= far) go(-1)
          setDx(0)
          return
        }
        if (dy > 120) leave(); else setDy(0)
      }}
      style={{ position: 'fixed', inset: 0, zIndex: 170 + zLift, background: `rgba(0,0,0,${Math.max(0.4, 0.97 - dy / 500)})`, display: 'flex', flexDirection: 'column',
        animation: out ? 'kFadeOut .22s ease forwards' : 'kFade .22s ease both' }}>
      <ChatStyles />
      <div style={{ paddingTop: 'max(var(--k-st), 8px)', display: 'flex', alignItems: 'center', gap: 10, padding: 'max(var(--k-st), 8px) 16px 8px', color: '#FFFFFF' }}>
        <GlassCircle native={false} icon="close" label="닫기" onClick={leave} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} />
        <div style={{ flex: 1, minWidth: 0, textAlign: 'center' }}>
          <div style={{ fontSize: 15, fontWeight: 700 }}>{m.sender_name}</div>
          {!hideTime && <div style={{ fontSize: 12, opacity: 0.7, marginTop: 1 }}>{monthDay(m.created_at)} {kstTime(m.created_at)}</div>}
          {urls && <div data-viewer-count="" aria-live="polite" style={{ fontSize: 12.5, opacity: 0.85, marginTop: 2, fontVariantNumeric: 'tabular-nums' }}>{idx + 1} / {urls.length}</div>}
        </div>
        {/* GIF 는 저장소 파일이 아니라 받기가 없다(자리만 맞춤) · 묶음은 넘길 때마다 그 장을 받는다(key) */}
        {isGif || noSave ? <span style={{ width: 44, flexShrink: 0 }} /> : (
          <ViewerSave key={curStatic ?? cur.attachment_url ?? ''} employeeId={employeeId} m={cur} staticUrl={curStatic} toast={toast} />
        )}
      </div>
      {urls ? (
        <div data-viewer-gallery="" style={{ flex: 1, minHeight: 0, position: 'relative', overflow: 'hidden' }} onClick={leave}>
          <div style={{ height: '100%', transform: `translateY(${dy}px) scale(${1 - dy / 1600})`, transition: dragging ? 'none' : 'transform .3s cubic-bezier(.2,.9,.3,1)', animation: 'ocZoom .32s cubic-bezier(.16,1,.3,1) both' }}>
            <div style={{ display: 'flex', height: '100%', transform: `translateX(calc(${-idx * 100}% + ${dx}px))`, transition: dragging ? 'none' : 'transform .3s cubic-bezier(.2,.9,.3,1)' }}>
              {urls.map((u, i) => (
                <div key={`${i}:${u}`} aria-hidden={i !== idx} {...(i === idx ? zoom.bind : {})} data-viewer-zoom={i === idx ? zoom.z.s.toFixed(2) : undefined}
                  style={{ flex: '0 0 100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 12, boxSizing: 'border-box', touchAction: 'none', overflow: 'hidden' }}>
                  {/* 지금 장 · 양옆 한 장씩만 그린다(묶음 10장을 한꺼번에 받지 않게) */}
                  {Math.abs(i - idx) <= 1 && (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={u} alt="" onClick={(e) => e.stopPropagation()} draggable={false} onContextMenu={noSave ? (e) => e.preventDefault() : undefined}
                      style={{ maxWidth: '100%', maxHeight: '100%', ...guard, objectFit: 'contain', borderRadius: 6, ...(i === idx ? zoomStyle() : {}) }} />
                  )}
                </div>
              ))}
            </div>
          </div>
          {/* 단추 누름이 바깥(닫기)으로 번지지 않게 감싼다 */}
          {finePointer && idx > 0 && <span onClick={(e) => e.stopPropagation()} style={sideBtn(-1)}><GlassCircle native={false} icon="arrowLeft" label="이전 사진" onClick={() => go(-1)} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} /></span>}
          {finePointer && idx < last && <span onClick={(e) => e.stopPropagation()} style={sideBtn(1)}><GlassCircle native={false} icon="arrowRight" label="다음 사진" onClick={() => go(1)} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} /></span>}
        </div>
      ) : (
        <div {...zoom.bind} data-viewer-zoom={zoom.z.s.toFixed(2)} style={{ flex: 1, minHeight: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 12, touchAction: 'none', overflow: 'hidden', ...(gifFit ? { containerType: 'size' } : {}),
            // 등장(ocZoom)은 칸에 — 그림에 걸면 fill both 의 transform:none 이 확대·밀어 닫기 transform 을 덮는다
            animation: 'ocZoom .32s cubic-bezier(.16,1,.3,1) both' }} onClick={leave}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={view.src} alt={m.attachment?.name ?? ''} onClick={(e) => e.stopPropagation()} onError={view.onError}
            draggable={noSave || zoom.zoomed ? false : undefined} onContextMenu={noSave ? (e) => e.preventDefault() : undefined}
            style={{ ...(gifFit ?? { maxWidth: '100%', maxHeight: '100%' }), ...guard, objectFit: 'contain', borderRadius: 6, ...zoomStyle(dy, 1 - dy / 1600) }} />
        </div>
      )}
      {m.image_summary && !urls && (
        <div onClick={(e) => e.stopPropagation()} className="k-rise"
          style={{ maxHeight: '30%', overflowY: 'auto', margin: '0 12px calc(12px + var(--k-sb))', padding: '13px 15px', borderRadius: 18, background: 'rgba(255,255,255,.1)', WebkitBackdropFilter: 'blur(20px)', backdropFilter: 'blur(20px)', color: '#FFFFFF', fontSize: 14, lineHeight: 1.6, whiteSpace: 'pre-wrap' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 5, fontSize: 12.5, fontWeight: 700, marginBottom: 4, opacity: 0.9 }}><TossIcon name="twinkle" size={12} />이미지 분석</div>
          {m.image_summary}
        </div>
      )}
      {toastNode}
    </div>,
    document.body,
  )
}

/** 사진 보기 [저장] — 장마다 따로 마운트(useFileActions 는 받을 주소를 처음 한 번만 잡는다 → 묶음은 key 로 장마다 새로) */
function ViewerSave({ employeeId, m, staticUrl, toast }: { employeeId: string; m: Msg | OfficeMessage; staticUrl?: string; toast: (t: string) => void }) {
  const fa = useFileActions(employeeId, m, { toast, fetchBytes: true, staticUrl })
  return <GlassCircle native={false} icon={fa.saveLabel === '저장' ? 'download' : 'share'} label={fa.saveLabel} onClick={fa.save} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} />
}

/** 공지 띠(머리줄 아래 유리) — 누르면 펼침 · 원문으로 · 접기 · 내리기 */
/** 가게 채팅(261118): 원문 글이 없는 공지(공지 표)는 onJump 없음 · 내리기 대신 '다시 열지 않음' 같은 이름은 removeLabel */
export function NoticeBanner({ notice, top, onJump, onRemove, removeLabel = '내리기' }: { notice: Msg; top: number | string; onJump?: () => void; onRemove?: () => void; removeLabel?: string }) {
  const [open, setOpen] = useState(false)
  const [hidden, setHidden] = useState(false)
  if (hidden) {
    return (
      <button type="button" aria-label="공지 보기" className="k-glass k-pop" onClick={() => setHidden(false)}
        style={{ position: 'absolute', right: 16, top, zIndex: 6, width: 40, height: 40, borderRadius: 20, border: 0, color: 'var(--k-blue)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
        <TossIcon name="loudspeaker" size={19} />
      </button>
    )
  }
  return (
    <div className="k-glass k-rise" style={{ position: 'absolute', left: 12, right: 12, top, zIndex: 6, borderRadius: 18, overflow: 'hidden' }}>
      <button type="button" onClick={() => setOpen((v) => !v)} style={{ width: '100%', display: 'flex', alignItems: open ? 'flex-start' : 'center', gap: 10, padding: '11px 12px 11px 14px', border: 0, background: 'transparent', color: 'var(--k-t1)', cursor: 'pointer', textAlign: 'left' }}>
        <span style={{ display: 'flex', color: 'var(--k-blue)', marginTop: open ? 1 : 0 }}><TossIcon name="loudspeaker" size={18} /></span>
        <span style={{ flex: 1, minWidth: 0, fontSize: 14, lineHeight: 1.5, ...(open ? { whiteSpace: 'pre-wrap', maxHeight: 180, overflowY: 'auto' } : { whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }) }}>{quoteOf(notice)}</span>
        <span style={{ display: 'flex', color: 'var(--k-t3)', transform: open ? 'rotate(180deg)' : 'none', transition: 'transform .25s ease' }}><TossIcon name="arrowDown" size={16} /></span>
      </button>
      {open && (
        <div className="k-fade" style={{ display: 'flex', gap: 6, padding: '0 12px 12px' }}>
          <span style={{ flex: 1, fontSize: 12, color: 'var(--k-t3)', alignSelf: 'center' }}>{notice.sender_name} · {monthDay(notice.created_at)}</span>
          {onJump && <button type="button" className="k-press" onClick={onJump} style={pill}>원문</button>}
          <button type="button" className="k-press" onClick={() => { setOpen(false); setHidden(true) }} style={pill}>접기</button>
          {onRemove && <button type="button" className="k-press" onClick={onRemove} style={{ ...pill, color: 'var(--k-red)' }}>{removeLabel}</button>}
        </div>
      )}
    </div>
  )
}
const pill: React.CSSProperties = { height: 30, padding: '0 12px', borderRadius: 15, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 12.5, fontWeight: 600 }

export function BookmarksSheet({ employeeId, roomId, onJump, onClose }: { employeeId: string; roomId: string; onJump: (m: Msg) => void; onClose: () => void }) {
  const [list, setList] = useState<Msg[] | null>(null)
  useEffect(() => {
    let alive = true
    void officeCall<{ messages: Msg[] }>(employeeId, 'bookmarks', { room_id: roomId }).then((r) => { if (alive) setList(r.data?.ok ? r.data.messages : []) })
    return () => { alive = false }
  }, [employeeId, roomId])
  return (
    <KSheet onClose={onClose} title="책갈피" height={0.6} expandable>
      {(close) => (
        <div style={{ padding: '4px 0 14px' }}>
          {!list ? <div style={{ display: 'flex', justifyContent: 'center', padding: 30 }}><Spinner size={18} /></div> : list.length === 0 ? (
            <div style={{ padding: '30px 24px', textAlign: 'center', fontSize: 14, color: 'var(--k-t3)', lineHeight: 1.6 }}>책갈피가 없어요{'\n'}말풍선을 길게 눌러 &lsquo;책갈피 설정&rsquo;을 해 보세요</div>
          ) : list.map((m, i) => (
            <button key={m.id} type="button" className="k-row k-rise" style={{ minHeight: 60, padding: '8px 20px', alignItems: 'flex-start', animationDelay: `${Math.min(i, 10) * 22}ms` }} onClick={() => { close(); window.setTimeout(() => onJump(m), 220) }}>
              <span style={{ display: 'flex', color: 'var(--k-yellow)', marginTop: 2 }}><TossIcon name="bookmark" size={17} /></span>
              <span style={{ flex: 1, minWidth: 0 }}>
                <span style={{ display: 'block', fontSize: 12.5, color: 'var(--k-t3)' }}>{m.sender_name} · {monthDay(m.created_at)} {kstTime(m.created_at)}</span>
                <span style={{ display: 'block', fontSize: 14.5, marginTop: 3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{quoteOf(m)}</span>
              </span>
            </button>
          ))}
        </div>
      )}
    </KSheet>
  )
}

export function UnlockSheet({ onUnlock, onClose }: { onUnlock: () => void; onClose: () => void }) {
  return (
    <KSheet onClose={onClose}>
      {(close) => (
        <div style={{ padding: '6px 22px 4px', textAlign: 'center' }}>
          <div style={{ width: 52, height: 52, borderRadius: 26, margin: '6px auto 0', background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name="lock" size={24} /></div>
          <div style={{ fontSize: 17, fontWeight: 700, marginTop: 12 }}>입력창 잠금을 풀까요?</div>
          <div style={{ fontSize: 14, color: 'var(--k-t3)', marginTop: 6, lineHeight: 1.55 }}>채팅방 설정에서 언제든 다시 잠글 수 있어요.</div>
          <SheetButtons>
            <button type="button" className="k-press" style={btn(false)} onClick={close}>취소</button>
            <button type="button" className="k-press" style={btn(true)} onClick={() => { onUnlock(); close() }}>잠금 풀기</button>
          </SheetButtons>
        </div>
      )}
    </KSheet>
  )
}
