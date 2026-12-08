/**
 * 사내 채팅 **2단계(00369, 카톡형 채팅방)** action 몸통 — server.ts 의 switch 가 모르는 action 을 여기로 넘긴다(계약 = contract.ts 2단계 주석).
 *  방 목록·방 정보·새 방·이름/공지·지우기 · 내 설정(알림 끔·즐겨찾기·입력창 잠금·배경·나가기) · 읽음 · 공감 · 책갈피 · 검색 · 서랍(사진/파일/링크) ·
 *  예약 글(목록·고치기·취소) · 나와의 채팅으로 보내기 · 대화 내보내기 · 날짜 목록 · AI(묻기·정리·맞춤법·번역)
 * 00369 가 없으면(officeSchema v2=false) 방 목록·방 정보만 1단계 꼴(기본 방 하나)로 돌려주고 나머지는 503 NOT_READY_V2.
 * ⚠ 풀 안전: 질의는 q(시간 상한) · 트랜잭션은 공감 하나(짧게) · Gemini 를 기다리는 동안 연결을 쥐지 않는다(질의 → 연결 반납 → AI).
 * ⚠ 비번: AI 로 보내는 글은 rules.redactSecrets 로 가리고, 맞춤법·번역 결과엔 표식을 원래 값으로 되돌린다(화면 입력창 글이라 원래 보낸 사람 것).
 */
import { randomUUID } from 'node:crypto'
import { iso, q, withTx, type DiDb, type DiQueryable } from '../shims/db'
import { callGemini, readGeminiEnv } from './ai/gemini'
import { canHandOff } from './access'
import { ASK_SYSTEM, looksKorean, parseAnswer, parseSpell, parseSummary, parseTranslate, SPELL_SYSTEM, SUMMARY_SYSTEM, TRANSLATE_SYSTEM } from './ai-tools'
import {
  OFFICE_DEFAULT_PREFS,
  OFFICE_DM_ROOM_NAME,
  OFFICE_EMOJI_RX,
  OFFICE_MEMO_ROOM_NAME,
  OFFICE_ROOM_DEFAULT,
  OFFICE_ROOM_NAME_MAX,
  OFFICE_SCHEDULE_MAX_MS,
  OFFICE_SCHEDULE_MIN_MS,
  OFFICE_AI_TEXT_MAX,
  OFFICE_TEXT_MAX,
  type OfficeMember,
  type OfficeReplyRef,
  type OfficeRoomDetail,
  type OfficeRoomPrefs,
  type OfficeRoomSummary,
} from './contract'
import { exportLine, extractLinks, normalizeReactions, toggleReaction } from './room-logic'
import { classifyCategory, redactSecrets } from './rules'
import { attachmentOf, messageOf, msgCols, scheduleAnalyze, signFor, type OfficeDeps } from './server'
import { MENTION_UNREAD_SQL, scheduleDueSweep } from './mention-server'
import {
  clip, effSql, json, loginLabel, NEED_DM, NEED_V2, NO_ROOM, noNul, officeMembers, officeSchema, peerNameOf, resolveRoom, roomAccessSql, roomDmSql, roomKindOf, uuidOf, visibleSql,
  type OfficeAuthed, type RoomRow,
} from './server-util'
import { isVideoAttachment, videoSql } from './video'

const EFF_M = effSql(true, 'm.')
const VIS = visibleSql(true)
const VIS_M = visibleSql(true, 'm.')

// ── server.ts 가 쓰는 작은 손잡이 ───────────────────────────────────────────

/** 읽음 = 지금(뒤로 가지 않는다) */
export async function upsertRead(db: DiQueryable, roomId: string, memberId: string): Promise<void> {
  await q(db, `insert into office.office_chat_reads (room_id, member_id, last_read_at) values ($1, $2, now())
      on conflict (room_id, member_id) do update set last_read_at = greatest(office.office_chat_reads.last_read_at, excluded.last_read_at)`, [roomId, memberId])
}

export async function readsOf(db: DiQueryable, roomId: string): Promise<Record<string, string | null>> {
  const r = await q(db, `select member_id, last_read_at from office.office_chat_reads where room_id = $1`, [roomId])
  const out: Record<string, string | null> = {}
  for (const x of r.rows) out[String(x.member_id)] = iso(x.last_read_at)
  return out
}

/** 답장 원문 앞부분 — 행들의 reply_to_id 를 한 번에 */
export async function attachReplies(db: DiQueryable, rows: Record<string, unknown>[]): Promise<Map<string, OfficeReplyRef>> {
  const ids = [...new Set(rows.map((r) => (r.reply_to_id == null ? null : String(r.reply_to_id))).filter((x): x is string => !!x))]
  const out = new Map<string, OfficeReplyRef>()
  if (!ids.length) return out
  const r = await q(db, `select id, sender_id, sender_name, body, attachment, deleted_at from office.office_chat_messages where id = any($1::uuid[])`, [ids])
  for (const x of r.rows) {
    const att = attachmentOf(x.attachment)
    out.set(String(x.id), {
      id: String(x.id),
      sender_id: String(x.sender_id),
      sender_name: String(x.sender_name ?? ''),
      body: x.deleted_at ? '' : clip(String(x.body ?? ''), 160),
      kind: att ? att.kind : 'text',
      ...(!x.deleted_at && isVideoAttachment(att) ? { video: true } : {}),
      ...(x.deleted_at ? { deleted: true } : {}),
    })
  }
  return out
}

/** 예약 시각이 지난 글 중 아직 분석 안 한 것 — 한 번만 집는다(ai_error 표지) */
export async function claimDueScheduled(db: DiQueryable, rows: Record<string, unknown>[]): Promise<string[]> {
  const ids = rows.filter((r) => r.scheduled_at != null && r.ai_status === 'pending' && !r.deleted_at && r.ai_error !== 'scheduled-claimed').map((r) => String(r.id))
  if (!ids.length) return []
  const r = await q(db, `update office.office_chat_messages set ai_error = 'scheduled-claimed'
      where id = any($1::uuid[]) and ai_status = 'pending' and scheduled_at <= now() and ai_error is distinct from 'scheduled-claimed' returning id`, [ids])
  return r.rows.map((x) => String(x.id))
}

// ── 방 목록·정보 ────────────────────────────────────────────────────────────

/**
 * 안 읽은 수 — 'null 이거나 그 뒤' 꼴(OR)은 색인 범위를 못 써서 5초 폴마다 방마다 모든 글을 훑었다(리뷰 G).
 * greatest(읽은 시각, 나간 시각) 한 경계로 묶어 idx_office_chat_messages_room_eff 범위로 읽고, 화면은 999+ 까지라 1000 에서 멈춘다.
 */
const UNREAD_CAP = 1000

const ROOM_LIST_SQL = `select r.id, r.name, r.created_at, r.created_by, r.created_by_name, r.private_owner, r.updated_at, r.notice_message_id,
    to_jsonb(r) ->> 'dm_a' as dm_a, to_jsonb(r) ->> 'dm_b' as dm_b,
    coalesce(p.favorite, false) as favorite, coalesce(p.muted, false) as muted, p.left_at,
    lm.body as last_body, lm.attachment as last_att, lm.sender_name as last_sender, lm.eff as last_at,
    (select count(*)::int from (select 1 from office.office_chat_messages m where m.room_id = r.id and m.deleted_at is null and m.sender_id <> $1
        and ${EFF_M} <= now()
        and ${EFF_M} > greatest(coalesce(rd.last_read_at, '-infinity'::timestamptz), coalesce(p.left_at, '-infinity'::timestamptz))
        limit ${UNREAD_CAP}) u) as unread,
    ${MENTION_UNREAD_SQL}
  from office.office_chat_rooms r
  left join office.office_chat_member_prefs p on p.room_id = r.id and p.member_id = $1
  left join office.office_chat_reads rd on rd.room_id = r.id and rd.member_id = $1
  left join lateral (select m.body, m.attachment, m.sender_name, ${EFF_M} as eff from office.office_chat_messages m
      where m.room_id = r.id and m.deleted_at is null and ${VIS_M} order by ${EFF_M} desc limit 1) lm on true
  where r.deleted_at is null and ${roomAccessSql('r', '$1')}`

/**
 * 1:1 상대(보는 사람 기준) — 사내 채팅 대화상대에 있으면 그 이름, 없으면(꺼짐·권한 잃음·지움) 계정 표에서 이름만(그래도 없으면 '알 수 없음').
 * 여러 방을 한 번에 — 대화상대 밖 상대만 질의 하나.
 */
async function dmPeers(db: DiQueryable, rows: Record<string, unknown>[], me: string, members: OfficeMember[]): Promise<Map<string, OfficeMember>> {
  const out = new Map<string, OfficeMember>()
  const byId = new Map(members.map((m) => [m.id, m]))
  const missing: string[] = []
  for (const x of rows) {
    const peer = roomKindOf(x, me).dm_peer
    if (!peer || out.has(peer)) continue
    const m = byId.get(peer)
    if (m) out.set(peer, m)
    else missing.push(peer)
  }
  if (missing.length) {
    const r = await q(db, `select id, login_id, nickname from office.office_members where id = any($1::uuid[])`, [missing])
    for (const x of r.rows) {
      const login = loginLabel(x.login_id)
      out.set(String(x.id), { id: String(x.id), login, name: String(x.nickname ?? '').trim() || login })
    }
    for (const id of missing) if (!out.has(id)) out.set(id, { id, login: '', name: '알 수 없음' })
  }
  return out
}

function summaryOf(x: Record<string, unknown>, members: number, me = '', peers?: Map<string, OfficeMember>): OfficeRoomSummary {
  const att = attachmentOf(x.last_att)
  const lastAt = iso(x.last_at)
  const kind = roomKindOf(x, me)
  const peer = kind.dm_peer ? peers?.get(kind.dm_peer) ?? null : null
  return {
    id: String(x.id),
    // 1:1 = 상대 이름(보는 사람 기준 · 저장 이름은 자리표)
    name: peer?.name || String(x.name ?? ''),
    is_default: String(x.id) === OFFICE_ROOM_DEFAULT,
    is_memo: kind.is_memo,
    ...(kind.is_dm ? { is_dm: true, dm_peer: peer } : {}),
    member_count: kind.is_dm ? 2 : kind.is_memo ? 1 : members,
    last: lastAt ? { body: clip(String(x.last_body ?? ''), 200), kind: att ? att.kind : 'text', ...(isVideoAttachment(att) ? { video: true } : {}), sender_name: String(x.last_sender ?? ''), at: lastAt } : null,
    unread: Math.min(999, Number(x.unread ?? 0)),
    mention_unread: Number(x.mention_unread ?? 0),
    favorite: x.favorite === true,
    muted: x.muted === true,
    created_at: iso(x.created_at) ?? '',
    created_by_name: x.created_by_name == null ? null : String(x.created_by_name),
    rev: iso(x.updated_at) ?? iso(x.created_at) ?? '',
  }
}

async function v1Rooms(db: DiQueryable): Promise<OfficeRoomSummary[]> {
  const r = await q(db, `select r.id, r.name, r.created_at, lm.body as last_body, lm.attachment as last_att, lm.sender_name as last_sender, lm.created_at as last_at
      from office.office_chat_rooms r left join lateral (select body, attachment, sender_name, created_at from office.office_chat_messages m
        where m.room_id = r.id and m.deleted_at is null order by m.created_at desc limit 1) lm on true where r.id = $1`, [OFFICE_ROOM_DEFAULT])
  const members = 0
  return r.rows.map((x) => ({ ...summaryOf({ ...x, unread: 0, updated_at: x.created_at }, members), member_count: 0 }))
}

async function actRooms(db: DiDb, auth: OfficeAuthed, v2: boolean, dm: boolean): Promise<Response> {
  if (!v2) return json(200, { ok: true, rooms: await v1Rooms(db), members: [], features: { v2, dm: false } })
  const members = await officeMembers(db)
  // 아직 글이 없는 1:1 은 직접 연 사람에게만(만든 사람 · dm_open/방 열기로 읽음 표지가 생긴 사람 — 카톡: 상대는 첫 글이 와야 목록에 생긴다)
  const r = await q(db, `${ROOM_LIST_SQL} and (p.left_at is null or lm.eff > p.left_at)
      and (not ${roomDmSql('r')} or lm.eff is not null or r.created_by = $1 or rd.last_read_at is not null)`, [auth.accountId])
  const peers = await dmPeers(db, r.rows, auth.accountId, members)
  const rooms = r.rows.map((x) => summaryOf(x, members.length, auth.accountId, peers))
  rooms.sort((a, b) => (a.favorite !== b.favorite ? (a.favorite ? -1 : 1) : (b.last?.at ?? b.created_at).localeCompare(a.last?.at ?? a.created_at)))
  return json(200, { ok: true, rooms, members, features: { v2, dm } })
}

async function prefsOf(db: DiQueryable, roomId: string, memberId: string): Promise<OfficeRoomPrefs> {
  const r = await q(db, `select muted, favorite, input_locked, wallpaper, bookmarks from office.office_chat_member_prefs where room_id = $1 and member_id = $2`, [roomId, memberId])
  const x = r.rows[0]
  if (!x) return { ...OFFICE_DEFAULT_PREFS }
  return {
    muted: x.muted === true,
    favorite: x.favorite === true,
    input_locked: x.input_locked === true,
    wallpaper: x.wallpaper == null ? null : String(x.wallpaper),
    bookmarks: Array.isArray(x.bookmarks) ? (x.bookmarks as unknown[]).map(String) : [],
  }
}

async function actRoom(db: DiDb, deps: OfficeDeps, auth: OfficeAuthed, room: RoomRow, v2: boolean): Promise<Response> {
  const members = v2 ? await officeMembers(db) : []
  if (!v2) {
    const [base] = await v1Rooms(db)
    const detail: OfficeRoomDetail = {
      ...base, notice: null, members, reads: {}, prefs: { ...OFFICE_DEFAULT_PREFS }, data_bytes: 0, first_at: null, can_delete: false, can_rename: false,
    }
    return json(200, { ok: true, room: detail, features: { v2 } })
  }
  const r = await q(db, `${ROOM_LIST_SQL} and r.id = $2`, [auth.accountId, room.id])
  const x = r.rows[0]
  if (!x) return NO_ROOM()
  const peers = room.is_dm ? await dmPeers(db, [x], auth.accountId, members) : undefined
  const meMember: OfficeMember = members.find((m) => m.id === auth.accountId) ?? { id: auth.accountId, login: auth.loginId, name: auth.name }
  // 대화상대 = 1:1 이면 두 사람(글 옆 안 읽은 수·멘션 목록이 이걸 쓴다) · 나와의 채팅 = 나 · 그 밖 = 사내 채팅 쓰는 사람 전부
  const memberList: OfficeMember[] = room.is_dm && room.dm_peer
    ? [meMember, peers?.get(room.dm_peer) ?? { id: room.dm_peer, login: '', name: '알 수 없음' }]
    : room.is_memo ? [meMember] : members
  let notice: ReturnType<typeof messageOf> | null = null // 프리티풀 tsconfig(noImplicitAny 꺼짐)에선 'let x = null' 이 null 형으로 굳는다 — 형을 적는다
  if (room.notice_message_id) {
    const n = await q(db, `select ${msgCols(true)} from office.office_chat_messages where id = $1 and room_id = $2 and deleted_at is null and ${VIS}`, [room.notice_message_id, room.id])
    if (n.rows[0]) notice = messageOf(n.rows[0], await signFor(deps.storage, n.rows), await attachReplies(db, n.rows))
  }
  const stats = await q(db, `select coalesce(sum(case when attachment is not null and jsonb_typeof(attachment -> 'size') = 'number' then (attachment ->> 'size')::numeric else 0 end), 0)::bigint as bytes,
      min(created_at) as first_at from office.office_chat_messages where room_id = $1 and deleted_at is null`, [room.id])
  const isBoss = canHandOff(auth.loginId)
  const detail: OfficeRoomDetail = {
    ...summaryOf(x, memberList.length, auth.accountId, peers),
    notice,
    members: memberList,
    reads: await readsOf(db, room.id),
    prefs: await prefsOf(db, room.id, auth.accountId),
    data_bytes: Number(stats.rows[0]?.bytes ?? 0),
    first_at: iso(stats.rows[0]?.first_at) ?? room.created_at,
    // 1:1 = 지우기 없음(한쪽이 지우면 상대 대화도 사라진다 — 나가기만) · 이름 = 상대 이름이라 못 바꿈
    can_delete: !room.is_default && !room.is_dm && (room.created_by === auth.accountId || isBoss || room.is_memo),
    can_rename: room.is_dm ? false : room.is_default ? isBoss : true,
    // 00372 자동응답 — 켜짐은 다들 보고(머리 '자동응답' 표시), 켜고 끄기는 사장만 · 나와의 채팅·1:1 제외
    auto_reply: room.auto_reply,
    can_auto_reply: isBoss && !room.is_memo && !room.is_dm && (await officeSchema(db)).auto,
  }
  return json(200, { ok: true, room: detail, features: { v2 } })
}

const roomName = (v: unknown) => noNul(String(v ?? '')).replace(/\s+/g, ' ').trim().slice(0, OFFICE_ROOM_NAME_MAX)

// ── 본체 ────────────────────────────────────────────────────────────────────

export async function handleRoomAction(action: string, db: DiDb, deps: OfficeDeps, auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response | null> {
  const ROOM_ACTIONS = new Set(['rooms', 'room', 'room_create', 'room_update', 'room_delete', 'prefs', 'read', 'days', 'export', 'react', 'bookmark', 'bookmarks', 'search', 'media',
    'scheduled', 'schedule_update', 'schedule_cancel', 'memo', 'ask_ai', 'summarize', 'spell', 'translate', 'locate', 'dm_open'])
  if (!ROOM_ACTIONS.has(action)) return null
  // AI 글 도구는 표와 상관없다
  if (action === 'spell') return actSpell(deps, body)
  if (action === 'translate') return actTranslate(deps, body)
  const { v2, dm } = await officeSchema(db)
  // 방 목록 폴 — 예약 글이 막 보였으면 분석 + 알림(멘션·새 글 — mention-server, 인스턴스마다 15초에 한 번 · 응답 뒤)
  if (action === 'rooms') { if (v2) scheduleDueSweep(deps, db, (id) => scheduleAnalyze(deps, db, id)); return actRooms(db, auth, v2, dm) }
  if (action === 'room_create') return v2 ? actRoomCreate(db, auth, body) : NEED_V2()
  if (action === 'dm_open') return v2 && dm ? actDmOpen(db, auth, body) : NEED_DM()
  if (action === 'schedule_update' || action === 'schedule_cancel') return v2 ? actScheduleEdit(db, auth, body, action) : NEED_V2()
  if (action === 'react') return v2 ? actReact(db, auth, body) : NEED_V2()
  if (action === 'memo') return v2 ? actMemo(db, deps, auth, body) : NEED_V2()
  if (action === 'ask_ai') return actAsk(db, deps, auth, body, v2)
  if (action === 'locate') {
    // 캘린더 '채팅에서 보기'(?m=<글 id>) — 그 글의 방·시각만 알려 준다. 방 권한(메모방=본인만)은 resolveRoom 이 그대로 본다.
    const id = uuidOf(body.id)
    if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
    const r = await q(db, `select room_id, ${effSql(v2)} as at from office.office_chat_messages where id = $1 and deleted_at is null and ${visibleSql(v2)}`, [id])
    const x = r.rows[0]
    const room = x ? await resolveRoom(db, auth, String(x.room_id), v2) : null
    if (!x || !room) return json(404, { ok: false, code: 'NO_MESSAGE', error: '원문을 찾지 못했어요' })
    return json(200, { ok: true, room_id: room.id, at: iso(x.at) })
  }
  const room = await resolveRoom(db, auth, body.room_id, v2)
  if (!room) return NO_ROOM()
  switch (action) {
    case 'room': return actRoom(db, deps, auth, room, v2)
    case 'media': return actMedia(db, deps, room, body, v2)
    case 'days': return actDays(db, room, v2)
    case 'export': return actExport(db, room, v2)
    case 'search': return actSearch(db, room, body, v2)
    case 'summarize': return actSummarize(db, deps, room, v2)
  }
  if (!v2) return NEED_V2()
  switch (action) {
    case 'room_update': return actRoomUpdate(db, auth, room, body)
    case 'room_delete': {
      // 1:1 은 지우지 않는다(상대 대화까지 사라짐) — 나가기(prefs left 'leave')만
      if (room.is_dm) return json(400, { ok: false, code: 'DM', error: '1:1 채팅은 지울 수 없어요 — 나가기를 써 주세요' })
      const isBoss = canHandOff(auth.loginId)
      if (room.is_default || !(room.created_by === auth.accountId || isBoss || room.is_memo)) return json(403, { ok: false, code: 'FORBIDDEN', error: '만든 사람만 지울 수 있어요' })
      await q(db, `update office.office_chat_rooms set deleted_at = now(), updated_at = now() where id = $1`, [room.id])
      return json(200, { ok: true })
    }
    case 'prefs': return actPrefs(db, auth, room, body)
    case 'read': await upsertRead(db, room.id, auth.accountId); return json(200, { ok: true })
    case 'bookmark': {
      const id = uuidOf(body.id)
      if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
      const on = body.on !== false
      const r = await q(db, `insert into office.office_chat_member_prefs (room_id, member_id, bookmarks) values ($1, $2, case when $4::boolean then array[$3::uuid] else '{}'::uuid[] end)
          on conflict (room_id, member_id) do update set updated_at = now(), bookmarks = case
            when not $4::boolean then array_remove(office.office_chat_member_prefs.bookmarks, $3::uuid)
            when $3::uuid = any(office.office_chat_member_prefs.bookmarks) then office.office_chat_member_prefs.bookmarks
            when coalesce(cardinality(office.office_chat_member_prefs.bookmarks), 0) >= 500 then office.office_chat_member_prefs.bookmarks[2:] || $3::uuid
            else office.office_chat_member_prefs.bookmarks || $3::uuid end
          returning bookmarks`, [room.id, auth.accountId, id, on])
      return json(200, { ok: true, bookmarks: Array.isArray(r.rows[0]?.bookmarks) ? (r.rows[0].bookmarks as unknown[]).map(String) : [] })
    }
    case 'bookmarks': {
      const r = await q(db, `select ${msgCols(true)} from office.office_chat_messages m where m.room_id = $1 and m.deleted_at is null and ${VIS_M}
          and m.id = any(coalesce((select bookmarks from office.office_chat_member_prefs where room_id = $1 and member_id = $2), '{}'::uuid[]))
          order by ${EFF_M} desc limit 500`, [room.id, auth.accountId])
      return json(200, { ok: true, messages: r.rows.map((x) => messageOf(x, new Map())) })
    }
    case 'scheduled': {
      const r = await q(db, `select ${msgCols(true)} from office.office_chat_messages where room_id = $1 and sender_id = $2 and deleted_at is null and scheduled_at > now()
          order by scheduled_at asc limit 100`, [room.id, auth.accountId])
      return json(200, { ok: true, messages: r.rows.map((x) => messageOf(x, new Map())) })
    }
  }
  return null
}

async function actRoomCreate(db: DiDb, auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response> {
  const name = roomName(body.name)
  if (!name) return json(400, { ok: false, code: 'BAD_NAME', error: '채팅방 이름을 적어 주세요' })
  const r = await q(db, `insert into office.office_chat_rooms (name, created_by, created_by_name) values ($1, $2, $3) returning id`, [name, auth.accountId, auth.name])
  const id = String(r.rows[0].id)
  await upsertRead(db, id, auth.accountId)
  return json(200, { ok: true, room_id: id })
}

/**
 * 1:1 열기(00390) — 같은 두 사람 = 늘 같은 방(살아 있는 것 하나 · uq_office_chat_rooms_dm). 없으면 만든다(동시에 열어도 하나 — on conflict 뒤 다시 찾기).
 * 상대 = 사내 채팅을 쓰는 다른 사내 계정만(officeMembers) · 나 자신 = 400(나와의 채팅은 '나에게'). 내 '나가기' 표지는 지운다(다시 목록에).
 * 🔒 private_owner = 방 id(마이그레이션 주석 — 1:1 을 모르는 코드엔 닫힌 방).
 */
async function actDmOpen(db: DiDb, auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response> {
  const peer = uuidOf(body.member_id)
  if (!peer) return json(400, { ok: false, code: 'BAD_ID', error: '상대를 골라 주세요' })
  if (peer === auth.accountId.toLowerCase()) return json(400, { ok: false, code: 'SELF', error: '나와의 채팅은 \'나에게\'로 보내 주세요' })
  const target = (await officeMembers(db)).find((m) => m.id === peer)
  if (!target) return json(404, { ok: false, code: 'NO_MEMBER', error: '사내 채팅을 쓰지 않는 계정이에요' })
  const find = async () => (await q(db, `select id from office.office_chat_rooms
      where dm_a = least($1::uuid, $2::uuid) and dm_b = greatest($1::uuid, $2::uuid) and deleted_at is null limit 1`, [auth.accountId, peer])).rows[0]
  let created = false
  let row = await find()
  if (!row) {
    const id = randomUUID()
    const name = clip(`${auth.name}, ${target.name}`, OFFICE_ROOM_NAME_MAX) || OFFICE_DM_ROOM_NAME
    const ins = await q(db, `insert into office.office_chat_rooms (id, name, created_by, created_by_name, private_owner, dm_a, dm_b)
        values ($1::uuid, $2, $3::uuid, $4, $1::uuid, least($3::uuid, $5::uuid), greatest($3::uuid, $5::uuid))
        on conflict (dm_a, dm_b) where dm_a is not null and deleted_at is null do nothing returning id`, [id, name, auth.accountId, auth.name, peer])
    if (ins.rows[0]) { row = ins.rows[0]; created = true } else row = await find()
  }
  if (!row) return json(503, { ok: false, code: 'DB', error: '1:1 채팅을 열지 못했어요' })
  const roomId = String(row.id)
  await q(db, `update office.office_chat_member_prefs set left_at = null, updated_at = now() where room_id = $1 and member_id = $2 and left_at is not null`, [roomId, auth.accountId])
  await upsertRead(db, roomId, auth.accountId)
  return json(200, { ok: true, room_id: roomId, created })
}

async function actRoomUpdate(db: DiDb, auth: OfficeAuthed, room: RoomRow, body: Record<string, unknown>): Promise<Response> {
  // 00372 자동응답 켜고 끄기 — 사장만 · 나와의 채팅 제외 · 표 없으면 503(다른 칸 바꾸기 전에 먼저 막는다)
  if ('auto_reply' in body) {
    if (typeof body.auto_reply !== 'boolean') return json(400, { ok: false, code: 'BAD', error: 'auto_reply 는 참/거짓이에요' })
    if (!canHandOff(auth.loginId)) return json(403, { ok: false, code: 'FORBIDDEN', error: '자동응답은 사장 계정만 켜고 끌 수 있어요' })
    if (room.is_memo) return json(400, { ok: false, code: 'PRIVATE', error: '나와의 채팅에는 자동응답을 켤 수 없어요' })
    if (room.is_dm) return json(400, { ok: false, code: 'PRIVATE', error: '1:1 채팅에는 자동응답을 켤 수 없어요' })
    if (!(await officeSchema(db)).auto) return json(503, { ok: false, code: 'NOT_READY_372', error: '자동응답 표(00372)가 아직 없어요 — 준비 중' })
  }
  if ('name' in body) {
    if (room.is_dm) return json(400, { ok: false, code: 'DM', error: '1:1 채팅 이름은 상대 이름이에요' })
    const name = roomName(body.name)
    if (!name) return json(400, { ok: false, code: 'BAD_NAME', error: '채팅방 이름을 적어 주세요' })
    if (room.is_default && !canHandOff(auth.loginId)) return json(403, { ok: false, code: 'FORBIDDEN', error: '기본 채팅방 이름은 사장만 바꿀 수 있어요' })
    await q(db, `update office.office_chat_rooms set name = $2, updated_at = now() where id = $1`, [room.id, name])
  }
  if ('notice_message_id' in body) {
    const mid = body.notice_message_id == null ? null : uuidOf(body.notice_message_id)
    if (body.notice_message_id != null && !mid) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 이상해요' })
    if (mid) {
      const ok = await q(db, `select 1 from office.office_chat_messages where id = $1 and room_id = $2 and deleted_at is null and ${VIS}`, [mid, room.id])
      if (!ok.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 글이에요' })
    }
    await q(db, `update office.office_chat_rooms set notice_message_id = $2, updated_at = now() where id = $1`, [room.id, mid])
  }
  if ('auto_reply' in body) {
    await q(db, `update office.office_chat_rooms set auto_reply = $2, auto_reply_by = $3, auto_reply_at = now(), updated_at = now() where id = $1`,
      [room.id, body.auto_reply === true, auth.loginId])
  }
  return json(200, { ok: true })
}

async function actPrefs(db: DiDb, auth: OfficeAuthed, room: RoomRow, body: Record<string, unknown>): Promise<Response> {
  const b = (k: string) => (typeof body[k] === 'boolean' ? (body[k] as boolean) : null)
  const setWall = 'wallpaper' in body
  const wall = body.wallpaper == null || body.wallpaper === 'default' ? null : String(body.wallpaper)
  if (wall !== null && !/^[a-z0-9-]{1,24}$/.test(wall)) return json(400, { ok: false, code: 'BAD', error: '배경 값이 이상해요' })
  // 나가기: leave = 새 글이 오면 다시 보임(카톡 1:1 처럼) · reject = 초대 거부 및 나가기(다시 안 보임)
  const left = body.left === 'leave' ? 'now' : body.left === 'reject' ? 'infinity' : null
  if (left && room.is_default) return json(400, { ok: false, code: 'DEFAULT_ROOM', error: '기본 채팅방은 나갈 수 없어요' })
  // 1:1 '초대 거부'(영영 안 보임)는 상대에겐 말없는 차단이 된다(보낸 글이 늘 '1') — 나가기만
  if (body.left === 'reject' && room.is_dm) return json(400, { ok: false, code: 'DM', error: '1:1 채팅은 나가기만 할 수 있어요' })
  const r = await q(db, `insert into office.office_chat_member_prefs (room_id, member_id, muted, favorite, input_locked, wallpaper, left_at)
      values ($1, $2, coalesce($3::boolean, false), coalesce($4::boolean, false), coalesce($5::boolean, false), $6, $7::timestamptz)
      on conflict (room_id, member_id) do update set
        muted = coalesce($3::boolean, office.office_chat_member_prefs.muted),
        favorite = coalesce($4::boolean, office.office_chat_member_prefs.favorite),
        input_locked = coalesce($5::boolean, office.office_chat_member_prefs.input_locked),
        wallpaper = case when $8::boolean then $6 else office.office_chat_member_prefs.wallpaper end,
        left_at = case when $7::timestamptz is not null then $7::timestamptz else office.office_chat_member_prefs.left_at end,
        updated_at = now()
      returning muted, favorite, input_locked, wallpaper, bookmarks`,
  [room.id, auth.accountId, b('muted'), b('favorite'), b('input_locked'), setWall ? wall : null, left, setWall])
  // 다시 들어온(새 글로 되살아난) 방에서 설정을 바꾸면 나감 표지는 그대로 두되, 읽음은 지금으로
  if (left) await upsertRead(db, room.id, auth.accountId)
  const x = r.rows[0] ?? {}
  const prefs: OfficeRoomPrefs = {
    muted: x.muted === true, favorite: x.favorite === true, input_locked: x.input_locked === true,
    wallpaper: x.wallpaper == null ? null : String(x.wallpaper), bookmarks: Array.isArray(x.bookmarks) ? (x.bookmarks as unknown[]).map(String) : [],
  }
  return json(200, { ok: true, prefs })
}

async function actReact(db: DiDb, auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  const emoji = String(body.emoji ?? '')
  if (!id || !OFFICE_EMOJI_RX.test(emoji)) return json(400, { ok: false, code: 'BAD', error: '공감 값이 이상해요' })
  const out = await withTx(db, async (c) => {
    const r = await q(c, `select m.reactions from office.office_chat_messages m join office.office_chat_rooms r on r.id = m.room_id
        where m.id = $1 and m.deleted_at is null and ${VIS_M} and r.deleted_at is null and ${roomAccessSql('r', '$2')} for update of m`, [id, auth.accountId])
    if (!r.rows[0]) return null
    const next = toggleReaction(normalizeReactions(r.rows[0].reactions), emoji, auth.accountId)
    await q(c, `update office.office_chat_messages set reactions = $2::jsonb, updated_at = now() where id = $1`, [id, JSON.stringify(next)])
    return next
  }, '4s')
  if (!out) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 글이에요' })
  return json(200, { ok: true, reactions: out })
}

async function actSearch(db: DiDb, room: RoomRow, body: Record<string, unknown>, v2: boolean): Promise<Response> {
  const text = noNul(String(body.q ?? '')).trim().slice(0, 100)
  if (!text) return json(200, { ok: true, hits: [] })
  const like = `%${text.replace(/[\\%_]/g, (c) => `\\${c}`)}%`
  const eff = effSql(v2)
  const r = await q(db, `select id, ${eff} as at from office.office_chat_messages where room_id = $1 and deleted_at is null and ${visibleSql(v2)}
      and (body ilike $2 escape '\\' or (coalesce(attachment ->> 'kind', '') <> 'gif' and (attachment ->> 'name') ilike $2 escape '\\')) order by ${eff} desc limit 300`, [room.id, like])
  return json(200, { ok: true, hits: r.rows.map((x) => ({ id: String(x.id), at: iso(x.at) })) })
}

async function actMedia(db: DiDb, deps: OfficeDeps, room: RoomRow, body: Record<string, unknown>, v2: boolean): Promise<Response> {
  const kind = body.kind === 'file' ? 'file' : body.kind === 'link' ? 'link' : 'image'
  const eff = effSql(v2)
  // video:true(서랍 '사진/동영상' · 모아 보기) = 동영상(저장 꼴 file)을 사진 칸에 넣고 파일 칸에서 뺀다(261116). 안 주면(+ 시트 최근 사진 · 사내 파일함) 예전 그대로
  const withVideo = body.video === true
  const where = kind === 'link' ? `body ~* 'https?://'`
    : withVideo && kind === 'image' ? `(attachment ->> 'kind' = 'image' or ${videoSql()})`
      : withVideo && kind === 'file' ? `(attachment ->> 'kind' = 'file' and not ${videoSql()})`
        : `attachment ->> 'kind' = '${kind}'`
  const r = await q(db, `select ${msgCols(v2)} from office.office_chat_messages where room_id = $1 and deleted_at is null and ${visibleSql(v2)} and ${where}
      order by ${eff} desc limit ${kind === 'image' ? 120 : 100}`, [room.id])
  const urls = kind === 'link' ? new Map<string, string>() : await signFor(deps.storage, r.rows)
  const items = r.rows.map((x) => {
    const m = messageOf(x, urls)
    return kind === 'link' ? { ...m, links: extractLinks(m.body) } : m
  })
  return json(200, { ok: true, items })
}

async function actDays(db: DiDb, room: RoomRow, v2: boolean): Promise<Response> {
  const eff = effSql(v2)
  const r = await q(db, `select to_char(${eff} at time zone 'Asia/Seoul', 'YYYY-MM-DD') as d, min(${eff}) as first, count(*)::int as n
      from office.office_chat_messages where room_id = $1 and deleted_at is null and ${visibleSql(v2)} group by 1 order by 1 desc limit 400`, [room.id])
  return json(200, { ok: true, days: r.rows.map((x) => ({ day: String(x.d), first: iso(x.first), count: Number(x.n) })) })
}

async function actExport(db: DiDb, room: RoomRow, v2: boolean): Promise<Response> {
  const eff = effSql(v2)
  const r = await q(db, `select sender_name, body, attachment, created_at${v2 ? ', scheduled_at' : ''} from office.office_chat_messages
      where room_id = $1 and deleted_at is null and ${visibleSql(v2)} order by ${eff} asc limit 20000`, [room.id], 15_000)
  const saved = new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 16).replace('T', ' ')
  const lines = [`${room.name} 사내 채팅 대화`, `저장한 날짜 : ${saved}`, '']
  for (const x of r.rows) {
    lines.push(exportLine({ sender_name: String(x.sender_name ?? ''), body: String(x.body ?? ''), created_at: iso(x.created_at) ?? '', scheduled_at: iso(x.scheduled_at), attachment: attachmentOf(x.attachment) }))
  }
  const safe = room.name.replace(/[\\/:*?"<>|]+/g, '_').slice(0, 40) || '사내채팅'
  return json(200, { ok: true, text: lines.join('\n'), name: `${safe}_대화_${saved.slice(0, 10)}.txt`, count: r.rows.length })
}

async function actScheduleEdit(db: DiDb, auth: OfficeAuthed, body: Record<string, unknown>, action: string): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  if (action === 'schedule_cancel') {
    const r = await q(db, `update office.office_chat_messages set deleted_at = now(), updated_at = now()
        where id = $1 and sender_id = $2 and deleted_at is null and scheduled_at > now() returning id`, [id, auth.accountId])
    if (!r.rows[0]) return json(409, { ok: false, code: 'STATE', error: '이미 보냈거나 없는 예약이에요' })
    return json(200, { ok: true })
  }
  const sets: string[] = []
  const vals: unknown[] = [id, auth.accountId]
  if (typeof body.text === 'string') {
    const text = noNul(body.text).replace(/\r\n/g, '\n').trim()
    if (!text) return json(400, { ok: false, code: 'EMPTY', error: '빈 글이에요' })
    if (text.length > OFFICE_TEXT_MAX) return json(400, { ok: false, code: 'TOO_LONG', error: `${OFFICE_TEXT_MAX}자까지` })
    vals.push(text)
    sets.push(`body = $${vals.length}`)
    const cat = classifyCategory(text)
    vals.push(cat, cat === 'free' ? 'default' : 'rule')
    sets.push(`category = case when category_source = 'user' then category else $${vals.length - 1} end`, `category_source = case when category_source = 'user' then 'user' else $${vals.length} end`)
  }
  if (body.scheduled_at) {
    const t = new Date(String(body.scheduled_at)).getTime()
    const now = Date.now()
    if (!Number.isFinite(t) || t < now + OFFICE_SCHEDULE_MIN_MS - 5_000 || t > now + OFFICE_SCHEDULE_MAX_MS) return json(400, { ok: false, code: 'BAD_TIME', error: '예약은 1분 뒤부터 1년 안으로 정해 주세요' })
    vals.push(new Date(t).toISOString())
    sets.push(`scheduled_at = $${vals.length}`)
  }
  if (!sets.length) return json(400, { ok: false, code: 'EMPTY', error: '바꿀 게 없어요' })
  // GIF 예약에 글을 붙이지 못한다 — 보내기와 같은 'GIF 는 글 없이'(글이 붙으면 분석도 안 되고 AI 묻기가 다시 생겼다, 리뷰). 같은 UPDATE 조건으로 막는다
  const textEdit = typeof body.text === 'string'
  const r = await q(db, `update office.office_chat_messages set ${sets.join(', ')}, updated_at = now()
      where id = $1 and sender_id = $2 and deleted_at is null and scheduled_at > now() + interval '5 seconds'${textEdit ? ` and coalesce(attachment ->> 'kind', '') <> 'gif'` : ''} returning ${msgCols(true)}`, vals)
  if (!r.rows[0]) {
    if (textEdit) {
      const g = await q(db, `select 1 from office.office_chat_messages where id = $1 and sender_id = $2 and deleted_at is null and attachment ->> 'kind' = 'gif'`, [id, auth.accountId])
      if (g.rows[0]) return json(400, { ok: false, code: 'BAD_GIF', error: 'GIF 예약에는 글을 붙일 수 없어요' })
    }
    return json(409, { ok: false, code: 'STATE', error: '이미 보냈거나 없는 예약이에요' })
  }
  return json(200, { ok: true, message: messageOf(r.rows[0], new Map()) })
}

/** 나에게 — 나와의 채팅(없으면 만든다)으로 글을 복사. 분석은 하지 않는다(일정·이슈·계정이 두 번 생기지 않게). */
async function actMemo(db: DiDb, deps: OfficeDeps, auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const src = await q(db, `select m.body, m.attachment, m.image_summary, m.category from office.office_chat_messages m join office.office_chat_rooms r on r.id = m.room_id
      where m.id = $1 and m.deleted_at is null and ${VIS_M} and r.deleted_at is null and ${roomAccessSql('r', '$2')}`, [id, auth.accountId])
  const s = src.rows[0]
  if (!s) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 글이에요' })
  let roomId: string
  const ex = await q(db, `select id from office.office_chat_rooms where private_owner = $1 and deleted_at is null limit 1`, [auth.accountId])
  if (ex.rows[0]) roomId = String(ex.rows[0].id)
  else {
    const mk = await q(db, `insert into office.office_chat_rooms (name, created_by, created_by_name, private_owner) values ($1, $2, $3, $2)
        on conflict (private_owner) where private_owner is not null and deleted_at is null do nothing returning id`, [OFFICE_MEMO_ROOM_NAME, auth.accountId, auth.name])
    if (mk.rows[0]) roomId = String(mk.rows[0].id)
    else {
      const again = await q(db, `select id from office.office_chat_rooms where private_owner = $1 and deleted_at is null limit 1`, [auth.accountId])
      if (!again.rows[0]) return json(503, { ok: false, code: 'DB', error: '나와의 채팅을 만들지 못했어요' })
      roomId = String(again.rows[0].id)
    }
  }
  await q(db, `insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, attachment, image_summary, ai_status)
      values ($1, $2, $3, $4, $5, $6, 'default', $7::jsonb, $8, 'skipped')`,
  [roomId, auth.accountId, auth.loginId, auth.name, String(s.body ?? ''), String(s.category ?? 'free'), s.attachment == null ? null : JSON.stringify(s.attachment), s.image_summary ?? null])
  await upsertRead(db, roomId, auth.accountId)
  void deps
  return json(200, { ok: true, room_id: roomId })
}

// ── AI ─────────────────────────────────────────────────────────────────────

function geminiEnv(deps: OfficeDeps) {
  return deps.gemini ?? readGeminiEnv(deps.env ?? process.env)
}

/**
 * 되돌릴 수 있게 가리기 — redactSecrets 는 짝 없는 비번을 '⟦PW?⟧'(번호 없음)로 지워 되돌릴 수 없다.
 * 입력창으로 돌아가는 글(맞춤법·번역)은 그 자리도 번호 표식으로 바꿔 원래 값으로 되돌린다.
 */
export function redactReversible(text: string): { text: string; refs: Map<string, string> } {
  const red = redactSecrets(text)
  if (!red.text.includes('⟦PW?⟧')) return red
  const refs = new Map(red.refs)
  let out = text
  for (const [ref, secret] of red.refs) out = out.split(secret).join(ref)
  let i = refs.size
  out = out.replace(/((?:비번|비밀번호|패스워드|password|passwd|pw)\s*[:：=]?\s*)(?!⟦PW)([^\s|,]{3,64})/gi, (_m, k: string, secret: string) => {
    const ref = `⟦PW${++i}⟧`
    refs.set(ref, secret)
    return `${k}${ref}`
  })
  return { text: out, refs }
}

/** 표식 → 원래 비번(화면 입력창으로 돌아가는 글이라) */
const unredact = (s: string, refs: Map<string, string>) => {
  let out = s
  for (const [ref, secret] of refs) out = out.split(ref).join(secret)
  return out
}

const TOO_LONG_AI = () => json(400, { ok: false, code: 'TOO_LONG', error: `${OFFICE_AI_TEXT_MAX}자까지 검사·번역할 수 있어요` })

async function actSpell(deps: OfficeDeps, body: Record<string, unknown>): Promise<Response> {
  // 잘라서 검사하면 '적용'이 뒤를 지운다(리뷰 D) — 자르지 않고 거절
  const text = noNul(String(body.text ?? '')).replace(/\r\n/g, '\n')
  if (text.length > OFFICE_AI_TEXT_MAX) return TOO_LONG_AI()
  if (!text.trim()) return json(200, { ok: true, result: { original: text, corrected: text, edits: [], ai: false } })
  const env = geminiEnv(deps)
  if (!env.key) return json(200, { ok: true, result: { original: text, corrected: text, edits: [], ai: false }, note: 'AI 키가 없어 검사하지 못했어요' })
  const red = redactReversible(text)
  const ai = await callGemini({ system: SPELL_SYSTEM, user: `<text>\n${red.text}\n</text>`, env, fetchImpl: deps.fetchImpl, budgetMs: 12_000, maxOutputTokens: 2048 })
  const p = ai.ok ? parseSpell(ai.text, red.text) : null
  if (!p) return json(200, { ok: true, result: { original: text, corrected: text, edits: [], ai: false }, note: ai.ok ? '검사 결과를 읽지 못했어요' : 'AI 가 잠깐 바빠요' })
  return json(200, {
    ok: true,
    result: { original: text, corrected: unredact(p.corrected, red.refs), edits: p.edits.map((e) => ({ ...e, from: unredact(e.from, red.refs), to: unredact(e.to, red.refs) })), ai: true },
  })
}

async function actTranslate(deps: OfficeDeps, body: Record<string, unknown>): Promise<Response> {
  const text = noNul(String(body.text ?? '')).replace(/\r\n/g, '\n')
  if (text.length > OFFICE_AI_TEXT_MAX) return TOO_LONG_AI()
  if (!text.trim()) return json(400, { ok: false, code: 'EMPTY', error: '번역할 글이 없어요' })
  const env = geminiEnv(deps)
  if (!env.key) return json(503, { ok: false, code: 'NO_AI', error: 'AI 키가 없어 번역하지 못했어요' })
  const red = redactReversible(text)
  const ai = await callGemini({ system: TRANSLATE_SYSTEM, user: `<text>\n${red.text}\n</text>`, env, fetchImpl: deps.fetchImpl, budgetMs: 12_000, maxOutputTokens: 2048 })
  const p = ai.ok ? parseTranslate(ai.text) : null
  if (!p) return json(502, { ok: false, code: 'AI', error: 'AI 가 잠깐 바빠요 — 다시 눌러 주세요' })
  return json(200, { ok: true, text: unredact(p.text, red.refs), to: p.to ?? (looksKorean(text) ? 'en' : 'ko') })
}

async function actAsk(db: DiDb, deps: OfficeDeps, auth: OfficeAuthed, body: Record<string, unknown>, v2: boolean): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const vis = visibleSql(v2, 'm.')
  const r = await q(db, `select m.room_id, m.body, m.sender_name, m.image_summary, m.attachment, m.created_at from office.office_chat_messages m join office.office_chat_rooms r on r.id = m.room_id
      where m.id = $1 and m.deleted_at is null and ${vis} ${v2 ? `and r.deleted_at is null and ${roomAccessSql('r', '$2')}` : ''}`, v2 ? [id, auth.accountId] : [id])
  const m = r.rows[0]
  if (!m) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 글이에요' })
  // GIF 만 있는 글은 AI 가 볼 게 없다(GIF 는 AI 로 보내지 않는다, 261116)
  if (!String(m.body ?? '').trim() && (m.attachment as Record<string, unknown> | null)?.kind === 'gif') return json(400, { ok: false, code: 'GIF', error: 'GIF 는 AI 가 보지 않아요' })
  const before = await q(db, `select sender_name, body from office.office_chat_messages where room_id = $1 and deleted_at is null and ${visibleSql(v2)} and created_at < $2
      order by created_at desc limit 6`, [m.room_id, m.created_at])
  const env = geminiEnv(deps)
  if (!env.key) return json(503, { ok: false, code: 'NO_AI', error: 'AI 키가 없어 설명하지 못했어요' })
  const ctx = before.rows.reverse().map((x) => `${String(x.sender_name ?? '')}: ${clip(redactSecrets(String(x.body ?? '')).text, 300)}`).join('\n')
  const att = attachmentOf(m.attachment)
  const msg = [redactSecrets(String(m.body ?? '')).text, att ? `[첨부] ${att.name}` : '', m.image_summary ? `[이미지 AI 요약] ${String(m.image_summary)}` : ''].filter(Boolean).join('\n')
  const ai = await callGemini({ system: ASK_SYSTEM, user: `<before>\n${ctx}\n</before>\n<msg sender="${String(m.sender_name ?? '').replace(/["<>]/g, '')}">\n${clip(msg, 3000)}\n</msg>`, env, fetchImpl: deps.fetchImpl, budgetMs: 15_000, maxOutputTokens: 1024 })
  const answer = ai.ok ? parseAnswer(ai.text) : null
  if (!answer) return json(502, { ok: false, code: 'AI', error: 'AI 가 잠깐 바빠요 — 다시 눌러 주세요' })
  return json(200, { ok: true, answer })
}

async function actSummarize(db: DiDb, deps: OfficeDeps, room: RoomRow, v2: boolean): Promise<Response> {
  const eff = effSql(v2)
  const r = await q(db, `select sender_name, body, attachment, ${eff} as at from office.office_chat_messages where room_id = $1 and deleted_at is null and ${visibleSql(v2)}
      order by ${eff} desc limit 120`, [room.id])
  if (!r.rows.length) return json(200, { ok: true, summary: { summary: '아직 대화가 없어요.', decisions: [], todos: [], schedule: [] }, count: 0 })
  const env = geminiEnv(deps)
  if (!env.key) return json(503, { ok: false, code: 'NO_AI', error: 'AI 키가 없어 정리하지 못했어요' })
  const lines = r.rows.reverse().map((x) => {
    const t = new Date(new Date(String(iso(x.at))).getTime() + 9 * 3600_000).toISOString().slice(5, 16).replace('T', ' ')
    const att = attachmentOf(x.attachment)
    return `${t} ${String(x.sender_name ?? '')} : ${clip(redactSecrets(String(x.body ?? '')).text, 400)}${att ? ` [첨부 ${att.name}]` : ''}`
  })
  const ai = await callGemini({ system: SUMMARY_SYSTEM, user: `<chat room="${room.name.replace(/["<>]/g, '')}">\n${clip(lines.join('\n'), 24_000)}\n</chat>`, env, fetchImpl: deps.fetchImpl, budgetMs: 25_000, maxOutputTokens: 2048 })
  const p = ai.ok ? parseSummary(ai.text) : null
  if (!p) return json(502, { ok: false, code: 'AI', error: 'AI 가 잠깐 바빠요 — 다시 눌러 주세요' })
  return json(200, { ok: true, summary: p, count: r.rows.length })
}
