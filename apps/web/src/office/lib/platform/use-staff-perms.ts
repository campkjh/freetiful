'use client'
/**
 * 프리티풀 이식(261208) — 원라인 /api/platform-staff 대신 세션 사본(staff_perms)을 그대로 쓴다.
 * 사본은 OfficeSessionProvider 가 서버 staff_list/bootstrap 응답으로 채운다(루트 = manage_staff 포함). 판정은 서버가 매 호출 다시 한다.
 */
import type { StaffPerm } from './staff-perms'

type Carrier = { staff_perms?: unknown } | null | undefined

export function useStaffPerms(session: Carrier): StaffPerm[] {
  const perms = session?.staff_perms
  return Array.isArray(perms) ? (perms.filter((p) => typeof p === 'string') as StaffPerm[]) : []
}
