'use client'
/**
 * 톡방 화면(PC) — 왼쪽 목록(320) | 오른쪽 방. 오른쪽은 같은 출처의 /desk/room/<id> 를 iframe 으로 띄운다: 방 안 부품(사진 보기·시트·말풍선 폭)이
 * 자기 칸 크기에 저절로 맞고, 폰 화면 코드를 건드리지 않아도 된다. 방을 바꿀 때는 새로 열지 않고 신호만 보낸다.
 * listOnly = Mac 프로그램(왼쪽 목록만 그리고 방은 프로그램이 옆 칸에 따로 띄운다 · 머리도 창 툴바가 그린다).
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { inProgram, onCmd, post, ROOM_ID, sendCmd, type DeskCommand, type PaneMessage } from '../bridge'
import DeskList, { type OpenHow } from './DeskList'

const LAST = 'ft-desk-last-room:'

export default function DeskTalk({ session, listOnly }: { session: EmployeeSession; listOnly: boolean }) {
  const uid = session.employee_id
  const router = useRouter()
  const [sel, setSel] = useState<string | null>(() => readLast(uid))
  const selRef = useRef(sel)
  const frame = useRef<HTMLIFrameElement | null>(null)
  const ready = useRef(false)
  // 처음 주소만 쓰고 그 뒤로는 신호로 바꾼다
  const [src] = useState(() => `/desk/room/${readLast(uid) ?? 'none'}`)

  const toFrame = useCallback((c: DeskCommand) => { const w = frame.current?.contentWindow; if (w && ready.current) sendCmd(w, c) }, [])
  const select = useCallback((id: string | null) => {
    selRef.current = id
    setSel(id)
    try { if (id) window.localStorage.setItem(LAST + uid, id); else window.localStorage.removeItem(LAST + uid) } catch { /* 그만 */ }
  }, [uid])

  const open = useCallback((id: string, name: string, how: OpenHow, message?: string | null) => {
    if (!ROOM_ID.test(id)) return
    if (how === 'window') {
      if (inProgram()) post({ type: 'openRoom', id, name, mode: 'window' })
      else window.open(`/desk/room/${id}`, `ftroom-${id}`, 'popup,width=440,height=720')
      return
    }
    select(id)
    if (listOnly) post({ type: 'openRoom', id, name, mode: 'pane' })
    else { toFrame({ type: 'room', id, message }); frame.current?.contentWindow?.focus() }
  }, [listOnly, select, toFrame])

  // 주소에 방이 적혀 왔으면(?room=&m= — 다른 메뉴의 [원문] · 브라우저) 그 방부터. 주소는 바로 비운다
  const jump = useRef<{ id: string; message: string | null } | null>(null)
  useEffect(() => {
    const u = new URL(window.location.href)
    const id = u.searchParams.get('room')
    const message = u.searchParams.get('m')
    if (!id) return
    u.searchParams.delete('room')
    u.searchParams.delete('m')
    window.history.replaceState(window.history.state, '', u.pathname + u.search)
    if (!ROOM_ID.test(id)) return
    jump.current = { id, message }
    open(id, '', 'pane', message)
  }, [open])

  // Mac: 켜자마자 지난번 방을 옆 칸에
  useEffect(() => { if (listOnly && selRef.current) post({ type: 'openRoom', id: selRef.current, name: '', mode: 'pane' }) }, [listOnly])

  // 프로그램 → 이 화면(목록 · 방 칸으로 넘길 것)
  useEffect(() => onCmd((c) => {
    if (c.type === 'room') {
      if (!ROOM_ID.test(c.id)) { select(null); toFrame(c); return }
      if (listOnly) select(c.id)
      else open(c.id, '', 'pane', c.message)
    } else if (c.type === 'active') toFrame(c)
    else if (c.type === 'cmd' && (c.name === 'search' || c.name === 'drawer' || c.name === 'close')) toFrame(c)
  }), [listOnly, open, select, toFrame])

  // 방 칸(iframe) → 이 화면
  useEffect(() => {
    if (listOnly) return
    const host = window as Window & { __ftDeskHost?: (m: unknown) => void }
    host.__ftDeskHost = (raw) => {
      const m = raw as PaneMessage
      if (m.type === 'ready') {
        ready.current = true
        const j = jump.current
        jump.current = null
        if (selRef.current) toFrame({ type: 'room', id: selRef.current, message: j?.id === selRef.current ? j?.message : null })
      } else if (m.type === 'openRoom') open(m.id, m.name, m.mode)
      else if (m.type === 'close') select(null)
      else if (m.type === 'find') { window.focus(); sendCmd(window, { type: 'cmd', name: 'find' }) }
      else if (m.type === 'section' && !inProgram()) router.push(m.section === 'admin' ? '/admin' : m.section === 'talk' ? '/desk' : `/desk/${m.section}${m.query ? `?${m.query}` : ''}`)
      else post(m)
    }
    return () => { delete host.__ftDeskHost }
  }, [listOnly, open, router, select, toFrame])

  return (
    <div className="desk-talk">
      <div className={`desk-side${listOnly ? ' only' : ''}`}><DeskList session={session} selected={sel} head={!listOnly} onOpen={open} /></div>
      {!listOnly && <div className="desk-pane"><iframe ref={frame} src={src} title="채팅방" allow="clipboard-read; clipboard-write; fullscreen" /></div>}
    </div>
  )
}

function readLast(uid: string): string | null {
  try { const v = window.localStorage.getItem(LAST + uid); return v && ROOM_ID.test(v) ? v : null } catch { return null }
}
