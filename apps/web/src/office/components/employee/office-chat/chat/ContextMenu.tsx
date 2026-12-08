'use client'

/**
 * 말풍선 길게 누르기 메뉴(카톡 녹화 f0035) — 말풍선 바로 위 공감 줄(262×40 #262626: ❤️👍✅😊😲😢 ⊕) + 아래 메뉴(262 폭 · 줄 39.5 · #292929 · 구분선 #333)가
 * 말풍선 위에 겹쳐 뜬다(뒤 어둡게 없음). 화면 끝에 닿으면 위로 밀어 올린다. 작게→정비율 스프링 · 이모지·줄 차례 등장 · 닫힘도 스르르.
 * + 이모지 판(키보드 자리 · 공감 고르기 시트 공용).
 */
import { useEffect, useRef, useState } from 'react'
import { OFFICE_REACTIONS } from '@/office/lib/office-chat/contract'
import { TossIcon, type TossIconName } from './chatKit'
import { KEmoji } from '../store/kakao/KakaoChat'

/** now = 누른 그 자리(사용자 동작 안)에서 바로 run 하고 메뉴는 그 뒤 스르르 닫는다 — 웹 입력칸 focus() 로 키보드를 올리는 답장·수정(iOS 는 동작 밖 focus 를 무시) */
export type MenuItem = { key: string; label: string; icon: TossIconName; danger?: boolean; run: () => void; now?: boolean }

const W = 262
const ROW = 39.5

export function ContextMenu({ rect, mine, items, onReact, onMoreReact, onClose, topLimit, bottomLimit, myReaction, reactions = OFFICE_REACTIONS }: {
  rect: Pick<DOMRect, 'top' | 'left' | 'right' | 'bottom'>
  mine: boolean
  items: MenuItem[]
  /** 없으면 공감 줄을 안 그린다(공감이 없는 채팅) */
  onReact?: (emoji: string) => void
  /** 없으면 ⊕(다른 공감) 없음 — 서버가 정해 둔 공감만 받는 채팅(일반바 단체방) */
  onMoreReact?: () => void
  onClose: () => void
  topLimit: number
  bottomLimit: number
  myReaction: string | null
  /** 공감 줄 이모지(기본 사내 채팅 여섯) */
  reactions?: readonly string[]
}) {
  const [out, setOut] = useState(false)
  // 길게 누른 뒤에만 그려진다(브라우저) — 화면 크기는 처음 값으로
  const [vw] = useState(() => (typeof window === 'undefined' ? 390 : window.innerWidth))
  const [vh] = useState(() => (typeof window === 'undefined' ? 844 : window.innerHeight))
  const timer = useRef<number | null>(null)
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  const leave = (then?: () => void) => {
    if (timer.current) return
    setOut(true)
    timer.current = window.setTimeout(() => { onClose(); then?.() }, 170)
  }
  const w = Math.min(W, vw - 24)
  const menuH = items.length * ROW
  let left = mine ? rect.right - 11 - w : rect.left + 11
  left = Math.max(12, Math.min(vw - 12 - w, left))
  let barTop = rect.top - 44
  let menuTop = rect.top + 5
  const maxBottom = vh - bottomLimit
  if (menuTop + menuH > maxBottom) { const d = menuTop + menuH - maxBottom; barTop -= d; menuTop -= d }
  if (!onReact) menuTop = Math.max(menuTop, topLimit)
  else if (barTop < topLimit) { barTop = topLimit; menuTop = Math.max(menuTop, barTop + 46) }
  const originX = mine ? 'calc(100% - 20px)' : '20px'
  return (
    <div style={{ position: 'fixed', inset: 0, zIndex: 120 }} onClick={() => leave()} onContextMenu={(e) => { e.preventDefault(); leave() }}>
      {onReact && <div className={`k-pop${out ? ' out' : ''}`} onClick={(e) => e.stopPropagation()}
        style={{ position: 'fixed', left, top: barTop, width: w, height: 40, borderRadius: 20, background: 'var(--k-bar)', boxShadow: 'var(--k-shadow)', display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 6px', transformOrigin: `${originX} 100%` }}>
        {reactions.map((e, i) => (
          // 공감은 누르는 순간 보낸다(261204) — 닫힘 0.17초 뒤로 미루면 그새 메뉴가 내려갈 때(정리 effect 가 타이머를 지움) 공감이 사라졌다
          <button key={e} type="button" aria-label={`공감 ${e}`} className="k-item" onClick={() => { if (timer.current) return; onReact?.(e); leave() }}
            style={{ animationDelay: `${40 + i * 30}ms`, width: 32, height: 32, border: 0, borderRadius: 16, background: myReaction === e ? 'var(--k-glass-press)' : 'transparent', fontSize: 21, lineHeight: 1, cursor: 'pointer', padding: 0, display: 'flex', alignItems: 'center', justifyContent: 'center',
              transition: 'transform .15s ease' }}
            onPointerDown={(ev) => { ev.currentTarget.style.transform = 'scale(1.35)' }} onPointerUp={(ev) => { ev.currentTarget.style.transform = '' }} onPointerLeave={(ev) => { ev.currentTarget.style.transform = '' }}>
            {/* 원라인 자체 이모지 그림(public/ym-emoji · 261208 사장 "원라인에 만든 이모지 넣어줘 — 공감표시") — 그림 없는 글자는 글자 그대로 */}
            <KEmoji e={e} size={24} />
          </button>
        ))}
        {onMoreReact && (
          <button type="button" aria-label="다른 공감" className="k-item" onClick={() => leave(onMoreReact)}
            style={{ animationDelay: `${40 + reactions.length * 30}ms`, width: 24, height: 24, border: 0, borderRadius: 12, background: 'var(--k-t1)', color: 'var(--k-bar)', cursor: 'pointer', padding: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <TossIcon name="plus" size={14} />
          </button>
        )}
      </div>}
      <div role="menu" className={`k-pop${out ? ' out' : ''}`} onClick={(e) => e.stopPropagation()}
        style={{ position: 'fixed', left, top: menuTop, width: w, borderRadius: 14, background: 'var(--k-menu)', boxShadow: 'var(--k-shadow)', overflow: 'hidden', transformOrigin: `${originX} 0`, animationDelay: '20ms' }}>
        {items.map((it, i) => (
          <button key={it.key} type="button" role="menuitem" onClick={() => { if (it.now) { it.run(); leave() } else leave(it.run) }}
            className="k-press" style={{ width: '100%', height: ROW, display: 'flex', alignItems: 'center', padding: '0 13px 0 13px', border: 0, background: 'transparent', cursor: 'pointer', textAlign: 'left',
              borderTop: i ? '.5px solid var(--k-menu-line)' : 'none', color: it.danger ? 'var(--k-red)' : 'var(--k-t1)', fontSize: 14, fontWeight: 500 }}>
            <span style={{ flex: 1 }}>{it.label}</span>
            <span style={{ display: 'flex', color: it.danger ? 'var(--k-red)' : 'var(--k-t2)' }}><TossIcon name={it.icon} size={17} /></span>
          </button>
        ))}
      </div>
    </div>
  )
}

// ── 이모지 ──────────────────────────────────────────────────────────────────
export const EMOJI_GROUPS: Array<{ key: string; tab: string; list: string[] }> = [
  { key: 'face', tab: '😀', list: ['😀', '😁', '😂', '🤣', '😊', '😍', '🥰', '😘', '😎', '🤩', '🥳', '😏', '🤔', '🤨', '😐', '😑', '🙄', '😬', '😮', '😲', '😳', '🥺', '😢', '😭', '😤', '😡', '🤯', '😱', '🤗', '🤭', '😴', '🤪', '😜', '😝', '🙃', '😇', '🫡', '🫠', '🤫', '😵‍💫'] },
  { key: 'hand', tab: '👍', list: ['👍', '👎', '👏', '🙌', '🙏', '🤝', '👌', '✌️', '🤞', '💪', '👋', '🫶', '☝️', '👉', '👀', '🧐', '🤷', '🙆', '🙅', '💁', '🏃', '🙇', '🫰', '✍️'] },
  { key: 'mark', tab: '❤️', list: ['❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '💯', '✅', '❌', '⭕', '❗', '❓', '⚠️', '🔥', '✨', '⭐', '🎉', '🎊', '💡', '📌', '📎', '📅', '⏰', '💰', '🚀', '🛠️', '🐛', '📢'] },
  { key: 'thing', tab: '☕', list: ['☕', '🍺', '🍻', '🍕', '🍗', '🍜', '🍣', '🍰', '🎂', '🍀', '🌙', '☀️', '🌧️', '❄️', '🚗', '✈️', '🏠', '🏢', '💻', '📱', '🎁', '🎵', '⚽', '🐶', '🐱', '🐻', '🐧', '🦄'] },
]

const RECENT_KEY = 'oc-recent-emoji'
export function readRecentEmoji(): string[] {
  try { const v = JSON.parse(window.localStorage.getItem(RECENT_KEY) ?? '[]'); return Array.isArray(v) ? v.filter((x) => typeof x === 'string').slice(0, 24) : [] } catch { return [] }
}
export function rememberEmoji(e: string) {
  try { window.localStorage.setItem(RECENT_KEY, JSON.stringify([e, ...readRecentEmoji().filter((x) => x !== e)].slice(0, 24))) } catch { /* 무시 */ }
}

export function EmojiGrid({ onPick, height = 260 }: { onPick: (e: string) => void; height?: number }) {
  const [recent] = useState<string[]>(() => (typeof window === 'undefined' ? [] : readRecentEmoji()))
  const groups = recent.length ? [{ key: 'recent', tab: '🕘', list: recent }, ...EMOJI_GROUPS] : EMOJI_GROUPS
  const [tab, setTab] = useState(groups[0].key)
  const cur = groups.find((g) => g.key === tab) ?? groups[0]
  return (
    <div style={{ display: 'flex', flexDirection: 'column', height }}>
      <div style={{ display: 'flex', gap: 4, padding: '6px 10px', flexShrink: 0, borderBottom: '.5px solid var(--k-line)' }}>
        {groups.map((g) => (
          <button key={g.key} type="button" onMouseDown={(e) => e.preventDefault()} onClick={() => setTab(g.key)} aria-label={g.key === 'recent' ? '최근' : g.tab}
            style={{ width: 38, height: 32, borderRadius: 10, border: 0, background: tab === g.key ? 'var(--k-card2)' : 'transparent', fontSize: 18, cursor: 'pointer', padding: 0 }}>
            {g.key === 'recent' ? <span style={{ display: 'flex', justifyContent: 'center', color: 'var(--k-t2)' }}><TossIcon name="clock" size={17} /></span> : g.tab}
          </button>
        ))}
      </div>
      <div key={cur.key} className="k-fade" style={{ flex: 1, minHeight: 0, overflowY: 'auto', display: 'grid', gridTemplateColumns: 'repeat(8, 1fr)', padding: '6px 6px 10px', alignContent: 'start' }}>
        {cur.list.map((e) => (
          <button key={e} type="button" onMouseDown={(ev) => ev.preventDefault()} onClick={() => { rememberEmoji(e); onPick(e) }}
            className="k-press" style={{ height: 42, border: 0, background: 'transparent', fontSize: 26, cursor: 'pointer', padding: 0 }}>{e}</button>
        ))}
      </div>
    </div>
  )
}
