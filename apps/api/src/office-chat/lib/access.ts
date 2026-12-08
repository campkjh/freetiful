/**
 * 사내 채팅·캘린더 **들여보내기 판정 — 한 곳**. 서버(server.ts authOffice)가 이것만 부른다.
 *
 * 프리티풀(261208 원라인에서 이식): 사내 계정 = office.office_members 의 살아 있는 행(is_active · deleted_at 없음 — authOffice 가 SQL 로 먼저 거른다).
 *   staff_perms 가 객체면 perms[feature] !== false 일 때만(shims/staff-perms).
 * 클로드에게 작업을 넘기는 버튼(카톡 제보함 러너)은 프리티풀에 없다 — canHandOff 는 늘 false(넘기기·자동응답 켜기 = 403).
 */
import { staffCan } from '../shims/staff-perms'

export type OfficeFeature = 'chat' | 'calendar'

/** 원라인 사장 계정 목록 자리 — 프리티풀엔 작업 러너가 없어 비워 둔다(자동응답 글을 보낼 사장 계정도 없음 = 자동응답 꺼짐) */
export const OFFICE_HANDOFF_LOGINS: readonly string[] = []

/** staffPerms 를 넘기면(서버) 사내 권한으로 판정 — undefined = 화면 쪽 대략 판정(서버가 다시 막는다) */
export function canUseOffice(login: string | null | undefined, feature: OfficeFeature, staffPerms?: unknown): boolean {
  const l = String(login ?? '').trim().toLowerCase()
  if (!l) return false
  if (staffPerms === undefined) return true
  return staffCan({ login_id: l, staff_perms: staffPerms ?? undefined }, feature)
}

export function canHandOff(login: string | null | undefined): boolean {
  void login
  return false
}
