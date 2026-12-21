'use client'
/**
 * 프리티풀 채팅 탭 칩 [채팅 | 사내 채팅 | 스케줄 | 워크스페이스](261208 · 워크스페이스 261221) — 사내 멤버에게만. 가벼운 조각만 둔다(사내 화면 코드는 OfficeTab 이 고를 때 받는다).
 * 모양(261208 사장 견본 = 카톡 폴더 칩): 알약 · 고름=진한 바탕 흰 굵은 글자 · 안 고름=회색 바탕 · 안 읽음 수=주황빨강 알약(globals .ft-seg-*).
 */
import { useEffect, useSyncExternalStore } from 'react'
import { useChatStore } from '@/lib/store/chat.store'
import { officeCall } from '@/office/lib/office-chat/client'
import type { OfficeMe } from './useOfficeMe'

export type ChatSection = 'chat' | 'office' | 'schedule' | 'workspace'

/** 주소 ?office= → 칸 */
export function sectionFromParam(v: string | null | undefined): ChatSection {
  return v === 'chat' ? 'office' : v === 'schedule' ? 'schedule' : v === 'workspace' ? 'workspace' : 'chat'
}

/** 칸 → 주소(다른 쿼리는 지운다 — room·m·from 은 그 칸 안에서만 뜻이 있다) */
export function sectionHref(s: ChatSection): string {
  return s === 'office' ? '/chat?office=chat' : s === 'schedule' ? '/chat?office=schedule' : s === 'workspace' ? '/chat?office=workspace' : '/chat'
}

/* ── 사내 채팅 안 읽음 합계 — 칩이 PC·모바일 두 곳에 그려져도 부르는 건 한 번(모듈 하나가 돌린다) ── */
const OFFICE_POLL_MS = 45_000
let officeUnread = 0
let officeUid = ''
let officeTimer: ReturnType<typeof setInterval> | null = null
let officeInflight = false
let officeUsers = 0
const officeSubs = new Set<() => void>()

async function refreshOfficeUnread() {
  if (!officeUid || officeInflight || (typeof document !== 'undefined' && document.visibilityState === 'hidden')) return
  officeInflight = true
  const uid = officeUid
  try {
    const r = await officeCall<{ rooms?: Array<{ unread?: number }> }>(uid, 'rooms', {}, 10_000)
    if (uid !== officeUid || !r.data?.ok || !Array.isArray(r.data.rooms)) return
    const n = r.data.rooms.reduce((sum, x) => sum + Math.max(0, Number(x.unread) || 0), 0)
    if (n !== officeUnread) { officeUnread = n; officeSubs.forEach((f) => f()) }
  } finally { officeInflight = false }
}
const onOfficeVisible = () => { if (document.visibilityState === 'visible') void refreshOfficeUnread() }

function useOfficeUnread(uid: string, enabled: boolean): number {
  useEffect(() => {
    if (!enabled || !uid) return
    if (officeUid !== uid) { officeUid = uid; officeUnread = 0; officeSubs.forEach((f) => f()) }
    officeUsers += 1
    if (officeUsers === 1) {
      void refreshOfficeUnread()
      officeTimer = setInterval(() => { void refreshOfficeUnread() }, OFFICE_POLL_MS)
      document.addEventListener('visibilitychange', onOfficeVisible)
    }
    return () => {
      officeUsers -= 1
      if (officeUsers === 0) {
        if (officeTimer) clearInterval(officeTimer)
        officeTimer = null
        document.removeEventListener('visibilitychange', onOfficeVisible)
      }
    }
  }, [uid, enabled])
  return useSyncExternalStore(
    (f) => { officeSubs.add(f); return () => { officeSubs.delete(f) } },
    () => (enabled ? officeUnread : 0),
    () => 0,
  )
}

const badgeText = (n: number) => (n > 999 ? '999+' : String(n))

export function ChatSectionChips({ me, value, onChange, className = '' }: {
  me: OfficeMe
  value: ChatSection
  onChange: (s: ChatSection) => void
  className?: string
}) {
  const canChat = me.is_root || me.perms.chat
  const chatUnread = useChatStore((s) => s.rooms.reduce((sum, r) => sum + (r.unreadCount || 0), 0))
  const officeN = useOfficeUnread(me.id, !!canChat)

  const items: Array<{ key: ChatSection; label: string; badge?: number }> = [{ key: 'chat', label: '채팅', badge: chatUnread }]
  if (canChat) items.push({ key: 'office', label: '사내 채팅', badge: officeN })
  if (me.is_root || me.perms.calendar) items.push({ key: 'schedule', label: '캘린더' })
  // 워크스페이스(261221) = 이사 직함(exec_role)이 있거나 루트 — 구글 드라이브 업무 시트를 직함별로 보고 고친다
  if (me.is_root || me.exec_role) items.push({ key: 'workspace', label: '워크스페이스' })
  if (items.length < 2) return null
  return (
    <div role="tablist" aria-label="채팅 종류" className={`flex items-center gap-2 overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden ${className}`}>
      {items.map((it) => (
        <button key={it.key} type="button" role="tab" aria-selected={value === it.key}
          className={`ft-seg-chip shrink-0${value === it.key ? ' on' : ''}`} onClick={() => { if (value !== it.key) onChange(it.key) }}>
          {it.label}
          {!!it.badge && it.badge > 0 && (
            <span key={it.badge} className="ft-seg-badge" aria-label={`안 읽음 ${it.badge}개`}>{badgeText(it.badge)}</span>
          )}
        </button>
      ))}
    </div>
  )
}
