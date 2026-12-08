'use client'

/**
 * 채팅 [친구] · 다른 회사 친구 1:1 · 채팅방 폴더 — 화면 쪽 받기·저장(/api/chat-friends · 00420 · 261205).
 * 신원 = 이 폰의 직원 로그인 토큰('employee-session'). 유앤미·모든 가게 공용.
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { readEmployeeSessionToken } from '@/office/lib/employee/logout'
import { EMPLOYEE_SESSION_HEADER } from '@/office/lib/employee/employee-data-header'
import { sanitizeFolders, type ChatFolder } from '@/office/lib/chat/chat-folders'

export type FriendPerson = { id: string; name: string; photo: string | null; status: string | null; same_company: boolean }
export type FriendDmRow = { id: string; other: FriendPerson; last_at: string | null; last_body: string; mine: boolean; unread: number }
/** 친구 설정(00421) — 내 목록에서만: 이름 · 즐겨찾기 · 숨김 · 차단 */
export type FriendPref = { friend_id: string; alias: string | null; favorite: boolean; hidden: boolean; blocked: boolean }
/** 프로필 소식 — 채팅 프로필(00419)이 최근 바뀐 순(같은 회사 + 코드 친구) */
export type FriendFeedRow = { id: string; name: string; photo: string | null; status: string | null; same_company: boolean; updated_at: string }
export type FriendsOverview = { code: string; friends: FriendPerson[]; added_me: FriendPerson[]; prefs?: FriendPref[]; feed?: FriendFeedRow[] }
/** 친구 화면이 [1:1 채팅]을 부를 때 넘기는 사람 */
export type FriendTarget = { id: string; name: string; photo: string | null; same_company: boolean }
export type FriendPrefPatch = Partial<Pick<FriendPref, 'alias' | 'favorite' | 'hidden' | 'blocked'>>

/** 목록·폴더에서 친구 1:1 줄의 열쇠 */
export const friendDmKey = (roomId: string) => `f:${roomId}`

export async function chatFriendsCall<T = Record<string, unknown>>(action: string, extra: Record<string, unknown> = {}): Promise<T> {
  const token = readEmployeeSessionToken('employee-session')
  const res = await fetch('/api/chat-friends', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(token ? { [EMPLOYEE_SESSION_HEADER]: token } : {}) },
    body: JSON.stringify({ action, ...extra }),
  })
  const d = await res.json().catch(() => ({})) as Record<string, unknown>
  if (!res.ok) throw new Error(typeof d.error === 'string' && d.error ? d.error : '잠시 후 다시 시도해 주세요.')
  return d as T
}

const hidden = () => typeof document !== 'undefined' && document.hidden

/** 채팅 목록에 붙일 친구 1:1 줄 — 보이는 동안 15초마다(화면이 숨으면 쉼) */
export function useFriendDms(enabled: boolean): { rows: FriendDmRow[]; refresh: () => void } {
  const [rows, setRows] = useState<FriendDmRow[]>([])
  const alive = useRef(true)
  const refresh = useCallback(() => {
    void chatFriendsCall<{ rooms?: FriendDmRow[] }>('dm_list').then((d) => { if (alive.current && Array.isArray(d.rooms)) setRows(d.rooms) }).catch(() => {})
  }, [])
  useEffect(() => {
    alive.current = true
    if (!enabled) return () => { alive.current = false }
    refresh()
    const t = window.setInterval(() => { if (!hidden()) refresh() }, 15000)
    return () => { alive.current = false; window.clearInterval(t) }
  }, [enabled, refresh])
  return { rows, refresh }
}

/** 내 채팅방 폴더 — 저장은 바로 화면에 넣고 서버에 쓴다(실패하면 되돌림) */
export function useChatFolders(enabled: boolean): { folders: ChatFolder[]; save: (next: ChatFolder[]) => Promise<boolean> } {
  const [folders, setFolders] = useState<ChatFolder[]>([])
  const cur = useRef<ChatFolder[]>([])
  useEffect(() => {
    if (!enabled) return
    let on = true
    void chatFriendsCall<{ folders?: unknown }>('folders').then((d) => { if (on) { const f = sanitizeFolders(d.folders); cur.current = f; setFolders(f) } }).catch(() => {})
    return () => { on = false }
  }, [enabled])
  const save = useCallback(async (next: ChatFolder[]) => {
    const prev = cur.current
    const clean = sanitizeFolders(next)
    cur.current = clean
    setFolders(clean)
    try {
      const d = await chatFriendsCall<{ folders?: unknown }>('folders_save', { folders: clean })
      const f = sanitizeFolders(d.folders)
      cur.current = f
      setFolders(f)
      return true
    } catch {
      cur.current = prev
      setFolders(prev)
      return false
    }
  }, [])
  return { folders, save }
}

/** [친구] 화면 — 내 코드·친구·나를 추가한 사람 */
export function useFriendsOverview(enabled: boolean) {
  const [data, setData] = useState<FriendsOverview | null>(null)
  const [error, setError] = useState<string | null>(null)
  const refresh = useCallback(() => {
    void chatFriendsCall<FriendsOverview>('friends').then((d) => { setData(d); setError(null) }).catch((e: unknown) => setError(e instanceof Error ? e.message : '친구 목록을 불러오지 못했어요'))
  }, [])
  useEffect(() => { if (enabled) refresh() }, [enabled, refresh])
  const add = useCallback(async (code: string) => {
    const d = await chatFriendsCall<{ friend: FriendPerson }>('add', { code })
    refresh()
    return d.friend
  }, [refresh])
  const addBack = useCallback(async (id: string) => {
    await chatFriendsCall('add_back', { employee_id: id })
    refresh()
  }, [refresh])
  const remove = useCallback(async (id: string) => {
    setData((d) => (d ? { ...d, friends: d.friends.filter((f) => f.id !== id) } : d))
    await chatFriendsCall('remove', { employee_id: id }).finally(refresh)
  }, [refresh])
  /** 친구 설정 한 사람 — 화면에 먼저 넣고 서버에 쓴다(실패하면 다시 받아 되돌림) */
  const setPref = useCallback(async (id: string, patch: FriendPrefPatch) => {
    setData((d) => {
      if (!d) return d
      const list = d.prefs ?? []
      const cur = list.find((p) => p.friend_id === id) ?? { friend_id: id, alias: null, favorite: false, hidden: false, blocked: false }
      const next = { ...cur, ...patch }
      if (next.hidden || next.blocked) next.favorite = false
      return { ...d, prefs: [next, ...list.filter((p) => p.friend_id !== id)] }
    })
    try {
      const r = await chatFriendsCall<{ pref: FriendPref }>('pref', { employee_id: id, ...patch })
      setData((d) => (d ? { ...d, prefs: [r.pref, ...(d.prefs ?? []).filter((p) => p.friend_id !== id)] } : d))
    } catch (e) {
      refresh()
      throw e
    }
  }, [refresh])
  return { data, error, refresh, add, addBack, remove, setPref }
}

// ── 이 기기에만 두는 것(본 표시 · 최근 검색 · 접힘) — 없거나 막혀도 화면은 그대로 돈다 ──

export function readLocal<T>(key: string, fallback: T): T {
  try {
    const raw = window.localStorage.getItem(key)
    return raw ? (JSON.parse(raw) as T) : fallback
  } catch { return fallback }
}
export function writeLocal(key: string, v: unknown) {
  try { window.localStorage.setItem(key, JSON.stringify(v)) } catch { /* 사생활 모드 등 — 이 기기 편의라 그만 */ }
}
