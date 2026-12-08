/**
 * 사내 채팅·캘린더 **들여보내기 판정 — 한 곳**. 서버 라우트(lib/office-chat/server)와 화면이 이것만 부른다.
 *
 * 지금(2026-11-15): 직원앱 **플랫폼 마스터 세션**(platform_master_accounts — master@aa.aa · onelinemaster · 앞으로 생길 사내 계정)이면 통과,
 *   임페리얼(QR 열람 전용 계정)만 뺀다. 세션 검증(토큰·자리표 회사·via_master 거절·계정 활성)은 server.ts authOffice 가 먼저 한다.
 * 나중: 사내 권한 시스템이 생기면 canUseOffice 안에서 `hasPerm(login, feature)` 한 줄로 바꾼다(호출부는 그대로).
 */
import { staffCan } from '@/office/lib/platform/staff-perms'

export type OfficeFeature = 'chat' | 'calendar'

const BLOCKED_LOGINS = new Set(['imperial@aa.aa'])

/** 사장(카톡 제보함 [확인]과 같은 계정) — 클로드에게 작업을 넘기는 버튼은 이 계정만 */
export const OFFICE_HANDOFF_LOGINS: readonly string[] = ['master@aa.aa']

/** staffPerms 를 넘기면(서버) 사내 권한(lib/platform/staff-perms)으로 판정 — 칸 없음(00367 전)=종전 마스터 권한, root=전부 */
export function canUseOffice(login: string | null | undefined, feature: OfficeFeature, staffPerms?: unknown): boolean {
  const l = String(login ?? '').trim().toLowerCase()
  if (!l || BLOCKED_LOGINS.has(l)) return false
  if (staffPerms === undefined) return true // 화면 쪽 대략 판정 — 서버가 다시 막는다
  return staffCan({ login_id: l, staff_perms: staffPerms ?? undefined }, feature)
}

export function canHandOff(login: string | null | undefined): boolean {
  return OFFICE_HANDOFF_LOGINS.includes(String(login ?? '').trim().toLowerCase())
}
