'use client'
/** 캘린더(PC) — 사내 캘린더 화면 그대로 */
import OfficeCalendarScreen from '@/office/components/employee/office-chat/OfficeCalendarScreen'
import DeskRoot from '../_ui/DeskRoot'

export default function DeskCalendarPage() {
  return <DeskRoot page="calendar">{(s) => <div className="desk-screen"><OfficeCalendarScreen key={s.employee_id} session={s} /></div>}</DeskRoot>
}
