'use client'

import { createContext, useContext } from 'react'

export interface EmployeeSession {
  employee_id: string
  employee_type: string
  company_id: string
  company_name?: string
  /** 가게 전용 시스템 표지(00422 companies.system_key — 'ilbunji'·'impact'·'blending', 261205 가게 복사). 옛 세션엔 없다(이름·id 판정 그대로) */
  company_system?: string | null
  nickname: string
  login_id?: string
  can_end_room: boolean
  can_end_freelancer: boolean
  can_input_tip?: boolean
  can_manage_rooms?: boolean
  can_tencafe_toggle?: boolean
  can_tencafe_multiplier?: boolean
  can_tencafe_timer?: boolean
  can_tencafe_assign?: boolean
  can_tencafe_edit_cycle?: boolean
  visible_freelancer_ids?: string[] | null
  store_type?: string
  /** 가게 모드(companies.store_mode). 'rotation_bar'=로테이션 바. usesRotationBar(session) 로 판정 (00194). */
  store_mode?: string | null
  is_worabel?: boolean
  is_hour_badge?: boolean
  guide_auto_suppressed?: boolean
  delegated_employee_ids?: string[]
  /** 현재 운영 명의(활성 팀). 연합 복수 가게에서 전환되는 값 — 스코프·정산 귀속이 전부 이걸 따른다 */
  team_id?: string | null
  /** 원소속 팀 (전환과 무관하게 고정) */
  home_team_id?: string | null
  /** 원소속 외에 관리 가능한 팀 — 비어 있으면 단일팀 직원(기존 동작 그대로) */
  managed_team_ids?: string[]
  is_personal_assistant?: boolean
  is_platform_master?: boolean
  /** 사내 권한 사본(플랫폼 마스터만, lib/platform/staff-perms) — 화면 숨김용. 없으면(옛 세션) resolveStaffPerms 가 LEGACY 로 본다 */
  staff_perms?: string[]
  /** 로그인 때 서버가 발급한 세션 토큰 (2026-09-06). 옛 세션엔 없다(그래도 기존 화면은 그대로 동작).
   *  ⚠ 세션 객체를 다시 쓸 때 **spread 로 보존**할 것 — 덮어쓰면 토큰이 사라져 돈·개인정보 화면이 재로그인을 요구한다.
   *  단, 계정 전환처럼 **다른 사람**으로 바뀌는 저장에서는 반드시 버린다(남의 토큰을 물고 있으면 안 된다). */
  session_token?: string
  impersonated_by_employee_id?: string
  impersonated_by_nickname?: string
}

export const EmployeeContext = createContext<EmployeeSession | null>(null)

export function useEmployeeSession() {
  return useContext(EmployeeContext)
}
