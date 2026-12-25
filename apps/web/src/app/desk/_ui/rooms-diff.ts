/**
 * 방 목록 두 장을 견줘 '새 글'을 찾는다(순수 함수 — 시험 = rooms-diff.test.ts).
 * 서버에 실시간 통로가 없어 방 목록을 5초마다 읽는다 → 지난번보다 마지막 글이 새롭고 안 읽은 수가 있으면 새 글이다.
 *  · 처음 읽은 목록(base 없음)은 알림을 안 띄운다 — 켤 때마다 밀린 글이 우르르 뜨지 않게(카카오톡 PC 와 같다)
 *  · 알림 끈 방은 안 띄운다. 단 나를 부른 글(멘션)이 늘었으면 띄운다(폰 알림과 같은 규칙)
 *  · 내가 쓴 글(다른 기기에서)은 안 띄운다
 */
import type { OfficeRoomSummary } from '@/office/lib/office-chat/contract'

export type RoomBase = Record<string, { unread: number; mention: number; at: string | null }>
export type FreshRoom = { room: OfficeRoomSummary; count: number; mention: boolean }

export function baseOf(rooms: readonly OfficeRoomSummary[]): RoomBase {
  const out: RoomBase = {}
  for (const r of rooms) out[r.id] = { unread: r.unread || 0, mention: r.mention_unread || 0, at: r.last?.at ?? null }
  return out
}

export function freshRooms(base: RoomBase | null, rooms: readonly OfficeRoomSummary[], me: { id: string; name: string }): FreshRoom[] {
  if (!base) return []
  const out: FreshRoom[] = []
  for (const r of rooms) {
    const unread = r.unread || 0
    if (!r.last || unread <= 0 || r.is_memo) continue
    const was = base[r.id]
    if (was?.at && Date.parse(r.last.at) <= Date.parse(was.at)) continue
    if (me.name && r.last.sender_name === me.name && unread <= (was?.unread ?? 0)) continue
    const mention = (r.mention_unread || 0) > (was?.mention ?? 0)
    if (r.muted && !mention) continue
    out.push({ room: r, count: Math.max(1, unread - (was?.unread ?? 0)), mention })
  }
  return out
}

/** 뱃지 숫자 — 알림 끈 방은 나를 부른 글만 센다. seen = 지금 보고 있는 방(곧 읽음이 되므로 0) */
export function unreadTotal(rooms: readonly OfficeRoomSummary[] | null, seen: string | null): number {
  let n = 0
  for (const r of rooms ?? []) {
    if (r.id === seen) continue
    n += Math.max(0, r.muted ? r.mention_unread || 0 : r.unread || 0)
  }
  return n
}
