/**
 * 플랫폼 마스터 화면 = 프리티풀 라이트 (2026-10-20 사장 "master@aa.aa여기 ui를 프리티풀처럼 디자인해줘").
 *
 * 누구에게: 플랫폼 마스터 세션(master@aa.aa · onelinemaster — platform_master_accounts) **본인** 화면만.
 *  · 임페리얼(imperial@aa.aa)은 같은 표 소속이지만 QR 스캔 기록 열람 전용 화면이라 종전 그대로 둔다.
 *  · 계정 전환 중(남의 세션)은 is_platform_master 가 없는 그 직원 세션이라 여기 걸리지 않는다 — 그 직원 화면 그대로.
 *
 * 무엇을: 직원앱 테마(나이트/모닝, 기기 전역 localStorage)와 무관하게 기본 **라이트**(프리티풀엔 다크가 없다) — 나이트판은 마스터가
 *   홈 '나이트 모드' 줄로 고른다(아래 MASTER_UI_THEME_KEY · 마스터 전용 키).
 *  · 레이아웃이 html[data-emp-theme] 을 'morning'(나이트판이면 'night')으로 **박기만** 한다(저장 안 함) — 같은 기기의 다른 계정은 자기 저장값 그대로.
 *    그래서 서브화면·마스터정산 본문처럼 아직 다시 그리지 않은 화면도 기존 모닝 매핑(globals.css)으로 함께 밝아진다.
 *  · 마스터 홈·하단 네비는 모닝 매핑에 기대지 않고 프리티풀 색(다시 매핑되지 않는 hex)으로 직접 그린다
 *    — master-ui.test.ts 가 그 파일들에 테마 CSS 가 뒤집는 클래스가 없는지 지킨다.
 */

/** 프리티풀 마이 화면 바탕(#F4F6FA) — 마스터 홈·셸 뿌리·iOS 상태바 띠 */
export const MASTER_UI_STAGE = '#F4F6FA'

/* ── 마스터 나이트판(2026-10-20 사장 "그리고 master@aa.aa뷰도 나이트 버전도 추가해줘") ─────────────────────────────
 * 같은 구조·같은 모션에 색만 어둡게 — 직원앱 나이트 톤(유앤미 푸른 그레이 · 카톡 제보함 나이트와 같은 값)의 토스 다크 사다리.
 *
 * 저장 = **마스터 전용 키**(MASTER_UI_THEME_KEY · 'light' | 'night' · 기본 라이트). 직원앱 테마(emp-theme)는 읽지도 쓰지도 않는다:
 *  · emp-theme 은 기기 전역이라, 마스터가 계정 전환으로 회사 계정 화면에 들어가면 그 화면이 이 값을 따른다 — 마스터가 고른 나이트가
 *    회사 계정 화면에 번지거나(쓰기), 회사 계정에서 고른 모닝/나이트가 마스터 화면을 뒤집으면(읽기) 안 된다.
 *  · 유앤미 셸의 'ym-theme' 와 같은 방식(화면 묶음마다 자기 키).
 * 적용 = 레이아웃만 한다(마스터 세션일 때만): html[data-emp-theme] 을 라이트면 'morning' · 나이트면 'night' 로 **박기만**(저장 안 함) +
 *  html[data-mu-theme="night"] 표지. 마스터 화면 조각은 useMasterUiNight()(그 표지를 읽음)로 뿌리에 .mu-night 를 달고,
 *  색은 (employee)/employee-master-night.css 가 .mu-night 아래에서만 다시 칠한다(라이트 코드·값은 한 줄도 안 바뀜).
 */
export const MASTER_UI_THEME_KEY = 'master-ui-theme'
export type MasterUiTheme = 'light' | 'night'
/** 마스터가 **고른 값(저장값)**이 바뀌면 쏜다 — setMasterUiTheme 만. 레이아웃이 듣고 표지·직원앱 테마 표지를 다시 박는다 */
export const MASTER_UI_THEME_EVENT = 'master-ui-theme-change'
/** html[data-mu-theme] **표지**가 바뀌면 쏜다 — applyMasterUiTheme 만. useMasterUiNight(화면 조각)가 듣는다.
 *  ⚠ 레이아웃은 이 이벤트를 듣지 않는다: 세션 복구가 표지를 박는 순간 아직 세션 없는 렌더의 리스너(마스터 아님 → 표지 떼기)가
 *    받으면 박은 표지를 곧바로 떼어 버린다(첫 그림이 라이트로 한 번 그려지던 것 — 하네스 실측 10/20). 두 이벤트를 나눠 막는다. */
export const MASTER_UI_THEME_APPLIED_EVENT = 'master-ui-theme-applied'
/** 나이트 무대(직원앱 나이트 톤 --ten-emp-stage · 제보함 나이트 --di-bg) — 홈·서브화면 바탕·상태바 띠 */
export const MASTER_UI_NIGHT_STAGE = '#0B0F15'

type ThemeStore = { getItem(key: string): string | null } | null | undefined

/** 저장값 읽기 — 정확히 'night' 일 때만 나이트(없음·깨진 값·읽기 실패 = 라이트, 사장이 본 화면 그대로) */
export function readMasterUiTheme(store: ThemeStore): MasterUiTheme {
  try { return store?.getItem(MASTER_UI_THEME_KEY) === 'night' ? 'night' : 'light' } catch { return 'light' }
}

/** 이 문서에서 마스터가 고른 값(setMasterUiTheme) — 저장이 막혀도(iOS WKWebView 저장 공간 꽉 참 → setItem throw) 스위치가 이 화면에선 먹게.
 *  모듈 메모리라 계정 전환·기기 계정 전환·복귀(전부 location 이동 = 새 문서)에서 비워진다. 표지는 여전히 레이아웃이 마스터 세션에만 단다. */
let chosenInThisDocument: MasterUiTheme | null = null

export function getMasterUiTheme(): MasterUiTheme {
  if (typeof window === 'undefined') return 'light'
  if (chosenInThisDocument) return chosenInThisDocument
  try { return readMasterUiTheme(window.localStorage) } catch { return 'light' }
}

/** 마스터 화면 모드가 직원앱 테마 표지(html[data-emp-theme])로 무엇을 박는가 — 라이트 = 모닝 매핑 · 나이트 = 직원앱 나이트 톤 */
export function masterUiEmpTheme(t: MasterUiTheme): 'morning' | 'night' {
  return t === 'night' ? 'night' : 'morning'
}

/** html[data-mu-theme="night"] 표지 — 나이트일 때만 단다(null = 마스터 아님/떠남 → 뗀다). 바뀌었을 때만 APPLIED 이벤트 */
export function applyMasterUiTheme(t: MasterUiTheme | null): void {
  if (typeof document === 'undefined') return
  const el = document.documentElement
  const was = el.dataset.muTheme === 'night'
  const next = t === 'night'
  if (next) el.dataset.muTheme = 'night'
  else delete el.dataset.muTheme
  if (was !== next && typeof window !== 'undefined') {
    try { window.dispatchEvent(new CustomEvent(MASTER_UI_THEME_APPLIED_EVENT, { detail: t })) } catch { /* noop */ }
  }
}

/** 지금 마스터 나이트가 적용돼 있나(레이아웃이 마스터 세션에만 다는 표지) */
export function isMasterUiNightApplied(): boolean {
  if (typeof document === 'undefined') return false
  return document.documentElement.dataset.muTheme === 'night'
}

/** 사용자 선택(마스터 홈 '나이트 모드' 줄) — 마스터 키에만 저장하고 표지를 바로 바꾼다. emp-theme 은 건드리지 않는다.
 *  돌려주는 값 = 저장(쓰고 되읽기)까지 됐나. false 여도 이 문서에선 고른 값으로 바뀐다(chosenInThisDocument) — 부르는 쪽이
 *  '다음에 열면 라이트로 돌아갈 수 있다'를 알린다(종전: 예외를 삼켜 레이아웃이 옛 값을 다시 읽고 스위치가 말없이 안 먹었다). */
export function setMasterUiTheme(t: MasterUiTheme): boolean {
  if (typeof window === 'undefined') return false
  chosenInThisDocument = t
  let saved = false
  try {
    window.localStorage.setItem(MASTER_UI_THEME_KEY, t)
    saved = window.localStorage.getItem(MASTER_UI_THEME_KEY) === t
  } catch { /* 저장 공간 꽉 참·시크릿 — 이 문서에선 위 메모리 값으로 */ }
  // 표지는 레이아웃이 이 이벤트를 받아 세션(마스터인지)을 보고 단다 — 여기서 직접 달지 않는다(마스터 밖에서 불려도 번지지 않게)
  try { window.dispatchEvent(new CustomEvent(MASTER_UI_THEME_EVENT, { detail: t })) } catch { /* noop */ }
  return saved
}

type MasterUiCarrier = {
  is_platform_master?: boolean | null
  company_id?: string | null
  login_id?: string | null
} | null | undefined

const IMPERIAL_LOGIN_ID = 'imperial@aa.aa'

/** 플랫폼 마스터 판정 — 레이아웃·마이페이지·마스터정산의 isPlatformMasterSession 과 같은 식 */
export function isPlatformMasterCarrier(s: MasterUiCarrier): boolean {
  return !!s && (s.is_platform_master === true || s.company_id === 'platform-master')
}

/** 프리티풀 라이트 마스터 화면을 쓰는 세션인가 — 플랫폼 마스터이되 임페리얼은 아님 */
export function isMasterUiSession(s: MasterUiCarrier): boolean {
  if (!isPlatformMasterCarrier(s)) return false
  return (s?.login_id || '').toLowerCase() !== IMPERIAL_LOGIN_ID
}
