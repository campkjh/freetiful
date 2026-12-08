'use client'
/**
 * 프리티풀 채팅 탭 칩 [채팅 | 사내 채팅 | 스케줄](261208) — 사내 멤버에게만. 가벼운 조각만 둔다(사내 화면 코드는 OfficeTab 이 고를 때 받는다).
 */
import type { OfficeMe } from './useOfficeMe'

export type ChatSection = 'chat' | 'office' | 'schedule'

/** 주소 ?office= → 칸 */
export function sectionFromParam(v: string | null | undefined): ChatSection {
  return v === 'chat' ? 'office' : v === 'schedule' ? 'schedule' : 'chat'
}

/** 칸 → 주소(다른 쿼리는 지운다 — room·m·from 은 그 칸 안에서만 뜻이 있다) */
export function sectionHref(s: ChatSection): string {
  return s === 'office' ? '/chat?office=chat' : s === 'schedule' ? '/chat?office=schedule' : '/chat'
}

export function ChatSectionChips({ me, value, onChange, className = '' }: {
  me: OfficeMe
  value: ChatSection
  onChange: (s: ChatSection) => void
  className?: string
}) {
  const items: Array<{ key: ChatSection; label: string }> = [{ key: 'chat', label: '채팅' }]
  if (me.is_root || me.perms.chat) items.push({ key: 'office', label: '사내 채팅' })
  if (me.is_root || me.perms.calendar) items.push({ key: 'schedule', label: '스케줄' })
  if (items.length < 2) return null
  return (
    <div role="tablist" aria-label="채팅 종류" className={`flex items-center gap-2 overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden ${className}`}>
      {items.map((it) => (
        <button key={it.key} type="button" role="tab" aria-selected={value === it.key}
          className={`ft-chip shrink-0${value === it.key ? ' on' : ''}`} onClick={() => { if (value !== it.key) onChange(it.key) }}>
          {it.label}
        </button>
      ))}
    </div>
  )
}
