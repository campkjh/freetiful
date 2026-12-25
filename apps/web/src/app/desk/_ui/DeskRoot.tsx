'use client'
/**
 * /desk 화면 공통 뼈대(PC 프로그램 전용) — 로그인 문 · 사내 멤버 확인 · 프로그램과 상태 맞추기 · 사내 화면끼리 이동.
 * 화면은 원라인에서 옮긴 사내 부품을 그대로 쓴다. PC 답게 바꾸는 것(마우스 오버·글자 고르기·스크롤바·가운데 창)은 desk.css 가
 * html[data-desk] 일 때만 한다 — 폰·앱·보통 웹 화면은 그대로다.
 */
import { useEffect, useState, type ReactNode } from 'react'
import { usePathname, useRouter } from 'next/navigation'
import { toast, Toaster } from 'sonner'
import { useAuthStore } from '@/lib/store/auth.store'
import { forgetSavedAccount } from '@/lib/store/accounts.store'
import { authApi } from '@/lib/api/auth.api'
import { isAdminUser } from '@/lib/admin-access'
import { DESK_GO_EVENT, deskActive, deskPathOf, deskTop, goOffice } from '@/lib/desk/env'
import { officeCall } from '@/office/lib/office-chat/client'
import { installDeskSession } from '@/lib/desk/session'
import { OfficeGate } from '@/office/components/employee/office-chat/officeKit'
import { OfficeSessionProvider } from '@/office/freetiful/OfficeSession'
import { refreshOfficeMe, useOfficeMe, type OfficeMe } from '@/office/freetiful/useOfficeMe'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { useEmployeeUiStore } from '@/office/stores/employeeUiStore'
import { inProgram, onCmd, post, ROOM_ID, sendCmd, tellHost, type DeskSection } from '../bridge'
import DeskLogin from './DeskLogin'
import { clearDrafts } from './drafts'
import WebRail from './WebRail'

export type DeskPage = DeskSection | 'room'

/** 로그아웃 — 웹 마이페이지 로그아웃과 같은 일(화면만 /main 으로 안 보낸다) */
export function signOutDesk() {
  const { user, refreshToken } = useAuthStore.getState()
  forgetSavedAccount(user?.id)
  clearDrafts()
  useAuthStore.getState().logout()
  if (refreshToken) authApi.logout(refreshToken).catch(() => {})
}

export default function DeskRoot({ page, children }: { page: DeskPage; children: (s: EmployeeSession, me: OfficeMe) => ReactNode }) {
  const router = useRouter()
  const user = useAuthStore((s) => s.user)
  const hydrated = useAuthStore((s) => s.hasHydrated)
  const me = useOfficeMe()
  // 프로그램인지·iframe 인지는 브라우저에서만 안다 — 첫 그림(서버)은 빈 바탕
  const [env, setEnv] = useState<{ program: boolean; framed: boolean } | null>(null)

  useEffect(() => {
    installDeskSession()
    const framed = deskTop() !== window
    const program = inProgram()
    setEnv({ program, framed })
    const el = document.documentElement
    el.dataset.desk = '1'
    el.dataset.deskPage = page
    if (program) el.dataset.deskOs = deskTop().__ftDesk?.os ?? ''
    if (framed) el.dataset.deskFramed = '1'
    return () => { delete el.dataset.desk; delete el.dataset.deskPage; delete el.dataset.deskOs; delete el.dataset.deskFramed }
  }, [page])

  // 프로그램 없이 브라우저로 열었을 때 — 창이 앞에 있는지 스스로 알린다(읽음 처리)
  useEffect(() => {
    if (!env || env.program || env.framed) return
    let last = deskActive()
    const check = () => window.setTimeout(() => {
      const now = deskActive()
      if (now === last) return
      last = now
      sendCmd(window, { type: 'active', value: now })
    }, 60)
    window.addEventListener('focus', check)
    window.addEventListener('blur', check)
    return () => { window.removeEventListener('focus', check); window.removeEventListener('blur', check) }
  }, [env])

  // 사내 화면끼리 이동(채팅 + 시트의 '일정' · 말풍선 [바로가기] · 캘린더의 시트 일정 · [원문] …)
  const uid = me?.id ?? null
  useEffect(() => {
    const go = async (e: Event) => {
      const to = (e as CustomEvent<{ section: DeskSection; query: string; href: string }>).detail
      if (!to) return
      let query = to.query
      // [원문] 은 글 번호만 안다 — 어느 방 글인지 먼저 찾는다
      const q = new URLSearchParams(query)
      const msg = q.get('m')
      if (to.section === 'talk' && msg && !q.get('room') && uid && ROOM_ID.test(msg)) {
        const r = await officeCall<{ room_id: string }>(uid, 'locate', { id: msg })
        if (!r.data?.ok) { toast(r.data?.error ?? '글을 찾지 못했어요'); return }
        q.set('room', r.data.room_id)
        query = q.toString()
      }
      if (deskTop() !== window || inProgram()) tellHost({ type: 'section', section: to.section, query })
      else if (to.section === 'talk' && page === 'talk') sendCmd(window, { type: 'room', id: q.get('room') ?? '', message: msg })
      else router.push(`${to.section === 'talk' ? '/desk' : `/desk/${to.section}`}${query ? `?${query}` : ''}`)
    }
    // 사내 부품 안의 보통 링크(/chat?office=…)도 폰 화면으로 새지 않게 같은 길로
    const link = (e: MouseEvent) => {
      if (e.button !== 0 || e.defaultPrevented) return
      const a = (e.target as Element | null)?.closest?.('a[href]') as HTMLAnchorElement | null
      if (!a || a.origin !== window.location.origin) return
      const path = a.pathname + a.search
      if (!deskPathOf(path)) return
      e.preventDefault()
      goOffice(path, () => {})
    }
    window.addEventListener(DESK_GO_EVENT, go)
    document.addEventListener('click', link, true)
    return () => { window.removeEventListener(DESK_GO_EVENT, go); document.removeEventListener('click', link, true) }
  }, [router, uid, page])

  // 파일을 엉뚱한 곳에 놓아도 창이 그 파일로 넘어가지 않게(방 안은 DropSend 가 받아 보낸다)
  useEffect(() => {
    const files = (e: DragEvent) => !!e.dataTransfer && Array.from(e.dataTransfer.types).includes('Files') && !(e.target as Element | null)?.closest?.('input[type="file"]')
    const move = (e: DragEvent) => { if (!files(e) || e.defaultPrevented) return; e.preventDefault(); if (e.dataTransfer) e.dataTransfer.dropEffect = 'none' }
    const drop = (e: DragEvent) => { if (files(e)) e.preventDefault() }
    window.addEventListener('dragover', move)
    window.addEventListener('drop', drop)
    return () => { window.removeEventListener('dragover', move); window.removeEventListener('drop', drop) }
  }, [])

  useEffect(() => onCmd((c) => { if (c.type === 'cmd' && c.name === 'logout') signOutDesk() }), [])

  // 초점 테두리는 Tab 으로 다니는 사람에게만(desk.css)
  useEffect(() => {
    const el = document.documentElement
    const key = (e: KeyboardEvent) => { if (e.key === 'Tab') el.dataset.deskTab = '1' }
    const point = () => { delete el.dataset.deskTab }
    window.addEventListener('keydown', key, true)
    window.addEventListener('pointerdown', point, true)
    return () => { window.removeEventListener('keydown', key, true); window.removeEventListener('pointerdown', point, true); point() }
  }, [])

  // 프로그램에 지금 상태를 알린다(메뉴에 보일 것 · 로그인 여부)
  const signedIn = hydrated && !!user && !!me
  useEffect(() => {
    if (!env?.program || env.framed || !hydrated) return
    if (user && me === undefined) return // 아직 확인 중
    post({ type: 'ready', page: signedIn ? page : 'login', signedIn })
    if (signedIn && me) {
      post({
        type: 'perms', name: me.nickname || me.login_id,
        talk: me.is_root || me.perms.chat, calendar: me.is_root || me.perms.calendar, workspace: me.is_root || !!me.exec_role,
        admin: isAdminUser(user) || hasAdminKey(),
      })
    } else post({ type: 'unread', count: 0 })
  }, [env, hydrated, user, me, signedIn, page])

  // 사내 멤버 확인이 처음부터 실패했으면(켜자마자 인터넷이 없었음) 될 때까지 다시
  useEffect(() => {
    if (!user || me !== undefined) return
    const t = window.setInterval(() => refreshOfficeMe(user.id), 4000)
    return () => window.clearInterval(t)
  }, [user, me])

  useStaleReload()

  if (!env || !hydrated) return <div className="desk-app" />
  // 방 칸·방 창은 로그인 폼을 띄우지 않는다 — 로그인은 목록 창 한 곳에서
  const side = page === 'room' && (env.framed || env.program)
  if (!user) return <div className="desk-app">{!side && <DeskLogin />}</div>
  if (me === undefined) return <div className="desk-app"><div className="desk-wait"><span className="desk-spin" aria-label="불러오는 중" /></div></div>
  if (me === null) return <div className="desk-app">{!side && <NotMember name={user.name} />}</div>
  const feature = page === 'calendar' ? 'calendar' : 'chat'
  return (
    <div className="desk-app" style={{ ['--oneline-native-nav-h' as string]: '0px' }}>
      <Toaster position="top-center" duration={2000} offset={{ top: 18 }} />
      {!env.program && !env.framed && page !== 'room' && <WebRail me={me} page={page} admin={isAdminUser(user) || hasAdminKey()} />}
      <div className="desk-body">
        <OfficeSessionProvider me={me}>
          <OfficeGate feature={feature}>{(s) => children(s, me)}</OfficeGate>
        </OfficeSessionProvider>
      </div>
    </div>
  )
}

function hasAdminKey(): boolean {
  try { return !!window.localStorage.getItem('admin-key') } catch { return false }
}

function NotMember({ name }: { name: string }) {
  return (
    <div className="desk-wait desk-rise">
      <div className="desk-card">
        <div className="desk-card-title">사내 계정만 쓸 수 있어요</div>
        <div className="desk-card-desc">{name ? `${name} 계정은 사내 명단에 없어요.` : '이 계정은 사내 명단에 없어요.'} 사내에서 쓰는 계정으로 다시 로그인해 주세요.</div>
        <button type="button" className="desk-btn" onClick={signOutDesk}>다른 계정으로 로그인</button>
      </div>
    </div>
  )
}

/** 웹이 새로 배포되면 — 쓰는 중이 아닐 때 조용히 다시 읽는다(쓰던 글·열어 둔 창이 있으면 미룬다) */
function useStaleReload() {
  const path = usePathname()
  useEffect(() => {
    let stale = false
    const busy = () => {
      if (deskActive()) return true
      if (useEmployeeUiStore.getState().backHandlers.length > 1) return true
      return Array.from(document.querySelectorAll<HTMLInputElement | HTMLTextAreaElement>('textarea, input:not([type=file]):not([type=checkbox])')).some((x) => x.value.trim() !== '')
    }
    const mark = () => { stale = true }
    const t = window.setInterval(() => { if (stale && !busy()) window.location.reload() }, 15_000)
    window.addEventListener('ftdesk:stale', mark)
    return () => { window.clearInterval(t); window.removeEventListener('ftdesk:stale', mark) }
  }, [path])
}
