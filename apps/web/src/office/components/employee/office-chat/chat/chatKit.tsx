'use client'

/**
 * 사내 채팅 2단계(카톡형, 2026-11-16 사장 녹화) 공용 조각 — 색 · 유리 · 아바타 · 시트 · 밀려 들어오는 판 · 스위치.
 *
 * 색 = 녹화 프레임의 단 사이 간격(나이트)을 원래 나이트 모드 쿨블랙으로 옮긴 값(261116 사장 지시): 무대 #0B0F15 · 카드 #1B212B · 유리 알약 #222934 · 입력창 #1F2631 · 상대 말풍선 #1F2631 ·
 *   내 말풍선 = 파랑 #3182F6(글자 흰색 — 261116 사장 지시로 카톡 노랑 → 파랑) · 메뉴 #292929(줄 #333) · 공감 줄 #262626 · 날짜 알약 #222 · 빨강 #FF3D27 · 멘션 파랑 #4A9DFF.
 *   라이트 = 흰 무대 · 옅은 회색 말풍선(#F1F2F4) · 노란 내 말풍선 그대로.
 * 테마는 마스터 라이트/나이트 설정을 따른다 — 뿌리 클래스 = useOcClass()(officeKit, 나이트 표지 훅은 그 한 곳) + 'ock'.
 * 유리 = 네이티브 유리(useNativeGlass)가 없을 때 웹이 같은 모양을 backdrop-filter: blur(20px) saturate(180%) 로 그린다.
 * 모션 = 시트 iOS 곡선(.32,.72,0,1) · 손잡이 끌기(속도 보고 닫기/펼치기) · 판 오른쪽에서 · 닫힘도 스르르(뚝 금지) · 줄이기 모션 설정이면 끈다.
 * ⚠ 글자 굵기 최대 700 · 아이콘은 사장 첨부 토스 mono(TossIcon)만.
 */
import { createContext, useCallback, useContext, useEffect, useId, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { useEmployeeUiStore } from '@/office/stores/employeeUiStore'
import { useNativeGlass, type GlassButtonInput, type GlassSpecInput } from '@/office/lib/native-glass/useNativeGlass'
import type { GlassEvent, GlassTabs } from '@/office/lib/native-glass/contract'
import { normalizeGlassTabs } from '@/office/lib/native-glass/tabs'
import { TossIcon, type TossIconName } from '../TossIcon'
import { OFFICE_CSS, useOcClass } from '../officeKit'
import { nativeToast } from '@/office/lib/native/toast'

export { TossIcon }
export type { TossIconName }

export const CHAT_CSS = `
.ock {
  --k-bg: #FFFFFF; --k-page: #F2F3F5; --k-head-fade: rgba(255,255,255,.94);
  --k-glass: rgba(255,255,255,.80); --k-glass-solid: #F4F4F5; --k-glass-line: rgba(0,0,0,.07); --k-glass-shadow: 0 4px 18px rgba(0,0,0,.08);
  --k-glass-press: rgba(0,0,0,.06); --k-composer: rgba(246,246,247,.92);
  --k-card: #FFFFFF; --k-card2: #F4F4F5; --k-sheet: #FFFFFF; --k-menu: #FFFFFF; --k-menu-line: #EFEFF0; --k-bar: #FFFFFF; --k-pill: #F1F2F4;
  --k-bubble: #F1F2F4; --k-on-bubble: #191919; --k-mine: #3182F6; --k-on-mine: #FFFFFF;
  /* 모달 보조 버튼 = 연한 파랑 + 파란 글씨(261221 사장 견본 '0원 뽑기 | 구매하기') */
  --k-btn2: #E8F3FF; --k-on-btn2: #1B64DA;
  --k-t1: #191919; --k-t2: #555A62; --k-t3: #8B9098; --k-t4: #A8ADB4; --k-name: #6B7079; --k-time: #9AA0A8;
  --k-line: #ECEDEF; --k-line2: #F3F4F6; --k-yellow: #3182F6; --k-blue: #2F7BEA; --k-hit: rgba(49,130,246,.18); --k-hit-on: #BFDBFF; --k-hit-ring: #191919;
  --k-red: #FF3D27; --k-red2-bg: #FFEDE8; --k-red2-ink: #E8461E; --k-scrim: rgba(0,0,0,.35); --k-tile: #C9CCD1;
  --k-toggle-off: #D5D7DB; --k-toggle-on: #3182F6; --k-react: #F1F2F4; --k-chip: #F1F2F4; --k-input: #F4F4F5; --k-ph: #9AA0A8;
  --k-emoji-bg: #E3E4E8; --k-shadow: 0 12px 36px rgba(0,0,0,.14); --k-grab: #C7CAD0; --k-skel: #EEEFF1; --k-skel2: #F6F7F8;
  --k-st: env(safe-area-inset-top, 0px); --k-sb: env(safe-area-inset-bottom, 0px);
  --k-gtab: rgba(255,255,255,.8); --k-gtab-line: rgba(0,0,0,.07); --k-gtab-spec: rgba(255,255,255,.95); --k-gtab-sheen: rgba(255,255,255,.55);
  --k-gtab-drop: 0 2px 8px rgba(0,0,0,.09); --k-gtab-on: rgba(49,130,246,.9); --k-gtab-on-drop: 0 3px 10px rgba(49,130,246,.34);
  --oc-accent: #2F7BEA;
  /* 말풍선 링크·멘션 파랑 · 나를 부른 멘션 바탕(카톡 단톡방 실측 261205) */
  --k-link: #2F7BEA; --k-mention-me-bg: rgba(49,130,246,.2); --k-mention-me-ink: #191919;
  color: var(--k-t1); letter-spacing: -0.2px; -webkit-font-smoothing: antialiased;
}
.ock.oc-night {
  /* 261116 사장 지시: 중성 검정 → 원래 나이트 모드의 쿨블랙(마스터 나이트 사다리 #0B0F15 < #1B212B < #222934 < #2A313D · 글자 #E7EAF1 > #AEB5C2 > #7F8898) */
  --k-bg: #0B0F15; --k-page: #0B0F15; --k-head-fade: rgba(11,15,21,.94);
  --k-glass: rgba(34,41,52,.80); --k-glass-solid: #222934; --k-glass-line: rgba(255,255,255,.06); --k-glass-shadow: 0 4px 18px rgba(0,0,0,.35);
  --k-glass-press: rgba(255,255,255,.08); --k-composer: rgba(31,38,49,.88);
  --k-card: #1B212B; --k-card2: #222934; --k-sheet: #1B212B; --k-menu: #262D38; --k-menu-line: #303845; --k-bar: #222934; --k-pill: #1F2631;
  --k-bubble: #1F2631; --k-on-bubble: #E7EAF1; --k-mine: #3182F6; --k-on-mine: #FFFFFF;
  --k-btn2: #1A2C47; --k-on-btn2: #8AB8FF;
  --k-t1: #E7EAF1; --k-t2: #AEB5C2; --k-t3: #7F8898; --k-t4: #646D7E; --k-name: #9AA2B1; --k-time: #7F8898;
  --k-line: #303845; --k-line2: #262D38; --k-yellow: #4A9DFF; --k-blue: #4A9DFF; --k-hit: rgba(74,157,255,.26); --k-hit-on: #9CC8FF; --k-hit-ring: #E7EAF1;
  --k-red: #FF3D27; --k-red2-bg: #3A1E24; --k-red2-ink: #FF6A2C; --k-scrim: rgba(0,0,0,.5); --k-tile: #6B7486;
  --k-toggle-off: #5E6778; --k-toggle-on: #3182F6; --k-react: #222934; --k-chip: #2A313D; --k-input: #222934; --k-ph: #646D7E;
  --k-link: #63A6F1; --k-mention-me-bg: #27456D; --k-mention-me-ink: #FFFFFF;
  --k-emoji-bg: #353D4A; --k-shadow: 0 12px 40px rgba(0,0,0,.55); --k-grab: #5E6778; --k-skel: #1B212B; --k-skel2: #222934;
  --k-gtab: rgba(42,49,61,.8); --k-gtab-line: rgba(255,255,255,.10); --k-gtab-spec: rgba(255,255,255,.14); --k-gtab-sheen: rgba(255,255,255,.07);
  --k-gtab-drop: 0 2px 10px rgba(0,0,0,.38); --k-gtab-on: rgba(49,130,246,.88); --k-gtab-on-drop: 0 3px 12px rgba(0,0,0,.42);
  /* 이슈 카드·정리 판(officeKit 변수)도 같은 쿨블랙 무대 색으로 */
  --oc-bg: #0B0F15; --oc-sub: #0B0F15; --oc-card: #1B212B; --oc-card-raise: #222934; --oc-fill: #222934; --oc-fill2: #2A313D;
  --oc-line: #303845; --oc-line2: #262D38; --oc-t1: #E7EAF1; --oc-t2: #AEB5C2; --oc-t3: #7F8898; --oc-t4: #646D7E; --oc-input: #222934;
  --oc-accent: #4A9DFF; --oc-accent-soft: #1A2C47;
}
/* .oc-root 는 무대 색을 칠한다 — 포털 뿌리(시트·판)는 투명이어야 뒤 채팅방이 비친다(각 판이 제 바탕을 칠함) */
.oc-root.ock { background: transparent; }
.ock, .ock * { box-sizing: border-box; }
.ock button { -webkit-tap-highlight-color: transparent; font: inherit; color: inherit; letter-spacing: inherit; }
.ock textarea, .ock input { font-family: inherit; letter-spacing: inherit; }
.ock textarea::placeholder, .ock input::placeholder { color: var(--k-ph); }
.ock ::-webkit-scrollbar { width: 0; height: 0; }
.k-glass { background: var(--k-glass); -webkit-backdrop-filter: blur(20px) saturate(180%); backdrop-filter: blur(20px) saturate(180%);
  box-shadow: var(--k-glass-shadow), inset 0 0 0 .5px var(--k-glass-line); }
/* 유리 단추 탭(iOS 26 Liquid Glass 알약 흉내 — 앱이 탭 줄을 안 그릴 때만 웹이 그린다: 안드·브라우저·옛 앱. 새 앱은 KPage tabs 로 진짜 유리): 반투명 + 흐림·채도 · 얇은 안쪽 테 · 위쪽 반사광 · 옅은 그림자.
   고른 탭 = 파랑 물든 유리 + 흰 굵은 글자 · 누르면 쫀득하게 줄었다 돌아옴. 뒤 내용이 비친다(띠 없음).
   유리 알파 .8 · 건수 = t2 — 흰 GIF·검은 사진이 밑으로 지나가도 건수 3:1 · 라벨 4.5:1 이상(리뷰: .62/.66 + t3 일 땐 밤 1.35:1 · 낮 2.0:1 로 숫자가 사라졌다). */
.k-gtab { position: relative; flex-shrink: 0; height: 36px; padding: 0 14px; border-radius: 18px; border: 0; display: flex; align-items: center; gap: 6px;
  font-size: 13.5px; font-weight: 500; color: var(--k-t1); cursor: pointer; isolation: isolate; white-space: nowrap;
  background: var(--k-gtab); -webkit-backdrop-filter: blur(16px) saturate(180%); backdrop-filter: blur(16px) saturate(180%);
  box-shadow: var(--k-gtab-drop), inset 0 0 0 .5px var(--k-gtab-line), inset 0 1px 0 var(--k-gtab-spec);
  transition: transform .26s cubic-bezier(.2,.9,.3,1.5), background-color .22s ease, color .22s ease, box-shadow .22s ease; }
.k-gtab::before { content: ''; position: absolute; inset: 0; border-radius: inherit; pointer-events: none; z-index: -1;
  background: linear-gradient(180deg, var(--k-gtab-sheen), transparent 58%); }
.k-gtab:active { transform: scale(.92); transition-duration: .12s; }
.k-gtab.on { background: var(--k-gtab-on); color: #FFFFFF; font-weight: 700;
  box-shadow: var(--k-gtab-on-drop), inset 0 0 0 .5px rgba(255,255,255,.26), inset 0 1px 0 rgba(255,255,255,.38); }
.k-gtab.on::before { background: linear-gradient(180deg, rgba(255,255,255,.26), transparent 60%); }
.k-gtab .k-gtab-n { font-size: 12px; font-weight: 600; letter-spacing: 0; color: var(--k-t2); }
.k-gtab.on .k-gtab-n { color: rgba(255,255,255,.82); }
.k-gtab .k-gtab-dot { width: 7px; height: 7px; border-radius: 4px; flex-shrink: 0; }
.k-gtab.on .k-gtab-dot { box-shadow: 0 0 0 1.5px rgba(255,255,255,.92); }
.k-circle { width: 44px; height: 44px; border-radius: 22px; border: 0; display: flex; align-items: center; justify-content: center; cursor: pointer; flex-shrink: 0;
  color: var(--k-t1); transition: transform .18s cubic-bezier(.2,.9,.3,1.4), background-color .2s ease; padding: 0; }
.k-circle:active { transform: scale(.88); }
.k-circle.on { background: var(--k-glass-press); }
/* 바탕 없는 아이콘 단추(프리티풀 사내 목록 머리 — 261221 사장 "동그라미들 풀어줘") */
.k-ibtn { width: 40px; height: 40px; padding: 0; border: 0; background: none; display: flex; align-items: center; justify-content: center; color: var(--k-t1); cursor: pointer; flex-shrink: 0;
  -webkit-tap-highlight-color: transparent; transition: transform .18s cubic-bezier(.2,.9,.3,1.4), opacity .15s ease, color .15s ease; }
.k-ibtn:active { transform: scale(.86); opacity: .6; }
.k-ibtn.on { color: #3182F6; }
.k-capsule { height: 44px; border-radius: 22px; display: flex; align-items: center; flex-shrink: 0; }
.k-capsule > button { height: 44px; border: 0; background: transparent; display: flex; align-items: center; justify-content: center; cursor: pointer; color: var(--k-t1); padding: 0; transition: transform .15s ease, opacity .15s ease; }
.k-capsule > button:active { transform: scale(.86); opacity: .7; }
.k-press { transition: transform .14s ease, background-color .18s ease, opacity .18s ease; cursor: pointer; }
.k-press:active:not(:disabled) { transform: scale(.96); }
/* 말풍선 한 덩이(MessageRow data-k-unit = 글 상자·꼬리·사진) — 꾹 눌러도 크기 그대로(261219 사장 "스케일다운 없애줘").
   보내는 중 흐림(opacity)만 같은 칸이라 꼬리까지 같이 흐려진다 */
[data-k-unit] { transition: opacity .2s ease; }
.k-row { width: 100%; display: flex; align-items: center; gap: 12px; border: 0; background: transparent; text-align: left; cursor: pointer; color: var(--k-t1); padding: 0 16px; transition: background-color .15s ease; }
.k-row:active { background: var(--k-glass-press); }
.k-swipe { -webkit-user-select: none; user-select: none; }
.k-swipe .k-row:active { background: transparent; }
.k-card { background: var(--k-card); border-radius: 14px; overflow: hidden; }
.k-label { font-size: 12px; font-weight: 600; color: var(--k-t3); }
.k-skel { background: linear-gradient(90deg, var(--k-skel) 25%, var(--k-skel2) 50%, var(--k-skel) 75%); background-size: 200% 100%; animation: ocShimmer 1.3s ease-in-out infinite; }
.k-scrim { position: fixed; inset: 0; background: var(--k-scrim); animation: kFade .26s ease both; }
.k-scrim.out { animation: kFadeOut .26s ease forwards; }
.k-sheet { transition: height .42s cubic-bezier(.32,.72,0,1), transform .42s cubic-bezier(.32,.72,0,1); animation: kSheetUp .46s cubic-bezier(.32,.72,0,1) both; will-change: transform; }
.k-sheet.drag { transition: none; }
.k-sheet.out { animation: kSheetDown .28s cubic-bezier(.4,0,1,1) forwards; }
.k-page { animation: kPageIn .44s cubic-bezier(.32,.72,0,1) both; will-change: transform; }
.k-page.out { animation: kPageOut .3s cubic-bezier(.4,0,1,1) forwards; }
.k-page-up { animation: kSheetUp .46s cubic-bezier(.32,.72,0,1) both; }
.k-page-up.out { animation: kSheetDown .3s cubic-bezier(.4,0,1,1) forwards; }
.k-pop { animation: kPop .34s cubic-bezier(.2,.9,.3,1.12) both; }
.k-pop.out { animation: kPopOut .18s ease forwards; }
.k-item { animation: kItem .32s cubic-bezier(.2,.9,.3,1) both; }
.k-grow { animation: kGrow .42s cubic-bezier(.2,.9,.3,1) both; }
.k-rise { animation: kRise .36s cubic-bezier(.16,1,.3,1) both; }
.k-fade { animation: kFade .24s ease both; }
.k-emoji-pop { animation: kEmoji .5s cubic-bezier(.2,.9,.3,1.5) both; }
.k-bounce { animation: kBounce .5s cubic-bezier(.2,.9,.3,1.4) both; }
.k-spin { animation: ocSpin .8s linear infinite; }
@keyframes kFade { from { opacity: 0 } to { opacity: 1 } }
@keyframes kFadeOut { to { opacity: 0 } }
@keyframes kSheetUp { from { transform: translateY(100%) } to { transform: translateY(0) } }
@keyframes kSheetDown { to { transform: translateY(110%) } }
@keyframes kPageIn { from { transform: translateX(100%) } to { transform: none } }
@keyframes kPageOut { to { transform: translateX(100%) } }
@keyframes kPop { 0% { opacity: 0; transform: scale(.55) } 40% { opacity: 1 } 100% { opacity: 1; transform: scale(1) } }
@keyframes kPopOut { to { opacity: 0; transform: scale(.85) } }
@keyframes kItem { from { opacity: 0; transform: translateY(6px) scale(.6) } to { opacity: 1; transform: none } }
@keyframes kGrow { 0% { transform: translateY(12px) scale(.6); opacity: 0 } 45% { opacity: 1 } 100% { transform: none; opacity: 1 } }
@keyframes kRise { from { transform: translateY(10px); opacity: 0 } to { transform: none; opacity: 1 } }
@keyframes kEmoji { 0% { transform: scale(.3) } 100% { transform: scale(1) } }
@keyframes kBounce { 0% { transform: scale(1) } 35% { transform: scale(1.32) } 100% { transform: scale(1) } }
@keyframes kSlideUp { from { transform: translateY(100%) } to { transform: none } }
@keyframes kReply { from { opacity: 0; transform: translateY(14px) } to { opacity: 1; transform: none } }
@keyframes kFlash { 0%, 100% { background-color: transparent } 30% { background-color: var(--k-hit) } }
@media (prefers-reduced-motion: reduce) {
  .ock *, .ock { animation-duration: .01ms !important; animation-iteration-count: 1 !important; transition-duration: .01ms !important; }
}
`

/**
 * 가게 채팅(직원앱 메시지·일반바 단체방·매점·주차 …)이 이 조각들을 빌려 쓸 때의 테마·층(261118 사장 "모든 가게 채팅을 마스터 채팅처럼").
 * 마스터 나이트 표지(useOcClass)는 마스터 세션에만 붙어서, 가게 화면에선 늘 라이트가 된다 → 가게 쪽이 제 테마(직원앱 라이트/나이트)를 여기로 넣는다.
 * zLift = 시트·판·사진 보기의 z 에 더할 값(일반바처럼 방 판이 z 250 인 화면 — 시트 기본 140 이 방 밑에 깔리지 않게). 마스터 채팅은 이 범위를 안 쓴다(예전 그대로).
 */
type ChatScope = { cls: string; dark: boolean; zLift: number }
const ChatScopeContext = createContext<ChatScope | null>(null)
export function ChatThemeScope({ dark, zLift = 0, children }: { dark: boolean; zLift?: number; children: ReactNode }) {
  const value = useMemo<ChatScope>(() => ({ cls: dark ? 'oc-root oc-night ock' : 'oc-root ock', dark, zLift }), [dark, zLift])
  return <ChatScopeContext.Provider value={value}>{children}</ChatScopeContext.Provider>
}
/** 시트·판 z 에 더할 값(가게 채팅 범위 안에서만 0 이 아님) */
export function useChatZLift(): number {
  return useContext(ChatScopeContext)?.zLift ?? 0
}

/** 뿌리 클래스 + 나이트 여부 */
export function useChatTheme(): { cls: string; dark: boolean } {
  const oc = useOcClass()
  const scope = useContext(ChatScopeContext)
  if (scope) return { cls: scope.cls, dark: scope.dark }
  return { cls: `${oc} ock`, dark: oc.includes('oc-night') }
}

/** 스타일 한 벌(포털 뿌리마다) */
export function ChatStyles() {
  return <style>{OFFICE_CSS + CHAT_CSS}</style>
}

// ── 아바타(카톡 스쿼클 · 사진 없음 → 계정마다 고정 색 + 첫 글자) ─────────────────────────
const AV = ['#6FA8FF', '#57C38D', '#B48CF2', '#F2A65A', '#EF7E8B', '#4FBFC9', '#8E9AAF', '#E3B341']
export function avatarColor(seed: string): string {
  let h = 0
  for (const ch of seed) h = (h * 31 + ch.charCodeAt(0)) >>> 0
  return AV[h % AV.length]
}

/**
 * 기본 프로필(사진 없는 사람) — 261204 사장 첨부 카톡 기본 프로필을 픽셀로 재서 그대로 그린 것(144 칸):
 * 판 = 슈퍼타원(지수 2.4) · 위→아래 옅은 그러데이션 · 사람 = 머리 동그라미 + 둥근 어깨(같은 색 계열 진한 톤).
 * 색만 바꾼 10벌(원본 민트의 OKLCH 밝기·채도 그대로 색상만 돌림) — 계정 씨앗으로 고르니 같은 사람은 늘 같은 색.
 */
const AVATAR_SQUIRCLE = 'M144 72L143.8 81.4L143.1 88.7L141.9 95.3L140.4 101.4L138.3 107.1L135.9 112.4L133 117.3L129.7 121.8L125.9 125.9L121.8 129.7L117.3 133L112.4 135.9L107.1 138.3L101.4 140.4L95.3 141.9L88.7 143.1L81.4 143.8L72 144L62.6 143.8L55.3 143.1L48.7 141.9L42.6 140.4L36.9 138.3L31.6 135.9L26.7 133L22.2 129.7L18.1 125.9L14.3 121.8L11 117.3L8.1 112.4L5.7 107.1L3.6 101.4L2.1 95.3L0.9 88.7L0.2 81.4L0 72L0.2 62.6L0.9 55.3L2.1 48.7L3.6 42.6L5.7 36.9L8.1 31.6L11 26.7L14.3 22.2L18.1 18.1L22.2 14.3L26.7 11L31.6 8.1L36.9 5.7L42.6 3.6L48.7 2.1L55.3 0.9L62.6 0.2L72 0L81.4 0.2L88.7 0.9L95.3 2.1L101.4 3.6L107.1 5.7L112.4 8.1L117.3 11L121.8 14.3L125.9 18.1L129.7 22.2L133 26.7L135.9 31.6L138.3 36.9L140.4 42.6L141.9 48.7L143.1 55.3L143.8 62.6Z'
const AVATAR_BODY = 'M42 95C42 86.12 56.1 78.25 72 78.25C87.9 78.25 102 86.12 102 95L102 96.5C102 100.5 96.18 103.75 89 103.75L55 103.75C47.82 103.75 42 100.5 42 96.5Z'
/** [판 위, 판 아래, 사람 위, 사람 아래] — 첫 벌 = 사장 첨부 원본(민트) */
export const AVATAR_TONES: ReadonlyArray<readonly [string, string, string, string]> = [
  ['#95E6DD', '#7DD6D1', '#37C0B4', '#2EBAAE'],
  ['#9EDFFE', '#8BCEF3', '#4DB6E3', '#46B0DD'],
  ['#B8D7FF', '#A2C6FC', '#75ACF0', '#6FA6EA'],
  ['#CFCFFE', '#C1BBF9', '#A19EEF', '#9B99E8'],
  ['#ECC4F6', '#E0B1E4', '#C891D7', '#C28BD1'],
  ['#FEBFDC', '#F1ADC8', '#DF8AB4', '#D984AE'],
  ['#FFC3C2', '#F7AEA9', '#E88A8B', '#E28486'],
  ['#FFC7A2', '#EEB78B', '#E19460', '#DB8E5A'],
  ['#EDD197', '#DAC182', '#CBA24B', '#C59D45'],
  ['#B9E2B0', '#A2D3A1', '#82BA73', '#7CB46E'],
]
/**
 * 같은 사람 = 같은 색. 유앤미 톡은 말풍선 씨앗이 '직원id|이름', 방 사진 씨앗이 '방id:이름'(명단에 이름만 온다)이라 둘 다 이름으로 맞춘다.
 * 그 밖(가게 채팅·사내 채팅)은 씨앗 그대로(직원 id · 로그인).
 */
export function avatarToneKey(seed: string): string {
  const bar = seed.indexOf('|')
  if (bar >= 0 && bar < seed.length - 1) return seed.slice(bar + 1)
  const m = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:(.+)$/i.exec(seed)
  return m ? m[1] : seed
}
export function avatarTone(seed: string): readonly [string, string, string, string] {
  let h = 0
  for (const ch of avatarToneKey(seed)) h = (h * 31 + ch.charCodeAt(0)) >>> 0
  return AVATAR_TONES[h % AVATAR_TONES.length]
}

/** 사진 없는 사람 기본 그림(카톡 기본 프로필 판) — KAvatar 밖(목록 표·초대 칸 등)에서도 같은 그림을 쓰게 따로 둔다 */
export function DefaultAvatar({ seed, size = 36, style }: { seed: string; size?: number; style?: CSSProperties }) {
  const uid = useId().replace(/[^a-zA-Z0-9_-]/g, '')
  const [t0, t1, p0, p1] = avatarTone(seed)
  return (
    <svg aria-hidden data-default-avatar="" width={size} height={size} viewBox="0 0 144 144" style={{ display: 'block', flexShrink: 0, ...style }}>
      <defs>
        <linearGradient id={`kav-b${uid}`} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor={t0} /><stop offset="1" stopColor={t1} /></linearGradient>
        <linearGradient id={`kav-p${uid}`} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor={p0} /><stop offset="1" stopColor={p1} /></linearGradient>
      </defs>
      <path d={AVATAR_SQUIRCLE} fill={`url(#kav-b${uid})`} />
      <g fill={`url(#kav-p${uid})`}><circle cx="72" cy="56.75" r="17.3" /><path d={AVATAR_BODY} /></g>
    </svg>
  )
}

export function KAvatar({ name, seed, size = 36, style, photo }: { name: string; seed: string; size?: number; style?: CSSProperties; photo?: string | null }) {
  // 사진(프로필 사진 · 가게 채팅 명부 사진 · 261118) — 있으면 그 사진을 그대로(같은 둥근 칸에 꽉 채운다)
  // eslint-disable-next-line @next/next/no-img-element -- 명부 사진은 Supabase 공개 주소라 next/image 최적화를 거치지 않는다
  if (photo) return <img src={photo} alt="" aria-hidden draggable={false} style={{ width: size, height: size, borderRadius: Math.round(size * 0.39), objectFit: 'cover', flexShrink: 0, background: 'var(--k-skel)', ...style }} />
  // 사진 없음 = 카톡 기본 프로필 판(261204 사장 — 예전 '색 칸 + 첫 글자' 대신) · 색은 계정마다 고정
  return <DefaultAvatar seed={seed || name || '?'} size={size} style={style} />
}

/** 방 사진(카톡 단체방 모음) — 넷이면 2×2 · 셋이면 위 하나 아래 둘 · 둘이면 대각 · 하나면 그대로 */
export function RoomCollage({ people, size = 48 }: { people: Array<{ id: string; name: string; photo?: string | null }>; size?: number }) {
  const list = people.slice(0, 4)
  if (list.length <= 1) {
    const p = list[0] ?? { id: 'room', name: '?' }
    return <KAvatar name={p.name} seed={p.id} size={size} photo={'photo' in p ? p.photo : null} />
  }
  const gap = Math.max(2, Math.round(size / 40))
  const t = Math.floor((size - gap) / 2)
  const pos: Array<[number, number]> = list.length === 2 ? [[0, 0], [t + gap, t + gap]]
    : list.length === 3 ? [[(size - t) / 2, 0], [0, t + gap], [t + gap, t + gap]]
      : [[0, 0], [t + gap, 0], [0, t + gap], [t + gap, t + gap]]
  return (
    <span aria-hidden style={{ position: 'relative', width: size, height: size, flexShrink: 0, display: 'block' }}>
      {list.map((p, i) => <KAvatar key={`${p.id}:${i}`} name={p.name} seed={p.id} size={t} photo={p.photo} style={{ position: 'absolute', left: pos[i][0], top: pos[i][1] }} />)}
    </span>
  )
}

// ── 유리 동그라미·알약 ──────────────────────────────────────────────────────
/** native = iOS 앱 인라인 유리(골타 워크스페이스 안에서 앱이 같은 자리에 네이티브 리퀴드 글래스로 그림 · 켜짐 = aria-pressed 파랑) */
/** native(기본 켬) = iOS 앱이면 인라인 네이티브 유리(GoltaInlineGlass)가 이 자리에 앱 단추를 그린다(261205 사장 '헤더 요소 전부 네이티브') · 검은 보기 판처럼 웹 모양을 지킬 곳만 native={false} */
export function GlassCircle({ icon, label, onClick, on = false, size = 44, iconSize = 22, color, bounceKey, style, children, native = true }: {
  icon?: TossIconName; label: string; onClick?: () => void; on?: boolean; size?: number; iconSize?: number; color?: string; bounceKey?: number | string; style?: CSSProperties; children?: ReactNode; native?: boolean
}) {
  return (
    <button type="button" aria-label={label} onClick={onClick} className={`k-circle k-glass${on ? ' on' : ''}`}
      data-native-glass={native ? 'icon' : undefined} aria-pressed={native ? on : undefined}
      style={{ width: size, height: size, borderRadius: size / 2, ...style }}>
      <span key={bounceKey} className={bounceKey ? 'k-bounce' : undefined} style={{ display: 'flex', color: color ?? 'var(--k-t1)' }}>
        {icon ? <TossIcon name={icon} size={iconSize} /> : children}
      </span>
    </button>
  )
}

export function Spinner({ size = 14, color = 'var(--k-t3)' }: { size?: number; color?: string }) {
  return <span className="k-spin" style={{ width: size, height: size, borderRadius: size, border: `1.8px solid ${color}`, borderTopColor: 'transparent', display: 'inline-block', flexShrink: 0 }} />
}

export function KToggle({ on, onChange, label }: { on: boolean; onChange: (v: boolean) => void; label: string }) {
  return (
    <button type="button" role="switch" aria-checked={on} aria-label={label} onClick={() => onChange(!on)}
      style={{ width: 51, height: 31, borderRadius: 16, border: 0, padding: 2, background: on ? 'var(--k-toggle-on)' : 'var(--k-toggle-off)', cursor: 'pointer', flexShrink: 0,
        transition: 'background-color .25s ease', display: 'flex', alignItems: 'center' }}>
      <span style={{ width: 27, height: 27, borderRadius: 14, background: '#FFFFFF', boxShadow: '0 2px 6px rgba(0,0,0,.25)', transform: on ? 'translateX(20px)' : 'none',
        transition: 'transform .32s cubic-bezier(.2,.9,.3,1.2)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        {!on && <span style={{ width: 9, height: 2, borderRadius: 1, background: '#8A8A8A' }} />}
      </span>
    </button>
  )
}

// ── 공용 훅 ─────────────────────────────────────────────────────────────────

/** 안드 하드웨어 뒤로 — 열린 동안 등록(맨 위 것부터 소비) */
export function useBackHandler(active: boolean, fn: () => void) {
  const ref = useRef(fn)
  useLayoutEffect(() => { ref.current = fn })
  useEffect(() => {
    if (!active) return
    const h = () => { ref.current(); return true }
    const ui = useEmployeeUiStore.getState()
    ui.pushBackHandler(h)
    return () => useEmployeeUiStore.getState().removeBackHandler(h)
  }, [active])
}

/** 닫힘도 스르르 — 애니메이션 끝나고 onClose */
/**
 * 닫기 움직임(ms) 뒤 onClose. onStart = 닫기를 **시작한 순간**(움직임 전) — 가게 채팅이 겹 수(pushModal)를 바로 줄이는 데 쓴다:
 * /bar 는 겹 수가 바뀔 때만 뒤로가기 칸을 다시 무는데, 움직임 동안 수가 그대로면 그 사이 두 번째 뒤로가 /bar 를 떠났다(261118 리뷰).
 */
export function useLeave(onClose: () => void, ms = 280, onStart?: () => void): [boolean, () => void] {
  const [out, setOut] = useState(false)
  const t = useRef<number | null>(null)
  const cb = useRef(onClose)
  const startCb = useRef(onStart)
  useLayoutEffect(() => { cb.current = onClose; startCb.current = onStart })
  useEffect(() => () => { if (t.current) window.clearTimeout(t.current) }, [])
  const leave = useCallback(() => {
    if (t.current) return
    setOut(true)
    startCb.current?.()
    t.current = window.setTimeout(() => cb.current(), ms)
  }, [ms])
  return [out, leave]
}

// ── 아래에서 올라오는 시트(손잡이 끌기 · 펼치기) ─────────────────────────────────────

/**
 * 카톡 시트: r28 위 모서리 · 손잡이 36×5 · 반투명 검정 뒤판 · 아래로 끌면(또는 빠르게 튕기면) 닫힘 · expandable 이면 위로 끌어 거의 전체로.
 * height = 처음 높이(px 또는 화면 비율 0~1) · 'auto' = 내용만큼(최대 화면-80).
 */
export function KSheet({ onClose, onLeave, children, height = 'auto', expandable = false, z = 140, title, scrim = true, maxTop = 96, onExpand }: {
  onClose: () => void
  /** 닫기 시작(움직임 전) — 가게 채팅 겹 수를 바로 줄인다(useLeave onStart). 사내 채팅은 1:1 열기 기다림 취소 표지로만(ProfileSheet · NewChatSheet) */
  onLeave?: () => void
  children: (close: () => void, expanded: boolean) => ReactNode
  height?: number | 'auto'
  expandable?: boolean
  z?: number
  title?: ReactNode
  scrim?: boolean
  /** 펼쳤을 때 위 끝(머리줄 아래) */
  maxTop?: number
  onExpand?: (v: boolean) => void
}) {
  const { cls } = useChatTheme()
  const zLift = useChatZLift()
  const [out, leave] = useLeave(onClose, 280, onLeave)
  const [expanded, setExpanded] = useState(false)
  const [drag, setDrag] = useState<number | null>(null)
  const start = useRef<{ y: number; scroll: HTMLElement | null } | null>(null)
  /** 마지막 두 점(속도 = 손을 뗄 때 빠르기) */
  const pts = useRef<{ prev: { y: number; t: number }; last: { y: number; t: number } }>({ prev: { y: 0, t: 0 }, last: { y: 0, t: 0 } })
  const [vh, setVh] = useState(844)
  useLayoutEffect(() => {
    const read = () => setVh(window.innerHeight || 844)
    read()
    window.addEventListener('resize', read)
    return () => window.removeEventListener('resize', read)
  }, [])
  useBackHandler(!out, leave)
  const base = height === 'auto' ? null : height <= 1 ? Math.round(vh * height) : height
  const full = Math.max(200, vh - maxTop)
  const cur = expanded ? full : base
  // 끌기 — 위로(펼치기)는 높이를, 아래로(닫기)는 위치를 바꾼다
  const dy = drag ?? 0
  const liveH = cur != null && dy < 0 && expandable ? Math.min(full, cur - dy) : cur
  const shift = dy > 0 ? dy : 0
  const onStart = (y: number, target: EventTarget | null) => {
    const sc = (target as HTMLElement | null)?.closest?.('[data-k-scroll]') as HTMLElement | null
    start.current = { y, scroll: sc }
    const now = performance.now()
    pts.current = { prev: { y, t: now }, last: { y, t: now } }
  }
  const onMove = (y: number) => {
    const s = start.current
    if (!s) return
    const d = y - s.y
    // 안쪽 목록이 위로 굴러가 있으면 목록 먼저
    if (s.scroll && s.scroll.scrollTop > 0 && d > 0) { start.current = { ...s, y }; return }
    if (s.scroll && d < 0 && (expanded || !expandable)) return
    if (Math.abs(d) < 4 && drag === null) return
    pts.current = { prev: pts.current.last, last: { y, t: performance.now() } }
    setDrag(d)
  }
  const onEnd = () => {
    const s = start.current
    start.current = null
    if (!s || drag === null) { setDrag(null); return }
    const { prev, last } = pts.current
    const v = (last.y - prev.y) / Math.max(8, last.t - prev.t) // px/ms(+ = 아래로)
    const d = drag
    setDrag(null)
    if (d > 0) {
      if (d > 110 || v > 0.55) {
        if (expanded) { setExpanded(false); onExpand?.(false) } else leave()
      }
      return
    }
    if (expandable && !expanded && (d < -50 || v < -0.45)) { setExpanded(true); onExpand?.(true) }
  }
  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={cls} data-pull-refresh-ignore data-native-nav-blocked="true" style={{ position: 'fixed', inset: 0, zIndex: z + zLift }}>
      <ChatStyles />
      {scrim && <div className={`k-scrim${out ? ' out' : ''}`} onClick={leave} />}
      {!scrim && <div style={{ position: 'fixed', inset: 0 }} onClick={leave} />}
      <div role="dialog" aria-modal="true" data-native-search-surface className={`k-sheet${drag !== null ? ' drag' : ''}${out ? ' out' : ''}`}
        onTouchStart={(e) => onStart(e.touches[0].clientY, e.target)} onTouchMove={(e) => onMove(e.touches[0].clientY)} onTouchEnd={onEnd} onTouchCancel={onEnd}
        onMouseDown={(e) => { if ((e.target as HTMLElement).closest('[data-k-grab]')) { onStart(e.clientY, null); const mv = (ev: MouseEvent) => onMove(ev.clientY); const up = () => { onEnd(); window.removeEventListener('mousemove', mv); window.removeEventListener('mouseup', up) }; window.addEventListener('mousemove', mv); window.addEventListener('mouseup', up) } }}
        // 앱 유리 글칸에 커서가 있으면 키보드 높이(--native-kb · InlineGlass)만큼 올린다 — 앱 키보드라 웹 화면은 안 줄어 시트가 키보드 뒤에 깔리던 것
        style={{ position: 'absolute', left: 0, right: 0, bottom: 'var(--native-kb, 0px)', transition: 'bottom .28s cubic-bezier(.2,.9,.3,1)', margin: '0 auto', width: 'min(100%, 560px)', height: liveH ?? undefined, maxHeight: `calc(100% - ${maxTop}px - var(--native-kb, 0px))`,
          background: 'var(--k-sheet)', borderRadius: '28px 28px 0 0', display: 'flex', flexDirection: 'column', overflow: 'hidden',
          transform: shift ? `translateY(${shift}px)` : undefined, boxShadow: 'var(--k-shadow)', paddingBottom: 'var(--k-sb)' }}>
        <div data-k-grab style={{ flexShrink: 0, height: title ? 'auto' : 22, paddingTop: 8, cursor: 'grab', touchAction: 'none' }}>
          <div style={{ width: 36, height: 5, borderRadius: 3, background: 'var(--k-grab)', margin: '0 auto' }} />
          {title && <div style={{ textAlign: 'center', fontSize: 15, fontWeight: 700, padding: '14px 16px 6px' }}>{title}</div>}
        </div>
        <div data-k-scroll style={{ flex: 1, minHeight: 0, overflowY: 'auto', overflowX: 'hidden', WebkitOverflowScrolling: 'touch', overscrollBehavior: 'contain' }}>
          {children(leave, expanded)}
        </div>
      </div>
    </div>,
    document.body,
  )
}

// ── 오른쪽에서 밀려 들어오는 판(서랍 하위 · 설정 · 선택 복사 …) ──────────────────────────

export type KPageGlass = {
  /** 네이티브 유리 머리(없으면 이 판이 떠 있는 동안 네이티브 크롬을 숨긴다) */
  top?: NonNullable<GlassSpecInput['top']> | null
  dim?: boolean
  onTap?: (id: string) => void
}

/** 판 본문에 넘기는 여백 — nativeTabs = 앱이 머리 밑 유리 탭 줄을 그린다(판은 웹 탭 줄을 안 그리고 top 아래에서 시작) */
export type KPagePad = { top: number | string; bottom: number | string; native: boolean; nativeTabs: boolean }

/** 네이티브 탭일 때 머리 그늘 꼬리 최대(머리줄 알약 아래 10 틈 안에서 끝 — 탭 뒤엔 본문만 있어 굴절이 보이게) */
const NATIVE_TABS_FADE_TAIL = 8

/**
 * 전체 화면 판 — 머리(뒤로 유리 동그라미 · 가운데 제목 · 오른쪽 단추)는 네이티브 유리가 있으면 앱이, 없으면 웹이 같은 모양으로.
 * from = 'right'(기본) | 'bottom'(예약 메시지처럼 아래에서).
 * tabs = 머리 밑 유리 탭 줄 — 새 앱(ack caps 'tabs')이면 앱이 진짜 유리로 그리고(pad.nativeTabs) 누름은 onTab(칸 id) · 그 밖(안드·브라우저·옛 앱)은 판이 제 웹 줄을 그린다.
 */
export function KPage({ title, onClose, children, right, rightGlass, from = 'right', z = 150, bg = 'var(--k-bg)', dim = false, onTap, closeIcon = 'back', bodyRef, headless = false, footer, fadeTail, tabs, onTab, floating }: {
  title?: string
  onClose: () => void
  children: (close: () => void, pad: KPagePad) => ReactNode
  /** 웹 머리 오른쪽 */
  right?: ReactNode
  /** 같은 단추의 네이티브 꼴 */
  rightGlass?: GlassButtonInput[]
  from?: 'right' | 'bottom'
  z?: number
  bg?: string
  dim?: boolean
  onTap?: (id: string) => void
  closeIcon?: 'back' | 'close'
  bodyRef?: React.Ref<HTMLDivElement>
  /** 머리 없이(본문이 머리를 그린다) — 네이티브 크롬 숨김 */
  headless?: boolean
  footer?: ReactNode
  /** 머리 그늘이 머리 아래 끝에서 더 내려오는 길이(기본 HeadFade 28) — 머리 밑에 sticky 줄(채팅 정리 유리 탭)을 둔 판은 그 줄 위 틈만큼만(그늘이 탭 뒤에 띠로 안 걸리게) */
  fadeTail?: number
  /** 머리 밑 유리 탭 줄(앱이 그릴 칸) — 정리 뒤 0칸이면 없는 것 */
  tabs?: GlassTabs | null
  /** 네이티브 탭 누름(그 칸 id) — 없으면 onTap */
  onTab?: (id: string) => void
  /**
   * 화면 아래 떠 있는 유리 단추(앱이 그림 · 누름 = onTap(id)) — 서랍 '노션' 탭의 '이슈 찾기'·'새 항목'(261119).
   * 앱이 그리면 pad.bottom = 그 단추 위 끝(glass.bottom). 웹(앱 없음)은 판이 제 단추를 그린다(pad.native 로 갈라서).
   */
  floating?: GlassSpecInput['floating']
}) {
  const { cls, dark } = useChatTheme()
  const zLift = useChatZLift()
  const [out, leave] = useLeave(onClose, 300)
  useBackHandler(!out, leave)
  const glassTabs = headless ? null : normalizeGlassTabs(tabs)
  const spec: GlassSpecInput = headless ? { dark, hidden: true } : {
    dark,
    dim,
    top: {
      leading: [{ id: 'page.back', label: closeIcon === 'close' ? '닫기' : '뒤로', icon: closeIcon }],
      title: title ?? '',
      align: 'center',
      trailing: rightGlass,
      // 머리 아래 그늘은 웹이 그린다(HeadFade) — 앱 그늘은 웹뷰 위층이라 머리 밑 칩 줄이 그 밑에 깔려 흐려졌다(261116 사장: 채팅 정리 머리 그라데이션)
      fade: false,
      ...(glassTabs ? { tabs: glassTabs } : {}),
    },
    composer: null,
    ...(floating ? { floating } : {}),
  }
  const glass = useNativeGlass(spec, (e: GlassEvent) => {
    if (e.type !== 'tap') return
    if (e.id === 'page.back') leave()
    else if (glassTabs?.items.some((t) => t.id === e.id)) (onTab ?? onTap)?.(e.id)
    else onTap?.(e.id)
  })
  const native = glass.active && !headless
  // 앱이 탭 줄을 그린다 — 새 앱(caps)일 때만. 옛 앱·안드·브라우저는 판이 웹 줄을 그대로(예전과 같음)
  const nativeTabs = native && glass.caps.tabs && !!glassTabs
  const headH = 44
  // 웹 머리(앱 없을 때) 실제 높이 — 그늘 높이를 맞춘다
  const headRef = useRef<HTMLDivElement | null>(null)
  const [webHead, setWebHead] = useState(60)
  // 웹 머리 오른쪽 단추 묶음 폭 — 단추가 둘 이상이면 가운데 제목이 그 밑으로 겹치지 않게 양쪽을 같은 만큼 비운다(하나면 예전 72 그대로)
  const rightRef = useRef<HTMLDivElement | null>(null)
  const [titleInset, setTitleInset] = useState(72)
  useLayoutEffect(() => {
    const el = rightRef.current
    if (!el) return
    const f = () => setTitleInset(Math.max(72, Math.ceil(el.getBoundingClientRect().width) + 28))
    f()
    const ro = new ResizeObserver(f)
    ro.observe(el)
    return () => ro.disconnect()
  }, [native, headless])
  useLayoutEffect(() => {
    const el = headRef.current
    if (!el) return
    const f = () => setWebHead(el.getBoundingClientRect().height)
    f()
    const ro = new ResizeObserver(f)
    ro.observe(el)
    return () => ro.disconnect()
  }, [native, headless])
  const padTop: number | string = native ? glass.top : headless ? 0 : `calc(max(var(--k-st), 8px) + ${headH + 8}px)`
  // 머리 그늘은 본문이 굴러갔을 때만(261116 사장: '채팅 정리 헤더가 컨텐츠를 가린다' — 굴리기 전엔 첫 카드 위가 흐리고 어두웠다). 맨 위면 아무것도 안 덮는다
  const [scrolled, setScrolled] = useState(false)
  // 앱은 KPage 아래에 아무것도 안 그린다(composer:null) — 아래 여백은 늘 안전영역만(glass.bottom 은 밑 화면 값을 지키느라 앞 값일 수 있다, 3차 9)
  // 떠 있는 단추를 앱이 그리면 그 위 끝까지 비운다(앱이 새 layout 을 보내기 전엔 앞 값이라 더 넉넉할 뿐)
  const padBottom: number | string = native && floating ? `max(var(--k-sb), ${Math.max(0, glass.bottom)}px)` : 'var(--k-sb)'
  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={cls} data-pull-refresh-ignore data-native-nav-blocked="true" style={{ position: 'fixed', inset: 0, zIndex: z + zLift }}>
      <ChatStyles />
      {from === 'right' && <div className={`k-scrim${out ? ' out' : ''}`} style={{ background: 'rgba(0,0,0,.28)' }} />}
      <div className={from === 'right' ? `k-page${out ? ' out' : ''}` : `k-page-up${out ? ' out' : ''}`}
        style={{ position: 'absolute', inset: 0, background: bg, display: 'flex', flexDirection: 'column', overflow: 'hidden',
          borderRadius: from === 'right' ? 0 : undefined, boxShadow: from === 'right' ? '-12px 0 40px rgba(0,0,0,.25)' : undefined }}>
        {/* 네이티브 탭이면 그늘은 머리줄까지만(꼬리 ≤8) — 탭 알약 뒤로 내려오면 뒤 본문 대신 그늘이 비쳐 굴절이 안 보였다 */}
        {!headless && <HeadFade bottom={nativeTabs ? glass.head : native ? glass.top : webHead} color={bg} dark={dark} z={4} show={scrolled}
          tail={nativeTabs ? Math.min(NATIVE_TABS_FADE_TAIL, fadeTail ?? NATIVE_TABS_FADE_TAIL) : fadeTail} />}
        {!native && !headless && (
          <div ref={headRef} style={{ position: 'absolute', left: 0, right: 0, top: 0, zIndex: 5, paddingTop: 'max(var(--k-st), 8px)', pointerEvents: 'none' }}>
            <div style={{ height: headH + 8, display: 'flex', alignItems: 'center', gap: 8, padding: '0 16px 8px', pointerEvents: 'auto', position: 'relative' }}>
              <GlassCircle icon={closeIcon} label={closeIcon === 'close' ? '닫기' : '뒤로'} onClick={leave} iconSize={closeIcon === 'close' ? 20 : 22} />
              <div style={{ position: 'absolute', left: titleInset, right: titleInset, textAlign: 'center', fontSize: 17, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', pointerEvents: 'none' }}>{title}</div>
              <div ref={rightRef} style={{ marginLeft: 'auto', display: 'flex', gap: 8 }}>{right}</div>
            </div>
          </div>
        )}
        <div ref={bodyRef} onScroll={(e) => setScrolled(e.currentTarget.scrollTop > 0)} style={{ flex: 1, minHeight: 0, overflowY: 'auto', WebkitOverflowScrolling: 'touch', overscrollBehavior: 'contain' }}>
          {children(leave, { top: padTop, bottom: padBottom, native, nativeTabs })}
        </div>
        {footer}
      </div>
    </div>,
    document.body,
  )
}

/** 시트·판 안 줄(아이콘 + 글 + 오른쪽) */
export function SheetRow({ icon, iconColor, label, sub, right, onClick, danger = false, height = 46, disabled = false }: {
  icon?: TossIconName; iconColor?: string; label: ReactNode; sub?: ReactNode; right?: ReactNode; onClick?: () => void; danger?: boolean; height?: number; disabled?: boolean
}) {
  return (
    <button type="button" className="k-row" onClick={onClick} disabled={disabled} style={{ height, opacity: disabled ? 0.4 : 1 }}>
      {icon && <span style={{ display: 'flex', color: iconColor ?? 'var(--k-t2)' }}><TossIcon name={icon} size={20} /></span>}
      <span style={{ flex: 1, minWidth: 0 }}>
        <span style={{ display: 'block', fontSize: 15, fontWeight: 500, color: danger ? 'var(--k-red)' : 'var(--k-t1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{label}</span>
        {sub && <span style={{ display: 'block', fontSize: 12.5, color: 'var(--k-t3)', marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{sub}</span>}
      </span>
      {right}
    </button>
  )
}

/**
 * 화면 가운데 잠깐 뜨는 알림(카톡 토스트) — sonner 대신.
 * body 로 바로 포털(z400) — 방 판(z60) 안에 두면 그 위에 뜬 시트(z140~180) 밑에 깔려 시트 안 오류가 안 보였다(리뷰 S).
 */
export function useKToast(): [ReactNode, (text: string) => void] {
  const [msg, setMsg] = useState<{ text: string; key: number } | null>(null)
  const timer = useRef<number | null>(null)
  const show = useCallback((text: string) => {
    if (nativeToast(text, { duration: 1900 })) return // iOS 앱 = 유리 토스트(261202)
    if (timer.current) window.clearTimeout(timer.current)
    setMsg({ text, key: Date.now() })
    timer.current = window.setTimeout(() => setMsg(null), 1900)
  }, [])
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  const node = msg && typeof document !== 'undefined' ? createPortal(
    <div role="status" style={{ position: 'fixed', left: 0, right: 0, top: '42%', zIndex: 400, display: 'flex', justifyContent: 'center', pointerEvents: 'none', padding: '0 24px' }}>
      <div key={msg.key} className="k-pop" style={{ maxWidth: 300, padding: '11px 18px', borderRadius: 14, background: 'rgba(27,33,43,.92)', color: '#FFFFFF', fontSize: 14, fontWeight: 500, textAlign: 'center', lineHeight: 1.45,
        WebkitBackdropFilter: 'blur(20px)', backdropFilter: 'blur(20px)', whiteSpace: 'pre-line' }}>{msg.text}</div>
    </div>,
    document.body,
  ) : null
  return [node, show]
}

/** 머리 그늘 꼬리(머리 아래 끝에서 더 내려오는 길이) 기본값 */
const HEAD_FADE_TAIL = 28
/**
 * 머리 아래 그늘 — 앱 GlassFadeView(iOS 26 막대 아래 부드러운 가장자리)와 같은 모양을 웹이 그린다: 흐림(아래로 사라지는 가림막) + 바탕색 그라데이션.
 * 높이 = bottom + tail(기본 28), 진한 구간 = bottom - 10 까지(앱과 같은 수치). color = 그 화면 바탕(#hex 또는 var(--…)) — 쿨블랙·배경 색 바꾸기를 그대로 따라감.
 * 웹이 그리는 까닭: 앱 그늘은 웹뷰 위층이라 공지 띠·칩 줄을 그 위로 올릴 수 없었다(261116 사장: 공지·칩은 그늘 위에). 그 위에 둘 것은 z 를 이보다 높게.
 * show=false 면 스르르 숨는다(.2s) — KPage 는 본문이 굴러갔을 때만 보인다. 투명도는 두 겹에 따로 준다: 감싼 칸에 주면 그 칸이 흐림의 '뒤판 뿌리'가 돼
 * 사라지고 나타나는 동안 흐림이 비었다가 끝에 뚝 붙는다.
 * solid = PC 프로그램(/desk)의 방 머리 — 유리 단추가 없는 자리라 번짐 없이 또렷한 바탕색으로(뒤 말풍선 색이 비치지 않게).
 */
export function HeadFade({ bottom, color, dark, z = 5, show = true, tail = HEAD_FADE_TAIL, solid = false }: { bottom: number; color: string; dark: boolean; z?: number; show?: boolean; tail?: number; solid?: boolean }) {
  const h = Math.max(1, bottom + Math.max(0, tail))
  const mid = Math.round(Math.min(0.95, Math.max(0.05, (bottom - 10) / h)) * 1000) / 10
  const hex = /^#[0-9a-f]{6}$/i.test(color)
  const tint = (x: number) => hex ? color + Math.round(x * 255).toString(16).padStart(2, '0') : `color-mix(in srgb, ${color} ${Math.round(x * 100)}%, transparent)`
  const mask = `linear-gradient(#000, #000 ${mid}%, transparent)`
  const fade: CSSProperties = { opacity: show ? 1 : 0, transition: 'opacity .2s ease' }
  return (
    <div aria-hidden data-head-fade={show ? 'on' : 'off'} style={{ position: 'absolute', left: 0, right: 0, top: 0, height: h, zIndex: z, pointerEvents: 'none' }}>
      {!solid && <div style={{ position: 'absolute', inset: 0, WebkitBackdropFilter: 'blur(12px) saturate(160%)', backdropFilter: 'blur(12px) saturate(160%)', WebkitMaskImage: mask, maskImage: mask, ...fade }} />}
      <div style={{ position: 'absolute', inset: 0, background: solid ? `linear-gradient(${tint(1)}, ${tint(1)} ${mid}%, ${tint(0)})` : `linear-gradient(${tint(dark ? 0.9 : 0.86)}, ${tint(dark ? 0.72 : 0.66)} ${mid}%, ${tint(0)})`, ...fade }} />
    </div>
  )
}
