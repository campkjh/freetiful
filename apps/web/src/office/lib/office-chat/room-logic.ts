/**
 * 사내 채팅 2단계(00369) — 서버·화면이 같이 쓰는 **순수 함수**(시험 = room-logic.test.ts). DB·DOM 없음.
 *  · 안 읽은 사람 수(글 옆 노란 숫자) · 카톡식 묶음(같은 사람·같은 분 = 한 묶음, 이름·아바타는 묶음 첫 줄 · 시각은 그 분의 마지막 줄)
 *  · 큰 이모지(이모지만 1~3개) · 링크 뽑기 · 멘션/검색어 칠하기 조각 · 공감 토글(한 사람 글마다 하나)
 */
import { OFFICE_EMOJI_RX, type OfficeReactions } from './contract'
import { mentionAllAt, OFFICE_MENTION_ALL } from './mentions'

const KST = 9 * 3600_000

/** 그 글의 실제 시각(예약 글은 예약 시각) */
export const effTime = (m: { created_at: string; scheduled_at?: string | null }): number => new Date(m.scheduled_at || m.created_at).getTime()

/** KST 'YYYY-MM-DD' */
export function kstDay(t: number): string {
  return new Date(t + KST).toISOString().slice(0, 10)
}

/** KST 분 단위 열쇠 — 'YYYY-MM-DDTHH:MM' */
export function kstMinute(t: number): string {
  return new Date(t + KST).toISOString().slice(0, 16)
}

/**
 * 안 읽은 사람 수 = 대화상대 중 보낸 사람 빼고, 마지막 읽은 시각이 글보다 앞선(또는 없는) 사람 수.
 * viewerId 는 지금 보고 있으니 읽은 것으로 친다.
 */
export function unreadCount(at: number, senderId: string, memberIds: readonly string[], reads: Record<string, string | null>, viewerId?: string): number {
  let n = 0
  for (const id of memberIds) {
    if (id === senderId || id === viewerId) continue
    const r = reads[id]
    if (!r || new Date(r).getTime() < at) n++
  }
  return n
}

export type GroupRow<M> =
  | { type: 'day'; day: string; key: string }
  | { type: 'msg'; m: M; head: boolean; tail: boolean; key: string }

/**
 * 카톡 묶음 — head(이름·아바타·꼬리 모서리) = 보낸 사람이 바뀌거나 분이 바뀜 · tail(시각) = 다음 글과 분/사람이 다름.
 * breakAfter(m) 가 true 면(이슈 카드가 달린 글 등) 그 글에서 묶음을 끊는다.
 */
export function groupRows<M extends { id: string; sender_id: string; created_at: string; scheduled_at?: string | null; client_id?: string | null }>(
  list: readonly M[], opts: { breakAfter?: (m: M) => boolean; timeOf?: (m: M) => number } = {},
): GroupRow<M>[] {
  const out: GroupRow<M>[] = []
  const t = opts.timeOf ?? effTime
  let lastDay = ''
  for (let i = 0; i < list.length; i++) {
    const m = list[i]
    const prev = list[i - 1]
    const next = list[i + 1]
    const tm = t(m)
    const day = kstDay(tm)
    if (day !== lastDay) { out.push({ type: 'day', day, key: `d-${day}` }); lastDay = day }
    const min = kstMinute(tm)
    const brokeBefore = !!prev && !!opts.breakAfter?.(prev)
    const head = !prev || brokeBefore || prev.sender_id !== m.sender_id || kstMinute(t(prev)) !== min
    const tail = !next || !!opts.breakAfter?.(m) || next.sender_id !== m.sender_id || kstMinute(t(next)) !== min
    out.push({ type: 'msg', m, head, tail, key: m.client_id || m.id })
  }
  return out
}

const EMOJI_ONE = /(?:\p{Regional_Indicator}{2}|[#*0-9]️?⃣|\p{Extended_Pictographic}(?:️|[\u{1F3FB}-\u{1F3FF}])?(?:‍\p{Extended_Pictographic}(?:️|[\u{1F3FB}-\u{1F3FF}])?)*)/gu

/** 이모지만(1~3개, 띄어쓰기 허용)이면 그 개수, 아니면 0 — 큰 이모지로 그린다 */
export function emojiOnlyCount(text: string): number {
  const s = text.trim()
  if (!s || s.length > 40) return 0
  const rest = s.replace(EMOJI_ONE, '').replace(/\s+/g, '')
  if (rest) return 0
  const n = s.match(EMOJI_ONE)?.length ?? 0
  return n >= 1 && n <= 3 ? n : 0
}

const LINK_RX = /\bhttps?:\/\/[^\s<>"'`]+[^\s<>"'`.,!?)\]}]/gi

export function extractLinks(text: string): string[] {
  return [...new Set(text.match(LINK_RX) ?? [])].slice(0, 10)
}

export type Seg = { t: string; kind: 'text' | 'mention' | 'link' | 'hit' }

/**
 * 글을 칠할 조각으로 — @이름(대화상대 이름과 맞을 때만) · 링크 · 검색어(대소문자 무시). 겹치면 앞에서부터 먼저 잡은 것.
 */
export function segments(text: string, opts: { names?: readonly string[]; query?: string } = {}): Seg[] {
  type Span = { s: number; e: number; kind: Seg['kind'] }
  const spans: Span[] = []
  const names = [...(opts.names ?? [])].filter((n) => n.trim()).sort((a, b) => b.length - a.length)
  if (names.length) {
    for (let i = text.indexOf('@'); i >= 0; i = text.indexOf('@', i + 1)) {
      // '@전체' 는 보낼 때 깃발과 같은 규칙일 때만 파랑(mentions.mentionAllAt — '@전체회의' 는 파랑 아님)
      const hit = names.find((n) => text.startsWith(n, i + 1) && (n !== OFFICE_MENTION_ALL || mentionAllAt(text, i)))
      if (hit) spans.push({ s: i, e: i + 1 + hit.length, kind: 'mention' })
    }
  }
  for (const m of text.matchAll(LINK_RX)) spans.push({ s: m.index ?? 0, e: (m.index ?? 0) + m[0].length, kind: 'link' })
  const qq = (opts.query ?? '').trim().toLowerCase()
  if (qq) {
    const low = text.toLowerCase()
    for (let i = low.indexOf(qq); i >= 0; i = low.indexOf(qq, i + qq.length)) spans.push({ s: i, e: i + qq.length, kind: 'hit' })
  }
  spans.sort((a, b) => a.s - b.s || (a.kind === 'hit' ? -1 : 1))
  const out: Seg[] = []
  let at = 0
  for (const sp of spans) {
    if (sp.s < at) continue
    if (sp.s > at) out.push({ t: text.slice(at, sp.s), kind: 'text' })
    out.push({ t: text.slice(sp.s, sp.e), kind: sp.kind })
    at = sp.e
  }
  if (at < text.length) out.push({ t: text.slice(at), kind: 'text' })
  return out
}

/** 공감 토글 — 한 사람은 글마다 하나: 같은 걸 다시 = 빼기 · 다른 걸 = 바꾸기. 빈 이모지 칸은 지운다. */
export function toggleReaction(cur: OfficeReactions | null | undefined, emoji: string, memberId: string): OfficeReactions {
  const out: OfficeReactions = {}
  let had = false
  for (const [k, ids] of Object.entries(cur ?? {})) {
    if (!Array.isArray(ids)) continue
    if (ids.includes(memberId) && k === emoji) had = true
    const rest = ids.filter((x) => x !== memberId)
    if (rest.length) out[k] = rest
  }
  if (!had) out[emoji] = [...(out[emoji] ?? []), memberId]
  return out
}

/**
 * 여러 리액션(유앤미 톡 카톡판 '여러 리액션 선택하기' — 261204) — 그 이모지만 넣고 뺀다(내가 단 다른 이모지는 그대로).
 * toggleReaction(한 사람 하나 — 다른 걸 고르면 바뀜)과 달리 한 글에 여러 개를 단다.
 */
export function toggleReactionMulti(cur: OfficeReactions | null | undefined, emoji: string, memberId: string): OfficeReactions {
  const out: OfficeReactions = {}
  let had = false
  for (const [k, ids] of Object.entries(cur ?? {})) {
    if (!Array.isArray(ids)) continue
    if (k !== emoji) { if (ids.length) out[k] = [...ids]; continue }
    had = ids.includes(memberId)
    const rest = ids.filter((x) => x !== memberId)
    if (rest.length) out[k] = rest
  }
  if (!had) out[emoji] = [...(out[emoji] ?? []), memberId]
  return out
}

/** 공감 정리(서버 jsonb → 화면) — 이모지 검사 · 중복 id 제거 · 순서 = 많은 순 */
export function normalizeReactions(v: unknown): OfficeReactions {
  if (!v || typeof v !== 'object' || Array.isArray(v)) return {}
  const out: OfficeReactions = {}
  for (const [k, ids] of Object.entries(v as Record<string, unknown>)) {
    if (!OFFICE_EMOJI_RX.test(k) || !Array.isArray(ids)) continue
    const list = [...new Set(ids.map(String).filter(Boolean))]
    if (list.length) out[k] = list
  }
  return out
}

/** 보낼 때 멘션 — 글에 '@이름' 이 실제로 남아 있는 대화상대만 */
export function mentionsIn(text: string, members: ReadonlyArray<{ id: string; name: string }>): string[] {
  const out: string[] = []
  for (const m of members) if (m.name && text.includes(`@${m.name}`)) out.push(m.id)
  return [...new Set(out)]
}

/** 입력 중 '@' 뒤 글자(멘션 고르기 목록 거르기) — 커서 앞이 '@글자'면 그 글자, 아니면 null */
export function mentionQuery(text: string, caret: number = text.length): string | null {
  const before = text.slice(0, caret)
  const m = /(^|\s)@([^\s@]{0,20})$/.exec(before)
  return m ? m[2] : null
}

/** 파일 크기(MB 둘째 자리 — 설정 '41.72MB') */
export function bytesLabel(n: number): string {
  if (n < 1024) return `${n}B`
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)}KB`
  return `${(n / 1024 / 1024).toFixed(2)}MB`
}

const DOW = ['일', '월', '화', '수', '목', '금', '토']
const DOW_LONG = ['일요일', '월요일', '화요일', '수요일', '목요일', '금요일', '토요일']

/** '2026년 11월 15일 일요일' */
export function dayLabel(ymd: string): string {
  const d = new Date(`${ymd}T00:00:00Z`)
  return `${d.getUTCFullYear()}년 ${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일 ${DOW_LONG[d.getUTCDay()]}`
}

/** 방 목록 시각 — 오늘 = '오후 1:41' · 어제 = '어제' · 올해 = '11월 15일' · 그 전 = '2025. 11. 15.' */
export function listTime(isoText: string, now: number = Date.now()): string {
  const t = new Date(isoText).getTime()
  const d = kstDay(t)
  const today = kstDay(now)
  if (d === today) {
    const k = new Date(t + KST)
    const h = k.getUTCHours()
    return `${h < 12 ? '오전' : '오후'} ${h % 12 === 0 ? 12 : h % 12}:${String(k.getUTCMinutes()).padStart(2, '0')}`
  }
  if (d === kstDay(now - 86_400_000)) return '어제'
  const [y, mo, da] = d.split('-').map(Number)
  if (String(y) === today.slice(0, 4)) return `${mo}월 ${da}일`
  return `${y}. ${mo}. ${da}.`
}

/** 예약 시각 표시 — '2026. 11. 16. 월요일  오전 2:00' */
export function scheduleLabel(t: number): string {
  const k = new Date(t + KST)
  const h = k.getUTCHours()
  return `${k.getUTCFullYear()}. ${k.getUTCMonth() + 1}. ${k.getUTCDate()}. ${DOW_LONG[k.getUTCDay()]}  ${h < 12 ? '오전' : '오후'} ${h % 12 === 0 ? 12 : h % 12}:${String(k.getUTCMinutes()).padStart(2, '0')}`
}

/** '11월 8일' (대화 시작) */
export function monthDay(isoText: string): string {
  const k = new Date(new Date(isoText).getTime() + KST)
  return `${k.getUTCMonth() + 1}월 ${k.getUTCDate()}일`
}

/** 짧은 요일 붙은 날짜 '11월 16일 (월)' */
export function shortDay(t: number): string {
  const k = new Date(t + KST)
  return `${k.getUTCMonth() + 1}월 ${k.getUTCDate()}일 (${DOW[k.getUTCDay()]})`
}

/** 대화 내보내기 한 줄 — '2026-11-16 오후 1:41, 이름 : 글' (카톡 내보내기 꼴) */
export function exportLine(m: { sender_name: string; body: string; created_at: string; scheduled_at?: string | null; attachment?: { name: string; kind?: string; url?: string } | null }): string {
  const t = effTime(m)
  const k = new Date(t + KST)
  const h = k.getUTCHours()
  const time = `${h < 12 ? '오전' : '오후'} ${h % 12 === 0 ? 12 : h % 12}:${String(k.getUTCMinutes()).padStart(2, '0')}`
  // GIF = [GIF] + GIPHY 주소(내보낸 글에서도 열어 볼 수 있게)
  const att = m.attachment ? (m.attachment.kind === 'gif' ? `[GIF]${m.attachment.url ? ` ${m.attachment.url}` : ''}` : `[파일] ${m.attachment.name}`) : ''
  const body = [m.body, att].filter(Boolean).join(' ')
  return `${kstDay(t)} ${time}, ${m.sender_name || '사내'} : ${body}`
}

// ── 1:1 대화(갠톡, 00390 · 2026-11-23 사장 "사내 채팅 이거 갠톡도 되게끔 해줘") — 화면 판정 한 곳 ─────────────────────────────

type ViewMember = { id: string; name: string; login?: string }
type ViewPerson = { id: string; name: string; photo?: string | null }

/** 방 목록 요약·방 정보 공통 칸(OfficeRoomSummary 꼴 — is_dm·dm_peer 는 옛 서버엔 없다) */
export type RoomViewSource = { id: string; name: string; is_memo: boolean; is_dm?: boolean; dm_peer?: ViewMember | null; member_count: number }

export type RoomView = {
  isDm: boolean
  isMemo: boolean
  /** 1:1 상대(보는 사람 기준) — 단체·나와의 채팅·상대 계정이 없어진 1:1 이면 null */
  peer: ViewMember | null
  /** 화면 이름 — 1:1 = 상대 이름(방 정보 대화상대 → dm_peer → 서버 이름) · 그 밖 = 방 이름 */
  title: string
  /** 방 사진 사람 — id 는 아바타 색 씨앗(1:1 상대는 login 으로: 말풍선·서랍 KAvatar 와 같은 색) */
  people: ViewPerson[]
  /** 목록 이름 옆 인원 — 1:1·나와의 채팅·2명 이하 방은 null */
  count: number | null
  /** 길게 누르기 머리 아래 줄 */
  subtitle: string
}

/**
 * 방 하나를 화면에 어떻게 보일지 — 목록 줄·길게 누르기 머리·채팅방 머리·서랍이 같은 규칙을 쓴다(1:1 갈래를 한 곳이라도 빠뜨리지 않게).
 * members = 방 정보(room)의 대화상대(있으면 1:1 상대를 여기서 — 닉네임이 바뀌면 바로) · groupPeople = 단체방 사진(부르는 쪽 그대로 · 없으면 방 이름 하나).
 */
export function roomView(room: RoomViewSource, opts: { meId: string; meName?: string; members?: readonly ViewMember[] | null; groupPeople?: readonly ViewPerson[] | null }): RoomView {
  const isMemo = !!room.is_memo
  const isDm = !!room.is_dm && !isMemo
  if (isMemo) {
    return { isDm: false, isMemo: true, peer: null, title: room.name, people: [{ id: opts.meId, name: opts.meName ?? '' }], count: null, subtitle: '나만 보는 채팅방' }
  }
  if (isDm) {
    const fromMembers = opts.members?.find((m) => m.id && m.id !== opts.meId) ?? null
    const peer = fromMembers ?? (room.dm_peer && room.dm_peer.id !== opts.meId ? room.dm_peer : null)
    const title = peer?.name?.trim() || room.name?.trim() || '알 수 없음'
    const people: ViewPerson[] = [peer ? { id: peer.login || peer.id, name: peer.name || title } : { id: room.id, name: title }]
    return { isDm: true, isMemo: false, peer, title, people, count: null, subtitle: '1:1 채팅' }
  }
  const people = opts.groupPeople?.length ? [...opts.groupPeople] : [{ id: room.id, name: room.name }]
  return { isDm: false, isMemo: false, peer: null, title: room.name, people, count: room.member_count > 2 ? room.member_count : null, subtitle: `대화상대 ${room.member_count}명` }
}

/** 나와 1:1 이 이미 있는 상대 id(새 채팅 시트 '대화 중' 표지) */
export function dmPeerIds(rooms: ReadonlyArray<{ is_dm?: boolean; is_memo?: boolean; dm_peer?: { id: string } | null }> | null | undefined): Set<string> {
  const out = new Set<string>()
  for (const r of rooms ?? []) if (r.is_dm && !r.is_memo && r.dm_peer?.id) out.add(r.dm_peer.id)
  return out
}

/** 새 채팅 시트 '1:1 채팅' 목록 — 나 빼고 · 이름·로그인에 검색어(대소문자 무시) · 이름 가나다 */
export function dmCandidates<M extends ViewMember>(members: readonly M[], meId: string, query: string): M[] {
  const q = String(query ?? '').trim().toLowerCase()
  return members
    .filter((m) => m.id && m.id !== meId)
    .filter((m) => !q || (m.name ?? '').toLowerCase().includes(q) || String(m.login ?? '').toLowerCase().includes(q))
    .sort((a, b) => (a.name ?? '').localeCompare(b.name ?? '', 'ko') || a.id.localeCompare(b.id))
}
