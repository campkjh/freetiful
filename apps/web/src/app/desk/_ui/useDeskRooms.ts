'use client'
/**
 * PC 프로그램 방 목록 — 한 창(목록)만 서버를 5초마다 읽고, 방 창들은 그걸 나눠 받는다(BroadcastChannel). 창이 여럿이어도 서버 부담은 하나.
 *  · main(목록 화면) = 읽기 · 나눠 주기 · 새 글 찾기(→ 알림) · 뱃지 숫자. 창을 닫아 숨어 있어도 돈다: 숨은 창은 브라우저가 타이머를 늦추므로
 *    프로그램이 5초마다 보내는 'tick' 으로도 읽는다. 보통 브라우저에서 연 /desk 는 보일 때만 읽는다.
 *  · 방 창 = 나눠 받기. 목록 창이 없으면(브라우저에서 방만 열었을 때) 스스로 20초마다 읽는다.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import type { OfficeFeatures, OfficeMember, OfficeRoomSummary } from '@/office/lib/office-chat/contract'
import { inProgram, onCmd } from '../bridge'
import { baseOf, freshRooms, type FreshRoom, type RoomBase } from './rooms-diff'

const EVERY_MS = 5000
const ALONE_MS = 20_000
/** 새로 고친 직후에도 그 사이 온 글을 놓치지 않게 — 마지막 목록을 잠깐 맡겨 둔다(2분) */
const BASE_KEY = 'ft-desk-base-v1'
const BASE_MS = 120_000

type RoomsResp = { rooms: OfficeRoomSummary[]; members: OfficeMember[]; features?: OfficeFeatures }
export type DeskRooms = { rooms: OfficeRoomSummary[] | null; members: OfficeMember[]; v2: boolean; dm: boolean; notReady: boolean; offline: boolean }
type Wire = { t: 'rooms'; v: DeskRooms } | { t: 'need' } | { t: 'again' } | { t: 'read'; id: string }

const EMPTY: DeskRooms = { rooms: null, members: [], v2: true, dm: false, notReady: false, offline: false }

export function useDeskRooms(uid: string, meName: string, opts: { main: boolean; onFresh?: (list: FreshRoom[]) => void }) {
  const { main } = opts
  const [state, setState] = useState<DeskRooms>(EMPTY)
  const stateRef = useRef(state)
  stateRef.current = state
  const onFresh = useRef(opts.onFresh)
  onFresh.current = opts.onFresh
  const chan = useRef<BroadcastChannel | null>(null)
  const inflight = useRef(false)
  const again = useRef(false)
  const lastAt = useRef(0)
  const heardAt = useRef(0)
  const base = useRef<RoomBase | null>(null)
  const alive = useRef(true)

  const say = useCallback((w: Wire) => { try { chan.current?.postMessage(w) } catch { /* 닫히는 중 */ } }, [])
  const put = useCallback((v: DeskRooms) => { stateRef.current = v; setState(v) }, [])

  const load = useCallback(async (force = false) => {
    if (inflight.current) { again.current = again.current || force; return }
    if (!force && Date.now() - lastAt.current < EVERY_MS - 800) return
    inflight.current = true
    try {
      const r = await officeCall<RoomsResp>(uid, 'rooms')
      if (!alive.current) return
      if (r.data?.code === 'NOT_READY') { put({ ...EMPTY, rooms: [], notReady: true }); return }
      if (!r.data?.ok || !Array.isArray(r.data.rooms)) { put({ ...stateRef.current, offline: r.status === 0 }); return }
      const next: DeskRooms = { rooms: r.data.rooms, members: r.data.members ?? [], v2: r.data.features?.v2 !== false, dm: r.data.features?.dm === true, notReady: false, offline: false }
      if (main) {
        if (!base.current) base.current = readBase(uid)
        const fresh = freshRooms(base.current, next.rooms!, { id: uid, name: meName })
        base.current = baseOf(next.rooms!)
        saveBase(uid, base.current)
        if (fresh.length) onFresh.current?.(fresh)
        say({ t: 'rooms', v: next })
      }
      put(next)
    } finally {
      inflight.current = false
      lastAt.current = Date.now()
      if (again.current) { again.current = false; void load(true) }
    }
  }, [uid, meName, main, put, say])

  useEffect(() => {
    alive.current = true
    const c = typeof BroadcastChannel === 'undefined' ? null : new BroadcastChannel(`ft-desk-${uid}`)
    chan.current = c
    let soon: number | null = null
    const reload = () => { if (soon) window.clearTimeout(soon); soon = window.setTimeout(() => void load(true), 250) }
    if (c) c.onmessage = (e: MessageEvent<Wire>) => {
      const w = e.data
      if (!w || typeof w !== 'object') return
      if (w.t === 'rooms' && !main) { heardAt.current = Date.now(); put(w.v) }
      else if (w.t === 'need' && main && stateRef.current.rooms) say({ t: 'rooms', v: stateRef.current })
      else if (w.t === 'again' && main) reload()
      else if (w.t === 'read' && main) { markRead(w.id); reload() }
    }
    const markRead = (id: string) => {
      const cur = stateRef.current
      if (!cur.rooms?.some((r) => r.id === id && (r.unread || r.mention_unread))) return
      put({ ...cur, rooms: cur.rooms.map((r) => (r.id === id ? { ...r, unread: 0, mention_unread: 0 } : r)) })
    }
    let first: number | null = null
    if (main) void load(true)
    else { say({ t: 'need' }); first = window.setTimeout(() => { if (!heardAt.current) void load(true) }, 700) }

    const poll = () => {
      if (main) { if (inProgram() || document.visibilityState === 'visible') void load() }
      else if (document.visibilityState === 'visible' && Date.now() - heardAt.current > ALONE_MS && Date.now() - lastAt.current > ALONE_MS) void load(true)
    }
    const timer = window.setInterval(poll, EVERY_MS)
    const show = () => { if (document.visibilityState === 'visible') { if (main) void load(true); else say({ t: 'need' }) } }
    const online = () => { if (main) void load(true) }
    document.addEventListener('visibilitychange', show)
    window.addEventListener('online', online)
    const off = onCmd((m) => { if (main && (m.type === 'tick' || (m.type === 'active' && m.value))) void load() })
    return () => {
      alive.current = false
      window.clearInterval(timer)
      if (first) window.clearTimeout(first)
      if (soon) window.clearTimeout(soon)
      document.removeEventListener('visibilitychange', show)
      window.removeEventListener('online', online)
      off()
      c?.close()
      chan.current = null
    }
  }, [uid, main, load, put, say])

  /** 바꿨으니 다시 읽어 달라(방 창이면 목록 창에게) */
  const refresh = useCallback(() => { if (main) void load(true); else { say({ t: 'again' }); void load(true) } }, [main, load, say])
  /** 이 방을 읽었다 — 목록 숫자를 바로 지운다 */
  const noteRead = useCallback((id: string) => {
    say({ t: 'read', id })
    const cur = stateRef.current
    if (cur.rooms) put({ ...cur, rooms: cur.rooms.map((r) => (r.id === id ? { ...r, unread: 0, mention_unread: 0 } : r)) })
  }, [put, say])
  /** 즐겨찾기 · 알림 · 나가기 — 먼저 화면에 바꾸고 서버에 알린다 */
  const prefs = useCallback((id: string, p: Record<string, unknown>) => {
    const cur = stateRef.current
    if (cur.rooms) {
      put({ ...cur, rooms: p.left ? cur.rooms.filter((r) => r.id !== id)
        : cur.rooms.map((r) => (r.id === id ? { ...r, ...(typeof p.favorite === 'boolean' ? { favorite: p.favorite } : {}), ...(typeof p.muted === 'boolean' ? { muted: p.muted } : {}) } : r)) })
    }
    void officeCall(uid, 'prefs', { room_id: id, ...p }).then(refresh)
  }, [uid, put, refresh])

  return useMemo(() => ({ ...state, refresh, noteRead, prefs }), [state, refresh, noteRead, prefs])
}

function readBase(uid: string): RoomBase | null {
  try {
    const v = JSON.parse(window.sessionStorage.getItem(BASE_KEY) ?? 'null') as { uid: string; at: number; base: RoomBase } | null
    return v && v.uid === uid && Date.now() - v.at < BASE_MS ? v.base : null
  } catch { return null }
}
function saveBase(uid: string, base: RoomBase) {
  try { window.sessionStorage.setItem(BASE_KEY, JSON.stringify({ uid, at: Date.now(), base })) } catch { /* 저장 못 해도 그만 */ }
}
