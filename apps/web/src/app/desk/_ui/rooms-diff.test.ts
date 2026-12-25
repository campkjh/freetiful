import { test } from 'node:test'
import assert from 'node:assert/strict'
import { baseOf, freshRooms, unreadTotal } from './rooms-diff'
import type { OfficeRoomSummary } from '@/office/lib/office-chat/contract'

const ME = { id: 'me', name: '나' }
const room = (id: string, p: Partial<OfficeRoomSummary> & { at?: string; by?: string } = {}): OfficeRoomSummary => ({
  id, name: id, is_default: false, is_memo: false, member_count: 3, unread: 0, favorite: false, muted: false, created_at: '2026-12-25T00:00:00Z', created_by_name: null, rev: '',
  last: { body: '글', kind: 'text', sender_name: p.by ?? '남', at: p.at ?? '2026-12-25T01:00:00Z' } as OfficeRoomSummary['last'], ...p,
})

test('처음 읽은 목록은 알림이 없다', () => {
  assert.equal(freshRooms(null, [room('a', { unread: 5 })], ME).length, 0)
})
test('마지막 글이 새롭고 안 읽은 글이 있으면 새 글', () => {
  const base = baseOf([room('a', { unread: 1 })])
  const f = freshRooms(base, [room('a', { unread: 3, at: '2026-12-25T01:00:05Z' })], ME)
  assert.equal(f.length, 1)
  assert.equal(f[0].count, 2)
})
test('같은 목록을 또 읽으면 조용하다', () => {
  const rooms = [room('a', { unread: 3 })]
  assert.equal(freshRooms(baseOf(rooms), rooms, ME).length, 0)
})
test('다른 기기에서 읽고 새로 온 글(안 읽은 수는 줄었어도) = 새 글', () => {
  const base = baseOf([room('a', { unread: 3 })])
  const f = freshRooms(base, [room('a', { unread: 1, at: '2026-12-25T01:00:05Z' })], ME)
  assert.equal(f.length, 1)
  assert.equal(f[0].count, 1)
})
test('알림 끈 방은 조용 · 나를 부르면 알림', () => {
  const base = baseOf([room('a', { muted: true })])
  assert.equal(freshRooms(base, [room('a', { muted: true, unread: 1, at: '2026-12-25T01:00:05Z' })], ME).length, 0)
  const f = freshRooms(base, [room('a', { muted: true, unread: 1, mention_unread: 1, at: '2026-12-25T01:00:05Z' })], ME)
  assert.equal(f.length, 1)
  assert.equal(f[0].mention, true)
})
test('내가 다른 기기에서 쓴 글은 조용', () => {
  const base = baseOf([room('a', { unread: 1 })])
  assert.equal(freshRooms(base, [room('a', { unread: 1, by: '나', at: '2026-12-25T01:00:05Z' })], ME).length, 0)
})
test('방금 생긴 방의 첫 글 = 새 글', () => {
  assert.equal(freshRooms(baseOf([]), [room('new', { unread: 1 })], ME).length, 1)
})
test('뱃지 = 알림 끈 방 빼고 · 멘션은 넣고 · 보고 있는 방은 0', () => {
  const rooms = [room('a', { unread: 3 }), room('b', { unread: 9, muted: true, mention_unread: 1 }), room('c', { unread: 4 })]
  assert.equal(unreadTotal(rooms, null), 8)
  assert.equal(unreadTotal(rooms, 'c'), 4)
  assert.equal(unreadTotal(null, null), 0)
})
