/**
 * 사내 채팅 서버 공용 손잡이 — server.ts(1단계 action) · room-server.ts(2단계 00369 action)가 같이 쓴다. 서버 전용.
 *  · 응답 꼴(json) · id/글 정리 · **2단계 표 유무 판정(officeSchema)** · 대화상대 목록(officeMembers) · 방 들여보내기(resolveRoom)
 * ⚠ 풀 안전(메모리 onelinesolution-pooler-safety): 세션 SET 없음 · 질의마다 시간 상한(q) · 판정·대화상대는 프로세스 캐시로 질의 수를 줄인다.
 */
import { iso, pgCode, q, type DiQueryable } from '../shims/db'
import { canHandOff, canUseOffice } from './access'
import { OFFICE_ROOM_DEFAULT, type OfficeMember } from './contract'

export const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } })

export const uuidOf = (v: unknown) => {
  const s = String(v ?? '').trim().toLowerCase()
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(s) ? s : null
}
export const noNul = (s: string) => s.replace(/\u0000/g, '')
export const clip = (s: string, n: number) => (s.length > n ? `${s.slice(0, n - 1)}…` : s)

/**
 * 프리티풀: 사내 계정 login_id = 이메일 · 없으면 전화번호 숫자 · 없으면 users.id(staff-server staff_add).
 * 화면·글(sender_login)·대화상대 목록에 나가는 값은 이것 — 전화번호 꼴이면 가린다(010-****-1234). 이메일·그 밖은 소문자 그대로.
 */
export function loginLabel(v: unknown): string {
  const s = String(v ?? '').trim().toLowerCase()
  return /^[+\d][\d\s-]{7,}$/.test(s) ? maskPhone(s) : s
}

/** 전화번호 가리기 — 010-****-1234(앞 3 · 끝 4만). +82 는 0 으로. 숫자가 너무 짧으면 '***' */
export function maskPhone(v: unknown): string {
  let d = String(v ?? '').replace(/\D/g, '')
  if (d.startsWith('82') && d.length >= 11) d = `0${d.slice(2)}`
  if (d.length < 8) return d ? '***' : ''
  return `${d.slice(0, 3)}-****-${d.slice(-4)}`
}

export type OfficeAuthed = { ok: true; accountId: string; loginId: string; name: string }

// ── 2단계(00369) 표 유무 — 켜졌으면 10분, 꺼졌으면 30초마다 다시 본다(적용 직후 1분 안에 켜진다) ──────────────
// auto = 자동응답 칸·표(00372 — rooms.auto_reply · messages.auto_reply · office_chat_bot_threads). 2단계가 켜져도 auto 가 없으면 30초마다 다시 본다.
// dm = 1:1 대화 칸·색인(00390 — rooms.dm_a · dm_b · uq_office_chat_rooms_dm). 1:1 **열기**(dm_open)만 이것에 기댄다 — 읽기·판정은 to_jsonb 라 칸 유무와 무관(roomAccessSql).
type SchemaState = { v2: boolean; auto: boolean; dm: boolean; at: number }
let schemaCache: SchemaState | null = null
const schemaTtl = (s: SchemaState) => (s.v2 && s.auto && s.dm ? 600_000 : 30_000)

/** 자동응답 칸·표(00372)가 있다고 본 적이 있나 — msgCols 처럼 동기로 칸 목록을 짜는 곳용(officeSchema 를 한 번은 거친 요청 안에서만 믿을 것) */
export function officeAutoReady(): boolean {
  return schemaCache?.v2 === true && schemaCache.auto === true
}

export function resetOfficeSchema(): void {
  schemaCache = null
}

/**
 * 판정이 **실패**(풀 대기 시간 초과·연결 오류)하면 v2=false 로 캐시하지 않는다 — 그러면 30초 동안 예약 글이 바로 나가고 방이 '없어졌다'로 닫혔다(리뷰 C).
 * 앞서 본 값이 있으면 그 값을 쓰고 곧(5초 뒤) 다시 보며, 처음부터 못 보면 오류를 던져 503(DB)으로 끝낸다(화면은 다음 폴에 다시).
 */
export async function officeSchema(db: DiQueryable): Promise<{ v2: boolean; auto: boolean; dm: boolean }> {
  const now = Date.now()
  if (schemaCache && now - schemaCache.at < schemaTtl(schemaCache)) return { v2: schemaCache.v2, auto: schemaCache.auto, dm: schemaCache.dm }
  let v2: boolean
  let auto: boolean
  let dm: boolean
  try {
    const r = await q(db, `select
        (select count(*) from information_schema.columns where table_schema = 'office' and table_name = 'office_chat_messages'
          and column_name in ('reply_to_id', 'reactions', 'mentions', 'scheduled_at'))::int as mcols,
        (select count(*) from information_schema.columns where table_schema = 'office' and table_name = 'office_chat_rooms'
          and column_name in ('notice_message_id', 'created_by', 'created_by_name', 'deleted_at', 'private_owner', 'updated_at'))::int as rcols,
        to_regclass('office.office_chat_reads') is not null as reads,
        to_regclass('office.office_chat_member_prefs') is not null as prefs,
        (select count(*) from information_schema.columns where table_schema = 'office' and column_name = 'auto_reply'
          and table_name in ('office_chat_rooms', 'office_chat_messages'))::int as acols,
        to_regclass('office.office_chat_bot_threads') is not null as bot,
        (select count(*) from information_schema.columns where table_schema = 'office' and table_name = 'office_chat_rooms'
          and column_name in ('dm_a', 'dm_b'))::int as dcols,
        to_regclass('office.uq_office_chat_rooms_dm') is not null as dmidx`)
    const x = r.rows[0] ?? {}
    v2 = Number(x.mcols) === 4 && Number(x.rcols) === 6 && x.reads === true && x.prefs === true
    auto = v2 && Number(x.acols) === 2 && x.bot === true
    // 색인까지 — dm_open 의 on conflict (dm_a, dm_b) 는 그 색인이 없으면 42P10(칸 없음 판정 밖)
    dm = v2 && Number(x.dcols) === 2 && x.dmidx === true
  } catch (e) {
    if (schemaCache) {
      schemaCache = { ...schemaCache, at: now - schemaTtl(schemaCache) + 5_000 }
      return { v2: schemaCache.v2, auto: schemaCache.auto, dm: schemaCache.dm }
    }
    throw e
  }
  schemaCache = { v2, auto, dm, at: now }
  return { v2, auto, dm }
}

/** 칸/표가 없다는 오류(되돌린 마이그레이션 등) — 판정 캐시를 버리고 다음 요청이 다시 보게 */
export function isSchemaMissing(e: unknown): boolean {
  const c = pgCode(e)
  if (c === '42703' || c === '42P01') { resetOfficeSchema(); return true }
  return false
}

// ── 대화상대 = 사내 채팅 권한이 있는 사내 계정 전부(1분 캐시) ─────────────────────────────
let memberCache: { list: OfficeMember[]; at: number } | null = null

export async function officeMembers(db: DiQueryable): Promise<OfficeMember[]> {
  const now = Date.now()
  if (memberCache && now - memberCache.at < 60_000) return memberCache.list
  // 프리티풀: root 는 늘 전부(staff_perms 를 안 본다) · login = loginLabel(전화번호 가림)
  const r = await q(db, `select m.id, m.login_id, m.nickname, case when m.is_root then null else to_jsonb(m) -> 'staff_perms' end as staff_perms
      from office.office_members m where m.is_active = true and m.deleted_at is null`)
  const list = r.rows
    .filter((x) => canUseOffice(String(x.login_id ?? ''), 'chat', x.staff_perms))
    .map((x) => ({ id: String(x.id), login: loginLabel(x.login_id), name: String(x.nickname ?? '').trim() || loginLabel(x.login_id) }))
    .sort((a, b) => (canHandOff(a.login) ? -1 : canHandOff(b.login) ? 1 : a.name.localeCompare(b.name, 'ko')))
  memberCache = { list, at: now }
  return list
}

export function resetMemberCache(): void {
  memberCache = null
}

// ── 방 ────────────────────────────────────────────────────────────────────

export type RoomRow = {
  id: string
  name: string
  is_default: boolean
  is_memo: boolean
  created_at: string
  created_by: string | null
  created_by_name: string | null
  notice_message_id: string | null
  rev: string
  /** 00372 자동응답 켜짐(칸이 없으면 false · 나와의 채팅·1:1 = 늘 false) */
  auto_reply: boolean
  /** 1:1 대화(00390) — 두 사람만 · name = 상대 이름(보는 사람 기준) */
  is_dm: boolean
  /** 1:1 두 사람 [dm_a, dm_b](1:1 아니면 null) */
  dm_members: [string, string] | null
  /** 1:1 상대 id(보는 사람 기준 · 1:1 아니면 null) */
  dm_peer: string | null
}

// ── 방 들여보내기 판정(SQL 한 곳) ───────────────────────────────────────────────
/*
 * 1:1 방(00390)은 private_owner = **자기 방 id** 로 저장한다 → 아래 판정을 모르는 질의(옛 코드·빠뜨린 곳)에선 '주인 없는 나와의 채팅' = 아무도 못 봄(닫힘).
 *  · roomAccessSql  = 내가 들어갈 수 있는 방: 공용 방 · 내 나와의 채팅 · 내가 낀 1:1
 *  · roomSharedSql  = 공용 방만(나와의 채팅·1:1 아님) — AI 분석·공용 판(계정·일정·이슈·QA)·자동응답은 이것만
 * dm 칸은 to_jsonb 로 읽는다 — 00390 적용 전(칸 없음)에도 질의가 돈다(그땐 1:1 방이 없다). t = 방 표 별칭(점 없이), me = 나(uuid 자리표, 예: '$2').
 */
export function roomAccessSql(t: string, me: string): string {
  return `(${t}.private_owner is null or ${t}.private_owner = ${me}::uuid or ${me}::uuid = (to_jsonb(${t}) ->> 'dm_a')::uuid or ${me}::uuid = (to_jsonb(${t}) ->> 'dm_b')::uuid)`
}
/** 공용 방 — private_owner 도 to_jsonb 로(00369 전 1단계 표에도 돈다: 칸 없음 = 공용) */
export function roomSharedSql(t: string): string {
  return `((to_jsonb(${t}) ->> 'private_owner') is null)`
}
/** 1:1 방 행인가(to_jsonb — 00390 전에도 돈다) */
export function roomDmSql(t: string): string {
  return `((to_jsonb(${t}) ->> 'dm_a') is not null)`
}

/** 방 행(dm_a·dm_b·private_owner) → 1:1 두 사람 · 나와의 채팅 여부 */
export function roomKindOf(x: Record<string, unknown>, me: string): { is_dm: boolean; is_memo: boolean; dm_members: [string, string] | null; dm_peer: string | null } {
  const a = x.dm_a == null ? '' : String(x.dm_a).toLowerCase()
  const b = x.dm_b == null ? '' : String(x.dm_b).toLowerCase()
  if (a && b) return { is_dm: true, is_memo: false, dm_members: [a, b], dm_peer: me.toLowerCase() === a ? b : a }
  return { is_dm: false, is_memo: x.private_owner != null, dm_members: null, dm_peer: null }
}

/** 1:1 상대 이름(계정이 꺼지거나 지워져도 이름은 남는다 — 닉네임 없으면 로그인) */
export async function peerNameOf(db: DiQueryable, peerId: string): Promise<{ login: string; name: string } | null> {
  const r = await q(db, `select login_id, nickname from office.office_members where id = $1::uuid limit 1`, [peerId])
  const x = r.rows[0]
  if (!x) return null
  const login = loginLabel(x.login_id)
  return { login, name: String(x.nickname ?? '').trim() || login }
}

/**
 * room_id → 들어갈 수 있는 방(없음·지움·남의 나와의 채팅 = null). 생략 = 기본 방.
 * 1단계 서버(v2 아님)는 기본 방만.
 */
export async function resolveRoom(db: DiQueryable, auth: OfficeAuthed, raw: unknown, v2: boolean): Promise<RoomRow | null> {
  const id = raw == null || raw === '' ? OFFICE_ROOM_DEFAULT : uuidOf(raw)
  if (!id) return null
  if (!v2) {
    if (id !== OFFICE_ROOM_DEFAULT) return null
    const r = await q(db, `select id, name, created_at from office.office_chat_rooms where id = $1`, [id])
    const x = r.rows[0]
    if (!x) return null
    return { id, name: String(x.name ?? ''), is_default: true, is_memo: false, created_at: iso(x.created_at) ?? '', created_by: null, created_by_name: null, notice_message_id: null, rev: iso(x.created_at) ?? '', auto_reply: false, is_dm: false, dm_members: null, dm_peer: null }
  }
  // auto_reply·dm 칸은 to_jsonb 로 읽는다 — 00372·00390 전에도 같은 질의가 돈다(칸 없음 = false·null)
  const r = await q(db, `select r.id, r.name, r.created_at, r.created_by, r.created_by_name, r.notice_message_id, r.private_owner, r.updated_at,
        coalesce((to_jsonb(r) ->> 'auto_reply')::boolean, false) as auto_reply, to_jsonb(r) ->> 'dm_a' as dm_a, to_jsonb(r) ->> 'dm_b' as dm_b
      from office.office_chat_rooms r where r.id = $1 and r.deleted_at is null and ${roomAccessSql('r', '$2')}`, [id, auth.accountId])
  const x = r.rows[0]
  if (!x) return null
  const kind = roomKindOf(x, auth.accountId)
  // 1:1 이름 = 상대 이름(보는 사람 기준 — 닉네임이 바뀌어도 바로) · 내보내기 파일 이름·AI 정리 머리도 이 이름
  const peer = kind.dm_peer ? await peerNameOf(db, kind.dm_peer) : null
  return {
    id,
    name: peer?.name || String(x.name ?? ''),
    is_default: id === OFFICE_ROOM_DEFAULT,
    is_memo: kind.is_memo,
    is_dm: kind.is_dm,
    dm_members: kind.dm_members,
    dm_peer: kind.dm_peer,
    created_at: iso(x.created_at) ?? '',
    created_by: x.created_by == null ? null : String(x.created_by),
    created_by_name: x.created_by_name == null ? null : String(x.created_by_name),
    notice_message_id: x.notice_message_id == null ? null : String(x.notice_message_id),
    rev: iso(x.updated_at) ?? iso(x.created_at) ?? '',
    auto_reply: x.private_owner == null && !kind.is_dm && x.auto_reply === true,
  }
}

export const NO_ROOM = () => json(404, { ok: false, code: 'NO_ROOM', error: '없는 채팅방이에요' })
export const NEED_V2 = () => json(503, { ok: false, code: 'NOT_READY_V2', error: '이 기능은 준비 중이에요(00369 미적용)' })
export const NEED_DM = () => json(503, { ok: false, code: 'NOT_READY_DM', error: '1:1 채팅은 준비 중이에요(00390 미적용)' })

/** 실제 시각 식 — 2단계면 예약 시각을 먼저 */
export const effSql = (v2: boolean, alias = '') => (v2 ? `coalesce(${alias}scheduled_at, ${alias}created_at)` : `${alias}created_at`)
/** 지금 보이는 글(예약 시각 전 글은 아무도 못 본다) */
export const visibleSql = (v2: boolean, alias = '') => (v2 ? `(${alias}scheduled_at is null or ${alias}scheduled_at <= now())` : 'true')
