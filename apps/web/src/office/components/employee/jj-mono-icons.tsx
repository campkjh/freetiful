'use client'

/**
 * 쩜오 흑백 아이콘(261204 사장 "지금 홈에 있는 아이콘들 내가 첨부한 아이콘들로 · 모든 검색창의 아이콘도 내가 준 흑백 아이콘으로").
 * lucide 아이콘과 **같은 이름·같은 props** 로 쓰는 대체품 — 쩜오(JjMonoProvider on)면 사장 첨부 흑백 아이콘(~/Documents/흑백아이콘 → tossIconData),
 * 그 밖 가게는 lucide 그대로. 화면은 `from 'lucide-react'` 를 `from '@/office/components/employee/jj-mono-icons'` 로 바꾸기만 한다.
 *
 * 크기·색은 lucide 처럼: className(h-5 w-5 · text-white/30 · rotate-180 …) 이 svg 에 그대로 간다(인라인 color 를 박지 않는다 — 클래스 색이 먹게).
 * size 숫자는 너비·높이 · strokeWidth 는 흑백 아이콘(면 그림)에 없어 무시.
 * 켜는 곳 = (employee)/layout.tsx (쩜오 · 마스터 화면 아님 — 하단 탭 흑백 아이콘 jjemoNavIcons 와 같은 기준).
 */
import { createContext, useContext, type CSSProperties, type ReactNode } from 'react'
import {
  Search as LSearch, Home as LHome, Flag as LFlag, Clock as LClock, Settings as LSettings, Plus as LPlus, X as LX,
  ChevronLeft as LChevronLeft, ChevronRight as LChevronRight, ChevronDown as LChevronDown, Lock as LLock,
  UtensilsCrossed as LUtensilsCrossed, ClipboardList as LClipboardList, DoorOpen as LDoorOpen, Users as LUsers,
  CalendarCheck as LCalendarCheck, Car as LCar, Eye as LEye, Check as LCheck, ListChecks as LListChecks,
  Pencil as LPencil, MessageCircle as LMessageCircle,
  type LucideIcon, type LucideProps,
} from 'lucide-react'
import { TOSS_ICONS, type TossIconName } from '@/office/components/employee/office-chat/tossIconData'

const JjMonoContext = createContext(false)

export function JjMonoProvider({ on, children }: { on: boolean; children: ReactNode }) {
  return <JjMonoContext.Provider value={on}>{children}</JjMonoContext.Provider>
}

/** 지금 흑백 아이콘 판인가(쩜오) */
export function useJjMono(): boolean {
  return useContext(JjMonoContext)
}

function mono(Lucide: LucideIcon, name: TossIconName) {
  function JjMonoIcon(props: LucideProps) {
    const on = useContext(JjMonoContext)
    if (!on) return <Lucide {...props} />
    const { className, size, color, style } = props
    const px = size === undefined ? 24 : typeof size === 'number' ? size : Number.parseFloat(size) || 24
    const icon = TOSS_ICONS[name]
    const label = props['aria-label']
    return (
      <svg viewBox={icon.vb} width={px} height={px} fill="none" className={className}
        style={{ flexShrink: 0, ...(color ? { color } : null), ...(style as CSSProperties | undefined) }}
        aria-hidden={label ? undefined : true} role={label ? 'img' : undefined} aria-label={label}
        dangerouslySetInnerHTML={{ __html: icon.d }} />
    )
  }
  JjMonoIcon.displayName = `JjMono(${name})`
  return JjMonoIcon
}

export const Search = mono(LSearch, 'search')
export const Home = mono(LHome, 'home')
export const Flag = mono(LFlag, 'flag')
export const Clock = mono(LClock, 'clock')
export const Settings = mono(LSettings, 'setting')
export const Plus = mono(LPlus, 'plus')
export const X = mono(LX, 'close')
export const ChevronLeft = mono(LChevronLeft, 'arrowLeft')
export const ChevronRight = mono(LChevronRight, 'arrowRight')
export const ChevronDown = mono(LChevronDown, 'arrowDown')
export const Lock = mono(LLock, 'lock')
export const UtensilsCrossed = mono(LUtensilsCrossed, 'food')
export const ClipboardList = mono(LClipboardList, 'memo')
export const DoorOpen = mono(LDoorOpen, 'exit')
export const Users = mono(LUsers, 'userTwo')
export const CalendarCheck = mono(LCalendarCheck, 'calendarCheck')
export const Car = mono(LCar, 'car')
export const Eye = mono(LEye, 'eyeOn')
export const Check = mono(LCheck, 'check')
export const ListChecks = mono(LListChecks, 'documentCheck')
export const Pencil = mono(LPencil, 'pencil')
export const MessageCircle = mono(LMessageCircle, 'chat')
