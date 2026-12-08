'use client'

/**
 * 카톡 아이폰판 방 조각(유앤미 톡 — 261204 사장 "ui완전 똑같이 구현해줘 이거 보고 — 다만 말풍선 색과 배경은 둬" · "이모티콘도 저거 똑같이").
 * StoreChatRoom 의 kakao 옵트인으로만 켜진다 — 다른 가게 채팅(골타·사내·일반바 …)은 종전 그대로.
 *
 *  · KakaoMenu        말풍선 꾹 — 메뉴 카드(글 왼쪽 · 선 아이콘 오른쪽 · 가는 줄 · 삭제 빨강) + 빠른 리액션 줄(최근 + 기본 여섯 · ⊕). 뒤를 어둡게 하지 않는다(영상 f002 측정: 메뉴가 떠도 뒤 색 그대로)
 *  · KakaoReactSheet  리액션 고르기 — 손잡이(끌어 올리면 펼침) · '여러 리액션 선택하기' · 찾기 칸 · 칩 줄 · 최근사용 · 기본 · 묶음들(6칸) · 여러 개면 말풍선 위 점선 칸 여섯
 *  · KakaoReactRow    말풍선 아래 — 알약(이모지 + 수) · ⊕ 동그라미 · 👤 동그라미
 *  · KakaoNoticeBand  머리 밑 공지 띠(아이콘 · 한 줄 · ✕ = 접기) · 접으면 작은 동그라미 · 누르면 펼침(전문 · 공지 내리기)
 *  · KakaoNoticeDialog 공지 확인 창(가운데 · ✕ · 두 줄 · [확인 | 취소]) · okOnly = 알럿([확인] 하나 — '이미 내려간 공지입니다.')
 *  · KakaoMentionCard  @멘션 목록(입력창 위 카드 · 큰 스쿼클 사진 · '나' 줄 맨 위 · 첫 줄 회색)
 *  · KakaoSystemPill  초대 줄(가운데 반투명 알약 · 이름 밑줄)
 *  · KakaoPhotoGrid   한 번에 보낸 사진 묶음(한 말풍선 바둑판 — 셋씩, 나머지 둘씩)
 *  · KakaoAvatar      사진 있으면 사진 · 없으면 카톡 기본 프로필 판(chatKit DefaultAvatar — 말풍선 아바타와 같은 그림·같은 색)
 * 이모지 그림 = public/ym-emoji(Fluent Emoji Flat · MIT) — lib/ym-talk/ym-emoji.
 */
import { useEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { DefaultAvatar, TossIcon } from '../../chat/chatKit'
import type { MenuItem } from '../../chat/ContextMenu'
import type { OfficeMember } from '@/office/lib/office-chat/contract'
import {
  YM_EMOJI_CHIPS, YM_EMOJI_GROUPS, ymEmojiName, ymEmojiSearch, ymEmojiSrc, ymRecentQueries, ymRecentReactions, ymRememberQuery, ymRememberReaction,
  YM_QUICK_REACTIONS, type YmEmojiRow,
} from '@/office/lib/ym-talk/ym-emoji'
import { KIcon, type KIconName } from './kakaoIcons'

// ── 색(영상 측정 — 다크 · 라이트는 카톡 라이트 결) ────────────────────────────
export type KPal = {
  menu: string; menuLine: string; menuShadow: string; sheet: string; search: string; chipLine: string; text: string; sub: string; faint: string
  red: string; pill: string; band: string; bandShadow: string; card: string; dialog: string; hl: string; dim: string; yellow: string; onYellow: string; line: string
}
export const kpal = (dark: boolean): KPal => (dark ? {
  menu: '#2C2C2C', menuLine: 'rgba(255,255,255,.075)', menuShadow: '0 8px 28px rgba(0,0,0,.45)', sheet: '#1E1E1E', search: '#2E2E2E', chipLine: '#3C3C3C',
  text: '#FFFFFF', sub: '#A2A2A2', faint: '#6E6E6E', red: '#EB5A3C', pill: '#262626', band: '#1F1F1F', bandShadow: 'none', card: '#1C1C1C', dialog: '#2C2C2E',
  hl: '#2A2A2A', dim: 'rgba(0,0,0,.5)', yellow: '#FEE500', onYellow: '#191919', line: 'rgba(255,255,255,.09)',
} : {
  menu: '#FFFFFF', menuLine: 'rgba(0,0,0,.07)', menuShadow: '0 8px 28px rgba(0,0,0,.16)', sheet: '#FFFFFF', search: '#F2F2F2', chipLine: '#E2E2E2',
  text: '#191919', sub: '#7A7A7A', faint: '#B4B4B4', red: '#E8452C', pill: '#EDEDED', band: '#FFFFFF', bandShadow: '0 1px 6px rgba(0,0,0,.1)', card: '#F6F6F6', dialog: '#FFFFFF',
  hl: '#F5F5F5', dim: 'rgba(0,0,0,.4)', yellow: '#FEE500', onYellow: '#191919', line: 'rgba(0,0,0,.08)',
})

// ── 이모지 한 칸 ─────────────────────────────────────────────────────────
export function KEmoji({ e, size, style }: { e: string; size: number; style?: CSSProperties }) {
  const src = ymEmojiSrc(e)
  if (!src) return <span aria-hidden style={{ fontSize: size * 0.86, lineHeight: 1, width: size, height: size, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', ...style }}>{e}</span>
  // eslint-disable-next-line @next/next/no-img-element -- 작은 정적 SVG(public/ym-emoji) — next/image 최적화가 필요 없다
  return <img src={src} alt="" aria-hidden draggable={false} width={size} height={size} decoding="async" style={{ width: size, height: size, display: 'block', flexShrink: 0, ...style }} />
}

// ── 아바타 — 사진이 있으면 사진 · 없으면 카톡 기본 프로필 판(chatKit DefaultAvatar · 261204 사장 "여기도 프로필 사진 적용되게끔") ──
/** name = 색 열쇠(말풍선 아바타와 같은 사람 = 같은 색 · 없으면 seed) */
export function KakaoAvatar({ seed, name, photo, size, radius }: { seed: string; name?: string | null; photo?: string | null; size: number; radius?: number }) {
  if (photo) {
    const r = radius ?? Math.round(size * 0.4)
    // eslint-disable-next-line @next/next/no-img-element -- 사용자 사진(버킷 주소)
    return <img src={photo} alt="" aria-hidden draggable={false} style={{ width: size, height: size, borderRadius: r, objectFit: 'cover', flexShrink: 0, display: 'block' }} />
  }
  return <DefaultAvatar seed={name || seed} size={size} />
}
/** 방 사진 모음(카톡 단톡 2×2) — 사진이 있으면 한 장 */
export function KakaoRoomFace({ faces, photo, size }: { faces: Array<{ id: string; name?: string | null; photo?: string | null }>; photo?: string | null; size: number }) {
  if (photo || faces.length <= 1) return <KakaoAvatar seed={faces[0]?.id ?? 'room'} name={faces[0]?.name} photo={photo ?? faces[0]?.photo} size={size} />
  const four = faces.slice(0, 4)
  const s = Math.round(size * 0.47)
  return (
    <span aria-hidden style={{ width: size, height: size, flexShrink: 0, display: 'grid', gridTemplateColumns: '1fr 1fr', gap: size - s * 2, alignContent: 'space-between' }}>
      {four.map((f, i) => <span key={f.id + i} style={{ display: 'flex', justifyContent: four.length === 3 && i === 2 ? 'center' : undefined, gridColumn: four.length === 3 && i === 2 ? '1 / span 2' : undefined }}><KakaoAvatar seed={f.id} name={f.name} photo={f.photo} size={s} /></span>)}
    </span>
  )
}

// ── 말풍선 꾹 메뉴 ────────────────────────────────────────────────────────
const MENU_W = 244
const MENU_ROW = 37.5
const QUICK_H = 40
const MENU_GAP = 6
const ICON_OF: Record<string, KIconName> = { copy: 'copy', reply: 'reply', notice: 'notice', delete: 'trash', edit: 'edit' }

export function KakaoMenu({ rect, mine, items, quick, myReactions, onReact, onMore, onClose, topLimit, bottomLimit, dark }: {
  rect: Pick<DOMRect, 'top' | 'left' | 'right' | 'bottom'>
  mine: boolean
  items: MenuItem[]
  /** 빠른 줄(최근 + 기본 여섯) — 없으면 줄 없음 */
  quick: readonly string[] | null
  myReactions: readonly string[]
  onReact: (e: string) => void
  onMore: () => void
  onClose: () => void
  topLimit: number
  bottomLimit: number
  dark: boolean
}) {
  const c = kpal(dark)
  const [out, setOut] = useState(false)
  const [vw] = useState(() => (typeof window === 'undefined' ? 390 : window.innerWidth))
  const [vh] = useState(() => (typeof window === 'undefined' ? 844 : window.innerHeight))
  const timer = useRef<number | null>(null)
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  const leave = (then?: () => void) => {
    if (timer.current) return
    setOut(true)
    timer.current = window.setTimeout(() => { onClose(); then?.() }, 150)
  }
  const w = Math.min(MENU_W, vw - 24)
  const left = Math.max(12, Math.min(vw - 12 - w, mine ? rect.right - 10 - w : rect.left + 10))
  const menuH = items.length * MENU_ROW
  const quickH = quick ? QUICK_H + MENU_GAP : 0
  const block = menuH + quickH
  const maxBottom = vh - bottomLimit
  // 말풍선이 아래 반이면 위로(메뉴 → 빠른 줄 → 말풍선), 위 반이면 아래로(말풍선 → 빠른 줄 → 메뉴) — 영상 f002·f015 는 위로
  const lower = (rect.top + rect.bottom) / 2 > (topLimit + maxBottom) / 2
  let top = lower ? rect.top - 6 - block : rect.bottom + 6
  if (top < topLimit) top = lower && rect.bottom + 6 + block <= maxBottom ? rect.bottom + 6 : topLimit
  if (top + block > maxBottom) top = Math.max(topLimit, maxBottom - block)
  const above = top + block <= rect.top
  const quickTop = above ? top + menuH + MENU_GAP : top
  const menuTop = above ? top : top + quickH
  const origin = `${mine ? 'calc(100% - 24px)' : '24px'} ${above ? '100%' : '0'}`
  return (
    <div data-kakao-menu="" style={{ position: 'fixed', inset: 0, zIndex: 120 }} onClick={() => leave()} onContextMenu={(e) => { e.preventDefault(); leave() }}>
      <div role="menu" aria-label="메시지 메뉴" className={`yk-pop${out ? ' out' : ''}`} onClick={(e) => e.stopPropagation()}
        style={{ position: 'fixed', left, top: menuTop, width: w, borderRadius: 13, background: c.menu, boxShadow: c.menuShadow, overflow: 'hidden', transformOrigin: origin }}>
        {items.map((it, i) => (
          <button key={it.key} type="button" role="menuitem" onClick={() => { if (it.now) { it.run(); leave() } else leave(it.run) }}
            className="yk-row" style={{ width: '100%', height: MENU_ROW, display: 'flex', alignItems: 'center', padding: '0 13px 0 14px', border: 0, background: 'transparent', cursor: 'pointer', textAlign: 'left',
              borderTop: i ? `.5px solid ${c.menuLine}` : 'none', color: it.danger ? c.red : c.text, fontSize: 15, fontWeight: 400, letterSpacing: '-.2px' }}>
            <span style={{ flex: 1 }}>{it.label}</span>
            <span style={{ display: 'flex', color: it.danger ? c.red : c.text, opacity: it.danger ? 1 : 0.92 }}>
              {ICON_OF[it.key] ? <KIcon name={ICON_OF[it.key]} size={20} /> : <TossIcon name={it.icon} size={18} />}
            </span>
          </button>
        ))}
      </div>
      {quick && (
        <div role="group" aria-label="빠른 리액션" className={`yk-pop${out ? ' out' : ''}`} onClick={(e) => e.stopPropagation()}
          style={{ position: 'fixed', left, top: quickTop, width: w, height: QUICK_H, borderRadius: 14, background: c.menu, boxShadow: c.menuShadow, overflow: 'hidden', transformOrigin: origin }}>
          <div style={{ display: 'flex', alignItems: 'center', height: '100%', overflowX: 'auto', scrollbarWidth: 'none', padding: '0 40px 0 6px' }}>
            {quick.map((e) => (
              <button key={e} type="button" aria-label={`리액션 ${ymEmojiName(e) ?? e}`} aria-pressed={myReactions.includes(e)} className="yk-emo"
                // 리액션은 누르는 순간 보낸다(261204 '공감표시가 안뜸') — 닫힘 뒤로 미루면 그새 메뉴가 내려갈 때 타이머째 지워졌다
                onClick={() => { if (timer.current) return; try { ymRememberReaction(e) } catch { /* 최근 목록 못 적음 — 리액션은 그대로 */ } onReact(e); leave() }}
                style={{ width: 34, height: 34, flexShrink: 0, border: 0, borderRadius: 17, padding: 0, background: myReactions.includes(e) ? c.hl : 'transparent', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
                <KEmoji e={e} size={26} />
              </button>
            ))}
          </div>
          <span aria-hidden style={{ position: 'absolute', right: 0, top: 0, bottom: 0, width: 46, background: `linear-gradient(to right, transparent, ${c.menu} 34%)`, pointerEvents: 'none' }} />
          <button type="button" aria-label="리액션 더 보기" onClick={() => leave(onMore)}
            style={{ position: 'absolute', right: 8, top: 8, width: 24, height: 24, borderRadius: 12, border: 0, padding: 0, background: dark ? '#FFFFFF' : '#191919', color: dark ? '#191919' : '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
            <KIcon name="plus" size={16} stroke={2.2} />
          </button>
        </div>
      )}
    </div>
  )
}

/** 빠른 줄 — 최근 사용(앞) + 기본 여섯(영상 f003 ❤️ 👍 ✅ 😝 😮 😢) · 같은 것 한 번 */
export function kakaoQuickRow(): string[] {
  const out: string[] = []
  for (const e of [...ymRecentReactions().slice(0, 6), ...YM_QUICK_REACTIONS]) if (!out.includes(e)) out.push(e)
  return out
}

// ── 리액션 고르기 시트 ──────────────────────────────────────────────────────
const SLOTS = 6
const GRID_ROW = 47.5

export function KakaoReactSheet({ dark, mine, target, multiStart = false, onPick, onClose, onLeave, z = 150 }: {
  dark: boolean
  /** 이 글에 내가 단 리액션(차례대로) */
  mine: readonly string[]
  /** 말풍선 자리(점선 칸을 그 위에) */
  target: { top: number } | null
  multiStart?: boolean
  /** multi = '여러 리액션 선택하기' 켬(시트를 닫지 않는다) */
  onPick: (e: string, multi: boolean) => void
  onClose: () => void
  /** 닫기 움직임을 시작할 때(겹 수를 먼저 줄인다 — KSheet 와 같은 약속) */
  onLeave?: () => void
  z?: number
}) {
  const c = kpal(dark)
  const [multi, setMulti] = useState(multiStart)
  const [q, setQ] = useState('')
  const [expanded, setExpanded] = useState(false)
  const [drag, setDrag] = useState<number | null>(null)
  const [out, setOut] = useState(false)
  // 시트는 브라우저에서만 뜬다(포털) — 첫 그림부터 화면 높이
  const [vh] = useState(() => (typeof window === 'undefined' ? 844 : window.innerHeight || 844))
  const [recent] = useState<string[]>(() => ymRecentReactions())
  const [recentQ, setRecentQ] = useState<string[]>(() => ymRecentQueries())
  const timer = useRef<number | null>(null)
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  const leave = () => {
    if (timer.current) return
    setOut(true)
    onLeave?.()
    timer.current = window.setTimeout(onClose, 240)
  }
  const pick = (e: string) => {
    ymRememberReaction(e)
    if (q.trim()) { ymRememberQuery(q); setRecentQ(ymRecentQueries()) }
    onPick(e, multi)
    if (!multi) leave()
  }
  const results = useMemo(() => (q.trim() ? ymEmojiSearch(q) : null), [q])
  const restTop = Math.round(vh * 0.413)
  const fullTop = 64
  const baseTop = expanded ? fullTop : restTop
  const top = Math.max(fullTop - 20, baseTop + (drag ?? 0))
  const start = useRef<{ y: number } | null>(null)
  const onDown = (e: React.PointerEvent) => { start.current = { y: e.clientY }; setDrag(0); (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId) }
  const onMove = (e: React.PointerEvent) => { if (start.current) setDrag(e.clientY - start.current.y) }
  const onUp = () => {
    const d = drag ?? 0
    start.current = null
    setDrag(null)
    if (d < -50) setExpanded(true)
    else if (d > 70) { if (expanded) setExpanded(false); else leave() }
  }
  const cell = (row: YmEmojiRow | string, key: string) => {
    const e = typeof row === 'string' ? row : row[0]
    const name = typeof row === 'string' ? ymEmojiName(e) ?? e : row[2]
    return (
      <button key={key} type="button" aria-label={name} aria-pressed={mine.includes(e)} className="yk-emo" onClick={() => pick(e)}
        style={{ height: GRID_ROW, border: 0, padding: 0, background: 'transparent', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
        <KEmoji e={e} size={34} />
      </button>
    )
  }
  const grid = (list: ReadonlyArray<YmEmojiRow | string>, key: string) => (
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(6, 1fr)', padding: '0 8px' }}>{list.map((r, i) => cell(r, `${key}-${i}`))}</div>
  )
  const title = (t: string) => <div style={{ padding: '18px 18px 8px', fontSize: 13, fontWeight: 600, color: dark ? '#E4E4E4' : '#3A3A3A' }}>{t}</div>
  const slotsLeft = typeof window === 'undefined' ? 60 : Math.round((window.innerWidth - (SLOTS * 36 + (SLOTS - 1) * 9)) / 2)
  return (
    <div data-kakao-react-sheet="" data-pull-refresh-ignore data-native-nav-blocked="true" style={{ position: 'fixed', inset: 0, zIndex: z }}>
      <div aria-hidden onClick={leave} className={`yk-dim${out ? ' out' : ''}`} style={{ position: 'absolute', inset: 0, background: c.dim }} />
      {multi && target && (
        <div aria-label="고른 리액션" role="list" className="yk-fade" style={{ position: 'fixed', left: slotsLeft, top: Math.max(8, target.top - 26), display: 'flex', gap: 9, pointerEvents: 'none' }}>
          {Array.from({ length: SLOTS }, (_, i) => (
            <span key={i} role="listitem" style={{ width: 36, height: 30, borderRadius: 6, border: '1.4px dashed rgba(255,255,255,.85)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              {mine[i] && <KEmoji e={mine[i]} size={22} />}
            </span>
          ))}
        </div>
      )}
      <button type="button" aria-pressed={multi} onClick={() => setMulti((v) => !v)} className={`yk-fade${out ? ' out' : ''}`}
        style={{ position: 'fixed', left: 14, top: top - 34, height: 28, display: 'flex', alignItems: 'center', gap: 6, border: 0, background: 'transparent', padding: 0, cursor: 'pointer', color: '#FFFFFF', fontSize: 13.5, fontWeight: 500, transition: drag === null ? 'top .26s cubic-bezier(.2,.8,.2,1)' : 'none' }}>
        <span aria-hidden style={{ width: 22, height: 22, borderRadius: 11, display: 'flex', alignItems: 'center', justifyContent: 'center',
          background: multi ? c.yellow : 'transparent', boxShadow: multi ? 'none' : 'inset 0 0 0 1.5px rgba(255,255,255,.75)', color: c.onYellow }}>
          {multi && <KIcon name="check" size={15} stroke={2.4} />}
        </span>
        여러 리액션 선택하기
      </button>
      <div role="dialog" aria-label="리액션 고르기" className={`yk-sheet${out ? ' out' : ''}`}
        style={{ position: 'fixed', left: 0, right: 0, top, bottom: 0, background: c.sheet, borderRadius: '16px 16px 0 0', display: 'flex', flexDirection: 'column', overflow: 'hidden',
          transition: drag === null ? 'top .26s cubic-bezier(.2,.8,.2,1)' : 'none' }}>
        <div onPointerDown={onDown} onPointerMove={onMove} onPointerUp={onUp} onPointerCancel={onUp}
          style={{ flexShrink: 0, height: 22, display: 'flex', justifyContent: 'center', alignItems: 'center', touchAction: 'none', cursor: 'grab' }}>
          <span aria-hidden style={{ width: 36, height: 4, borderRadius: 2, background: dark ? '#5A5A5A' : '#D2D2D2' }} />
        </div>
        <div style={{ flexShrink: 0, padding: '4px 14px 0' }}>
          <label style={{ height: 36, borderRadius: 18, background: c.search, display: 'flex', alignItems: 'center', gap: 7, padding: '0 14px', color: c.sub }}>
            <KIcon name="search" size={17} stroke={2} style={{ color: dark ? '#D8D8D8' : '#555' }} />
            <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="찾고 싶은 리액션 검색" aria-label="찾고 싶은 리액션 검색" enterKeyHint="search"
              style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: c.text, fontSize: 16, padding: 0 }} />
            {q && <button type="button" aria-label="지우기" onClick={() => setQ('')} style={{ width: 18, height: 18, borderRadius: 9, border: 0, padding: 0, background: c.faint, color: c.sheet, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><KIcon name="close" size={11} stroke={2.6} /></button>}
          </label>
        </div>
        <div role="group" aria-label="리액션 찾기 낱말" style={{ flexShrink: 0, display: 'flex', gap: 6, overflowX: 'auto', scrollbarWidth: 'none', padding: '12px 14px 4px' }}>
          {[...recentQ.map((t) => ({ t, recent: true })), ...YM_EMOJI_CHIPS.filter((t) => !recentQ.includes(t)).map((t) => ({ t, recent: false }))].map(({ t, recent: r }) => (
            <button key={`${r ? 'r' : 'c'}:${t}`} type="button" aria-pressed={q.trim() === t} onClick={() => setQ(q.trim() === t ? '' : t)}
              style={{ flexShrink: 0, height: 30, padding: '0 12px', borderRadius: 15, border: `1px solid ${q.trim() === t ? c.text : c.chipLine}`, background: 'transparent', color: c.text, fontSize: 14, display: 'flex', alignItems: 'center', gap: 4, cursor: 'pointer', whiteSpace: 'nowrap' }}>
              {r && <TossIcon name="clock" size={13} color={c.faint} />}
              {t}
            </button>
          ))}
        </div>
        <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain', paddingBottom: 'calc(20px + env(safe-area-inset-bottom, 0px))' }}>
          {results ? (
            results.length ? <>{title('검색 결과')}{grid(results, 'q')}</>
              : <div style={{ padding: '48px 20px', textAlign: 'center', fontSize: 14, color: c.sub }}>찾는 리액션이 없어요</div>
          ) : (
            <>
              {recent.length > 0 && <>{title('최근사용')}{grid(recent, 'recent')}</>}
              {YM_EMOJI_GROUPS.map((g) => <div key={g.key}>{title(g.title)}{grid(g.items, g.key)}</div>)}
            </>
          )}
        </div>
      </div>
    </div>
  )
}

// ── 말풍선 아래 리액션 줄 ────────────────────────────────────────────────────
export function KakaoReactRow({ reactions, mine, dark, onPill, onAdd, onWho }: {
  reactions: ReadonlyArray<[string, string[]]>
  mine: boolean
  dark: boolean
  onPill: () => void
  onAdd: (el: HTMLElement) => void
  onWho: () => void
}) {
  const c = kpal(dark)
  const total = reactions.reduce((a, [, ids]) => a + ids.length, 0)
  const shown = reactions.slice(0, 3)
  const circle: CSSProperties = { width: 24, height: 24, borderRadius: 12, border: 0, padding: 0, background: c.pill, color: c.text, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }
  return (
    <div data-kakao-reactions="" style={{ display: 'flex', alignItems: 'center', gap: 4, marginTop: 5, justifyContent: mine ? 'flex-end' : 'flex-start' }}>
      <button type="button" className="k-press" aria-label={`리액션 ${total}개 — 누른 사람 보기`} onClick={onPill}
        style={{ height: 24, padding: '0 8px 0 5px', borderRadius: 12, border: 0, background: c.pill, display: 'flex', alignItems: 'center', gap: 4, cursor: 'pointer' }}>
        <span style={{ display: 'flex' }}>{shown.map(([e], i) => <KEmoji key={e} e={e} size={16} style={{ marginLeft: i ? -3 : 0 }} />)}</span>
        <span style={{ fontSize: 11.5, fontWeight: 600, color: c.text, fontVariantNumeric: 'tabular-nums' }}>{total}</span>
      </button>
      <button type="button" className="k-press" aria-label="리액션 더하기" onClick={(e) => onAdd(e.currentTarget)} style={circle}><KIcon name="plus" size={15} stroke={2} /></button>
      <button type="button" className="k-press" aria-label="리액션 남긴 사람" onClick={onWho} style={circle}><KIcon name="person" size={15} stroke={1.9} /></button>
    </div>
  )
}

// ── 공지 띠 ───────────────────────────────────────────────────────────────
export function KakaoNoticeBand({ notice, top, dark, folded, onFold, onUnfold, onRemove }: {
  notice: { text: string; name: string; at: string }
  top: number
  dark: boolean
  folded: boolean
  onFold: () => void
  onUnfold: () => void
  onRemove?: () => void
}) {
  const c = kpal(dark)
  const [open, setOpen] = useState(false)
  if (folded) {
    return (
      <button type="button" data-kakao-notice-folded="" aria-label="공지 펼치기" onClick={onUnfold} className="k-press yk-fade"
        style={{ position: 'absolute', right: 12, top: top + 2, zIndex: 6, width: 36, height: 36, borderRadius: 18, border: 0, padding: 0, background: c.band, boxShadow: c.bandShadow, color: c.sub, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
        <KIcon name="note" size={19} />
      </button>
    )
  }
  const d = new Date(notice.at)
  const when = Number.isFinite(d.getTime()) ? `${d.getFullYear()}. ${d.getMonth() + 1}. ${d.getDate()}.` : ''
  return (
    <div data-kakao-notice="" className="yk-fade" style={{ position: 'absolute', left: 10, right: 10, top, zIndex: 6, borderRadius: 12, background: c.band, boxShadow: c.bandShadow, overflow: 'hidden' }}>
      <div style={{ display: 'flex', alignItems: open ? 'flex-start' : 'center', gap: 8, minHeight: 40, padding: open ? '11px 8px 4px 12px' : '0 8px 0 12px' }}>
        <span style={{ display: 'flex', color: c.sub, marginTop: open ? 1 : 0 }}><KIcon name="note" size={19} /></span>
        <button type="button" aria-expanded={open} onClick={() => setOpen((v) => !v)}
          style={{ flex: 1, minWidth: 0, border: 0, padding: 0, background: 'transparent', textAlign: 'left', cursor: 'pointer', color: c.text, opacity: 0.88, fontSize: 13.5, lineHeight: open ? 1.55 : '40px',
            ...(open ? { whiteSpace: 'pre-wrap', wordBreak: 'break-word', maxHeight: '40vh', overflowY: 'auto' } : { whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }) }}>
          {notice.text}
        </button>
        <button type="button" aria-label="공지 접기" onClick={onFold}
          style={{ width: 32, height: 32, flexShrink: 0, border: 0, padding: 0, background: 'transparent', color: c.text, opacity: 0.9, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', marginTop: open ? -5 : 0 }}>
          <KIcon name="close" size={18} stroke={1.8} />
        </button>
      </div>
      {open && (
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '4px 12px 10px 39px' }}>
          <span style={{ flex: 1, minWidth: 0, fontSize: 12, color: c.sub, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{notice.name}{when ? ` · ${when}` : ''}</span>
          {onRemove && <button type="button" onClick={onRemove} style={{ height: 28, padding: '0 11px', borderRadius: 14, border: `1px solid ${c.chipLine}`, background: 'transparent', color: c.text, fontSize: 12.5, cursor: 'pointer' }}>공지 내리기</button>}
        </div>
      )}
    </div>
  )
}

// ── 공지 확인 창 ────────────────────────────────────────────────────────────
export function KakaoNoticeDialog({ text, dark, onOk, onClose, onLeave, z = 170, okOnly = false, label = '공지 등록' }: {
  text: string; dark: boolean; onOk: () => void; onClose: () => void; onLeave?: () => void; z?: number
  /** 알럿(✕ · [확인] 하나) — '이미 내려간 공지입니다.'(261206 PDF 3번). ✕·딤을 눌러도 확인과 같다 */
  okOnly?: boolean
  label?: string
}) {
  const c = kpal(dark)
  const [out, setOut] = useState(false)
  const timer = useRef<number | null>(null)
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  const leave = (then?: () => void) => {
    if (timer.current) return
    setOut(true)
    onLeave?.()
    timer.current = window.setTimeout(() => { onClose(); then?.() }, 160)
  }
  return (
    <div data-kakao-notice-dialog="" data-pull-refresh-ignore data-native-nav-blocked="true" style={{ position: 'fixed', inset: 0, zIndex: z, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24 }}>
      <div aria-hidden onClick={() => leave(okOnly ? onOk : undefined)} className={`yk-dim${out ? ' out' : ''}`} style={{ position: 'absolute', inset: 0, background: c.dim }} />
      <div role="alertdialog" aria-label={label} className={`yk-pop${out ? ' out' : ''}`}
        style={{ position: 'relative', width: 'min(300px, 100%)', borderRadius: 14, background: c.dialog, boxShadow: '0 12px 40px rgba(0,0,0,.3)', overflow: 'hidden', transformOrigin: '50% 50%' }}>
        <button type="button" aria-label="닫기" onClick={() => leave(okOnly ? onOk : undefined)}
          style={{ position: 'absolute', right: 8, top: 8, width: 32, height: 32, border: 0, padding: 0, background: 'transparent', color: c.sub, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
          <KIcon name="close" size={18} stroke={1.6} />
        </button>
        <div data-notice-confirm="" style={{ padding: '34px 24px 30px', fontSize: 15.5, lineHeight: 1.55, color: c.text, whiteSpace: 'pre-line', wordBreak: 'keep-all' }}>{text}</div>
        <div style={{ display: 'flex', borderTop: `.5px solid ${c.line}` }}>
          <button type="button" onClick={() => leave(onOk)} style={{ flex: 1, height: 50, border: 0, background: 'transparent', color: c.text, fontSize: 15.5, cursor: 'pointer' }}>확인</button>
          {!okOnly && <span aria-hidden style={{ width: .5, background: c.line }} />}
          {!okOnly && <button type="button" onClick={() => leave()} style={{ flex: 1, height: 50, border: 0, background: 'transparent', color: c.text, fontSize: 15.5, cursor: 'pointer' }}>취소</button>}
        </div>
      </div>
    </div>
  )
}

// ── @멘션 목록 ─────────────────────────────────────────────────────────────
export function KakaoMentionCard({ members, me, query, bottom, dark, onPick }: {
  members: OfficeMember[]
  /** 맨 위 '나' 줄 */
  me?: { id: string; name: string; photo?: string | null } | null
  query: string
  bottom: number | string
  dark: boolean
  onPick: (m: OfficeMember) => void
}) {
  const c = kpal(dark)
  const t = query.trim().toLowerCase()
  const hit = (n: string) => !t || n.toLowerCase().includes(t)
  const rows: Array<{ m: OfficeMember; me: boolean; photo?: string | null }> = [
    ...(me && hit(me.name) ? [{ m: { id: me.id, login: '', name: me.name } as OfficeMember, me: true, photo: me.photo }] : []),
    ...members.filter((m) => hit(m.name)).slice(0, 40).map((m) => ({ m, me: false, photo: (m as OfficeMember & { photo?: string | null }).photo ?? null })),
  ]
  if (!rows.length) return null
  return (
    <div data-kakao-mention="" role="listbox" aria-label="멘션할 대화상대" className="yk-fade"
      style={{ position: 'absolute', left: 12, right: 12, bottom, zIndex: 9, maxHeight: 60 * 3.6, overflowY: 'auto', borderRadius: 14, background: c.dialog, boxShadow: dark ? '0 0 0 .5px rgba(255,255,255,.08), 0 8px 24px rgba(0,0,0,.4)' : '0 0 0 .5px rgba(0,0,0,.1), 0 8px 24px rgba(0,0,0,.12)' }}>
      {rows.map((r, i) => (
        <button key={r.m.id + (r.me ? ':me' : '')} type="button" role="option" aria-selected={i === 0} onMouseDown={(e) => e.preventDefault()} onClick={() => onPick(r.m)}
          style={{ width: '100%', height: 60, display: 'flex', alignItems: 'center', gap: 12, padding: '0 14px', border: 0, background: i === 0 ? c.hl : 'transparent', cursor: 'pointer', textAlign: 'left', color: c.text }}>
          <KakaoAvatar seed={r.m.id} name={r.m.name} photo={r.photo} size={44} radius={17} />
          {r.me && <span aria-label="나" style={{ width: 19, height: 19, borderRadius: 10, background: dark ? '#5C5C5C' : '#4B5563', color: '#FFFFFF', fontSize: 10.5, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, marginRight: -6 }}>나</span>}
          <span style={{ fontSize: 16, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{r.m.name}</span>
        </button>
      ))}
    </div>
  )
}

// ── 초대 줄 ───────────────────────────────────────────────────────────────
export function KakaoSystemPill({ text, marks, dark, roomy }: { text: string; marks: readonly string[]; dark: boolean; roomy?: boolean }) {
  const parts: ReactNode[] = []
  if (!marks.length) parts.push(text)
  else {
    // 긴 이름 먼저 — '민수'가 '민수2' 안을 먼저 먹지 않게
    const sorted = [...new Set(marks)].sort((a, b) => b.length - a.length)
    let rest = text
    let k = 0
    while (rest) {
      let at = -1
      let name = ''
      for (const n of sorted) { const i = rest.indexOf(`${n}님`); if (i >= 0 && (at < 0 || i < at)) { at = i; name = n } }
      if (at < 0) { parts.push(rest); break }
      if (at > 0) parts.push(rest.slice(0, at))
      parts.push(<span key={k++} style={{ textDecoration: 'underline', textUnderlineOffset: 3, textDecorationThickness: 1 }}>{name}</span>)
      rest = rest.slice(at + name.length)
    }
  }
  return (
    <span data-kakao-system="" style={{ maxWidth: '100%', display: 'inline-block', padding: roomy ? '7px 14px' : '5px 12px', borderRadius: 14, background: dark ? 'rgba(255,255,255,.08)' : 'rgba(0,0,0,.07)',
      color: dark ? 'rgba(255,255,255,.78)' : 'rgba(0,0,0,.68)', fontSize: `calc(${roomy ? 15 : 12.5}px * var(--k-msg-scale, 1))`, lineHeight: 1.45, textAlign: 'center', wordBreak: 'keep-all' }}>
      {parts}
    </span>
  )
}

// ── 사진 묶음(한 말풍선 바둑판) ──────────────────────────────────────────────
/** 줄마다 칸 수 — 셋씩, 남으면 끝을 둘씩(4 = 2·2 · 5 = 3·2 · 7 = 3·2·2 · 10 = 3·3·2·2) */
export function photoRows(n: number): number[] {
  if (n <= 1) return n ? [1] : []
  if (n === 2) return [2]
  if (n === 4) return [2, 2]
  const rows: number[] = []
  let left = n
  if (left % 3 === 1) { left -= 4; for (let i = 0; i < left / 3; i++) rows.push(3); rows.push(2, 2); return rows }
  if (left % 3 === 2) { left -= 2; for (let i = 0; i < left / 3; i++) rows.push(3); rows.push(2); return rows }
  for (let i = 0; i < left / 3; i++) rows.push(3)
  return rows
}
export function KakaoPhotoGrid({ urls, onOpen, width = 246 }: { urls: readonly string[]; onOpen: (url: string) => void; width?: number }) {
  const rows = photoRows(urls.length)
  // 줄마다 첫 장 자리(앞 줄 장 수 합) — 그리는 중에 값을 고치지 않게 미리 센다
  const starts = rows.map((_, r) => rows.slice(0, r).reduce((a, b) => a + b, 0))
  const GAP = 2
  return (
    <div data-kakao-photos={urls.length} style={{ width, display: 'flex', flexDirection: 'column', gap: GAP, borderRadius: 14, overflow: 'hidden' }}>
      {rows.map((n, r) => {
        const cells = urls.slice(starts[r], starts[r] + n)
        const h = Math.round((width - GAP * (n - 1)) / n)
        return (
          <div key={r} style={{ display: 'flex', gap: GAP, height: h }}>
            {cells.map((u, j) => (
              <button key={`${r}-${j}`} type="button" aria-label="사진 크게 보기" onClick={(e) => { e.stopPropagation(); onOpen(u) }}
                style={{ flex: 1, minWidth: 0, height: '100%', border: 0, padding: 0, background: 'rgba(127,127,127,.18)', cursor: 'zoom-in', overflow: 'hidden' }}>
                {/* eslint-disable-next-line @next/next/no-img-element -- 채팅 사진(버킷 주소) — 말풍선 칸에 맞춰 자른다 */}
                <img src={u} alt="" loading="lazy" decoding="async" draggable={false} style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />
              </button>
            ))}
          </div>
        )
      })}
    </div>
  )
}

// ── 방 배경(채팅방 설정 › 배경화면 — 나만 보임 · 00417 ym_chat_room_names.wallpaper) ──────────────
/** 색상 배경 18색(영상 f0035 3칸 바둑판 — 픽셀에서 잰 값) */
export const KAKAO_WALL_COLORS = [
  '#A1B8C8', '#BDCDDC', '#F0F0F0', '#5C79A5', '#95BEAE', '#469B94', '#8EA74B', '#FDC401', '#EB8151',
  '#EF696A', '#F091B9', '#4C3839', '#C1C1C1', '#4A4849', '#393B6C', '#133040', '#777F92', '#0B0B0D',
] as const
export type KakaoWall = { bg: string; edge: string; light: boolean }
const lumOf = (hex: string) => { const n = parseInt(hex.slice(1), 16); return (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255 }
/** '#RRGGBB' | 'img:https://…' → 판 배경 · 위아래 끝 색 · 밝은가(밝으면 판 전체를 밝은 판으로 — 맞춤 설정 그림 테마와 같은 규칙) */
export function kakaoWall(v: string | null | undefined): KakaoWall | null {
  if (!v) return null
  if (/^#[0-9a-f]{6}$/i.test(v)) return { bg: v, edge: v, light: lumOf(v) > 0.6 }
  if (v.startsWith('img:')) {
    const u = v.slice(4)
    if (!/^https:\/\/[^\s"'()\\]+$/.test(u)) return null
    return { bg: `linear-gradient(rgba(0,0,0,.24), rgba(0,0,0,.24)), url("${u}") center / cover no-repeat, #111418`, edge: '#111418', light: false }
  }
  return null
}
/** 배경 위 글(이름·시각·날짜 알약) 색 — 말풍선 색은 그대로 둔다(사장 "말풍선 색과 배경은 둬") */
export function kakaoWallVars(w: KakaoWall): CSSProperties {
  return (w.light
    ? { '--k-name': 'rgba(25,31,40,.74)', '--k-time': 'rgba(25,31,40,.58)', '--k-pill': 'rgba(0,0,0,.1)', '--k-t2': 'rgba(25,31,40,.8)', '--k-t3': 'rgba(25,31,40,.6)' }
    : { '--k-name': 'rgba(255,255,255,.82)', '--k-time': 'rgba(255,255,255,.62)', '--k-pill': 'rgba(0,0,0,.22)', '--k-t2': 'rgba(255,255,255,.86)', '--k-t3': 'rgba(255,255,255,.66)' }) as CSSProperties
}

// ── 움직임(작게→정비율 · 시트 올라옴 · 딤) ──────────────────────────────────────
export const KAKAO_CSS = `
.yk-pop{animation:ykPop .17s cubic-bezier(.2,.9,.3,1.15) both}
.yk-pop.out{animation:ykPopOut .15s ease both}
@keyframes ykPop{from{opacity:0;transform:scale(.86)}to{opacity:1;transform:none}}
@keyframes ykPopOut{from{opacity:1;transform:none}to{opacity:0;transform:scale(.92)}}
.yk-sheet{animation:ykUp .28s cubic-bezier(.2,.8,.2,1) both}
.yk-sheet.out{animation:ykDown .24s ease both}
@keyframes ykUp{from{transform:translateY(100%)}to{transform:none}}
@keyframes ykDown{from{transform:none}to{transform:translateY(100%)}}
.yk-dim{animation:ykFade .2s ease both}
.yk-dim.out,.yk-fade.out{animation:ykFadeOut .2s ease both}
.yk-fade{animation:ykFade .2s ease both}
@keyframes ykFade{from{opacity:0}to{opacity:1}}
@keyframes ykFadeOut{from{opacity:1}to{opacity:0}}
.yk-row:active{background:rgba(127,127,127,.16)!important}
.yk-emo{transition:transform .14s ease}
.yk-emo:active{transform:scale(1.28)}
@media (prefers-reduced-motion: reduce){.yk-pop,.yk-sheet,.yk-dim,.yk-fade{animation:none}}
`

/** body 로 내보내는 겹(시트 · 창)에 쓰는 포털 — 판 밖(앱 유리 겹 위)에 떠야 할 때 */
export function KPortal({ children }: { children: ReactNode }) {
  if (typeof document === 'undefined') return null
  return createPortal(children, document.body)
}
