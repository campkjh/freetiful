'use client'
/**
 * PC 톡방 목록(카카오톡 PC 왼쪽 목록) — 한 번 누르면 오른쪽 칸에, 두 번 누르면 새 창으로. 오른쪽 클릭 = 메뉴 · ↑↓ 로 옮기고 Enter 로 연다.
 * 방 사진·미리보기 글·시각·새 채팅 시트는 폰 목록(ChatList)과 같은 부품을 쓴다. 새 글 찾기(알림)·뱃지 숫자도 이 화면이 맡는다 —
 * 프로그램은 이 화면을 창이 닫혀 있어도 살려 둔다.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import type { OfficeRoomSummary } from '@/office/lib/office-chat/contract'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { listTime, roomView } from '@/office/lib/office-chat/room-logic'
import { Empty, ListSkeleton, NewChatSheet, previewOf } from '@/office/components/employee/office-chat/chat/ChatList'
import { ChatStyles, RoomCollage, TossIcon, useChatTheme, useKToast } from '@/office/components/employee/office-chat/chat/chatKit'
import { deskActive } from '@/lib/desk/env'
import { onCmd, post } from '../bridge'
import DeskDialog from './DeskDialog'
import DeskMenu, { type DeskMenuItem } from './DeskMenu'
import { unreadTotal, type FreshRoom } from './rooms-diff'
import { useDeskRooms } from './useDeskRooms'

export type OpenHow = 'pane' | 'window'

export default function DeskList({ session, selected, head, onOpen }: {
  session: EmployeeSession
  /** 오른쪽 칸에 떠 있는 방 */
  selected: string | null
  /** 웹이 머리(제목·찾기·새 채팅)를 그리나 — Mac 프로그램은 창 툴바가 그린다 */
  head: boolean
  onOpen: (id: string, name: string, how: OpenHow) => void
}) {
  const uid = session.employee_id
  const meName = session.nickname ?? ''
  const { cls } = useChatTheme()
  const [toastNode, toast] = useKToast()
  const roomsRef = useRef<OfficeRoomSummary[]>([])
  const selRef = useRef(selected)
  selRef.current = selected

  const onFresh = useCallback((list: FreshRoom[]) => {
    for (const f of list) {
      const name = nameOf(f.room, uid, meName)
      post({ type: 'message', roomId: f.room.id, room: name, sender: f.room.last?.sender_name || name, body: previewOf(f.room).slice(0, 300), count: f.count, mention: f.mention })
    }
  }, [uid, meName])
  const store = useDeskRooms(uid, meName, { main: true, onFresh })
  const { rooms, members, v2, dm, notReady, offline, refresh, noteRead, prefs } = store

  const [q, setQ] = useState('')
  const [cursor, setCursor] = useState<string | null>(null)
  const [menu, setMenu] = useState<{ x: number; y: number; r: OfficeRoomSummary } | null>(null)
  const [creating, setCreating] = useState(false)
  const [leaving, setLeaving] = useState<OfficeRoomSummary | null>(null)
  const findRef = useRef<HTMLInputElement | null>(null)
  const listRef = useRef<HTMLDivElement | null>(null)

  const others = useMemo(() => members.filter((m) => m.id !== uid), [members, uid])
  const list = useMemo(() => {
    const t = q.trim().toLowerCase()
    return (rooms ?? []).filter((r) => !t || r.name.toLowerCase().includes(t) || (r.last?.body ?? '').toLowerCase().includes(t)
      || (!!r.is_dm && !!r.dm_peer && ((r.dm_peer.name ?? '').toLowerCase().includes(t) || (r.dm_peer.login ?? '').toLowerCase().includes(t))))
  }, [rooms, q])
  roomsRef.current = list

  // 뱃지 — 보고 있는 방은 곧 읽음이라 0 으로 친다
  const total = unreadTotal(rooms, selected && deskActive() ? selected : null)
  useEffect(() => { if (rooms) post({ type: 'unread', count: total }) }, [rooms, total])

  const openRow = useCallback((r: OfficeRoomSummary, how: OpenHow) => {
    setCursor(r.id)
    noteRead(r.id)
    onOpen(r.id, nameOf(r, uid, meName), how)
  }, [noteRead, onOpen, uid, meName])

  const step = useCallback((d: 1 | -1) => {
    const rows = roomsRef.current
    if (!rows.length) return
    setCursor((c) => {
      const at = rows.findIndex((r) => r.id === (c ?? selRef.current))
      const next = rows[at < 0 ? (d > 0 ? 0 : rows.length - 1) : Math.max(0, Math.min(rows.length - 1, at + d))]
      window.requestAnimationFrame(() => listRef.current?.querySelector(`[data-room="${CSS.escape(next.id)}"]`)?.scrollIntoView({ block: 'nearest' }))
      return next.id
    })
  }, [])
  const enter = useCallback(() => {
    const r = roomsRef.current.find((x) => x.id === cursor) ?? roomsRef.current[0]
    if (r) openRow(r, 'pane')
  }, [cursor, openRow])

  // 프로그램 메뉴·툴바·단축키
  useEffect(() => onCmd((c) => {
    if (c.type === 'filter') { setQ(c.q.slice(0, 60)); setCursor(null); return }
    if (c.type !== 'cmd') return
    if (c.name === 'find') { findRef.current?.focus(); findRef.current?.select() }
    else if (c.name === 'new') setCreating(true)
    else if (c.name === 'down') step(1)
    else if (c.name === 'up') step(-1)
    else if (c.name === 'compose') enter()
  }), [step, enter])

  const createRoom = async (name: string): Promise<string | null> => {
    const r = await officeCall<{ room_id: string }>(uid, 'room_create', { name })
    if (!r.data?.ok) { toast(r.data?.error ?? '방을 만들지 못했어요'); return null }
    refresh()
    return r.data.room_id
  }
  const openDm = async (memberId: string): Promise<string | null> => {
    const r = await officeCall<{ room_id: string }>(uid, 'dm_open', { member_id: memberId })
    if (!r.data?.ok || !r.data.room_id) { toast(r.status === 0 ? '연결이 불안정해요 — 잠시 뒤 다시 해 주세요' : r.data?.error ?? '1:1 채팅방을 열지 못했어요'); return null }
    refresh()
    return r.data.room_id
  }

  const menuItems = (r: OfficeRoomSummary): DeskMenuItem[] => [
    { key: 'open', label: '채팅방 열기', run: () => openRow(r, 'pane') },
    { key: 'window', label: '새 창으로 열기', hint: '두 번 누르기', run: () => openRow(r, 'window') },
    ...(v2 ? [
      { key: 'fav', label: r.favorite ? '즐겨찾기 해제' : '즐겨찾기 추가', line: true, run: () => prefs(r.id, { favorite: !r.favorite }) },
      { key: 'mute', label: r.muted ? '채팅방 알림 켜기' : '채팅방 알림 끄기', run: () => prefs(r.id, { muted: !r.muted }) },
    ] : []),
    ...(r.unread > 0 ? [{ key: 'read', label: '읽음으로 표시', run: () => { noteRead(r.id); void officeCall(uid, 'read', { room_id: r.id }).then(refresh); post({ type: 'read', roomId: r.id }) } }] : []),
    ...(v2 && !r.is_default && !r.is_memo ? [{ key: 'leave', label: '채팅방 나가기', danger: true, line: true, run: () => setLeaving(r) }] : []),
  ]

  return (
    <div className={`${cls} desk-list`}>
      <ChatStyles />
      {head && (
        <div className="desk-list-head">
          <div className="desk-list-title">톡방</div>
          <button type="button" className="desk-ibtn" aria-label="새 채팅" title="새 채팅" onClick={() => setCreating(true)}>
            <TossIcon name="chat" size={21} />
            <span className="plus"><TossIcon name="plus" size={10} /></span>
          </button>
        </div>
      )}
      {head && (
        <div className="desk-find">
          <TossIcon name="search" size={16} />
          <input ref={findRef} value={q} placeholder="채팅방, 대화 내용 찾기" aria-label="채팅방 찾기" spellCheck={false}
            onChange={(e) => { setQ(e.target.value); setCursor(null) }}
            onKeyDown={(e) => {
              if (e.nativeEvent.isComposing) return
              if (e.key === 'ArrowDown') { e.preventDefault(); step(1) }
              else if (e.key === 'ArrowUp') { e.preventDefault(); step(-1) }
              else if (e.key === 'Enter') { e.preventDefault(); enter() }
              else if (e.key === 'Escape') { e.preventDefault(); if (q) setQ(''); else e.currentTarget.blur() }
            }} />
          {q && <button type="button" aria-label="지우기" onClick={() => { setQ(''); findRef.current?.focus() }}><TossIcon name="close" size={11} /></button>}
        </div>
      )}
      {offline && <div className="desk-offline">인터넷 연결을 기다리는 중이에요</div>}
      <div ref={listRef} className="desk-rows" role="listbox" aria-label="채팅방" tabIndex={0}
        onKeyDown={(e) => {
          if (e.key === 'ArrowDown') { e.preventDefault(); step(1) }
          else if (e.key === 'ArrowUp') { e.preventDefault(); step(-1) }
          else if (e.key === 'Enter') { e.preventDefault(); enter() }
        }}>
        {notReady ? <Empty icon="chat" title="사내 채팅 준비 중이에요" desc="잠시 뒤 다시 열어 주세요." />
          : rooms === null ? <ListSkeleton />
            : list.length === 0 ? <Empty icon={q ? 'search' : 'chat'} title={q ? '찾는 채팅방이 없어요' : '채팅방이 없어요'} />
              : list.map((r) => (
                <Row key={r.id} r={r} name={nameOf(r, uid, meName)} people={peopleOf(r, uid, meName, others)} on={selected === r.id} focus={cursor === r.id && selected !== r.id}
                  unread={selected === r.id && deskActive() ? 0 : r.unread}
                  onOpen={(how) => openRow(r, how)} onMenu={(x, y) => { setCursor(r.id); setMenu({ x, y, r }) }} />
              ))}
      </div>
      {menu && <DeskMenu at={menu} label={`${menu.r.name} 메뉴`} items={menuItems(menu.r)} onClose={() => setMenu(null)} />}
      {creating && (
        <NewChatSheet members={dm ? members : []} meId={uid} rooms={rooms} v2={v2} onClose={() => setCreating(false)} onCreate={createRoom} onOpenDm={openDm}
          onOpen={(id) => { const r = rooms?.find((x) => x.id === id); onOpen(id, r ? nameOf(r, uid, meName) : '', 'pane') }} />
      )}
      {leaving && (
        <DeskDialog title="채팅방을 나갈까요?" ok="나가기" danger onClose={() => setLeaving(null)} onOk={() => prefs(leaving.id, { left: 'leave' })}>
          <b>{nameOf(leaving, uid, meName)}</b> 방이 목록에서 사라져요.
        </DeskDialog>
      )}
      {toastNode}
    </div>
  )
}

const nameOf = (r: OfficeRoomSummary, uid: string, meName: string) => (r.is_dm ? roomView(r, { meId: uid, meName }).title : r.name)
function peopleOf(r: OfficeRoomSummary, uid: string, meName: string, others: Array<{ id: string; name: string }>): Array<{ id: string; name: string }> {
  if (r.is_memo) return [{ id: uid, name: meName }]
  if (r.is_dm) return roomView(r, { meId: uid, meName }).people.map((p) => ({ id: p.id, name: p.name }))
  return others.length ? others : [{ id: r.id, name: r.name }]
}

function Row({ r, name, people, on, focus, unread, onOpen, onMenu }: {
  r: OfficeRoomSummary; name: string; people: Array<{ id: string; name: string }>; on: boolean; focus: boolean; unread: number
  onOpen: (how: OpenHow) => void; onMenu: (x: number, y: number) => void
}) {
  // 두 번 누르기 = 새 창. 첫 번째 누름에 오른쪽 칸이 먼저 열려도 괜찮다(카카오톡 PC 처럼 바로 반응)
  return (
    <button type="button" role="option" aria-selected={on} tabIndex={-1} data-room={r.id} className={`desk-row${on ? ' on' : ''}${focus ? ' cur' : ''}`}
      onClick={(e) => { if (e.detail <= 1) onOpen('pane') }} onDoubleClick={() => onOpen('window')}
      onContextMenu={(e) => { e.preventDefault(); onMenu(e.clientX, e.clientY) }}>
      <RoomCollage people={people} size={44} />
      <span className="mid">
        <span className="top">
          <span className="name">{name}</span>
          {!r.is_memo && !r.is_dm && r.member_count > 2 && <span className="n">{r.member_count}</span>}
          {r.is_memo && <span className="me">나</span>}
          {r.favorite && <span className="ic" style={{ color: '#3182F6' }}><TossIcon name="star" size={12} /></span>}
          {r.muted && <span className="ic"><TossIcon name="alarmOff" size={12} /></span>}
        </span>
        <span className="last">{previewOf(r)}</span>
      </span>
      <span className="end">
        <span className="at">{r.last ? listTime(r.last.at) : ''}</span>
        {unread > 0
          ? <span className={`badge${r.muted && !r.mention_unread ? ' quiet' : ''}`}>{r.mention_unread ? '@' : ''}{unread > 300 ? '300+' : unread}</span>
          : <span className="badge-gap" />}
      </span>
    </button>
  )
}
