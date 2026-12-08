/**
 * 사내 채팅 **태그(언급 · @멘션)** — 서버·화면이 같이 쓰는 순수 함수(시험 = mentions.test.ts). DB·DOM 없음.
 * (2026-11-16 사장 "태그(언급) 기능도 추가해줘" — 카톡처럼)
 *
 *  · @전체 — 대화상대가 3명 이상인 방에서 '@' 목록 맨 위에 '전체'. 고르면 글에 '@전체 ' 가 들어가고 보낼 때 mention_all:true 를 같이 보낸다.
 *    펼치기(그 방 대화상대 전원 − 보낸 사람 − 그 방 '초대 거부·나가기' 한 사람)는 **서버가** 한다(resolveSendMentions) — 화면이 고른 id 목록을 믿지 않는다.
 *    글에 '@전체' 가 실제로 남아 있고 mention_all:true 일 때만(둘 다) 펼친다 — 지나가는 말로 쓴 '@전체' 나 옛 화면은 펼치지 않는다. 새 DB 칸 없음(mentions 배열에 펼쳐 저장).
 *  · 고르기 목록 — 입력창 커서는 앱(네이티브 유리 입력창)에서 알 수 없어 웹·앱 모두 **글 끝**의 '@글자' 를 본다(mentionQuery 기본값과 같다).
 *  · 보낼 때 멘션 — 글의 '@' 자리마다 **가장 긴** 대화상대 이름 하나만(‘김정’·‘김정훈’ 둘 다 있으면 '@김정훈' 은 김정훈만).
 *  · 알림 문구 — 제목 = 방 이름 · 본문 = '{보낸 사람}님이 회원님을 언급했어요: {글 앞 60자}'.
 *    잠금화면에 뜨므로 **보수적으로**: 계정·비번 꼴(extractCredentials) · 비번/계정/아이디 같은 낱말 · 'id / 비번' 짝이 보이면 글은 아예 빼고
 *    '…님이 회원님을 언급했어요 (내용은 채팅에서 확인해 주세요)' 만(리뷰 — '비번은 abcd1234' 처럼 조사가 끼면 redactSecrets 가 못 가렸다). 공용 redactSecrets 는 그대로.
 */
import { extractCredentials, redactSecrets } from './rules'
import { isVideoAttachment } from './video'

export const OFFICE_MENTION_ALL = '전체'
/** '전체' 가 목록에 나오는 대화상대 수(나 포함) */
export const OFFICE_MENTION_ALL_MIN_MEMBERS = 3
/** 하나하나 고른 멘션 상한(종전 그대로) */
export const OFFICE_MENTION_MAX = 50
/** @전체 로 펼친 뒤 상한 — 사내 계정 수보다 넉넉히, 글 한 줄 배열이 끝없이 커지지 않게 */
export const OFFICE_MENTION_ALL_MAX = 200
/** 알림 본문 글 앞부분 길이 */
export const OFFICE_MENTION_PREVIEW_MAX = 60

type MemberLike = { id: string; name: string; login?: string }

/**
 * '@전체' 뒤 — 글 끝/빈칸/문장부호, 또는 흔한 조사(최대 둘) 뒤에 그것. '@전체에게'·'@전체님들'·'@전체도요' 는 태그, '@전체회의'·'@전체공지' 는 아님.
 * 말풍선 파랑(room-logic.segments)·보낼 때 깃발(mentionSendFields)·서버 펼치기(resolveSendMentions)가 **이 한 규칙**을 쓴다(파랑인데 아무도 안 불리던 것, 리뷰).
 */
const ALL_TAIL = /^(?:여러분|님들|분들|에게|한테|님|께|은|는|이|가|을|를|도|만|에|의|요){0,2}(?:$|[^\p{L}\p{N}_])/u

/** text[i] 가 '@' 이고 거기서 '@전체' 태그가 시작하나 — 앞은 글 처음/빈칸/여는 괄호('a@전체' 아님) · 뒤는 ALL_TAIL */
export function mentionAllAt(text: string, i: number): boolean {
  const s = String(text ?? '')
  const tag = `@${OFFICE_MENTION_ALL}`
  if (!s.startsWith(tag, i)) return false
  const before = i === 0 ? '' : s[i - 1]
  if (before && !/[\s([{（「『"'“‘]/.test(before)) return false
  return ALL_TAIL.test(s.slice(i + tag.length, i + tag.length + 8))
}

/** 글에 '@전체' 태그가 있나(mentionAllAt) */
export function hasMentionAll(text: string): boolean {
  const s = String(text ?? '')
  const tag = `@${OFFICE_MENTION_ALL}`
  for (let i = s.indexOf(tag); i >= 0; i = s.indexOf(tag, i + 1)) if (mentionAllAt(s, i)) return true
  return false
}

/**
 * 보낼 때 멘션 id — 글의 '@' 자리마다 그 자리에서 시작하는 가장 긴 대화상대 이름(대소문자 그대로) 하나. 말풍선 파랑 칠하기(room-logic.segments)와 같은 규칙.
 * members 는 부르는 쪽이 '나'를 뺀 목록.
 */
export function mentionIdsIn(text: string, members: readonly MemberLike[]): string[] {
  const s = String(text ?? '')
  const byLen = members.filter((m) => m.name && m.name.trim()).slice().sort((a, b) => b.name.length - a.name.length)
  const out: string[] = []
  for (let i = s.indexOf('@'); i >= 0; i = s.indexOf('@', i + 1)) {
    const hit = byLen.find((m) => s.startsWith(m.name, i + 1))
    if (hit && !out.includes(hit.id)) out.push(hit.id)
  }
  return out
}

/**
 * 보낼 때 같이 보낼 칸 — { mentions, mention_all? }. others = 나를 뺀 대화상대(화면 전용 — 서버는 resolveSendMentions 로 다시 정한다).
 * room(넘기면) — memberCount = 나 포함 대화상대 수: 3명 미만이면 '@전체' 를 적어도 mention_all 을 싣지 않는다(고르기 목록에 '전체'가 없는 방과 같은 규칙) ·
 * isDm = 1:1 대화(00390): 멘션 자체가 없다(늘 빈 배열 · mention_all 없음 — 서버도 무시). 안 넘기면 종전 그대로.
 */
export function mentionSendFields(text: string, others: readonly MemberLike[], room: { memberCount?: number; isDm?: boolean } = {}): { mentions: string[]; mention_all?: true } {
  if (room.isDm) return { mentions: [] }
  const mentions = mentionIdsIn(text, others)
  const allOk = room.memberCount === undefined || room.memberCount >= OFFICE_MENTION_ALL_MIN_MEMBERS
  return allOk && hasMentionAll(text) ? { mentions, mention_all: true } : { mentions }
}

export type MentionCandidate<M extends MemberLike = MemberLike> = { kind: 'all'; count: number } | { kind: 'member'; m: M }

/**
 * '@' 고르기 목록 — query = 글 끝 '@' 뒤 글자(mentionQuery). memberCount = 나 포함 대화상대 수(3명 이상이면 '전체' 를 맨 위에).
 * '전체' 는 빈 글자·'전'·'전체'·'all'·'모두' 앞부분에 맞으면. 사람은 이름·로그인에 글자가 들어 있으면. 최대 limit 줄.
 */
export function mentionCandidates<M extends MemberLike>(others: readonly M[], query: string, opts: { memberCount: number; limit?: number }): MentionCandidate<M>[] {
  const q = String(query ?? '').trim().toLowerCase()
  const limit = opts.limit ?? 6
  const out: MentionCandidate<M>[] = []
  const allMatch = !q || [OFFICE_MENTION_ALL, 'all', '모두'].some((w) => w.startsWith(q))
  if (opts.memberCount >= OFFICE_MENTION_ALL_MIN_MEMBERS && others.length > 0 && allMatch) out.push({ kind: 'all', count: others.length })
  for (const m of others) {
    if (out.length >= limit) break
    if (!q || m.name.toLowerCase().includes(q) || String(m.login ?? '').toLowerCase().includes(q)) out.push({ kind: 'member', m })
  }
  return out
}

/**
 * 고른 이름을 글에 넣는다. replaceQuery = 글 끝 '@글자' 를 바꾼다(목록에서 고름) · 아니면 글 끝에 덧붙인다(서랍 '멘션' 단추).
 * 커서를 모르는 앱 입력창과 같은 규칙(글 끝) — 넣은 뒤 빈칸 하나.
 */
export function insertMentionText(text: string, name: string, replaceQuery: boolean): string {
  const base = replaceQuery ? text.replace(/@([^\s@]{0,20})$/, '') : text.replace(/\s*$/, text ? ' ' : '')
  return `${base}@${name} `
}

/**
 * 서버 — 보낸 글의 멘션 확정. explicit = 화면이 보낸 id(문자열 아니면 버림) · validIds = 지금 사내 채팅을 쓰는 계정(대화상대) ·
 * allIds = @전체 로 펼칠 사람(대화상대 − 그 방을 '초대 거부·나가기' 한 사람) · 나와의 채팅 = 늘 빈 배열.
 * @전체 는 mentionAll && 글에 '@전체' 가 있을 때만. 보낸 사람은 @전체 펼침에서 뺀다(하나하나 고른 건 종전대로 둔다 — 알림은 따로 보낸 사람을 뺀다).
 */
export function resolveSendMentions(input: {
  explicit: unknown
  mentionAll: unknown
  text: string
  senderId: string
  isMemo: boolean
  validIds: readonly string[]
  allIds?: readonly string[]
}): string[] {
  if (input.isMemo) return []
  const valid = new Set(input.validIds)
  const norm = (x: unknown) => {
    const s = String(x ?? '').trim().toLowerCase()
    return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(s) ? s : null
  }
  const picked = Array.isArray(input.explicit)
    ? [...new Set(input.explicit.map(norm).filter((x): x is string => !!x && valid.has(x)))].slice(0, OFFICE_MENTION_MAX)
    : []
  if (input.mentionAll !== true || !hasMentionAll(input.text)) return picked
  const out = [...picked]
  for (const id of input.allIds ?? input.validIds) {
    if (out.length >= OFFICE_MENTION_ALL_MAX) break
    const x = norm(id)
    if (x && x !== input.senderId && valid.has(x) && !out.includes(x)) out.push(x)
  }
  return out
}

/** 알림 받을 사람 — 멘션 ∩ 지금 대화상대 − 보낸 사람 − 그 방을 거부·나간 사람. 순서 유지 · 상한 */
export function mentionPushRecipients(input: { mentions: readonly string[]; senderId: string; activeIds: readonly string[]; rejectedIds?: readonly string[] }): string[] {
  const active = new Set(input.activeIds)
  const rejected = new Set(input.rejectedIds ?? [])
  const out: string[] = []
  for (const id of input.mentions) {
    if (out.length >= OFFICE_MENTION_ALL_MAX) break
    if (id && id !== input.senderId && active.has(id) && !rejected.has(id) && !out.includes(id)) out.push(id)
  }
  return out
}

/** 잠금화면에 글을 보이면 안 되는 낱말 — 조사가 끼어도(비번은·비밀번호는) 걸리게 낱말만 본다. 넓게(보수적으로) — 걸려도 글 앞부분만 빠질 뿐 */
const RX_SECRET_HINT = /(비번|비밀번호|패스워드|암호(?!화)|password|passwd|\bpass(?![a-z])|\bpwd?(?![a-z])|계정|아이디|\bid\s*[:：=/]|인증\s*(번호|코드)|\botp\b|api\s*(키|key)|토큰|token|시크릿|secret)/i
/** 'semi01 / semi1234' 같은 짝(앞 = 글자로 시작하는 로그인 꼴 · 뒤 = 숫자 섞인 4자 이상) */
const RX_SECRET_PAIR = /(?:^|\s)[A-Za-z][\w.@+-]{2,}\s*\/\s*(?=\S*\d)\S{4,}/

/** 알림에 글 앞부분을 실으면 안 되나(맨 위 주석) */
export function mentionPreviewUnsafe(text: string): boolean {
  const s = String(text ?? '')
  return RX_SECRET_HINT.test(s) || RX_SECRET_PAIR.test(s) || extractCredentials(s).length > 0
}

/** 알림 본문 글 앞부분 — 줄바꿈·겹친 빈칸은 하나로 · 비번은 •••• · 60자 넘으면 …(알림은 mentionPushBody 가 위험한 글을 먼저 뺀다) */
export function mentionPreview(text: string, max: number = OFFICE_MENTION_PREVIEW_MAX): string {
  const red = redactSecrets(String(text ?? '')).text.replace(/⟦PW(?:\d+|\?)⟧/g, '••••')
  const flat = red.replace(/\s+/g, ' ').trim()
  const chars = [...flat]
  return chars.length > max ? `${chars.slice(0, max - 1).join('')}…` : flat
}

export function mentionPushTitle(roomName: string): string {
  return String(roomName ?? '').trim() || '사내 채팅'
}

export const MENTION_PUSH_HIDDEN_TAIL = '(내용은 채팅에서 확인해 주세요)'

export function mentionPushBody(senderName: string, text: string): string {
  const who = String(senderName ?? '').trim() || '누군가'
  if (mentionPreviewUnsafe(text)) return `${who}님이 회원님을 언급했어요 ${MENTION_PUSH_HIDDEN_TAIL}`
  return `${who}님이 회원님을 언급했어요: ${mentionPreview(text)}`
}

/**
 * **새 글 알림(멘션 아님)** 첨부 이름 — 글 없이 보낸 사진·동영상·파일·GIF 는 이름표만(파일 이름은 잠금화면에 싣지 않는다). 첨부 없으면 ''.
 * (2026-11-19 사장 "master 에서 채팅 보내면 푸시가 안 감" — 새 글 알림 = mention-server pushOfficeMessage)
 */
export function officeAttachmentLabel(att: { kind?: unknown; mime?: unknown; name?: unknown } | null | undefined): string {
  if (!att || typeof att !== 'object') return ''
  if (att.kind === 'gif') return 'GIF'
  if (att.kind === 'image') return '사진'
  if (isVideoAttachment({ kind: String(att.kind ?? ''), mime: String(att.mime ?? ''), name: String(att.name ?? '') })) return '동영상'
  return att.kind ? '파일' : ''
}

/**
 * 새 글 알림 본문 = '{보낸 사람}: {글 앞 60자}' · 글이 없으면 첨부 이름표('사장: 사진').
 * 멘션 알림과 **같은 가림** — 비번·계정 꼴이면(mentionPreviewUnsafe) 글을 빼고 '{보낸 사람}: (내용은 채팅에서 확인해 주세요)' · 비번 꼴은 ••••(mentionPreview).
 */
export function messagePushBody(senderName: string, text: string, attachmentLabel = ''): string {
  const who = String(senderName ?? '').trim() || '누군가'
  const t = String(text ?? '').trim()
  if (!t) return `${who}: ${attachmentLabel || '새 메시지'}`
  if (mentionPreviewUnsafe(t)) return `${who}: ${MENTION_PUSH_HIDDEN_TAIL}`
  return `${who}: ${mentionPreview(t)}`
}

/** 알림을 누르면 열 주소 — 사내 채팅 화면이 ?m=(locate) 로 그 글의 방을 찾아 열고 그 글로 간다.
 *  프리티풀(261208): 채팅 탭 안 사내 채팅 = /chat?office=chat&room=…&m=… (푸시는 shims/push 가 https://freetiful.com 을 붙인다) */
export function mentionHref(roomId: string, messageId: string): string {
  return `/chat?office=chat&room=${encodeURIComponent(roomId)}&m=${encodeURIComponent(messageId)}`
}

/** 나를 언급한 글인가(내가 보낸 글은 아님) */
export function mentionsMe(m: { sender_id: string; mentions?: readonly string[] | null; deleted?: boolean }, me: string): boolean {
  return !!me && m.sender_id !== me && !m.deleted && Array.isArray(m.mentions) && m.mentions.includes(me)
}

export type MentionHit = { id: string; at: string }

/**
 * 방 안 '@ 나를 언급한 메시지 N' 알약이 갈 곳 — 서버가 방을 열 때 준 안 읽은 멘션(serverHits) + 방을 보는 동안 아래에 쌓인 새 멘션(fresh) − 이미 본 것(seen).
 * 옛 글부터(시각 · 같으면 id) 차례.
 */
/**
 * 방을 보는 동안 쌓인 새 멘션을 **따로 모은다** — ChatRoom 의 unseen 은 '새 메시지'·맨 아래로·아래 근처 스크롤에서 바로 비워져,
 * unseen 에서 그때그때 뽑으면 멘션을 보기도 전에 알약이 사라졌다(리뷰). 여기 모은 것은 본 것(seen)·알약으로 간 것으로만 빠진다.
 * at = 보인 시각(예약 글은 예약 시각). 바뀐 게 없으면 prev 를 그대로 돌려준다(다시 그리기 줄임).
 */
export function addFreshMentionHits(
  prev: readonly MentionHit[],
  msgs: ReadonlyArray<{ id: string; sender_id: string; created_at: string; scheduled_at?: string | null; mentions?: readonly string[] | null; deleted?: boolean; pending?: boolean }>,
  me: string,
): readonly MentionHit[] {
  const have = new Set(prev.map((h) => h.id))
  const add: MentionHit[] = []
  for (const m of msgs) {
    if (m.pending || have.has(m.id) || !mentionsMe(m, me)) continue
    have.add(m.id)
    add.push({ id: m.id, at: m.scheduled_at || m.created_at })
  }
  return add.length ? [...prev, ...add] : prev
}

export function pendingMentionHits(serverHits: readonly MentionHit[], fresh: readonly MentionHit[], seen: ReadonlySet<string>): MentionHit[] {
  const map = new Map<string, MentionHit>()
  for (const h of [...serverHits, ...fresh]) if (h && h.id && !seen.has(h.id) && !map.has(h.id)) map.set(h.id, h)
  return [...map.values()].sort((a, b) => a.at.localeCompare(b.at) || a.id.localeCompare(b.id))
}
