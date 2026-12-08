/**
 * 사내(플랫폼 마스터) 계정 권한 — **단일 진실** (2026-11-15 사장 "앞으로 사내에 그런 계정들을 하나씩 만들거야 … 최종 상위 계정은
 * master@aa.aa 이고 이 계정에 각 사내에서 볼 수 있는 것이나 조작할 수 있는 권한 등 또한 관리자 계정을 추가할 수 있는 권한 부여").
 *
 * 누가: platform_master_accounts 의 계정(= 사내 계정). 임페리얼(imperial@aa.aa)은 같은 표지만 QR 스캔 전용이라 여기 권한과 무관(늘 빈 권한).
 *  · master@aa.aa = **최종 상위(root)** — 늘 전부. 강등·끄기·삭제 불가(서버가 막는다).
 *  · 그 밖 사내 계정 = staff_perms(00367 칸, text[]) 에 적힌 것만.
 *  · staff_perms 가 **null(칸 없음·00367 미적용·옛 행)** = LEGACY_PLATFORM_MASTER_PERMS — 00367 이전에 모든 플랫폼 마스터가 실제로 쓰던 것
 *    그대로(fail-safe: 마이그레이션 전이어도 지금 화면·서버 동작이 하나도 안 바뀐다). 00367 은 onelinemaster 에 이 목록을 명시로 박는다.
 *
 * 어디서 쓰나: 서버(lib/platform/staff-server · employee-data · workkeeper-members · dev-inbox authMaster · account-factory) 가 판정하고,
 *   화면(마이페이지 마스터 홈·하단 네비)은 같은 함수로 **숨기기만** 한다 — 화면이 숨겨도 서버가 다시 막는다.
 * ⚠ 이 파일은 클라이언트에서도 읽는다(server-only 금지). DB·env 를 만지지 않는 순수 함수만.
 */

export const STAFF_ROOT_LOGIN = 'master@aa.aa'
export const STAFF_IMPERIAL_LOGIN = 'imperial@aa.aa'

export type StaffPermGroup = 'workkeeper' | 'company' | 'ops' | 'app' | 'office' | 'admin'

type StaffPermDef = {
  key: string
  label: string
  desc: string
  group: StaffPermGroup
  /** 이 권한이 있으면 같이 켜지는 권한(조작 → 보기) */
  implies?: readonly string[]
}

/** 권한 목록 — 마스터 화면이 실제로 여는 것에서 뽑았다. 순서 = 관리 화면 표시 순서 */
export const STAFF_PERM_CATALOG = [
  // 워크키퍼
  { key: 'workkeeper_view', group: 'workkeeper', label: '워크키퍼 보기', desc: '가입자 · 충전 요청 · 현금영수증 · 알림 · 공고 · 상담' },
  { key: 'workkeeper_points', group: 'workkeeper', label: '포인트 지급 · 회수', desc: '부장 지갑에 포인트 지급 · 회수', implies: ['workkeeper_view'] },
  { key: 'workkeeper_venue', group: 'workkeeper', label: '부장 업장 권한', desc: '부장 업장분석 입력 권한 켜기 · 끄기', implies: ['workkeeper_view'] },
  { key: 'workkeeper_switch', group: 'workkeeper', label: '워크키퍼 계정 전환', desc: '[이 계정으로 워크키퍼 열기]', implies: ['workkeeper_view'] },
  // 업장
  { key: 'company_view', group: 'company', label: '업장현황 보기', desc: '업장 목록 · 한눈보기' },
  { key: 'account_switch', group: 'company', label: '직원 계정전환', desc: '업장 직원 계정으로 들어가 조작(강제 접속)' },
  { key: 'freelancer_switch', group: 'company', label: '프리랜서전환', desc: '프리랜서 계정으로 보기' },
  { key: 'settlement_view', group: 'company', label: '마스터정산', desc: '마스터정산 화면' },
  { key: 'alcohol_sales', group: 'company', label: '주류판매', desc: '호실 담당자 기준 주류 판매 기록' },
  // 운영
  { key: 'urgent_inbox', group: 'ops', label: '긴급지원함', desc: '직원 긴급 쪽지 읽기 · 답장 · 삭제' },
  { key: 'lounge_admin', group: 'ops', label: '라운지관리', desc: '라운지 전체 글 보기 · 삭제' },
  { key: 'dev_inbox', group: 'ops', label: '카톡 제보함', desc: '머리 종 · 제보 확인 · 예약 작업' },
  // 원라인과 소통 소식(261205) — 전 가게 직원 채팅 목록 '원라인과 소통' 방에 업데이트 · 이벤트 · 공지 올리기. LEGACY 에 없음(master@aa.aa 만 · 다른 계정은 줘야 함)
  { key: 'oneline_channel', group: 'ops', label: '원라인과 소통 소식', desc: '업데이트 · 이벤트 · 공지 쓰기 · 고치기 · 지우기' },
  // 앱 관리
  { key: 'app_admin', group: 'app', label: '앱 관리 보기', desc: '버전체크 · 관리 · 사용량 분석 · 프리랜서 연결' },
  { key: 'account_factory', group: 'app', label: '계정 만들기', desc: '회사 · 직원 대량 생성 · 엑셀' },
  // 사내 업무
  { key: 'chat', group: 'office', label: '채팅', desc: '사내 채팅' },
  { key: 'calendar', group: 'office', label: '캘린더', desc: '사내 캘린더' },
  // 사내 계정
  { key: 'manage_staff', group: 'admin', label: '사내 계정 관리', desc: '사내 계정 추가 · 권한 부여(내가 가진 권한만) · 끄기' },
] as const satisfies readonly StaffPermDef[]

export type StaffPerm = (typeof STAFF_PERM_CATALOG)[number]['key']

export const STAFF_PERM_GROUPS: ReadonlyArray<{ key: StaffPermGroup; label: string }> = [
  { key: 'workkeeper', label: '워크키퍼' },
  { key: 'company', label: '업장' },
  { key: 'ops', label: '운영' },
  { key: 'app', label: '앱 관리' },
  { key: 'office', label: '사내 업무' },
  { key: 'admin', label: '사내 계정' },
]

export const ALL_STAFF_PERMS: readonly StaffPerm[] = STAFF_PERM_CATALOG.map((p) => p.key)
const PERM_SET = new Set<string>(ALL_STAFF_PERMS)

/**
 * 00367 이전 '그 밖 플랫폼 마스터(onelinemaster)' 가 실제로 쓸 수 있던 것 — 서버가 막지 않던 것만.
 *  · 들어감: 워크키퍼(WORKKEEPER_MEMBERS_LOGINS — 보기 · 포인트 · 업장 권한) · 업장현황(list_platform_company_statuses) · 직원/프리랜서 계정전환
 *    (getImpersonationSource = 플랫폼 마스터 누구나) · 마스터정산 · 긴급지원함 · 라운지관리 · 앱 관리 보기 · 새 탭 채팅/캘린더.
 *  · 안 들어감(종전에도 master@aa.aa 만 — 서버 403): 워크키퍼 계정 전환 · 주류판매 · 카톡 제보함 · 계정 만들기 · 사내 계정 관리.
 * ⚠ 00367 SQL 의 onelinemaster 백필 배열과 같아야 한다(staff-perms.test.ts 가 대조).
 */
export const LEGACY_PLATFORM_MASTER_PERMS: readonly StaffPerm[] = [
  'workkeeper_view', 'workkeeper_points', 'workkeeper_venue',
  'company_view', 'account_switch', 'freelancer_switch', 'settlement_view',
  'urgent_inbox', 'lounge_admin', 'app_admin', 'chat', 'calendar',
]

export function isStaffPerm(v: unknown): v is StaffPerm {
  return typeof v === 'string' && PERM_SET.has(v)
}

export function isRootLogin(login: string | null | undefined): boolean {
  return (login || '').trim().toLowerCase() === STAFF_ROOT_LOGIN
}

export function isImperialLogin(login: string | null | undefined): boolean {
  return (login || '').trim().toLowerCase() === STAFF_IMPERIAL_LOGIN
}

/** 목록에 없는 값 버리기 · 중복 빼기 · implies 채우기 · 목록 순서로 정렬 */
export function normalizeStaffPerms(input: unknown): StaffPerm[] {
  const raw = Array.isArray(input) ? input : []
  const set = new Set<StaffPerm>()
  for (const v of raw) if (isStaffPerm(v)) set.add(v)
  for (const def of STAFF_PERM_CATALOG) {
    if (!set.has(def.key)) continue
    const implies = (def as StaffPermDef).implies
    if (implies) for (const i of implies) if (isStaffPerm(i)) set.add(i)
  }
  return ALL_STAFF_PERMS.filter((p) => set.has(p))
}

export type StaffCarrier = { login_id?: string | null; staff_perms?: unknown } | null | undefined

/**
 * 이 계정의 실제 권한.
 *  · root(master@aa.aa) = 전부(저장값 무시) · 임페리얼 = 없음
 *  · staff_perms 가 배열 = 그것(정규화) · null/undefined(칸 없음·옛 행) = LEGACY_PLATFORM_MASTER_PERMS
 */
export function resolveStaffPerms(account: StaffCarrier): StaffPerm[] {
  if (!account) return []
  if (isRootLogin(account.login_id)) return [...ALL_STAFF_PERMS]
  if (isImperialLogin(account.login_id)) return []
  if (Array.isArray(account.staff_perms)) return normalizeStaffPerms(account.staff_perms)
  return [...LEGACY_PLATFORM_MASTER_PERMS]
}

export function hasStaffPerm(perms: readonly string[] | null | undefined, perm: StaffPerm): boolean {
  return !!perms && perms.includes(perm)
}

/** 계정에서 바로 판정(서버 편의) */
export function staffCan(account: StaffCarrier, perm: StaffPerm): boolean {
  return hasStaffPerm(resolveStaffPerms(account), perm)
}

/**
 * 권한 바꾸기 계산 — 주는 사람은 **자기가 가진 권한만** 켜고 끌 수 있다(root 는 전부).
 *  결과 = (지금 권한 중 주는 사람이 못 만지는 것) ∪ (요청 중 주는 사람이 가진 것). 못 만지는 권한은 그대로 남는다.
 */
export function mergeGrant(grantorPerms: readonly StaffPerm[], current: readonly StaffPerm[], requested: unknown): StaffPerm[] {
  const can = new Set(grantorPerms)
  const req = normalizeStaffPerms(requested)
  const kept = current.filter((p) => !can.has(p))
  const given = req.filter((p) => can.has(p))
  return normalizeStaffPerms([...kept, ...given])
}

/** 요청에 주는 사람이 갖지 않은 권한이 섞였나(화면이 막는 걸 우회한 요청 → 서버가 403 으로 알린다) */
export function grantExceeds(grantorPerms: readonly StaffPerm[], current: readonly StaffPerm[], requested: unknown): StaffPerm[] {
  const can = new Set(grantorPerms)
  const cur = new Set(current)
  const req = new Set(normalizeStaffPerms(requested))
  const out: StaffPerm[] = []
  for (const p of ALL_STAFF_PERMS) {
    if (can.has(p)) continue
    if (req.has(p) !== cur.has(p)) out.push(p)
  }
  return out
}

/**
 * 이 관리자가 대상 계정을 관리(권한 변경·끄기·삭제·비번 재설정)할 수 있나.
 *  · root 대상 = 아무도 못 함 · 임페리얼 = 못 함(특수 계정) · 자기 자신 = 못 함(스스로 잠그기·승격 방지)
 *  · root 관리자 = 전부 · 그 밖 = manage_staff 가 있고, 대상 권한이 전부 내 권한 안일 때만(나보다 넓은 계정은 못 건드린다)
 */
export function canManageStaff(
  actor: { id: string; login_id: string; perms: readonly StaffPerm[] },
  target: { id: string; login_id: string; perms: readonly StaffPerm[] },
): boolean {
  if (isRootLogin(target.login_id) || isImperialLogin(target.login_id)) return false
  if (actor.id === target.id) return false
  if (isRootLogin(actor.login_id)) return true
  if (!hasStaffPerm(actor.perms, 'manage_staff')) return false
  const mine = new Set(actor.perms)
  return target.perms.every((p) => mine.has(p))
}

/** 새 사내 계정 아이디 — 소문자 영숫자 · @ . _ - , 3~40자(로그인 입구가 소문자로 대조한다) */
export const STAFF_LOGIN_RE = /^[a-z0-9][a-z0-9@._-]{2,39}$/
export const STAFF_PASSWORD_MIN = 8
export const STAFF_PASSWORD_MAX = 72
export const STAFF_NICKNAME_MAX = 20

export function normalizeStaffLogin(v: unknown): string {
  return typeof v === 'string' ? v.trim().toLowerCase() : ''
}

/** 사내 계정 API(/api/platform-staff) 경로 · 응답 모양 */
export const PLATFORM_STAFF_API = '/api/platform-staff'

export type StaffAccountRow = {
  id: string
  login_id: string
  nickname: string
  is_active: boolean
  is_root: boolean
  /** staff_perms 가 비어 있어 옛 기본(LEGACY)을 따르는 중 */
  legacy: boolean
  perms: StaffPerm[]
  created_at: string | null
  created_by_login: string | null
  /** 이 관리자가 바꿀 수 있나(canManageStaff) */
  manageable: boolean
}

export type StaffLogRow = {
  created_at: string | null
  actor_login: string
  target_login: string
  action: string
  perms_after: StaffPerm[] | null
}

export type StaffMeResult = { ok: true; id: string; login_id: string; is_root: boolean; perms: StaffPerm[]; ready: boolean }
export type StaffListResult = { ok: true; ready: boolean; me: StaffMeResult; accounts: StaffAccountRow[]; logs: StaffLogRow[] }
