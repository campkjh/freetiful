'use client'
/**
 * 프리티풀 채팅 탭 › 사내(261208 사장 "원라인처럼 네비게이션바 채팅에 칩 — 사내 채팅 · 스케줄 · 원라인솔루션 어드민 master 처럼 똑같이 · AI 로 구분까지").
 *  · 칩 [채팅 | 사내 채팅 | 스케줄 | 워크스페이스] — 사내 멤버(office_me)에게만. 주소 ?office=chat|schedule|workspace 로 고른다(새로고침·푸시 딥링크 그대로).
 *  · 칩을 고르면 채팅 탭 **내용이 바뀐다**(원래 채팅 목록 위에 덮는 것 아님 — 사장 '덧붙여 되는 것 같다' 261208): 채팅 페이지가 이 칸만 그린다.
 *    폰 = 칩 줄 + 원라인 사내 화면(높이 = 화면 − 하단 탭바) · PC = 공통 헤더 아래 둥근 흰 칸(채팅 2단 카드와 같은 자리·높이).
 *  · 채팅방·시트는 원라인 그대로 몸 밖 포털(화면 전체 · role=dialog 라 iOS 네이티브 탭바도 숨는다).
 */
import { useEffect } from 'react'
import { Toaster } from 'sonner'
import OfficeChatScreen from '@/office/components/employee/office-chat/OfficeChatScreen'
import OfficeCalendarScreen from '@/office/components/employee/office-chat/OfficeCalendarScreen'
import WorkspaceScreen from '@/office/components/employee/workspace/WorkspaceScreen'
import { OfficeGate } from '@/office/components/employee/office-chat/officeKit'
import { OfficeSessionProvider } from './OfficeSession'
import type { OfficeMe } from './useOfficeMe'
import { ChatSectionChips, type ChatSection } from './OfficeChips'

export type { ChatSection }

const VIEW_CSS = `
@keyframes ftOfficeIn { from { opacity: 0; } to { opacity: 1; } }
.ft-office-view { display: flex; flex-direction: column; background: #fff;
  height: calc(100dvh - 58px - max(0.5rem, env(safe-area-inset-bottom, 0px))); }
/* 하단 탭바(58 + .pb-safe) 바로 위에서 끝난다 · 안드는 .pb-safe 와 같이 env 를 뺀다 */
html[data-platform="android"] .ft-office-view { height: calc(100dvh - 58px - 0.5rem); }
/* iOS 앱 — 스케줄 날 시트가 올라와 탭바가 내려간 동안은 화면 끝까지(OfficeCalendarScreen navTuck · 261221) */
html[data-ios-app="1"][data-ft-nav-tuck="1"] .ft-office-view { height: 100dvh; }
.ft-office-view .ft-office-chips { flex: none; padding: calc(8px + var(--ft-sat, 0px)) 16px 4px; background: #fff; }
.ft-office-view .ft-office-body { position: relative; flex: 1; min-height: 0; animation: ftOfficeIn .24s ease both; }
@media (min-width: 1024px) {
  .ft-office-view { height: calc(100vh - 140px); margin: 20px 0; border-radius: 24px; overflow: hidden; }
  .ft-office-view .ft-office-chips { padding: 20px 20px 6px; }
}
@media (prefers-reduced-motion: reduce) { .ft-office-view .ft-office-body { animation: none; } }
`

/** 사내 칸(사내 채팅 · 스케줄) — 채팅 페이지가 원래 목록 대신 이것만 그린다 */
export function OfficeTabView({ me, section, onSection }: { me: OfficeMe; section: Exclude<ChatSection, 'chat'>; onSection: (s: ChatSection) => void }) {
  // 사내 칸 = 한 화면(밑 페이지가 같이 끌려 스크롤되지 않게 — 목록·달력은 자기 칸 안에서 스크롤)
  useEffect(() => {
    const el = document.documentElement
    const prev = el.style.overflow
    el.style.overflow = 'hidden'
    window.scrollTo(0, 0)
    return () => { el.style.overflow = prev }
  }, [])
  return (
    <div className="ft-office-view" data-office-view={section} style={{ ['--oneline-native-nav-h' as string]: '0px' }}>
      <style>{VIEW_CSS}</style>
      {/* iOS 앱 제자리 네이티브 유리 = 루트 layout 의 NativeInlineGlassMount(261219 — 앱 전체) */}
      <Toaster position="top-center" duration={2000} offset={{ top: 'calc(env(safe-area-inset-top, 0px) + 12px)' }} mobileOffset={{ top: 'calc(env(safe-area-inset-top, 0px) + 8px)' }} />
      <ChatSectionChips me={me} value={section} onChange={onSection} className="ft-office-chips" />
      <div key={section} className="ft-office-body">
        <OfficeSessionProvider me={me}>
          {section === 'office'
            ? <OfficeGate feature="chat">{(s) => <OfficeChatScreen session={s} listTitle="사내 채팅" />}</OfficeGate>
            : section === 'workspace'
              ? <OfficeGate feature="chat">{(s) => <WorkspaceScreen session={s} />}</OfficeGate>
              : <OfficeGate feature="calendar">{(s) => <OfficeCalendarScreen session={s} />}</OfficeGate>}
        </OfficeSessionProvider>
      </div>
    </div>
  )
}
