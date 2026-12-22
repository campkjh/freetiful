'use client'

/**
 * 사내 채팅·캘린더 공용 조각 — 색 변수·테마·관문·시트·아바타·아이콘.
 * 2026-11-16 사장 "ui좀 보강해 다른 업장처럼 고급스럽고 프리티풀처럼 토스틱하게 애니메이션도 그리고 나이트모드 화이트 모드에 따라서 달라지게끔".
 *
 * ⚠ 색은 CSS 변수(.oc-root)로만 — Tailwind 색 유틸은 globals.css 모닝 블록이 !important 로 뒤집는다(카톡 제보함 260/10/20 교훈).
 * 테마 = 마스터 화면 라이트/나이트 설정을 그대로 따른다: useOcClass() 가 마스터 나이트 표지 훅(useMasterUiNight)을 읽어
 *   뿌리마다 'oc-root' 또는 'oc-root oc-night' 를 준다(몸 밖 포털 시트도 같은 훅 → 같은 색). 라이트 = 프리티풀(흰 무대·#F2F3F5 말풍선·#3182F6),
 *   나이트 = 마스터 나이트 사다리(무대 #0B0F15 < 카드 #1B212B < 채움 #222934 < #2A313D · 글자 #E7EAF1 > #AEB5C2 > #7F8898 · 강조 #5B9BF8).
 * 모션 = 프리티풀 어법: 새 말풍선 bubbleGrow · 툴팁 메뉴 popMenuIn(작게→정비율)+항목 오른쪽→왼쪽 차례 · 시트 스프링 위로·닫힘도 스르르(뚝 금지) ·
 *   목록 차례 등장 · 눌림 0.96. prefers-reduced-motion 이면 전부 끈다.
 */
import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { useEmployeeSession, type EmployeeSession } from '@/office/lib/employee/session'
import { canUseOffice, type OfficeFeature } from '@/office/lib/office-chat/access'
import type { OfficeCategory } from '@/office/lib/office-chat/contract'
import { useMasterUiNight } from '@/office/components/employee/master-ui/useMasterUiNight'

export const OFFICE_CSS = `
.oc-root {
  --oc-bg: #FFFFFF; --oc-sub: #F2F4F6; --oc-surface: #FFFFFF; --oc-head: rgba(255,255,255,.86); --oc-card: #FFFFFF; --oc-card-raise: #FFFFFF;
  --oc-fill: #F2F4F6; --oc-fill2: #E5E8EB; --oc-line: #E5E8EB; --oc-line2: #F2F4F6;
  --oc-t1: #191F28; --oc-t2: #4E5968; --oc-t3: #8B95A1; --oc-t4: #B0B8C1;
  --oc-bubble: #F2F3F5; --oc-on-bubble: #2B313D; --oc-mine: #3182F6; --oc-on-mine: #FFFFFF;
  --oc-accent: #3182F6; --oc-accent-fill: #3182F6; --oc-accent-press: #2272EB; --oc-accent-soft: rgba(49,130,246,.09);
  --oc-red: #F04452; --oc-red-soft: rgba(240,68,82,.09); --oc-ok: #03A66A; --oc-warn: #E8830C;
  --oc-scrim: rgba(0,0,0,.45); --oc-shadow: 0 10px 32px rgba(0,0,0,.12), 0 1px 3px rgba(0,0,0,.05); --oc-shadow-sm: 0 2px 10px rgba(0,0,0,.06);
  --oc-input: #F2F4F6; --oc-viewer: rgba(0,0,0,.94);
  --oc-cat-bug-bg: rgba(240,68,82,.10); --oc-cat-bug-fg: #E42939; --oc-cat-bug-dot: #F04452;
  --oc-cat-feature-bg: rgba(49,130,246,.10); --oc-cat-feature-fg: #1B64DA; --oc-cat-feature-dot: #3182F6;
  --oc-cat-notice-bg: rgba(255,159,10,.14); --oc-cat-notice-fg: #C26A00; --oc-cat-notice-dot: #FFA00A;
  --oc-cat-free-bg: rgba(139,149,161,.14); --oc-cat-free-fg: #4E5968; --oc-cat-free-dot: #8B95A1;
  --oc-cat-meeting-bg: rgba(3,178,108,.11); --oc-cat-meeting-fg: #038A57; --oc-cat-meeting-dot: #03B26C;
  --oc-cat-account-bg: rgba(124,92,255,.11); --oc-cat-account-fg: #6A45E8; --oc-cat-account-dot: #7C5CFF;
  color: var(--oc-t1); background: var(--oc-bg); color-scheme: light;
  font-feature-settings: 'tnum' 0; -webkit-font-smoothing: antialiased; letter-spacing: -0.2px;
}
.oc-root.oc-night {
  --oc-bg: #0B0F15; --oc-sub: #0B0F15; --oc-surface: #131922; --oc-head: rgba(11,15,21,.84); --oc-card: #1B212B; --oc-card-raise: #222934;
  --oc-fill: #222934; --oc-fill2: #2A313D; --oc-line: #303845; --oc-line2: #262D38;
  --oc-t1: #E7EAF1; --oc-t2: #AEB5C2; --oc-t3: #7F8898; --oc-t4: #646D7E;
  --oc-bubble: #1F2631; --oc-on-bubble: #E7EAF1; --oc-mine: #3182F6; --oc-on-mine: #FFFFFF;
  --oc-accent: #5B9BF8; --oc-accent-fill: #3182F6; --oc-accent-press: #2272EB; --oc-accent-soft: #1A2C47;
  --oc-red: #FF6E78; --oc-red-soft: #3A1E24; --oc-ok: #2FCB86; --oc-warn: #FF9A3D;
  --oc-scrim: rgba(0,0,0,.6); --oc-shadow: 0 14px 44px rgba(0,0,0,.55), 0 1px 0 rgba(255,255,255,.03) inset; --oc-shadow-sm: 0 2px 12px rgba(0,0,0,.35);
  --oc-input: #1B212B; --oc-viewer: rgba(0,0,0,.96);
  --oc-cat-bug-bg: #3A1E24; --oc-cat-bug-fg: #FF6E78; --oc-cat-bug-dot: #FF6E78;
  --oc-cat-feature-bg: #1A2C47; --oc-cat-feature-fg: #5B9BF8; --oc-cat-feature-dot: #5B9BF8;
  --oc-cat-notice-bg: #3A3020; --oc-cat-notice-fg: #FFC24D; --oc-cat-notice-dot: #FFC24D;
  --oc-cat-free-bg: #2A313D; --oc-cat-free-fg: #AEB5C2; --oc-cat-free-dot: #959DAB;
  --oc-cat-meeting-bg: #15332B; --oc-cat-meeting-fg: #2FCB86; --oc-cat-meeting-dot: #2FCB86;
  --oc-cat-account-bg: #2A2347; --oc-cat-account-fg: #A58BFF; --oc-cat-account-dot: #A58BFF;
  color-scheme: dark;
}
.oc-root, .oc-root * { box-sizing: border-box; }
.oc-root button { -webkit-tap-highlight-color: transparent; font: inherit; color: inherit; letter-spacing: inherit; }
.oc-root input, .oc-root textarea { font-family: inherit; letter-spacing: inherit; }
.oc-root input::placeholder, .oc-root textarea::placeholder { color: var(--oc-t4); }
.oc-root ::-webkit-scrollbar { width: 0; height: 0; }
.oc-press { transition: transform .12s ease, background-color .15s ease, opacity .15s ease; }
.oc-press:active:not(:disabled) { transform: scale(.96); }
.oc-ibtn { width: 40px; height: 40px; border-radius: 20px; border: 0; background: transparent; display: flex; align-items: center; justify-content: center; cursor: pointer; flex-shrink: 0; color: var(--oc-t1); transition: transform .12s ease, background-color .15s ease; text-decoration: none; }
.oc-ibtn:active { transform: scale(.9); background: var(--oc-fill); }
.oc-btn { flex: 1; display: flex; align-items: center; justify-content: center; gap: 6px; min-width: 0; height: 56px; padding: 0 16px; border: 0; border-radius: 17px; font-size: 17px; font-weight: 600; cursor: pointer; transition: transform .1s ease, background-color .15s ease, opacity .15s ease; }
.oc-btn:active:not(:disabled) { transform: scale(.97); }
.oc-btn:disabled { opacity: .45; cursor: default; }
.oc-btn.primary { background: var(--oc-accent-fill); color: #FFFFFF; }
.oc-btn.primary:active:not(:disabled) { background: var(--oc-accent-press); }
/* 보조 = 연한 파랑 바탕 · 파란 글씨(261221 사장 견본 — 모달 버튼 전부) · 나이트는 어두운 파랑 */
.oc-btn.secondary { background: #E8F3FF; color: #1B64DA; }
.oc-btn.secondary:active:not(:disabled) { background: #D6E9FF; }
.oc-night .oc-btn.secondary { background: #1A2C47; color: #8AB8FF; }
.oc-night .oc-btn.secondary:active:not(:disabled) { background: #22385A; }
.oc-btn.danger { background: var(--oc-red-soft); color: var(--oc-red); }
.oc-btn.sm { height: 44px; border-radius: 13px; font-size: 15px; }
/* .oc-root button 의 font:inherit(특정도 0,1,1)가 .oc-btn 크기·굵기를 덮어 16px·400 으로 나오던 것 바로잡기(261222 사장 "모달 버튼 글씨 너무 얇아 · 적어도 600") */
.oc-root .oc-btn { font-size: 17px; font-weight: 600; }
.oc-root .oc-btn.sm { font-size: 15px; }
.oc-field { width: 100%; height: 52px; font-size: 16px; padding: 0 16px; border-radius: 14px; border: 1.5px solid transparent; background: var(--oc-input); color: var(--oc-t1); outline: none; transition: border-color .15s ease, background-color .15s ease; }
.oc-field:focus { border-color: var(--oc-accent-fill); background: var(--oc-card); }
.oc-rise { animation: ocRise .42s cubic-bezier(.16,1,.3,1) both; }
.oc-fade { animation: ocFade .28s ease both; }
.oc-bubble-in { animation: ocBubble .42s cubic-bezier(.2,.9,.3,1) both; }
.oc-skel { background: linear-gradient(90deg, var(--oc-fill) 25%, var(--oc-fill2) 50%, var(--oc-fill) 75%); background-size: 200% 100%; animation: ocShimmer 1.3s ease-in-out infinite; }
.oc-scrim { position: fixed; inset: 0; background: var(--oc-scrim); animation: ocFade .22s ease both; }
.oc-scrim.out { animation: ocFadeOut .24s ease forwards; }
.oc-sheet { animation: ocUp .38s cubic-bezier(.16,1,.3,1) both; }
.oc-scrim.out .oc-sheet { animation: ocDown .24s cubic-bezier(.4,0,1,1) forwards; }
.oc-panel { animation: ocIn .36s cubic-bezier(.16,1,.3,1) both; }
.oc-scrim.out .oc-panel { animation: ocOut .24s cubic-bezier(.4,0,1,1) forwards; }
.oc-pop { animation: ocPop .34s cubic-bezier(.2,.9,.3,1.1) both; }
.oc-pop-item { animation: ocItem .3s cubic-bezier(.2,.9,.3,1) both; }
.oc-chip-pop { animation: ocChip .32s cubic-bezier(.2,.9,.3,1.3) both; }
.oc-dot-live { animation: ocPulse 1.4s ease-in-out infinite; }
@keyframes ocBubble { 0% { transform: translateY(10px) scale(.62); opacity: 0 } 45% { opacity: 1 } 100% { transform: none; opacity: 1 } }
@keyframes ocRise { from { transform: translateY(10px); opacity: 0 } to { transform: none; opacity: 1 } }
@keyframes ocFade { from { opacity: 0 } to { opacity: 1 } }
@keyframes ocFadeOut { to { opacity: 0 } }
@keyframes ocUp { from { transform: translateY(100%) } to { transform: none } }
@keyframes ocDown { to { transform: translateY(100%) } }
@keyframes ocIn { from { transform: translateX(100%) } to { transform: none } }
@keyframes ocOut { to { transform: translateX(100%) } }
@keyframes ocPop { 0% { opacity: 0; transform: scale(.5) } 35% { opacity: 1 } 100% { opacity: 1; transform: scale(1) } }
@keyframes ocItem { from { opacity: 0; transform: translateX(20px) } to { opacity: 1; transform: none } }
@keyframes ocChip { 0% { transform: scale(.82) } 100% { transform: scale(1) } }
@keyframes ocShimmer { 0% { background-position: 100% 0 } 100% { background-position: -100% 0 } }
@keyframes ocPulse { 0%, 100% { opacity: 1 } 50% { opacity: .35 } }
@keyframes ocSpin { to { transform: rotate(360deg) } }
@keyframes ocSlideL { from { transform: translateX(36px); opacity: 0 } to { transform: none; opacity: 1 } }
@keyframes ocSlideR { from { transform: translateX(-36px); opacity: 0 } to { transform: none; opacity: 1 } }
@keyframes ocZoom { from { transform: scale(.92); opacity: 0 } to { transform: none; opacity: 1 } }
@media (prefers-reduced-motion: reduce) {
  .oc-root *, .oc-root { animation-duration: .01ms !important; animation-iteration-count: 1 !important; transition-duration: .01ms !important; }
}
`

/** 뿌리 클래스 — 마스터 화면 라이트/나이트 설정을 따른다(포털 시트도 이걸로) */
export function useOcClass(): string {
  const night = useMasterUiNight()
  return night ? 'oc-root oc-night' : 'oc-root'
}

/** 카테고리 색(라이트/나이트 둘 다 CSS 변수) */
export function catTone(c: OfficeCategory): { bg: string; fg: string; dot: string } {
  return { bg: `var(--oc-cat-${c}-bg)`, fg: `var(--oc-cat-${c}-fg)`, dot: `var(--oc-cat-${c}-dot)` }
}

export function isOfficeSession(s: EmployeeSession | null, feature: OfficeFeature): boolean {
  if (!s) return false
  // 사내 계정 전환(261122)으로 들어온 세션도 플랫폼 세션 — 그 계정으로 채팅·캘린더를 쓴다(서버 authOffice 가 낸 사람 = master@aa.aa 를 확인).
  // 직원 계정전환 세션은 회사 세션이라 아래 pm 에서 걸러진다
  const pm = s.is_platform_master === true || s.company_id === 'platform-master'
  return pm && canUseOffice(s.login_id, feature)
}

export function OfficeGate({ feature, children }: { feature: OfficeFeature; children: (s: EmployeeSession) => ReactNode }) {
  const session = useEmployeeSession()
  const cls = useOcClass()
  if (!session) return null
  if (!isOfficeSession(session, feature)) {
    return (
      <div className={cls} style={{ height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24, textAlign: 'center' }}>
        <style>{OFFICE_CSS}</style>
        <div className="oc-rise">
          <div style={{ fontSize: 20, fontWeight: 700 }}>사내 계정만 쓸 수 있어요</div>
          <div style={{ marginTop: 8, fontSize: 15, color: 'var(--oc-t2)' }}>원라인 사내 계정으로 로그인해 주세요.</div>
        </div>
      </div>
    )
  }
  return <>{children(session)}</>
}

export function NotReady({ what }: { what: string }) {
  return (
    <div className="oc-rise" style={{ padding: '64px 24px', textAlign: 'center' }}>
      <div style={{ width: 64, height: 64, borderRadius: 22, margin: '0 auto', background: 'var(--oc-accent-soft)', color: 'var(--oc-accent)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{Ico.spark(28)}</div>
      <div style={{ marginTop: 16, fontSize: 19, fontWeight: 700 }}>{what} 준비 중이에요</div>
      <div style={{ marginTop: 6, fontSize: 15, color: 'var(--oc-t3)' }}>잠시 뒤 다시 열어 주세요.</div>
    </div>
  )
}

/** 비어 있음 — 동그란 아이콘 + 제목 + 한 줄 */
export function EmptyState({ icon, title, desc }: { icon: ReactNode; title: string; desc?: string }) {
  return (
    <div className="oc-rise" style={{ padding: '56px 24px', textAlign: 'center' }}>
      <div style={{ width: 60, height: 60, borderRadius: 30, margin: '0 auto', background: 'var(--oc-fill)', color: 'var(--oc-t3)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{icon}</div>
      <div style={{ marginTop: 14, fontSize: 17, fontWeight: 700, color: 'var(--oc-t1)' }}>{title}</div>
      {desc && <div style={{ marginTop: 6, fontSize: 14.5, lineHeight: 1.55, color: 'var(--oc-t3)', whiteSpace: 'pre-line' }}>{desc}</div>}
    </div>
  )
}

// ── 아바타(이름 첫 글자 · 계정마다 고정 색) ─────────────────────────────────────
const AV_TONES: Array<[string, string]> = [
  ['var(--oc-cat-feature-bg)', 'var(--oc-cat-feature-fg)'],
  ['var(--oc-cat-meeting-bg)', 'var(--oc-cat-meeting-fg)'],
  ['var(--oc-cat-account-bg)', 'var(--oc-cat-account-fg)'],
  ['var(--oc-cat-notice-bg)', 'var(--oc-cat-notice-fg)'],
  ['var(--oc-cat-bug-bg)', 'var(--oc-cat-bug-fg)'],
]
export function Avatar({ name, seed, size = 36 }: { name: string; seed: string; size?: number }) {
  let h = 0
  for (const ch of seed) h = (h * 31 + ch.charCodeAt(0)) >>> 0
  const [bg, fg] = AV_TONES[h % AV_TONES.length]
  const letter = (name || seed || '?').trim().slice(0, 1).toUpperCase()
  return (
    <span aria-hidden style={{ width: size, height: size, borderRadius: size / 2, background: bg, color: fg, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: Math.round(size * 0.42), fontWeight: 700, flexShrink: 0 }}>
      {letter}
    </span>
  )
}

// ── 닫힘도 스르르 — 시트·패널 공용 ─────────────────────────────────────────────
export function useClosing(onClose: () => void, ms = 240): [boolean, () => void] {
  const [closing, setClosing] = useState(false)
  const t = useRef<number | null>(null)
  useEffect(() => () => { if (t.current) window.clearTimeout(t.current) }, [])
  const close = useCallback(() => {
    if (t.current) return
    setClosing(true)
    t.current = window.setTimeout(onClose, ms)
  }, [onClose, ms])
  return [closing, close]
}

/** 아래에서 올라오는 시트(프리티풀 .ft-sheet 어법: r24 · 손잡이 · 스프링 · 닫힘 스르르) */
export function OcSheet({ onClose, children, maxWidth = 520, z = 130 }: { onClose: () => void; children: (close: () => void) => ReactNode; maxWidth?: number; z?: number }) {
  const cls = useOcClass()
  const [closing, close] = useClosing(onClose)
  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={cls} data-pull-refresh-ignore style={{ position: 'fixed', inset: 0, zIndex: z, background: 'transparent' }}>
      <style>{OFFICE_CSS}</style>
      <div className={`oc-scrim${closing ? ' out' : ''}`} onClick={close} role="dialog" aria-modal="true"
        style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'center' }}>
        <div className="oc-sheet" onClick={(e) => e.stopPropagation()}
          style={{ width: `min(100%, ${maxWidth}px)`, maxHeight: 'calc(100dvh - 40px)', overflowY: 'auto', background: 'var(--oc-card)', borderRadius: '24px 24px 0 0', padding: '10px 20px calc(20px + env(safe-area-inset-bottom, 0px))', boxShadow: 'var(--oc-shadow)' }}>
          <div style={{ width: 36, height: 4, borderRadius: 2, background: 'var(--oc-fill2)', margin: '0 auto 16px' }} />
          {children(close)}
        </div>
      </div>
    </div>,
    document.body,
  )
}

/** 마스터 앱 토스 mono 결의 선 아이콘 */
export const Ico = {
  menu: (s = 24) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round"><path d="M4.5 7h15M4.5 12h15M4.5 17h15" /></svg>
  ),
  close: (s = 24) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round"><path d="M6.5 6.5l11 11M17.5 6.5l-11 11" /></svg>
  ),
  plus: (s = 22) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round"><path d="M12 5v14M5 12h14" /></svg>
  ),
  send: (s = 18) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.4} strokeLinecap="round" strokeLinejoin="round"><path d="M12 19V5M5.5 11.5L12 5l6.5 6.5" /></svg>
  ),
  file: (s = 20) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.8} strokeLinejoin="round"><path d="M13.5 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8.5z" /><path d="M13.5 3v5.5H19" /></svg>
  ),
  folder: (s = 22) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="currentColor"><path d="M3 7.2A2.2 2.2 0 0 1 5.2 5h3.9c.6 0 1.1.2 1.5.6l1.3 1.3c.4.4.9.6 1.5.6h5.4A2.2 2.2 0 0 1 21 9.7v7.1a2.2 2.2 0 0 1-2.2 2.2H5.2A2.2 2.2 0 0 1 3 16.8z" /></svg>
  ),
  key: (s = 20) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.9} strokeLinecap="round" strokeLinejoin="round"><circle cx="8" cy="15" r="4" /><path d="M11 12l8-8M16 7l2 2M14 9l1.5 1.5" /></svg>
  ),
  chat: (s = 26) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="currentColor"><path d="M12 3.5c-4.9 0-8.75 3.3-8.75 7.6 0 2.5 1.33 4.7 3.4 6.1l-.6 2.6c-.1.5.4.9.85.65l3.05-1.7c.66.13 1.35.2 2.05.2 4.9 0 8.75-3.3 8.75-7.6S16.9 3.5 12 3.5z" /></svg>
  ),
  cal: (s = 24) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.9} strokeLinecap="round"><rect x="3.5" y="5" width="17" height="15.5" rx="3.5" /><path d="M3.5 10h17M8 3v4M16 3v4" /></svg>
  ),
  calFill: (s = 26) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="currentColor"><path d="M7 2.75a1 1 0 0 1 1 1V5h8V3.75a1 1 0 1 1 2 0V5h.5A3.5 3.5 0 0 1 22 8.5v10a3.5 3.5 0 0 1-3.5 3.5h-13A3.5 3.5 0 0 1 2 18.5v-10A3.5 3.5 0 0 1 5.5 5H6V3.75a1 1 0 0 1 1-1zM4 10v8.5c0 .83.67 1.5 1.5 1.5h13c.83 0 1.5-.67 1.5-1.5V10z" /></svg>
  ),
  back: (s = 24) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round"><path d="M15 5l-7 7 7 7" /></svg>
  ),
  chevron: (s = 18, dir: 'left' | 'right' | 'down' = 'right') => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round">
      <path d={dir === 'right' ? 'M9 5l7 7-7 7' : dir === 'left' ? 'M15 5l-7 7 7 7' : 'M5 9l7 7 7-7'} />
    </svg>
  ),
  check: (s = 18) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5" /></svg>
  ),
  copy: (s = 16) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinejoin="round"><rect x="8.5" y="8.5" width="12" height="12" rx="2.5" /><path d="M15.5 8.5V5.8a2.3 2.3 0 0 0-2.3-2.3H5.8a2.3 2.3 0 0 0-2.3 2.3v7.4a2.3 2.3 0 0 0 2.3 2.3h2.7" /></svg>
  ),
  eye: (s = 16, off = false) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round">
      <path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z" /><circle cx="12" cy="12" r="3" />{off && <path d="M4 4l16 16" />}
    </svg>
  ),
  download: (s = 18) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round"><path d="M12 4v11M7 10.5l5 5 5-5M5 20h14" /></svg>
  ),
  down: (s = 20) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.4} strokeLinecap="round" strokeLinejoin="round"><path d="M12 5v14M5.5 12.5L12 19l6.5-6.5" /></svg>
  ),
  spark: (s = 12) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="currentColor"><path d="M12 2.5l2.1 6.1c.2.5.6.9 1.1 1.1l6.1 2.1-6.1 2.1c-.5.2-.9.6-1.1 1.1L12 21.5l-2.1-6.1c-.2-.5-.6-.9-1.1-1.1L2.7 12.2l6.1-2.1c.5-.2.9-.6 1.1-1.1z" /></svg>
  ),
  clock: (s = 14) => (
    <svg width={s} height={s} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round"><circle cx="12" cy="12" r="8.5" /><path d="M12 7.5V12l3 2" /></svg>
  ),
}
