/**
 * 채팅 [친구] 화면 순수 계산(261205 카톡 친구 탭) — React·브라우저 없이(시험 = src/lib/chat/chat-friends-home.test.ts).
 */
import type { FriendFeedRow, FriendPerson, FriendPref } from './friendsData'

/** 같은 회사 명단 한 줄(부르는 쪽 — 가게 = staff-chat chat_contacts · 유앤미 = members) */
export type FriendsHomePerson = { id: string; name: string; photo: string | null; sub?: string | null }

/** 화면에 그릴 친구(명단 + 코드 친구 + 채팅 프로필 + 친구 설정을 합친 것) */
export type HomeFriend = {
  id: string; name: string; realName: string; photo: string | null; status: string | null; sub: string | null
  same_company: boolean; code: boolean; order: number; pref: FriendPref | null
}

export const DAY = 86400000
export const UPDATE_DAYS = 7
export const FEED_DAYS = 30

export function agoText(iso: string, now = Date.now()): string {
  const t = Date.parse(iso)
  if (!Number.isFinite(t)) return ''
  const m = Math.floor((now - t) / 60000)
  if (m < 1) return '방금'
  if (m < 60) return `${m}분 전`
  if (m < 60 * 24) return `${Math.floor(m / 60)}시간 전`
  if (m < 60 * 24 * 7) return `${Math.floor(m / 1440)}일 전`
  const d = new Date(t)
  return `${d.getMonth() + 1}월 ${d.getDate()}일`
}

/**
 * 명단 + 코드 친구 + 소식(채팅 프로필) + 설정 → 그릴 친구들. 순수 함수(시험 = chat-friends-home.test.ts).
 * 이름 = 내가 바꾼 이름 → 채팅 프로필 이름 → 명단 이름 · 나는 뺀다 · 같은 사람은 한 번(코드 친구 먼저).
 */
export function mergeFriends(me: string, coworkers: readonly FriendsHomePerson[] | null, codeFriends: readonly FriendPerson[], feed: readonly FriendFeedRow[], prefs: readonly FriendPref[], showCoworkers = true): HomeFriend[] {
  const prefBy = new Map(prefs.map((p) => [p.friend_id, p]))
  const feedBy = new Map(feed.map((f) => [f.id, f]))
  const out = new Map<string, HomeFriend>()
  let order = 0
  const put = (id: string, base: { name: string; photo: string | null; status: string | null; sub: string | null; same_company: boolean; code: boolean }) => {
    if (!id || id === me || out.has(id)) return
    const f = feedBy.get(id)
    const pref = prefBy.get(id) ?? null
    const realName = f?.name || base.name
    out.set(id, { id, realName, name: pref?.alias || realName, photo: f?.photo ?? base.photo, status: f ? f.status : base.status, sub: base.sub, same_company: base.same_company, code: base.code, order: order++, pref })
  }
  for (const p of codeFriends) put(p.id, { name: p.name, photo: p.photo, status: p.status, sub: null, same_company: p.same_company, code: true })
  if (showCoworkers) for (const c of coworkers ?? []) put(c.id, { name: c.name, photo: c.photo, status: null, sub: c.sub ?? null, same_company: true, code: false })
  return [...out.values()]
}

export const byName = (a: HomeFriend, b: HomeFriend) => a.name.localeCompare(b.name, 'ko')

/** 친구 QR — 이 글자를 읽으면 그 코드로 친구 추가(다른 QR 은 코드 8자리를 찾아 본다) */
export const friendQrText = (code: string) => `ONELINE-FRIEND:${code.replace(/-/g, '')}`
export function friendCodeFromQr(text: string): string | null {
  const t = String(text || '').toUpperCase()
  const m = t.match(/ONELINE-FRIEND:([A-HJ-NP-Z2-9]{8})/) ?? t.match(/(?:^|[^A-Z0-9])([A-HJ-NP-Z2-9]{4})-?([A-HJ-NP-Z2-9]{4})(?:$|[^A-Z0-9])/)
  if (!m) return null
  return m[2] ? `${m[1]}${m[2]}` : m[1]
}
