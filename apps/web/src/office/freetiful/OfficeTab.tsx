'use client'
/**
 * 프리티풀 채팅 탭 › 사내(261208 사장 "원라인처럼 네비게이션바 채팅에 칩 — 사내 채팅 · 스케줄 · 원라인솔루션 어드민 master 처럼 똑같이 · AI 로 구분까지").
 *  · 칩 [채팅 | 사내 채팅 | 스케줄] — 사내 멤버(office_me)에게만. 주소 ?office=chat|schedule 로 고른다(새로고침·푸시 딥링크 그대로).
 *  · 사내 화면 = 원라인 사내 채팅·캘린더 그대로(src/office/**) — 몸 밖 포털 칸(PageTransition 의 transform 밑이면 fixed 가 어긋난다)에
 *    위 칩 줄 + 화면. 아래 끝 = 하단 탭바 위(채팅방·시트는 원래대로 화면 전체 · role=dialog 라 iOS 네이티브 탭바도 숨는다).
 */
import { useEffect, useState } from 'react'
import { createPortal } from 'react-dom'
import { Toaster } from 'sonner'
import OfficeChatScreen from '@/office/components/employee/office-chat/OfficeChatScreen'
import OfficeCalendarScreen from '@/office/components/employee/office-chat/OfficeCalendarScreen'
import { OfficeGate } from '@/office/components/employee/office-chat/officeKit'
import { OfficeSessionProvider } from './OfficeSession'
import type { OfficeMe } from './useOfficeMe'
import { ChatSectionChips, type ChatSection } from './OfficeChips'

export type { ChatSection }

const SHELL_CSS = `
.ft-office-shell { position: fixed; left: 0; right: 0; top: 0; bottom: calc(58px + max(0.5rem, env(safe-area-inset-bottom, 0px))); z-index: 40;
  display: flex; flex-direction: column; background: #fff; }
/* 하단 탭바(58 + .pb-safe) 바로 위에서 끝난다 · 안드는 .pb-safe 와 같이 env 를 뺀다 */
html[data-platform="android"] .ft-office-shell { bottom: calc(58px + 0.5rem); }
.ft-office-shell .ft-office-chips { flex: none; padding: calc(8px + var(--ft-sat, 0px)) 16px 4px; background: #fff; }
.ft-office-shell .ft-office-body { position: relative; flex: 1; min-height: 0; }
@media (min-width: 1024px) {
  .ft-office-shell { top: var(--ft-office-top, 73px); bottom: 0; max-width: 1280px; margin: 0 auto; padding: 0 32px; background: #fff; }
  .ft-office-shell .ft-office-chips { padding: 16px 0 6px; }
}
`

/** 사내 칸(사내 채팅 · 스케줄) — 칩 줄 + 원라인 사내 화면 */
export function OfficeTabShell({ me, section, onSection }: { me: OfficeMe; section: Exclude<ChatSection, 'chat'>; onSection: (s: ChatSection) => void }) {
  const [mounted, setMounted] = useState(false)
  useEffect(() => { setMounted(true) }, [])
  // PC: 위 공통 헤더 아래에서 시작(헤더 높이는 그려진 값으로)
  useEffect(() => {
    if (!mounted) return
    const set = () => {
      const h = document.querySelector('header.sticky') as HTMLElement | null
      const b = h && h.offsetParent !== null ? Math.round(h.getBoundingClientRect().bottom) : 0
      document.documentElement.style.setProperty('--ft-office-top', `${Math.max(0, b)}px`)
    }
    set()
    window.addEventListener('resize', set)
    return () => window.removeEventListener('resize', set)
  }, [mounted])
  // 사내 칸이 떠 있는 동안 밑 페이지는 스크롤하지 않는다(뒤 목록이 같이 끌려 다니지 않게)
  useEffect(() => {
    const prev = document.documentElement.style.overflow
    document.documentElement.style.overflow = 'hidden'
    return () => { document.documentElement.style.overflow = prev }
  }, [])
  if (!mounted) return null
  return createPortal(
    <div className="ft-office-shell" data-office-shell={section} style={{ ['--oneline-native-nav-h' as string]: '0px' }}>
      <style>{SHELL_CSS}</style>
      <Toaster position="top-center" duration={2000} offset={{ top: 'calc(env(safe-area-inset-top, 0px) + 12px)' }} mobileOffset={{ top: 'calc(env(safe-area-inset-top, 0px) + 8px)' }} />
      <ChatSectionChips me={me} value={section} onChange={onSection} className="ft-office-chips" />
      <div className="ft-office-body">
        <OfficeSessionProvider me={me}>
          {section === 'office'
            ? <OfficeGate feature="chat">{(s) => <OfficeChatScreen session={s} listTitle="사내 채팅" />}</OfficeGate>
            : <OfficeGate feature="calendar">{(s) => <OfficeCalendarScreen session={s} />}</OfficeGate>}
        </OfficeSessionProvider>
      </div>
    </div>,
    document.body,
  )
}
