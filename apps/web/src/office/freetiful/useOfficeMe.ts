'use client'
/**
 * 프리티풀 사내(261208) — 지금 로그인한 회원이 사내 멤버인가(채팅 탭 칩 · 사내 채팅/스케줄 들여보내기).
 * 서버 office_me(멤버 아니면 200 {member:false}) 를 회원마다 한 번 · 화면 복귀 때 다시. 칩 깜빡임 막으려고 sessionStorage 에 마지막 값.
 */
import { useEffect, useSyncExternalStore } from 'react'
import { useAuthStore } from '@/lib/store/auth.store'
import { officeCall } from '@/office/lib/office-chat/client'

export type OfficeMe = {
  id: string
  login_id: string
  nickname: string | null
  is_root: boolean
  perms: { chat: boolean; calendar: boolean }
  /** 이사 직함(CEO·COO·CSO·CTO …) — 워크스페이스 칩 · 없으면 null(261221) */
  exec_role?: string | null
}
type Entry = { member: boolean; me: OfficeMe | null; at: number }

const KEY = (uid: string) => `ft-office-me:${uid}`
const cache = new Map<string, Entry>()
const inflight = new Set<string>()
const listeners = new Set<() => void>()
let version = 0
const emit = () => { version += 1; listeners.forEach((l) => l()) }
const subscribe = (l: () => void) => { listeners.add(l); return () => { listeners.delete(l) } }

function readSaved(uid: string): Entry | null {
  try {
    const raw = window.sessionStorage.getItem(KEY(uid))
    if (!raw) return null
    const v = JSON.parse(raw) as Entry
    return typeof v?.member === 'boolean' ? v : null
  } catch { return null }
}

export function refreshOfficeMe(uid: string) {
  if (!uid || inflight.has(uid)) return
  inflight.add(uid)
  void officeCall<{ member?: boolean; me?: OfficeMe }>(uid, 'office_me', {}, 10_000)
    .then((r) => {
      if (!r.data?.ok) return // 연결 실패·서버 배포 전 = 마지막 값 그대로
      const e: Entry = { member: r.data.member === true && !!r.data.me, me: r.data.member ? r.data.me ?? null : null, at: Date.now() }
      cache.set(uid, e)
      try { window.sessionStorage.setItem(KEY(uid), JSON.stringify(e)) } catch { /* 저장 못 해도 그만 */ }
      emit()
    })
    .finally(() => { inflight.delete(uid) })
}

/** 사내 멤버면 me · 아니면 null · 아직 모름 = undefined */
export function useOfficeMe(): OfficeMe | null | undefined {
  const uid = useAuthStore((s) => s.user?.id ?? null)
  const token = useAuthStore((s) => s.accessToken)
  useSyncExternalStore(subscribe, () => version, () => 0)
  useEffect(() => {
    if (!uid || !token) return
    if (!cache.has(uid)) {
      const saved = readSaved(uid)
      if (saved) { cache.set(uid, saved); emit() }
    }
    refreshOfficeMe(uid)
    const onShow = () => { if (document.visibilityState === 'visible') refreshOfficeMe(uid) }
    document.addEventListener('visibilitychange', onShow)
    return () => document.removeEventListener('visibilitychange', onShow)
  }, [uid, token])
  if (!uid || !token) return null
  const e = cache.get(uid)
  if (!e) return undefined
  return e.member ? e.me : null
}
