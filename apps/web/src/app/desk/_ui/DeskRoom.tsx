'use client'
/**
 * 방 하나(PC) — 방 창(/desk/room/<id>)과 넓은 화면의 오른쪽 칸(iframe · Mac 은 웹뷰)이 같은 화면을 쓴다. 방 안은 사내 톡방 부품(ChatRoom) 그대로.
 * PC 라서 여기서 더하는 것: 끌어 놓기·붙여넣기로 보내기 · Esc 로 하나씩 닫고 마지막엔 방 닫기 · ⌘/Ctrl+F 대화 검색 · 고른 글자 복사 ·
 *   오른쪽 클릭 메뉴를 마우스 자리에 · 아무 데서나 치면 입력칸으로 · 쓰다 만 글 보관.
 * 방을 바꿀 땐 화면을 새로 열지 않고 'room' 신호로 그 자리에서 바꾼다(빠르다).
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import { hasStaffPerm } from '@/office/lib/platform/staff-perms'
import { useStaffPerms } from '@/office/lib/platform/use-staff-perms'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { roomView } from '@/office/lib/office-chat/room-logic'
import type { OfficeRoomSummary } from '@/office/lib/office-chat/contract'
import ChatRoom, { type ChatRoomDesk, type ChatRoomDeskApi } from '@/office/components/employee/office-chat/chat/ChatRoom'
import { ChatStyles, TossIcon, useChatTheme } from '@/office/components/employee/office-chat/chat/chatKit'
import { useEmployeeUiStore } from '@/office/stores/employeeUiStore'
import { DESK_READ_EVENT, deskTop } from '@/lib/desk/env'
import { toast } from 'sonner'
import { inProgram, onCmd, ROOM_ID, tellHost } from '../bridge'
import { readDraft, saveDraft } from './drafts'
import DropSend from './DropSend'
import { useDeskRooms } from './useDeskRooms'

type Open = { id: string; jump: { id: string; at: string } | null; n: number }

export default function DeskRoom({ session, first }: { session: EmployeeSession; first: string }) {
  const uid = session.employee_id
  const meName = session.nickname ?? ''
  const { cls } = useChatTheme()
  const canInvite = hasStaffPerm(useStaffPerms(session), 'manage_staff')
  const store = useDeskRooms(uid, meName, { main: false })
  const { rooms, members, dm, refresh, noteRead } = store
  const [open, setOpen] = useState<Open | null>(() => (ROOM_ID.test(first) ? { id: first, jump: null, n: 0 } : null))
  const openRef = useRef(open)
  openRef.current = open
  const [framed] = useState(() => deskTop() !== window)
  /** 목록 옆 칸(iframe · Mac 은 주소에 ?pane=1 을 붙여 연 웹뷰) — 방 창과 달리 그 자리에서 방이 바뀐다 */
  const [pane] = useState(() => framed || new URLSearchParams(window.location.search).get('pane') === '1')
  const [nativeHead] = useState(() => inProgram() && deskTop().__ftDesk?.os === 'mac')
  const [pinned, setPinned] = useState(false)
  const api = useRef<ChatRoomDeskApi | null>(null)
  const mouse = useRef<{ x: number; y: number } | null>(null)
  const roomsRef = useRef<OfficeRoomSummary[] | null>(rooms)
  roomsRef.current = rooms

  const show = useCallback((id: string | null, jump: Open['jump'] = null) => {
    const cur = openRef.current
    if (!id) {
      if (cur) { setOpen(null); tellHost({ type: 'title', id: null, title: '', sub: '' }) }
    } else if (cur?.id === id && !jump) {
      window.setTimeout(() => api.current?.focus(), 30)
      return
    } else setOpen({ id, jump, n: (cur?.n ?? 0) + 1 })
    // 새로 고쳐도 같은 방이게 주소만 맞춘다(화면은 그대로)
    try { window.history.replaceState(window.history.state, '', `/desk/room/${id ?? 'none'}${window.location.search}`) } catch { /* 주소만 못 바꿈 */ }
  }, [])

  // 부모·프로그램이 보낸 말
  useEffect(() => onCmd((c) => {
    if (c.type === 'room') {
      if (!ROOM_ID.test(c.id)) { show(null); return }
      if (c.message && ROOM_ID.test(c.message)) {
        void officeCall<{ room_id: string; at: string }>(uid, 'locate', { id: c.message }).then((r) => {
          show(c.id, r.data?.ok && r.data.room_id === c.id ? { id: c.message!, at: r.data.at } : null)
        })
      } else show(c.id)
    } else if (c.type === 'pinned') setPinned(c.value)
    else if (c.type === 'cmd') {
      if (c.name === 'search') api.current?.search()
      else if (c.name === 'drawer') api.current?.drawer()
      else if (c.name === 'compose') api.current?.focus()
      else if (c.name === 'close') back()
    }
  }), [show, uid])

  // 오른쪽 칸(iframe)이면 부모에게 다 떴다고 알린다 — 부모가 지금 방을 보내 준다
  useEffect(() => { if (framed) tellHost({ type: 'ready', page: 'room', signedIn: true }) }, [framed])

  // 읽음 → 목록 숫자·떠 있는 알림 지우기
  useEffect(() => {
    const read = (e: Event) => {
      const id = (e as CustomEvent<{ roomId: string }>).detail?.roomId
      if (!id) return
      noteRead(id)
      tellHost({ type: 'read', roomId: id })
    }
    window.addEventListener(DESK_READ_EVENT, read)
    return () => window.removeEventListener(DESK_READ_EVENT, read)
  }, [noteRead])

  // 키보드 · 마우스
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (e.isComposing || e.keyCode === 229) return
      const mod = e.metaKey || e.ctrlKey
      if (e.key === 'Escape') { if (!e.defaultPrevented) { e.preventDefault(); back() } return }
      if (mod && !e.altKey && !e.shiftKey && e.key.toLowerCase() === 'f') { e.preventDefault(); api.current?.search(); return }
      if (mod && !e.altKey && !e.shiftKey && e.key.toLowerCase() === 'k' && !inProgram()) { e.preventDefault(); tellHost({ type: 'find' }); return }
      // 아무 데서나 치기 시작하면 입력칸으로(⌘/Ctrl+V 도 — 붙여넣기가 입력칸에 들어가게)
      const typing = !mod && !e.altKey && e.key.length === 1
      const paste = mod && e.key.toLowerCase() === 'v'
      if ((typing || paste) && nothingFocused() && !overlayOpen()) api.current?.focus()
    }
    const down = (e: MouseEvent) => { mouse.current = { x: e.clientX, y: e.clientY } }
    // 고른 글자가 있으면 오른쪽 클릭 = 시스템 메뉴(복사) — 말풍선 메뉴를 안 띄운다
    const ctx = (e: MouseEvent) => {
      mouse.current = { x: e.clientX, y: e.clientY }
      const sel = window.getSelection()
      if (sel && !sel.isCollapsed && sel.toString().trim() && e.target instanceof Node && sel.containsNode(e.target, true)) e.stopPropagation()
    }
    // 대화 빈 곳을 누르면 입력칸에 커서(글자를 고르는 중이면 그대로)
    const up = (e: MouseEvent) => {
      const t = e.target as HTMLElement | null
      if (e.button !== 0 || !t?.closest('[data-desk-log]') || t.closest('button, a, input, textarea, video, [role="menu"]')) return
      const sel = window.getSelection()
      if (sel && !sel.isCollapsed) return
      window.setTimeout(() => { if (nothingFocused() && !overlayOpen()) api.current?.focus() }, 0)
    }
    window.addEventListener('keydown', key)
    window.addEventListener('mousedown', down, true)
    window.addEventListener('contextmenu', ctx, true)
    window.addEventListener('mouseup', up)
    return () => {
      window.removeEventListener('keydown', key)
      window.removeEventListener('mousedown', down, true)
      window.removeEventListener('contextmenu', ctx, true)
      window.removeEventListener('mouseup', up)
    }
  }, [])

  // 방이 열리면 입력칸에 커서(그려진 뒤 한 번)
  const openKey = open ? `${open.id}:${open.n}` : null
  useEffect(() => {
    if (!openKey) return
    const t = window.setTimeout(() => { if (nothingFocused()) api.current?.focus() }, 120)
    return () => window.clearTimeout(t)
  }, [openKey])

  const openRoom = useCallback((id: string) => {
    const r = roomsRef.current?.find((x) => x.id === id)
    const name = r ? (r.is_dm ? roomView(r, { meId: uid, meName }).title : r.name) : ''
    // 오른쪽 칸 = 그 자리에서 바꾼다 · 방 창 = 새 창(프로그램) · 브라우저 방 창 = 그 자리에서
    if (framed || inProgram()) tellHost({ type: 'openRoom', id, name, mode: pane ? 'pane' : 'window' })
    else show(id)
  }, [framed, pane, show, uid, meName])
  const createRoom = useCallback(async (name: string): Promise<string | null> => {
    const r = await officeCall<{ room_id: string }>(uid, 'room_create', { name })
    if (!r.data?.ok) { toast(r.data?.error ?? '방을 만들지 못했어요'); return null }
    refresh()
    return r.data.room_id
  }, [uid, refresh])
  const openDm = useCallback(async (memberId: string): Promise<string | null> => {
    const r = await officeCall<{ room_id: string }>(uid, 'dm_open', { member_id: memberId })
    if (!r.data?.ok || !r.data.room_id) { toast(r.status === 0 ? '연결이 불안정해요 — 잠시 뒤 다시 해 주세요' : r.data?.error ?? '1:1 채팅방을 열지 못했어요'); return null }
    refresh()
    return r.data.room_id
  }, [uid, refresh])

  const id = open?.id ?? null
  const onTitle = useCallback((title: string, count: number) => {
    if (!id) return
    document.title = title
    tellHost({ type: 'title', id, title, sub: count > 0 ? `${count}명` : '' })
  }, [id])
  const onDraft = useCallback((t: string) => { if (id) saveDraft(uid, id, t) }, [uid, id])
  const desk = useMemo<ChatRoomDesk | null>(() => id ? {
    nativeHead,
    head: (x) => <Head {...x} pane={pane} pinned={pinned} onPin={() => tellHost({ type: 'pin' })} onWindow={() => tellHost({ type: 'openRoom', id, name: x.title, mode: 'window' })} />,
    onTitle, api, draft: readDraft(uid, id), onDraft, menuAt: () => mouse.current,
  } : null, [id, nativeHead, pane, pinned, onTitle, onDraft, uid])

  if (!open || !desk) return <EmptyPane cls={cls} bare={pane} />
  return (
    <>
      <ChatRoom key={openKey} session={session} roomId={open.id} initial={rooms?.find((r) => r.id === open.id) ?? null} jump={open.jump} otherUnread={0} canInvite={canInvite}
        onClose={() => { show(null); tellHost({ type: 'close' }); if (!framed && !inProgram()) window.close() }}
        onOpenRoom={openRoom} onRoomsChanged={refresh} onCreateRoom={createRoom} dm={dm} onOpenDm={openDm} directory={members} rooms={rooms} desk={desk} />
      <DropSend api={api} />
    </>
  )
}

function nothingFocused(): boolean {
  const a = document.activeElement
  return !a || a === document.body || (a instanceof HTMLButtonElement && !a.closest('[role="menu"], [aria-modal="true"]'))
}
/** 시트·메뉴·사진 보기가 떠 있나 — 방(뒤로 스택 1) 위에 더 있으면 그렇다 */
function overlayOpen(): boolean {
  return useEmployeeUiStore.getState().backHandlers.length > 1 || !!document.querySelector('.desk-dialog, .desk-menu, [role="menu"]')
}
/** Esc — 맨 위 것부터 하나씩(메뉴 → 시트 → 검색 → 방) */
function back(): void {
  const hs = useEmployeeUiStore.getState().backHandlers
  hs[hs.length - 1]?.()
}

function EmptyPane({ cls, bare }: { cls: string; bare: boolean }) {
  return (
    <div className={`${cls} desk-empty`}>
      <ChatStyles />
      <div className="desk-rise">
        <span className="ic"><TossIcon name="chat" size={30} /></span>
        <div className="t">{bare ? '왼쪽에서 톡방을 골라 주세요' : '톡방을 닫았어요'}</div>
        <div className="d">{bare ? '두 번 누르면 새 창으로 열려요' : '이 창은 닫아도 돼요'}</div>
      </div>
    </div>
  )
}

function Head({ title, count, onSearch, onDrawer, pane, pinned, onPin, onWindow }: {
  title: string; count: number; onSearch: () => void; onDrawer: () => void; pane: boolean; pinned: boolean; onPin: () => void; onWindow: () => void
}) {
  return (
    <div className="desk-room-head">
      <div className="name"><span className="t">{title}</span>{count > 0 && <span className="n">{count}</span>}</div>
      {!pane && inProgram() && (
        <button type="button" className={`desk-ibtn${pinned ? ' on' : ''}`} aria-pressed={pinned} aria-label="늘 위에 두기" title={pinned ? '늘 위에 두기 끄기' : '늘 위에 두기'} onClick={onPin}><TossIcon name="pushPin" size={19} /></button>
      )}
      {pane && <button type="button" className="desk-ibtn" aria-label="새 창으로 열기" title="새 창으로 열기" onClick={onWindow}><NewWindowIcon /></button>}
      <button type="button" className="desk-ibtn" aria-label="대화 검색" title="대화 검색" onClick={onSearch}><TossIcon name="search" size={20} /></button>
      <button type="button" className="desk-ibtn" aria-label="채팅방 서랍" title="채팅방 서랍" onClick={onDrawer}><TossIcon name="menu" size={20} /></button>
    </div>
  )
}

function NewWindowIcon() {
  return (
    <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d="M13.5 4H20v6.5M20 4l-8.5 8.5M10 5.5H7A2.5 2.5 0 0 0 4.5 8v9A2.5 2.5 0 0 0 7 19.5h9a2.5 2.5 0 0 0 2.5-2.5v-3" />
    </svg>
  )
}
