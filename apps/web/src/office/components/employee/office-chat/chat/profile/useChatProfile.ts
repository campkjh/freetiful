'use client'

/**
 * 채팅 내 프로필 받기·저장·사진 올리기(/api/chat-profile · 00419) — 화면 쪽.
 * 받은 값은 직원 id 로 모아 둔다(같은 사람 프로필을 다시 열 때 깜빡임 없이 · 저장하면 바로 갈아 끼움).
 * 신원 = 이 폰의 직원 로그인 토큰('employee-session') — 없으면 서버가 401('다시 로그인해 주세요').
 */
import { useEffect, useSyncExternalStore } from 'react'
import { compressLoungeImage } from '@/office/lib/lounge/client'
import { sanitizeChatProfile, type ChatProfile } from '@/office/lib/chat/chat-profile'
import { officeCall } from '@/office/lib/office-chat/client'

const cache = new Map<string, ChatProfile>()
const pending = new Set<string>()
const failed = new Set<string>()
const listeners = new Set<() => void>()
let version = 0
const bump = () => { version += 1; for (const l of listeners) l() }
const subscribe = (l: () => void) => { listeners.add(l); return () => { listeners.delete(l) } }

/**
 * 프리티풀 이식(261208): 원라인 /api/chat-profile 대신 사내 채팅 API 의 profile_get(사진 = 프리티풀 프로필 사진).
 * 프로필 편집·사진 올리기는 프리티풀 마이 화면이 맡는다 → save·upload 는 안내만.
 */
export async function chatProfileCall<T = Record<string, unknown>>(action: string, extra: Record<string, unknown> = {}): Promise<T> {
  if (action !== 'get') throw new Error('프로필은 마이 › 프로필에서 바꿔 주세요.')
  const r = await officeCall<Record<string, unknown>>('', 'profile_get', extra)
  if (!r.data?.ok) throw new Error(typeof r.data?.error === 'string' && r.data.error ? r.data.error : '잠시 후 다시 시도해 주세요.')
  return r.data as T
}

/** 받은 값(화면에서도 한 번 더 다듬는다 — 사진 주소는 서버가 이미 걸렀다) */
const shape = (raw: unknown): ChatProfile => sanitizeChatProfile(raw, (u) => /^https:\/\//.test(u))

function load(employeeId: string) {
  if (pending.has(employeeId)) return
  pending.add(employeeId)
  chatProfileCall<{ profile?: unknown }>('get', { employee_id: employeeId })
    .then((d) => { failed.delete(employeeId); cache.set(employeeId, shape(d.profile)); bump() })
    .catch(() => { failed.add(employeeId); bump() /* 못 받으면 기본 판 그대로(내 프로필은 편집을 막고 다시 받기) */ })
    .finally(() => { pending.delete(employeeId) })
}

/** 그 사람 프로필 — 받기 전·못 받으면 null(부르는 쪽은 기본 판). 열 때마다 새로 받아 갈아 끼운다 */
export function useChatProfile(employeeId: string | null | undefined): ChatProfile | null {
  useSyncExternalStore(subscribe, () => version, () => 0)
  useEffect(() => { if (employeeId) load(employeeId) }, [employeeId])
  return employeeId ? cache.get(employeeId) ?? null : null
}

/** 내 프로필 화면용 — 받기 전(loading)·못 받음(failed)을 구분해야 편집이 빈 판으로 덮어쓰지 않는다 */
export function useChatProfileState(employeeId: string): { profile: ChatProfile | null; failed: boolean; retry: () => void } {
  useSyncExternalStore(subscribe, () => version, () => 0)
  useEffect(() => { load(employeeId) }, [employeeId])
  return { profile: cache.get(employeeId) ?? null, failed: !cache.has(employeeId) && failed.has(employeeId), retry: () => load(employeeId) }
}

export async function saveMyChatProfile(employeeId: string, profile: ChatProfile): Promise<ChatProfile> {
  const d = await chatProfileCall<{ profile?: unknown }>('save', { profile })
  const saved = shape(d.profile)
  cache.set(employeeId, saved)
  bump()
  return saved
}

/** 사진 한 장 올리기(1600px JPEG 로 줄여서) → 공개 주소 */
export async function uploadChatProfileImage(kind: 'photo' | 'bg', file: File): Promise<string> {
  if (!file.type.startsWith('image/')) throw new Error('사진 파일만 올릴 수 있어요.')
  const { base64 } = await compressLoungeImage(file)
  const d = await chatProfileCall<{ url?: unknown }>('upload', { kind, image_base64: base64 })
  if (typeof d.url !== 'string' || !d.url) throw new Error('사진을 올리지 못했어요.')
  return d.url
}
