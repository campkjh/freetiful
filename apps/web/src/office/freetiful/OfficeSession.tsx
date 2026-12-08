'use client'
/**
 * 프리티풀 사내(261208) — 원라인 사내 화면(OfficeGate·OfficeChatScreen…)이 읽는 직원 세션(EmployeeContext)을 프리티풀 로그인으로 만든다.
 *  employee_id = 프리티풀 회원 id(서버 office.office_members.id 와 같다) · 플랫폼 마스터 세션 꼴(company_id 'platform-master')로 줘야 OfficeGate 가 통과시킨다.
 *  staff_perms = 화면 숨김용 사본(최종 관리자 = manage_staff → 방 서랍 '초대하기'). 판정은 서버가 매 호출 다시 한다.
 */
import { useMemo, type ReactNode } from 'react'
import { EmployeeContext, type EmployeeSession } from '@/office/lib/employee/session'
import type { OfficeMe } from './useOfficeMe'

export function OfficeSessionProvider({ me, children }: { me: OfficeMe; children: ReactNode }) {
  const session = useMemo<EmployeeSession>(() => {
    const perms: string[] = []
    if (me.is_root || me.perms.chat) perms.push('chat')
    if (me.is_root || me.perms.calendar) perms.push('calendar')
    if (me.is_root) perms.push('manage_staff')
    return {
      employee_id: me.id,
      employee_type: 'master',
      company_id: 'platform-master',
      company_name: '프리티풀 사내',
      nickname: me.nickname || me.login_id,
      login_id: me.login_id,
      can_end_room: false,
      can_end_freelancer: false,
      is_platform_master: true,
      staff_perms: perms,
    }
  }, [me])
  return <EmployeeContext.Provider value={session}>{children}</EmployeeContext.Provider>
}
