'use client'

/**
 * 대화상대 프로필 — 카톡 아이폰 친구 프로필 화면 그대로(261204 사장 화면녹화 "이거 구현해줘 완전 똑같이").
 * 말풍선 아바타(또는 서랍 대화상대 줄)를 누르면 화면 전체가 아래에서 쑥 올라온다(뒤 채팅은 그대로 · 어둡게 안 함).
 *
 * 녹화 실측(440pt 폭 화면 · pt):
 *  · 바탕 #788490(배경 사진 없는 카톡 기본) · 글자 흰색
 *  · 왼쪽 위 유리 동그라미 X 44(왼 20 · 위 = 상태바 아래) — 누르면 하얗게 빛난 뒤 닫힘
 *  · 아바타 64(왼 16 · 화면 높이 46% 자리) → 12 아래 이름 26 굵게 → 19 아래 테두리 칸(높이 46 · 좌우 16 · r9 · 1px 흰 40%) 두 칸 + 가운데 세로줄(26)
 *    칸 글씨 15 · 아이콘 19 + 간격 7
 *  · 칸 24 아래 = 사진 칸(화면 1/3 폭 · 3:4 · 왼쪽 끝 붙음) — 카톡 피드 첫 칸. 우리는 프로필 사진이 있을 때만
 *  · 올라옴 ≈ 0.24초(빠르게 시작해 부드럽게 멈춤) · 내려감 ≈ 0.2초(천천히 시작해 빨라짐) · 아래로 끌어도 닫힘
 * 카톡의 선물·송금(오른쪽 위 알약)·통화·페이스톡은 우리 앱에 없는 기능이라 그 자리에 우리 동작(1:1 채팅·멘션)을 둔다. 아이콘은 토스 mono 만.
 * 오른쪽 위 ⋯(261205 친구 탭 녹화) = menu 가 있을 때만 — 유리 메뉴(즐겨찾기 · 친구 설정). alias = 내가 바꾼 친구 이름(그 사람 프로필 이름보다 먼저).
 */
import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { KAvatar, Spinner, TossIcon, useBackHandler, useChatZLift, useLeave, type TossIconName } from './chatKit'
import { EffectCanvas, ProfileBgLayer } from './profile/profileArt'
import { DecoLayer } from './profile/ProfileDeco'
import { useChatProfile } from './profile/useChatProfile'
import { useNativeGlass } from '@/office/lib/native-glass/useNativeGlass'
import { GlassMenu, type GlassMenuItem } from './friends/FriendPages'

export type KakaoProfileAction = {
  key: string
  label: string
  icon: TossIconName
  /** close(then?) = 화면을 내린 뒤 then. Promise 면 끝날 때까지 칸에 도는 표시(그동안 다른 칸 막음) */
  run: (close: (then?: () => void) => void, alive: () => boolean) => void | Promise<unknown>
}

const BG = '#788490'
const OPEN_MS = 240
const CLOSE_MS = 200

export function KakaoProfile({ name, seed, photo, sub, actions = [], z = 180, onClose, onLeave, employeeId, alias, menu, glassOff = false }: {
  name: string
  /** 내가 바꾼 이름(친구 설정 · 00421) — 있으면 이 이름 */
  alias?: string | null
  /** 오른쪽 위 ⋯ 메뉴(카톡 즐겨찾기 · 친구 설정) — 없으면 ⋯ 도 없다 */
  menu?: GlassMenuItem[]
  /** 그 사람 직원 id — 있으면 채팅 프로필(00419 · 배경·효과·꾸미기·이름·상태메시지·사진)을 받아 그린다 */
  employeeId?: string | null
  /** 아바타 색 열쇠 — 말풍선 아바타와 같은 값(같은 사람 = 같은 색) */
  seed: string
  photo?: string | null
  /** 이름 밑 한 줄(카톡 상태메시지 자리 — 아이디·직급) */
  sub?: string | null
  actions?: KakaoProfileAction[]
  z?: number
  onClose: () => void
  /** 닫기 시작(움직임 전) — 가게 채팅 겹 수를 바로 줄인다 */
  onLeave?: () => void
  /** 위에 다른 판(이름 입력 등)이 덮을 때 — iOS 앱 유리 X·⋯ 를 내린다(앱 유리는 웹뷰 위라 덮는 판 위로 비친다) */
  glassOff?: boolean
}) {
  const zLift = useChatZLift()
  const prof = useChatProfile(employeeId && /^[0-9a-f-]{36}$/i.test(employeeId) ? employeeId : null)
  const shownName = alias || (prof?.name ?? name)
  const shownSub = prof?.status ?? sub
  const shownPhoto = prof?.photo ?? photo
  const [out, leave] = useLeave(onClose, CLOSE_MS, onLeave)
  const [shown, setShown] = useState(false)
  const [busy, setBusy] = useState<string | null>(null)
  const [drag, setDrag] = useState<number | null>(null)
  const [menuAt, setMenuAt] = useState<{ top: number; right: number } | null>(null)
  const hasMenu = !!menu && menu.length > 0
  const alive = useRef(true)
  const then = useRef<(() => void) | null>(null)
  useEffect(() => { alive.current = true; return () => { alive.current = false } }, [])
  // 첫 그림은 화면 밑 → 다음 그림에 올림(그래야 transition 이 돈다)
  useLayoutEffect(() => {
    const id = requestAnimationFrame(() => requestAnimationFrame(() => setShown(true)))
    return () => cancelAnimationFrame(id)
  }, [])
  useBackHandler(!out, () => close())
  const close = (after?: () => void) => {
    if (out) return
    alive.current = false
    then.current = after ?? null
    leave()
  }
  // iOS 앱 = 위 X 를 앱 네이티브 유리로(261204 사장) · 끌어 내리는 동안엔 숨김(앱 유리는 웹뷰 위 층이라 같이 안 내려간다)
  const glass = useNativeGlass(out || !shown || glassOff ? null : {
    dark: true,
    hidden: drag !== null || undefined,
    top: { fade: false, leading: [{ id: 'kp.close', label: '닫기', icon: 'close', iconColor: '#FFFFFF' }],
      ...(hasMenu ? { trailing: [{ id: 'kp.more', label: '더보기', icon: 'dots' as const, iconColor: '#FFFFFF' }] } : {}) },
  }, (e) => {
    if (e.type !== 'tap') return
    if (e.id === 'kp.close') close()
    else if (e.id === 'kp.more') setMenuAt({ top: (glass.head || 100) + 6, right: 16 })
  })
  // 닫힘 움직임이 끝나 onClose 가 불린 뒤(언마운트) then — 방 열기 등은 화면이 다 내려간 뒤에
  useEffect(() => () => { const f = then.current; then.current = null; if (f) window.setTimeout(f, 0) }, [])

  // 아래로 끌어 닫기
  const panel = useRef<HTMLDivElement | null>(null)
  const start = useRef<{ y: number; t: number; ly: number; lt: number } | null>(null)
  // 안이 굴러가 있으면(작은 화면 · 사진 칸) 굴림 먼저 — 맨 위에서만 끌어 닫기
  const onStart = (y: number) => { if ((panel.current?.scrollTop ?? 0) > 0) return; const t = performance.now(); start.current = { y, t, ly: y, lt: t } }
  const onMove = (y: number) => {
    const s = start.current
    if (!s) return
    const d = y - s.y
    if (drag === null && d < 6) return
    s.ly = y; s.lt = performance.now()
    setDrag(Math.max(0, d))
  }
  const onEnd = (y: number) => {
    const s = start.current
    start.current = null
    if (!s || drag === null) { setDrag(null); return }
    const v = (y - s.ly) / Math.max(8, performance.now() - s.lt)
    const d = drag
    if (d > 120 || v > 0.6) { close(); return }
    setDrag(null)
  }

  const y = out || !shown ? '100%' : `${drag ?? 0}px`
  const transition = drag !== null ? 'none'
    : out ? `transform ${CLOSE_MS}ms cubic-bezier(.45,0,.85,.45)` : `transform ${OPEN_MS}ms cubic-bezier(.2,.85,.25,1)`
  if (typeof document === 'undefined') return null
  return createPortal(
    <div data-kakao-profile data-native-nav-blocked="true" data-pull-refresh-ignore style={{ position: 'fixed', inset: 0, zIndex: z + zLift, pointerEvents: out ? 'none' : undefined }}>
      <style>{CSS}</style>
      <div role="dialog" aria-modal="true" aria-label={`${shownName} 프로필`}
        onTouchStart={(e) => { if (!(e.target as HTMLElement).closest('button')) onStart(e.touches[0].clientY) }}
        onTouchMove={(e) => onMove(e.touches[0].clientY)}
        onTouchEnd={(e) => onEnd(e.changedTouches[0]?.clientY ?? 0)} onTouchCancel={() => { start.current = null; setDrag(null) }}
        style={{ position: 'absolute', inset: 0, background: BG, color: '#fff', transform: `translate3d(0, ${y}, 0)`, transition, willChange: 'transform', overflow: 'hidden' }}>
      {/* 무대(그 사람이 꾸민 배경·효과·꾸미기) — 굴러가는 칸 뒤에 고정 */}
      {prof ? <><ProfileBgLayer bg={prof.bg} /><EffectCanvas effect={prof.effect} /><DecoLayer deco={prof.deco} editing={false} /></> : null}
      <div ref={panel}
        style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', overflowX: 'hidden', overflowY: 'auto', overscrollBehavior: 'contain', WebkitOverflowScrolling: 'touch' }}>
        {/* 위 줄 — 유리 X(iOS 앱 = 앱 네이티브 유리가 그린다) */}
        {!glass.active && <div style={{ position: 'sticky', top: 0, zIndex: 1, flexShrink: 0, height: 0 }}>
          <button type="button" aria-label="닫기" className="kp-glass" onClick={() => close()}
            style={{ position: 'absolute', left: 20, top: 'max(env(safe-area-inset-top, 0px), 12px)', width: 44, height: 44, borderRadius: 22 }}>
            <TossIcon name="close" size={22} />
          </button>
          {hasMenu && (
            <button type="button" aria-label="더보기" data-kp-more="" className="kp-glass" onClick={(e) => { const r = e.currentTarget.getBoundingClientRect(); setMenuAt({ top: r.bottom + 6, right: Math.max(8, window.innerWidth - r.right) }) }}
              style={{ position: 'absolute', right: 20, top: 'max(env(safe-area-inset-top, 0px), 12px)', width: 44, height: 44, borderRadius: 22 }}>
              <TossIcon name="dots" size={22} />
            </button>
          )}
        </div>}
        {/* 화면 46% 자리부터 아바타 */}
        <div style={{ flex: '0 0 auto', height: 'max(46%, calc(env(safe-area-inset-top, 0px) + 96px))' }} />
        <div style={{ flexShrink: 0, padding: '0 16px' }}>
          <div style={{ width: 64, height: 64, filter: 'drop-shadow(0 2px 6px rgba(0,0,0,.10))' }}>
            <KAvatar name={shownName} seed={seed} size={64} photo={shownPhoto} />
          </div>
          <div style={{ marginTop: 12, fontSize: 26, lineHeight: '32px', fontWeight: 700, letterSpacing: 0, textShadow: '0 1px 2px rgba(0,0,0,.06)',
            overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{shownName}</div>
          {shownSub ? <div style={{ marginTop: 4, fontSize: 15, lineHeight: '20px', color: 'rgba(255,255,255,.78)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{shownSub}</div> : null}
        </div>
        {actions.length > 0 && (
          <div style={{ flexShrink: 0, margin: '19px 16px 0', height: 46, boxSizing: 'border-box', border: '1px solid rgba(255,255,255,.4)', borderRadius: 9,
            background: 'rgba(255,255,255,.03)', display: 'flex', alignItems: 'center', overflow: 'hidden' }}>
            {actions.map((a, i) => (
              <Seg key={a.key} divider={i > 0} disabled={busy !== null && busy !== a.key}
                onClick={async () => {
                  if (busy !== null || out) return
                  const r = a.run(close, () => alive.current)
                  if (r && typeof (r as Promise<unknown>).then === 'function') {
                    setBusy(a.key)
                    try { await r } finally { if (alive.current) setBusy(null) }
                  }
                }}>
                {busy === a.key ? <Spinner size={16} color="#fff" /> : <TossIcon name={a.icon} size={19} />}
                <span>{a.label}</span>
              </Seg>
            ))}
          </div>
        )}
        {shownPhoto ? (
          <div style={{ flexShrink: 0, marginTop: 24, width: 'calc(100% / 3)', aspectRatio: '146.7 / 194.7', background: 'rgba(255,255,255,.08)', overflow: 'hidden' }}>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={shownPhoto} alt="" draggable={false} style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />
          </div>
        ) : null}
        <div style={{ flex: '1 0 calc(24px + env(safe-area-inset-bottom, 0px))' }} />
      </div>
      </div>
      {menuAt && hasMenu && <GlassMenu forceDark pos={menuAt} items={menu} z={z + 40} onClose={() => setMenuAt(null)} />}
    </div>,
    document.body,
  )
}

function Seg({ divider, disabled, onClick, children }: { divider: boolean; disabled: boolean; onClick: () => void; children: ReactNode }) {
  const line: CSSProperties = { position: 'absolute', left: 0, top: '50%', width: 1, height: 26, marginTop: -13, background: 'rgba(255,255,255,.42)' }
  return (
    <button type="button" className="kp-seg" disabled={disabled} onClick={onClick}
      style={{ position: 'relative', flex: 1, minWidth: 0, height: '100%', border: 0, padding: '0 8px', background: 'transparent', color: '#fff', fontSize: 15, fontWeight: 500, letterSpacing: 0,
        display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7, cursor: 'pointer', opacity: disabled ? 0.5 : 1, whiteSpace: 'nowrap' }}>
      {divider && <span aria-hidden style={line} />}
      {children}
    </button>
  )
}

const CSS = `
[data-kakao-profile] .kp-glass{display:flex;align-items:center;justify-content:center;padding:0;border:0;cursor:pointer;color:#fff;
  background:rgba(255,255,255,.05);-webkit-backdrop-filter:blur(14px) saturate(150%);backdrop-filter:blur(14px) saturate(150%);
  box-shadow:inset 0 1px 0 rgba(255,255,255,.30),inset 0 -1px 0 rgba(0,0,0,.05),0 0 0 .5px rgba(28,38,50,.42);
  transition:background .18s ease,transform .18s ease;-webkit-tap-highlight-color:transparent}
[data-kakao-profile] .kp-glass:active{background:rgba(255,255,255,.92);transform:scale(1.04)}
[data-kakao-profile] .kp-seg{-webkit-tap-highlight-color:transparent;transition:background .15s ease}
[data-kakao-profile] .kp-seg:active:not(:disabled){background:rgba(255,255,255,.12)}
`
