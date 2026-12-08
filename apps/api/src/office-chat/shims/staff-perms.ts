/**
 * 사내 계정 권한 — 원라인 src/lib/platform/staff-perms.ts 자리(옮겨 온 코드가 쓰는 staffCan 하나만).
 * 프리티풀: 사내 계정 = office.office_members 행. staff_perms = jsonb 객체 { chat?: boolean, calendar?: boolean }.
 *  · 채팅·캘린더(chat·calendar) = 적힌 값이 false 일 때만 막는다(칸 없음·null·객체 아님 = 허용)
 *  · 그 밖 권한(dev_inbox — QA 보드의 '카톡 제보함' 카드)은 명시로 true 일 때만(프리티풀엔 카톡 제보함이 없다)
 */
export type StaffPerm = 'chat' | 'calendar' | 'dev_inbox' | (string & {})

export type StaffCarrier = { login_id?: string | null; staff_perms?: unknown }

const DEFAULT_ON = new Set(['chat', 'calendar'])

export function staffPermsObject(v: unknown): Record<string, unknown> | null {
  return v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null
}

export function staffCan(account: StaffCarrier, perm: StaffPerm): boolean {
  const perms = staffPermsObject(account.staff_perms)
  if (DEFAULT_ON.has(perm)) return !perms || perms[perm] !== false
  return !!perms && perms[perm] === true
}
