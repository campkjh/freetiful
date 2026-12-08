/**
 * /api/employee-data 에 **직원 로그인 토큰을 헤더로** 싣는 화면 쪽 도우미 (2026-11-16 보안 1단계 · 기록 모드, 00376).
 *
 * 왜: /api/employee-data 는 본문 company_id·action 만 믿는 무인증 라우트다. 막기 전에 '토큰을 실으면 몇 %가 통과하나'를
 *   재야 한다(서버 = lib/employee/employee-data-audit 가 세기만 한다). 본문은 한 글자도 안 바꾸고 헤더 하나만 더한다.
 *
 * ⚠ 서버는 이 헤더로 신원을 판정한다(00378 — 기본은 세기만, DB 스위치로 강제). 화면은 이제 루트의 fetch 래퍼
 *   (employee-data-fetch)가 모든 /api/employee-data 요청에 이 헤더를 싣는다 — 아래 도우미는 래퍼가 없던 시절 호출부용으로 남는다.
 * ⚠ 토큰 모양(base64url 16~512자)이 아니면 싣지 않는다 — 헤더 값에 못 쓰는 글자가 섞이면 fetch 자체가 TypeError 로 터진다.
 * ⚠ 저장소는 **부를 때마다** 읽는다(계정 전환·마스터 전환이 'employee-session' 을 갈아 끼운다). 읽기가 막히면(사파리 비공개 등) 헤더 없이.
 * ⚠ 회사 일치는 여기서 거르지 않는다 — 서버가 '토큰 회사 ≠ body 회사'(연합·통합관리자 같은 정당한 교차 요청)를 세야 2단계 판단이 선다.
 *   같은 출처(/api/…) 요청이라 토큰이 밖으로 나가지 않는다.
 * 서버·화면 둘 다 읽는다 — next·DB·crypto 를 만지지 않는다.
 */

/** 직원 로그인 토큰을 싣는 헤더 이름(소문자 — fetch Headers 는 대소문자를 가리지 않는다) */
export const EMPLOYEE_SESSION_HEADER = 'x-employee-session'

/* ── 신원 문(00378, 2026-11-16) 응답 약속 — 서버(employee-data-auth)·화면 fetch 래퍼(employee-data-fetch)가 같이 읽는다 ──
   강제 모드에서만 나온다(기록 모드에선 응답이 예전과 같다). 래퍼는 401 + 머리 login_required 일 때만 움직인다. */
/** 막을 때 붙이는 응답 머리 */
export const EMPLOYEE_DATA_AUTH_TAG_HEADER = 'x-employee-data-auth'
export const EMPLOYEE_DATA_LOGIN_REQUIRED_TAG = 'login_required'
export const EMPLOYEE_DATA_FORBIDDEN_TAG = 'forbidden'
export const EMPLOYEE_DATA_RETRY_TAG = 'retry'
/** 응답 본문 code */
export const EMPLOYEE_DATA_AUTH_REQUIRED_CODE = 'EMPLOYEE_AUTH_REQUIRED'
export const EMPLOYEE_DATA_AUTH_FORBIDDEN_CODE = 'EMPLOYEE_AUTH_FORBIDDEN'
export const EMPLOYEE_DATA_AUTH_RETRY_CODE = 'EMPLOYEE_AUTH_RETRY'
/** 래퍼 → 화면(EmployeeDataAuthListener) '로그인 다시' 신호 — cancelable, 받은 쪽이 preventDefault 하면 래퍼는 손을 뗀다.
 *  detail = { token } — 401 을 받은 요청에 실었던 토큰(없으면 null). 듣는 쪽은 지금 토큰과 같을 때만 정리한다(2026-11-16 검토 #9) */
export const EMPLOYEE_DATA_AUTH_EVENT = 'employee-data-auth-required'
/** 어느 화면이 불렀나(래퍼가 /company… 에서만 'company' 를 싣는다) — **세기용**(신원 아님 · 아무나 보낼 수 있다).
 *  회사웹의 세션 죽은 PC 와 래퍼가 안 닿는 직원 화면을 기록표에서 가르려고(would_block_auth*_co, 2026-11-16 검토 #8) */
export const EMPLOYEE_DATA_SCREEN_HEADER = 'x-employee-data-screen'
export const EMPLOYEE_DATA_SCREEN_COMPANY = 'company'

const TOKEN_RE = /^[A-Za-z0-9_-]{16,512}$/

/** 헤더에 실어도 되는 토큰 모양인가(직원 토큰 = randomBytes(32) base64url 43자) — 화면 래퍼와 같은 규칙 */
export function headerSafeToken(v: unknown): string | null {
  return typeof v === 'string' && TOKEN_RE.test(v) ? v : null
}

type StorageLike = { getItem: (key: string) => string | null }

/** 이 기기의 직원 로그인 토큰(localStorage 'employee-session'.session_token) — 회사는 가리지 않는다. 없거나 못 읽으면 null */
export function employeeSessionTokenFrom(storage?: StorageLike | null): string | null {
  try {
    const st = storage ?? (typeof window !== 'undefined' ? window.localStorage : null)
    const raw = st?.getItem('employee-session')
    if (!raw) return null
    const s = JSON.parse(raw) as { session_token?: unknown } | null
    return s && typeof s === 'object' ? headerSafeToken(s.session_token) : null
  } catch {
    return null
  }
}

/** /api/employee-data fetch 헤더 — 예전 { 'Content-Type': 'application/json' } 에 토큰 헤더 하나만 더한다(없으면 예전 그대로) */
export function employeeDataHeaders(storage?: StorageLike | null): Record<string, string> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' }
  const token = employeeSessionTokenFrom(storage)
  if (token) headers[EMPLOYEE_SESSION_HEADER] = token
  return headers
}
