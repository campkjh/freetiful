/**
 * 프리티풀 사내 채팅 **전용 action** — 원라인에 없던 것(261208 이식 때 더함). server.ts handleOffice 가 넘긴다.
 *
 *  · office_me                         — 사내 계정 문(인증 전 · 사내 계정 아니어도 403 아님): { member:false } | { member:true, me:{id, login_id, nickname, is_root, perms} }
 *  · staff_list / staff_search{q} / staff_add{user_id} / staff_remove{id} / staff_set_perms{id, perms:{chat?, calendar?, admin?}} / staff_set_role{id, exec_role}
 *                                      — 사내 계정 관리. root(office_members.is_root)만, 아니면 403.
 *  · profile_get{employee_id?}         — 카톡형 프로필 팝업(이름·상태 없음 · 사진 = users.profileImageUrl https 만). 사내 계정만 볼 수 있다.
 *  · link_preview{url}                 — 채팅 링크 카드(원라인 /api/link-preview 규칙 그대로: 6시간·카드 없음 30분 기억 · 같은 주소 한 번만 · 사람마다 분당 40번).
 *
 * 사내 계정 = office.office_members(id = public.users.id). 권한 = staff_perms jsonb { chat?, calendar?, admin? } — root 는 늘 전부.
 * 전화번호는 응답에 그대로 내보내지 않는다(maskPhone — 010-****-1234). 로그에 이름·이메일·번호를 찍지 않는다.
 */
import { isTableMissing, iso, q, type DiDb, type DiQueryable } from './shims/db'
import { staffPermsObject } from './shims/staff-perms'
import { OFFICE_ROOM_DEFAULT } from './lib/contract'
import { json, loginLabel, maskPhone, noNul, resetMemberCache, uuidOf, type OfficeAuthed } from './lib/server-util'
import { SOCIAL } from '../common/admin-access'
import { cleanPreviewUrl, type LinkPreview } from './lib/link-preview'
import { fetchLinkPreview } from './lib/link-preview-server'

export const STAFF_ACTIONS = new Set(['staff_list', 'staff_search', 'staff_add', 'staff_remove', 'staff_set_perms', 'staff_set_role'])

type StaffAuth = OfficeAuthed & { isRoot: boolean }

const FORBIDDEN_ROOT = () => json(403, { ok: false, code: 'FORBIDDEN', error: '사내 계정 관리는 최고 관리자만 할 수 있어요' })

/** root = 전부 true · 그 밖 = staff_perms[기능] !== false(access.canUseOffice 와 같은 규칙) · 어드민만은 켠 사람만(=== true · common/admin-access.ts) */
export function permsOf(isRoot: boolean, staffPerms: unknown): { chat: boolean; calendar: boolean; admin: boolean } {
  if (isRoot) return { chat: true, calendar: true, admin: true }
  const p = staffPermsObject(staffPerms)
  return { chat: !p || p.chat !== false, calendar: !p || p.calendar !== false, admin: p?.admin === true }
}

/** https 사진 주소만(그 밖 = null) */
const httpsOnly = (v: unknown) => (typeof v === 'string' && /^https:\/\//i.test(v.trim()) ? v.trim() : null)
/** 프로필 사진 주소 — https 그대로 · 우리 업로드 상대경로(/uploads/…)는 웹 주소를 붙인다(웹이 /uploads 를 API 로 넘긴다) · 그 밖 = null */
const WEB_ORIGIN = (process.env.OFFICE_WEB_ORIGIN || 'https://freetiful.com').replace(/\/+$/, '')
const photoUrl = (v: unknown) => {
  if (typeof v !== 'string') return null
  const t = v.trim()
  if (/^\/uploads\/[^\s"'<>]+$/.test(t)) return `${WEB_ORIGIN}${t}`
  return httpsOnly(t)
}

// ── office_me (인증 전) ────────────────────────────────────────────────────────

export async function actOfficeMe(db: DiDb | null, userId: string | null | undefined): Promise<Response> {
  const id = uuidOf(userId)
  if (!userId) return json(401, { ok: false, code: 'LOGIN', error: '다시 로그인해 주세요' })
  if (!db || !id) return json(200, { ok: true, member: false })
  try {
    // 기본 키 한 번(색인)
    const r = await q(db, `select id, login_id, nickname, is_root, staff_perms, exec_role from office.office_members where id = $1 and is_active = true and deleted_at is null`, [id])
    const x = r.rows[0]
    if (!x) return json(200, { ok: true, member: false })
    const isRoot = x.is_root === true
    return json(200, {
      ok: true,
      member: true,
      me: { id: String(x.id), login_id: loginLabel(x.login_id), nickname: x.nickname == null ? null : String(x.nickname), is_root: isRoot, perms: permsOf(isRoot, x.staff_perms), exec_role: x.exec_role == null ? null : String(x.exec_role) },
    })
  } catch (e) {
    // office 스키마·표가 아직 없으면(0001 미적용) = 사내 계정 아님
    if (isTableMissing(e) || String((e as { code?: unknown })?.code ?? '') === '3F000') return json(200, { ok: true, member: false })
    return json(503, { ok: false, code: 'DB', error: 'DB 가 잠깐 흔들려요 — 잠시 뒤 다시' })
  }
}

// ── 사내 계정 관리(root) ───────────────────────────────────────────────────────

export async function handleStaffAction(action: string, db: DiDb, auth: StaffAuth, body: Record<string, unknown>): Promise<Response> {
  if (!auth.isRoot) return FORBIDDEN_ROOT()
  switch (action) {
    case 'staff_list': return staffList(db, auth)
    case 'staff_search': return staffSearch(db, body)
    case 'staff_add': return staffAdd(db, body)
    case 'staff_remove': return staffRemove(db, auth, body)
    case 'staff_set_perms': return staffSetPerms(db, body)
    case 'staff_set_role': return staffSetRole(db, body)
  }
  return json(400, { ok: false, code: 'BAD_ACTION', error: '모르는 action' })
}

function memberOf(x: Record<string, unknown>) {
  const isRoot = x.is_root === true
  return {
    id: String(x.id),
    login_id: loginLabel(x.login_id),
    nickname: x.nickname == null ? null : String(x.nickname),
    is_root: isRoot,
    is_active: x.is_active === true,
    perms: permsOf(isRoot, x.staff_perms),
    exec_role: x.exec_role == null ? null : String(x.exec_role),
    profile_image: photoUrl(x.profile_image),
    role: x.role == null ? null : String(x.role),
    created_at: iso(x.created_at),
  }
}

const MEMBER_SQL = `select m.id, m.login_id, m.nickname, m.is_root, m.is_active, m.staff_perms, m.exec_role, m.created_at, u."profileImageUrl" as profile_image, u.role::text as role
  from office.office_members m left join public.users u on u.id = m.id::text`

async function staffList(db: DiQueryable, auth: StaffAuth): Promise<Response> {
  const r = await q(db, `${MEMBER_SQL} where m.is_active = true and m.deleted_at is null order by m.is_root desc, m.created_at asc limit 500`)
  return json(200, { ok: true, me: { id: auth.accountId, is_root: auth.isRoot }, members: r.rows.map(memberOf) })
}

async function staffSearch(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const raw = noNul(String(body.q ?? '')).replace(/\s+/g, ' ').trim().slice(0, 60)
  if (raw.length < 2) return json(400, { ok: false, code: 'SHORT', error: '두 글자 이상 적어 주세요' })
  const like = `%${raw.replace(/[\\%_]/g, (c) => `\\${c}`)}%`
  const digits = raw.replace(/\D/g, '')
  const phoneLike = digits.length >= 3 ? `%${digits}%` : ''
  const r = await q(db, `select u.id, u.name, u.email, u.phone, u.role::text as role, u."profileImageUrl" as profile_image,
        exists (select 1 from office.office_members m where m.id::text = u.id and m.is_active = true and m.deleted_at is null) as member
      from public.users u
      where u."isActive" = true and u."isBanned" = false and u."deletedAt" is null and u."mergedToUserId" is null
        and (u.name ilike $1 escape '\\' or u.email ilike $1 escape '\\'
          or ($2 <> '' and regexp_replace(coalesce(u.phone, ''), '\\D', '', 'g') like $2))
      order by (lower(u.name) = lower($3)) desc, u."createdAt" desc limit 20`, [like, phoneLike, raw])
  return json(200, {
    ok: true,
    users: r.rows.map((x) => ({
      id: String(x.id),
      name: String(x.name ?? ''),
      login: x.email ? String(x.email) : x.phone ? maskPhone(x.phone) : null,
      role: x.role == null ? null : String(x.role),
      profile_image: photoUrl(x.profile_image),
      member: x.member === true,
    })),
  })
}

async function staffAdd(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.user_id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'user_id 가 필요해요' })
  // login_id = 이메일 · 없으면 전화번호 숫자 · 없으면 id / nickname = 이름. 지웠던 계정이면 되살린다(권한은 기본 = 전부 켜짐으로)
  const r = await q(db, `insert into office.office_members (id, login_id, nickname, is_root, is_active, deleted_at, staff_perms, created_at, updated_at)
      select u.id::uuid,
        coalesce(nullif(lower(btrim(coalesce(u.email, ''))), ''), nullif(regexp_replace(coalesce(u.phone, ''), '\\D', '', 'g'), ''), u.id),
        nullif(btrim(u.name), ''), false, true, null, null, now(), now()
      from public.users u
      where u.id = $1 and u."isActive" = true and u."isBanned" = false and u."deletedAt" is null and u."mergedToUserId" is null
      on conflict (id) do update set
        is_active = true, deleted_at = null, login_id = excluded.login_id, nickname = excluded.nickname,
        staff_perms = case when office.office_members.deleted_at is not null or office.office_members.is_active = false then null else office.office_members.staff_perms end,
        updated_at = now()
      returning id`, [id])
  if (!r.rows[0]) return json(404, { ok: false, code: 'NO_USER', error: '없거나 쓸 수 없는 계정이에요' })
  // 기본 방 옛 글이 전부 '안 읽음'으로 뜨지 않게 — 지금 읽음(원라인 00369 읽음 백필과 같은 뜻)
  await q(db, `insert into office.office_chat_reads (room_id, member_id, last_read_at) values ($1, $2, now()) on conflict (room_id, member_id) do nothing`, [OFFICE_ROOM_DEFAULT, id])
  resetMemberCache()
  const m = await q(db, `${MEMBER_SQL} where m.id = $1`, [id])
  return json(200, { ok: true, member: m.rows[0] ? memberOf(m.rows[0]) : null })
}

async function staffRemove(db: DiQueryable, auth: StaffAuth, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  if (id === auth.accountId) return json(400, { ok: false, code: 'SELF', error: '나 자신은 뺄 수 없어요' })
  const cur = await q(db, `select is_root from office.office_members where id = $1 and is_active = true and deleted_at is null`, [id])
  if (!cur.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '사내 계정이 아니에요' })
  if (cur.rows[0].is_root === true) return json(403, { ok: false, code: 'ROOT', error: '최고 관리자는 뺄 수 없어요' })
  await q(db, `update office.office_members set is_active = false, deleted_at = now(), updated_at = now() where id = $1 and is_root = false`, [id])
  resetMemberCache()
  return json(200, { ok: true })
}

async function staffSetPerms(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const req = staffPermsObject(body.perms)
  const patch: Record<string, boolean> = {}
  for (const k of ['chat', 'calendar', 'admin'] as const) if (req && typeof req[k] === 'boolean') patch[k] = req[k] as boolean
  if (!Object.keys(patch).length) return json(400, { ok: false, code: 'BAD', error: 'perms{chat?, calendar?, admin?} 가 필요해요' })
  const cur = await q(db, `select is_root from office.office_members where id = $1 and is_active = true and deleted_at is null`, [id])
  if (!cur.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '사내 계정이 아니에요' })
  if (cur.rows[0].is_root === true) return json(400, { ok: false, code: 'ROOT', error: '최고 관리자는 늘 모든 권한이에요' })
  if (patch.admin) {
    const s = await q(db, `select 1 from public.auth_providers where "userId" = $1 and provider::text = any($2) limit 1`, [id, [...SOCIAL]])
    if (!s.rows[0]) return json(400, { ok: false, code: 'NO_SOCIAL', error: '이메일로만 가입한 계정이에요. 카카오나 네이버로 로그인한 계정을 넣어 주세요' })
  }
  const r = await q(db, `update office.office_members set staff_perms = (case when jsonb_typeof(staff_perms) = 'object' then staff_perms else '{}'::jsonb end) || $2::jsonb,
      updated_at = now() where id = $1 and is_root = false returning is_root, staff_perms`, [id, JSON.stringify(patch)])
  resetMemberCache()
  const x = r.rows[0]
  return json(200, { ok: true, perms: x ? permsOf(false, x.staff_perms) : null })
}

/** 임원 직함(CEO·COO·CTO·CMO·CPO·CFO·본부장 · 빈 값 = 뺌) — 서랍 '노션' 판이 이사별로 묶는다(0002, 261208) */
async function staffSetRole(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const raw = typeof body.exec_role === 'string' ? noNul(body.exec_role).trim().slice(0, 20) : ''
  const role = raw ? (/^[a-z]{3}$/i.test(raw) ? raw.toUpperCase() : raw) : null
  const r = await q(db, `update office.office_members set exec_role = $2, updated_at = now() where id = $1 and is_active = true and deleted_at is null returning exec_role`, [id, role])
  if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '사내 계정이 아니에요' })
  return json(200, { ok: true, exec_role: r.rows[0].exec_role ?? null })
}

// ── profile_get ──────────────────────────────────────────────────────────────

export async function actProfileGet(db: DiQueryable, auth: OfficeAuthed, target: string | null): Promise<Response> {
  const id = target ?? auth.accountId
  const r = await q(db, `select m.id, u."profileImageUrl" as photo from office.office_members m left join public.users u on u.id = m.id::text
      where m.id = $1 and m.is_active = true and m.deleted_at is null`, [id])
  if (!r.rows[0]) return json(403, { ok: false, error: '볼 수 없는 프로필이에요.' })
  return json(200, { ok: true, profile: { name: null, status: null, photo: photoUrl(r.rows[0].photo), bg: { kind: 'default' }, effect: 'none', deco: [] } })
}

// ── link_preview(원라인 app/api/link-preview/route.ts 규칙) ─────────────────────

const HIT_MS = 6 * 3600_000
const MISS_MS = 30 * 60_000
const CACHE_MAX = 800
const PER_MIN = 40

const lpCache = new Map<string, { at: number; p: LinkPreview | null }>()
const lpInflight = new Map<string, Promise<LinkPreview | null>>()
const lpRate = new Map<string, { at: number; n: number }>()

function lpRemember(url: string, p: LinkPreview | null) {
  lpCache.delete(url)
  lpCache.set(url, { at: Date.now(), p })
  while (lpCache.size > CACHE_MAX) lpCache.delete(lpCache.keys().next().value as string)
}

function lpCached(url: string): { p: LinkPreview | null } | null {
  const c = lpCache.get(url)
  if (!c) return null
  if (Date.now() - c.at > (c.p ? HIT_MS : MISS_MS)) { lpCache.delete(url); return null }
  return { p: c.p }
}

function lpAllowed(who: string): boolean {
  const now = Date.now()
  const r = lpRate.get(who)
  if (!r || now - r.at > 60_000) { lpRate.set(who, { at: now, n: 1 }); if (lpRate.size > 5000) lpRate.clear(); return true }
  r.n += 1
  return r.n <= PER_MIN
}

export async function actLinkPreview(auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response> {
  const u = cleanPreviewUrl(body.url)
  if (!u) return json(200, { ok: true, preview: null })
  const key = u.href
  const hit = lpCached(key)
  if (hit) return json(200, { ok: true, preview: hit.p })
  if (!lpAllowed(auth.accountId)) return json(429, { ok: false, error: '잠시 뒤에 다시 해 주세요.' })
  let job = lpInflight.get(key)
  if (!job) {
    job = fetchLinkPreview(key).finally(() => lpInflight.delete(key))
    lpInflight.set(key, job)
  }
  const p = await job
  lpRemember(key, p)
  return json(200, { ok: true, preview: p })
}
