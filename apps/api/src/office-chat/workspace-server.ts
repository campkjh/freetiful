/**
 * 사내 워크스페이스(261221 사장 — "업무용 구글 드라이브 ↔ 사내 채팅 · 스케줄 옆 워크스페이스 · 이사진별로 조작 가능 · 서로 연동 ·
 * 간편한 UI · CTO 는 전부 · 캘린더에도 시트 내용이 알아서"). 화면 약속 = web office/lib/office-chat/workspace.ts.
 *
 *  · 구글 = 업무용 계정의 Apps Script 웹 앱 '다리'(workspace-bridge.ts) — 비밀값·주소는 office_ws_settings 한 줄.
 *  · 이사 직함(office_members.exec_role)별 드라이브 폴더·시트(office_ws_sources) → 폴더를 풀어 시트 목록(office_ws_files)
 *    → 시트 내용 보관(office_ws_cache) → 화면용 표(workspace-parse.ts).
 *  · 권한: 내 직함 워크스페이스만 · CTO · 루트 = 전부 + 설정. 다른 이사 시트라도 담당자 칸이 나면 그 줄만 보고 고친다(서로 연동).
 *  · 캘린더: 날짜 칸 있는 줄 → office_calendar_events(source 'sheet', ws_key 로 덮어쓰기 · 사라진 줄은 지움). 그 시트를 볼 수 있는 사람에게만 보인다.
 *  · 10분마다(크론) 드라이브 수정 시각을 보고 바뀐 시트만 다시 읽는다.
 * 로그에 시트 내용·이름·비밀값을 찍지 않는다.
 */
import { randomBytes } from 'node:crypto'
import { q, iso, withTx, isTableMissing, pgCode, type DiDb, type DiQueryable } from './shims/db'
import { json, noNul, uuidOf, type OfficeAuthed } from './lib/server-util'
import { bridgeScript, callBridge, BridgeError, type BridgeSettings } from './workspace-bridge'
import { mediaAlbums, mediaPage, verifyFolderToken, forgetAlbum, folderTitle, DRIVE_ID_RX } from './workspace-media'
import { announceUploads } from './workspace-notify'
import { mentionPushPortFromEnv, messagePushPortFromEnv } from './lib/mention-server'
import { parseSheet, calendarRows, colOf, rowTitle, isDone, personTokens, ownerMatches, wellFormed, type ParsedSheet, type RawSheet, type WsRow } from './workspace-parse'
import { phoneOf, placeOf, stepsOf, usesOf, type WsStep, type WsUse, sheetDay } from './workspace-use'

export const WS_ACTIONS = new Set(['ws_home', 'ws_role', 'ws_file', 'ws_row', 'ws_row_save', 'ws_row_add', 'ws_row_delete', 'ws_setup', 'ws_connect', 'ws_browse', 'ws_source_add', 'ws_source_remove', 'ws_sync', 'ws_media', 'ws_media_list', 'ws_cal_targets'])
export const WS_ROLES = ['CEO', 'COO', 'CSO', 'CTO', 'CMO', 'CPO', 'CFO', '본부장']

const ROLE_COLORS: Record<string, string> = {
  CEO: '#3182F6', COO: '#00B386', CSO: '#8B5CF6', CTO: '#4E5968', CMO: '#F04452', CPO: '#FF8A00', CFO: '#0BA5D8', 본부장: '#B47B00',
}
const roleColor = (r: string) => ROLE_COLORS[r] ?? '#6B7684'
const roleRank = (r: string) => { const i = WS_ROLES.indexOf(r); return i < 0 ? 99 : i }

type Auth = OfficeAuthed & { isRoot?: boolean }
/** canAll = 전 직함 보고 고치기(CEO·CTO·루트) · canSetup = 드라이브 연결·폴더 설정(CTO·루트) */
type Viewer = { id: string; name: string; role: string | null; canAll: boolean; canSetup: boolean }

const kstToday = () => new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 10)
const str = (v: unknown, max: number) => (typeof v === 'string' ? noNul(v).trim().slice(0, max) : '')
const addDays = (isoDate: string, n: number) => { const d = new Date(`${isoDate}T00:00:00Z`); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10) }

const FORBID = () => json(403, { ok: false, code: 'FORBIDDEN', error: '이 워크스페이스를 볼 권한이 없어요' })
const NEED_SETUP = () => json(403, { ok: false, code: 'FORBIDDEN', error: '연결 설정은 CTO 만 할 수 있어요' })
const NOT_CONNECTED = () => json(409, { ok: false, code: 'NOT_CONNECTED', error: '구글 드라이브가 아직 연결되지 않았어요' })
const NOT_READY = () => json(503, { ok: false, code: 'NOT_READY_WS', error: '워크스페이스 준비 중이에요(0004 미적용)' })
const bridgeFail = (e: BridgeError) => json(502, { ok: false, code: e.code, error: e.message })

// ── 나 · 멤버 ────────────────────────────────────────────────────────────────

async function viewerOf(db: DiQueryable, auth: Auth): Promise<Viewer> {
  const r = await q(db, `select exec_role, nickname from office.office_members where id = $1`, [auth.accountId])
  const role = r.rows[0]?.exec_role == null ? null : String(r.rows[0].exec_role).trim() || null
  return { id: auth.accountId, name: String(r.rows[0]?.nickname ?? auth.name ?? ''), role, canAll: auth.isRoot === true || role === 'CTO' || role === 'CEO', canSetup: auth.isRoot === true || role === 'CTO' }
}
const canView = (v: Viewer, role: string) => v.canAll || (v.role != null && v.role === role)

/** 캘린더 등이 묻는 '내가 볼 수 있는 직함' — null = 전부 */
export async function wsVisibleRoles(db: DiQueryable, auth: Auth): Promise<string[] | null> {
  try {
    const v = await viewerOf(db, auth)
    return v.canAll ? null : v.role ? [v.role] : []
  } catch {
    return []
  }
}

async function roleMembers(db: DiQueryable): Promise<Map<string, string[]>> {
  const r = await q(db, `select exec_role, nickname from office.office_members where is_active = true and deleted_at is null and exec_role is not null`)
  const m = new Map<string, string[]>()
  for (const x of r.rows) {
    const role = String(x.exec_role ?? '').trim()
    if (!role) continue
    const list = m.get(role) ?? []
    if (x.nickname) list.push(String(x.nickname))
    m.set(role, list)
  }
  return m
}
const tokensOf = (names: string[]) => [...new Set(names.flatMap(personTokens))]

// ── 다리 설정 ────────────────────────────────────────────────────────────────

type Settings = { url: string | null; secret: string; email: string | null; checked_at: string | null; last_error: string | null }

async function settingsOf(db: DiQueryable, create = false): Promise<Settings | null> {
  if (create) {
    await q(db, `insert into office.office_ws_settings (id, bridge_secret) values (1, $1) on conflict (id) do nothing`, [randomBytes(24).toString('hex')])
  }
  const r = await q(db, `select bridge_url, bridge_secret, bridge_email, checked_at, last_error from office.office_ws_settings where id = 1`)
  const x = r.rows[0]
  if (!x) return null
  return { url: x.bridge_url ? String(x.bridge_url) : null, secret: String(x.bridge_secret), email: x.bridge_email ? String(x.bridge_email) : null, checked_at: iso(x.checked_at), last_error: x.last_error ? String(x.last_error) : null }
}
const bridgeOf = (st: Settings | null): BridgeSettings | null => (st?.url ? { url: st.url, secret: st.secret } : null)
const bridgeView = (st: Settings | null) => ({ connected: !!st?.url, email: st?.email ?? null, checked_at: st?.checked_at ?? null, error: st?.url ? st.last_error : null })

/** 다리가 다시 잘 되면 화면의 오류 표시를 지운다 */
async function clearBridgeError(db: DiQueryable) {
  await q(db, `update office.office_ws_settings set last_error = null where id = 1 and last_error is not null`).catch(() => {})
}
async function noteBridgeError(db: DiQueryable, e: unknown) {
  if (!(e instanceof BridgeError)) return
  if (!['BRIDGE_HTML', 'BRIDGE_SECRET', 'BRIDGE_DOWN', 'BRIDGE_UNCLAIMED'].includes(e.code)) return
  await q(db, `update office.office_ws_settings set last_error = $1, checked_at = now() where id = 1`, [e.message]).catch(() => {})
}

// ── 드라이브 주소 → id ──────────────────────────────────────────────────────

export function driveIdOf(raw: string): string | null {
  const s = raw.trim()
  const m = s.match(/\/(?:spreadsheets\/d|folders|file\/d|document\/d)\/([A-Za-z0-9_-]{10,})/) || s.match(/[?&]id=([A-Za-z0-9_-]{10,})/)
  if (m) return m[1]
  return /^[A-Za-z0-9_-]{10,200}$/.test(s) ? s : null
}
const BRIDGE_URL_RE = /^https:\/\/script\.google\.com\/(?:a\/macros\/[A-Za-z0-9.-]+|macros)\/s\/[A-Za-z0-9_-]{20,}\/exec$/

// ── 시트 목록 풀기 · 내용 읽기 · 캘린더 ───────────────────────────────────────

type SourceRow = { id: string; role: string; kind: 'folder' | 'sheet' | 'media'; drive_id: string; title: string; url: string; added_at: string | null }
const sourceOf = (x: Record<string, unknown>): SourceRow => ({
  id: String(x.id), role: String(x.exec_role), kind: x.kind === 'folder' ? 'folder' : x.kind === 'media' ? 'media' : 'sheet', drive_id: String(x.drive_id), title: String(x.title ?? ''), url: String(x.url ?? ''), added_at: iso(x.created_at),
})
async function sourcesOf(db: DiQueryable, role?: string): Promise<SourceRow[]> {
  const r = role
    ? await q(db, `select id, exec_role, kind, drive_id, title, url, created_at from office.office_ws_sources where deleted_at is null and exec_role = $1 order by created_at`, [role])
    : await q(db, `select id, exec_role, kind, drive_id, title, url, created_at from office.office_ws_sources where deleted_at is null order by exec_role, created_at`)
  return r.rows.map(sourceOf)
}

const lastResolved = new Map<string, number>()
const RESOLVE_MS = 10 * 60_000

/**
 * 뒤에서 구글 확인(261221 사장 "COO 뜨는 게 너무 느려" — 열 때마다 다리 meta 3초 · 폴더 훑기 18초를 기다렸다).
 * 화면은 보관본으로 바로 답하고, 확인은 여기서 — 같은 열쇠는 한 번에 하나 · 끝나고 45초 안엔 다시 안 한다.
 * 돌려주는 값 = 지금 확인 중인가(화면이 몇 초 뒤 조용히 다시 묻는다).
 */
const checking = new Map<string, Promise<void>>()
const lastCheck = new Map<string, number>()
const CHECK_MS = 45_000
function checkLater(key: string, job: () => Promise<unknown>): boolean {
  if (checking.has(key)) return true
  if (Date.now() - (lastCheck.get(key) ?? 0) < CHECK_MS) return false
  lastCheck.set(key, Date.now())
  const p = job()
    .then(() => undefined)
    .catch((e) => console.warn('[office-ws] 뒤 확인 실패', key, e instanceof BridgeError ? e.code : pgCode(e) || (e as Error)?.name))
    .finally(() => { checking.delete(key); lastCheck.set(key, Date.now()) })
  checking.set(key, p)
  return true
}

type BridgeFile = { id: string; title: string; kind?: string; url: string; updated?: string; folder?: string | null }

async function resolveSources(db: DiQueryable, br: BridgeSettings, sources: SourceRow[], force: boolean): Promise<void> {
  // 시트를 바로 넣은 소스 — 휴지통·지움이면 빼고, 살아 있으면 넣는다
  const sheetSrc = sources.filter((s) => s.kind === 'sheet' && (force || Date.now() - (lastResolved.get(s.id) ?? 0) >= RESOLVE_MS))
  if (sheetSrc.length) {
    let alive: Set<string> | null = null
    try {
      const m = await callBridge<{ files?: Array<{ id: string; error?: string; trashed?: boolean }> }>(br, 'meta', { ids: sheetSrc.map((s) => s.drive_id) }, 30_000)
      alive = new Set((m.files ?? []).filter((x) => !x.error && x.trashed !== true).map((x) => x.id))
    } catch (e) {
      if (!(e instanceof BridgeError)) throw e
      await noteBridgeError(db, e)
    }
    for (const s of sheetSrc) {
      if (alive && !alive.has(s.drive_id)) { await q(db, `delete from office.office_ws_files where source_id = $1`, [s.id]); lastResolved.set(s.id, Date.now()); continue }
      await q(db, `insert into office.office_ws_files (exec_role, file_id, source_id, title, url, seen_at) values ($1, $2, $3, $4, $5, now())
                   on conflict (exec_role, file_id) do update set source_id = excluded.source_id, seen_at = now()`, [s.role, s.drive_id, s.id, s.title, s.url])
      if (alive) lastResolved.set(s.id, Date.now())
    }
  }
  for (const s of sources) {
    if (s.kind !== 'folder') continue // 사진첩(media)은 시트를 안 찾는다
    if (!force && Date.now() - (lastResolved.get(s.id) ?? 0) < RESOLVE_MS) continue
    try {
      const res = await callBridge<{ files?: BridgeFile[] }>(br, 'sheets_in', { folderId: s.drive_id, depth: 3 }, 40_000)
      const files = Array.isArray(res.files) ? res.files.filter((f) => f && typeof f.id === 'string') : []
      for (const f of files) {
        await q(db, `insert into office.office_ws_files (exec_role, file_id, source_id, title, url, folder, drive_updated_at, seen_at) values ($1, $2, $3, $4, $5, $6, $7, now())
                     on conflict (exec_role, file_id) do update set source_id = excluded.source_id, title = excluded.title, url = excluded.url, folder = excluded.folder, drive_updated_at = excluded.drive_updated_at, seen_at = now()`,
          [s.role, f.id, s.id, String(f.title ?? '').slice(0, 300), String(f.url ?? ''), f.folder ? String(f.folder).slice(0, 300) : null, f.updated ?? null])
      }
      await q(db, `delete from office.office_ws_files where source_id = $1 and not (file_id = any($2::text[]))`, [s.id, files.map((f) => f.id)])
      lastResolved.set(s.id, Date.now())
    } catch (e) {
      if (!(e instanceof BridgeError)) throw e
      await noteBridgeError(db, e)
      if (e.code === 'NOT_FOUND' || e.code === 'NO_ACCESS') await q(db, `delete from office.office_ws_files where source_id = $1`, [s.id])
    }
  }
}

type CacheRow = { file_id: string; title: string; url: string; drive_updated_at: string | null; fetched_at: string | null; synced_at: string | null; data: { tz?: string; sheets?: RawSheet[] } | null; error: string | null }
const cacheOf = (x: Record<string, unknown>): CacheRow => ({
  file_id: String(x.file_id), title: String(x.title ?? ''), url: String(x.url ?? ''), drive_updated_at: iso(x.drive_updated_at), fetched_at: iso(x.fetched_at), synced_at: iso(x.synced_at),
  data: x.data && typeof x.data === 'object' ? (x.data as CacheRow['data']) : null, error: x.error ? String(x.error) : null,
})
async function cacheRow(db: DiQueryable, fileId: string): Promise<CacheRow | null> {
  const r = await q(db, `select file_id, title, url, drive_updated_at, fetched_at, synced_at, data, error from office.office_ws_cache where file_id = $1`, [fileId], 10_000)
  return r.rows[0] ? cacheOf(r.rows[0]) : null
}

/** 보관본 메타만(큰 data 칸은 안 읽는다) */
async function cacheMeta(db: DiQueryable, fileId: string): Promise<(CacheRow & { has_data: boolean }) | null> {
  const r = await q(db, `select file_id, title, url, drive_updated_at, fetched_at, synced_at, error, data is not null as has_data from office.office_ws_cache where file_id = $1`, [fileId])
  return r.rows[0] ? { ...cacheOf({ ...r.rows[0], data: null }), has_data: r.rows[0].has_data === true } : null
}

/** 파싱 결과 기억 — 열쇠 = 읽은 때 · 드라이브 수정 시각 · 오늘(연도 없는 날짜가 새해에 바뀐다) */
const parsedMemo = new Map<string, { key: string; sheets: ParsedSheet[] }>()
const memoKey = (c: { fetched_at: string | null; drive_updated_at: string | null }) => `${c.fetched_at}|${c.drive_updated_at}|${kstToday()}`
function parsedOf(c: CacheRow): ParsedSheet[] {
  const key = memoKey(c)
  const hit = parsedMemo.get(c.file_id)
  if (hit && hit.key === key) return hit.sheets
  const today = kstToday()
  const sheets = (c.data?.sheets ?? []).map((s) => parseSheet(s, today))
  parsedMemo.set(c.file_id, { key, sheets })
  if (parsedMemo.size > 300) parsedMemo.delete(parsedMemo.keys().next().value as string)
  return sheets
}
/** 파싱된 시트 — 기억이 맞으면 data 를 안 읽는다 */
async function parsedFor(db: DiQueryable, fileId: string): Promise<{ meta: CacheRow; sheets: ParsedSheet[] } | null> {
  const m = await cacheMeta(db, fileId)
  if (!m?.has_data) return null
  const hit = parsedMemo.get(fileId)
  if (hit && hit.key === memoKey(m)) return { meta: m, sheets: hit.sheets }
  const c = await cacheRow(db, fileId)
  return c?.data ? { meta: c, sheets: parsedOf(c) } : null
}

/** 여러 파일의 파싱 결과 — 질의 두 번(메타 · 기억에 없는 것만 data) */
async function parsedMany(db: DiQueryable, ids: string[]): Promise<Map<string, { meta: CacheRow; sheets: ParsedSheet[] }>> {
  const out = new Map<string, { meta: CacheRow; sheets: ParsedSheet[] }>()
  if (!ids.length) return out
  const mr = await q(db, `select file_id, title, url, drive_updated_at, fetched_at, synced_at, error, data is not null as has_data from office.office_ws_cache where file_id = any($1::text[])`, [ids])
  const miss: string[] = []
  for (const x of mr.rows) {
    if (x.has_data !== true) continue
    const m = cacheOf({ ...x, data: null })
    const hit = parsedMemo.get(m.file_id)
    if (hit && hit.key === memoKey(m)) out.set(m.file_id, { meta: m, sheets: hit.sheets })
    else miss.push(m.file_id)
  }
  if (miss.length) {
    const dr = await q(db, `select file_id, title, url, drive_updated_at, fetched_at, synced_at, data, error from office.office_ws_cache where file_id = any($1::text[])`, [miss], 20_000)
    for (const x of dr.rows) { const c = cacheOf(x); if (c.data) out.set(c.file_id, { meta: c, sheets: parsedOf(c) }) }
  }
  return out
}

/** 다리에서 온 시트 — 글은 짝 잃은 서로게이트·NUL 고치기(Postgres jsonb 가 거부) */
function cleanSheets(v: unknown): RawSheet[] {
  if (!Array.isArray(v)) return []
  const t = (x: unknown) => wellFormed(noNul(String(x ?? '')))
  return v.filter((x) => x && typeof x === 'object').map((x) => {
    const o = x as Record<string, unknown>
    return {
      name: t(o.name),
      rows: Number(o.rows) || 0,
      cols: Number(o.cols) || 0,
      display: Array.isArray(o.display) ? o.display.map((row) => (Array.isArray(row) ? row.map(t) : [])) : [],
      dates: o.dates && typeof o.dates === 'object' ? (o.dates as Record<string, string>) : {},
      formulas: Array.isArray(o.formulas) ? o.formulas.filter((k): k is string => typeof k === 'string') : [],
    }
  })
}
const cleanRow = (row: { r: number; cells: string[]; dates?: Record<string, string> }) => ({ ...row, cells: (row.cells ?? []).map((x) => wellFormed(noNul(String(x ?? '')))) })

const FRESH_MS = 60_000
const lastChecked = new Map<string, number>()

/** 시트 내용 — 보관본이 1분 안이면 그대로 · 지났으면 드라이브 수정 시각만 보고 바뀌었을 때만 다리에서 읽는다(바뀌었으면 캘린더도) */
async function loadFile(db: DiDb, br: BridgeSettings | null, fileId: string, force: boolean): Promise<CacheRow | null> {
  const c = await cacheRow(db, fileId)
  if (!br) return c
  if (!force && c?.data && c.fetched_at) {
    if (Date.now() - Math.max(new Date(c.fetched_at).getTime(), lastChecked.get(fileId) ?? 0) < FRESH_MS) return c
    try {
      const m = await callBridge<{ files?: Array<{ id: string; updated?: string; error?: string }> }>(br, 'meta', { ids: [fileId] }, 20_000)
      const up = m.files?.[0]
      if (up && !up.error && up.updated && c.drive_updated_at && new Date(up.updated).getTime() === new Date(c.drive_updated_at).getTime()) {
        lastChecked.set(fileId, Date.now())
        return c
      }
    } catch (e) {
      if (!(e instanceof BridgeError)) throw e
      await noteBridgeError(db, e)
      return { ...c, error: e.message }
    }
  }
  try {
    const raw = await callBridge<{ title?: string; url?: string; updated?: string; tz?: string; sheets?: RawSheet[] }>(br, 'read', { id: fileId }, 45_000)
    const sheets = cleanSheets(raw.sheets)
    lastChecked.set(fileId, Date.now())
    await clearBridgeError(db)
    const r = await q(db, `insert into office.office_ws_cache (file_id, title, url, drive_updated_at, fetched_at, data, error) values ($1, $2, $3, $4, clock_timestamp(), $5::jsonb, null)
                 on conflict (file_id) do update set title = excluded.title, url = excluded.url, drive_updated_at = excluded.drive_updated_at, fetched_at = clock_timestamp(), data = excluded.data, error = null
                 returning file_id, title, url, drive_updated_at, fetched_at, synced_at, data, error`,
      [fileId, String(raw.title ?? '').slice(0, 300), String(raw.url ?? ''), raw.updated ?? null, JSON.stringify({ tz: raw.tz ?? null, sheets })], 15_000)
    await q(db, `update office.office_ws_files set title = $2, url = $3, drive_updated_at = $4 where file_id = $1`, [fileId, String(raw.title ?? '').slice(0, 300), String(raw.url ?? ''), raw.updated ?? null])
    const next = cacheOf(r.rows[0])
    if (!c || c.drive_updated_at !== next.drive_updated_at || !c.synced_at) await syncCalendar(db, next)
    return next
  } catch (e) {
    if (!(e instanceof BridgeError)) throw e
    await noteBridgeError(db, e)
    await q(db, `insert into office.office_ws_cache (file_id, error) values ($1, $2) on conflict (file_id) do update set error = excluded.error`, [fileId, e.message]).catch(() => {})
    if (e.code === 'BRIDGE_SECRET' || e.code === 'BRIDGE_HTML') throw e
    return c ? { ...c, error: e.message } : null
  }
}

/** 시트 → 캘린더(그 파일 몫을 통째로 맞춘다) */
async function syncCalendar(db: DiDb, c: CacheRow): Promise<number> {
  const rr = await q(db, `select exec_role from office.office_ws_files where file_id = $1`, [c.file_id])
  const roles = rr.rows.map((x) => String(x.exec_role)).sort((a, b) => roleRank(a) - roleRank(b))
  if (!roles.length) {
    await q(db, `update office.office_calendar_events set deleted_at = now(), updated_at = now() where ws_file_id = $1 and deleted_at is null`, [c.file_id])
    return 0
  }
  const role = roles[0]
  const rows = calendarRows(c.file_id, c.title || '시트', role, parsedOf(c), kstToday())
  await withTx(db, async (t) => {
    if (rows.length) {
      await q(t, `insert into office.office_calendar_events
                    (title, note, kind, start_date, end_date, start_time, approximate, source, created_by_login, item_type, done, location, color, ws_key, ws_file_id, ws_sheet, ws_row, ws_role)
                  select x.title, x.note, 'manual', x.start_date::date, x.end_date::date, x.start_time, false, 'sheet', '구글 시트', x.item_type, x.done, x.location, $3, x.ws_key, $1, x.ws_sheet, x.ws_row, $2
                    from jsonb_to_recordset($4::jsonb) as x(ws_key text, title text, note text, start_date text, end_date text, start_time text, item_type text, done boolean, location text, ws_sheet text, ws_row int)
                  on conflict (ws_key) where ws_key is not null and deleted_at is null
                  do update set title = excluded.title, note = excluded.note, start_date = excluded.start_date, end_date = excluded.end_date, start_time = excluded.start_time,
                    item_type = excluded.item_type, done = excluded.done, location = excluded.location, color = excluded.color, ws_sheet = excluded.ws_sheet, ws_row = excluded.ws_row,
                    ws_role = excluded.ws_role, updated_at = now()`,
        [c.file_id, role, roleColor(role), JSON.stringify(rows)], 20_000)
    }
    await q(t, `update office.office_calendar_events set deleted_at = now(), updated_at = now() where ws_file_id = $1 and deleted_at is null and not (ws_key = any($2::text[]))`, [c.file_id, rows.map((x) => x.ws_key)], 20_000)
    await q(t, `update office.office_ws_cache set synced_at = now() where file_id = $1`, [c.file_id])
  }, '25s')
  return rows.length
}

/** 어느 직함에도 없는 파일의 캘린더 줄 · 보관본 치우기 */
async function sweepOrphans(db: DiQueryable): Promise<void> {
  await q(db, `update office.office_calendar_events e set deleted_at = now(), updated_at = now()
                where e.source = 'sheet' and e.deleted_at is null and not exists (select 1 from office.office_ws_files f where f.file_id = e.ws_file_id)`, [], 20_000)
  await q(db, `delete from office.office_ws_cache c where not exists (select 1 from office.office_ws_files f where f.file_id = c.file_id)`, [], 20_000)
  await q(db, `delete from office.office_calendar_events where source = 'sheet' and deleted_at is not null and deleted_at < now() - interval '30 days'`, [], 20_000)
}

/** 크론 · '다시 동기화' — 한 프로세스에 하나만(도는 중이면 그 결과를 같이 기다린다) */
let syncing: Promise<{ files: number; events: number }> | null = null
export function runWorkspaceSync(db: DiDb, force = false): Promise<{ files: number; events: number }> {
  if (syncing) return syncing
  syncing = doSync(db, force).finally(() => { syncing = null })
  return syncing
}

/** 폴더 다시 풀기 → 드라이브 수정 시각 비교 → 바뀐 시트만 다시 읽기 → 캘린더 */
async function doSync(db: DiDb, force: boolean): Promise<{ files: number; events: number }> {
  let st: Settings | null
  try { st = await settingsOf(db) } catch (e) { if (isTableMissing(e) || pgCode(e) === '3F000') return { files: 0, events: 0 }; throw e }
  const br = bridgeOf(st)
  if (!br) return { files: 0, events: 0 }
  await resolveSources(db, br, await sourcesOf(db), force)
  const fr = await q(db, `select distinct file_id from office.office_ws_files`)
  const ids = fr.rows.map((x) => String(x.file_id))
  const updated = new Map<string, string | null>()
  const gone: string[] = []
  for (let i = 0; i < ids.length; i += 150) {
    try {
      const res = await callBridge<{ files?: Array<{ id: string; updated?: string; error?: string; trashed?: boolean }> }>(br, 'meta', { ids: ids.slice(i, i + 150) }, 45_000)
      for (const f of res.files ?? []) {
        if (f.error === 'NOT_FOUND' || f.trashed === true) gone.push(f.id)
        else updated.set(f.id, f.updated ?? null)
      }
    } catch (e) {
      if (!(e instanceof BridgeError)) throw e
      await noteBridgeError(db, e)
      return { files: 0, events: 0 } // 다리가 안 되면 이번 회차는 끝(다음 10분에 다시)
    }
  }
  // 휴지통·지운 시트 = 워크스페이스에서 빼기(캘린더는 아래 sweepOrphans 가)
  if (gone.length) await q(db, `delete from office.office_ws_files where file_id = any($1::text[])`, [gone])
  let n = 0
  for (const id of ids) {
    if (gone.includes(id)) continue
    try {
      const c = await cacheMeta(db, id)
      const up = updated.get(id) ?? null
      const changed = force || !c?.has_data || !c.synced_at || (up != null && c.drive_updated_at != null && new Date(up).getTime() !== new Date(c.drive_updated_at).getTime()) || (up != null && c.drive_updated_at == null)
      if (!changed) continue
      const next = await loadFile(db, br, id, true)
      if (next?.data && force) await syncCalendar(db, next)
      n += 1
    } catch (e) {
      if (e instanceof BridgeError && (e.code === 'BRIDGE_SECRET' || e.code === 'BRIDGE_HTML' || e.code === 'BRIDGE_UNCLAIMED')) break
      console.warn('[office-ws] 시트 하나 건너뜀', e instanceof BridgeError ? e.code : pgCode(e) || (e as Error)?.name)
    }
  }
  await sweepOrphans(db)
  // 새 업로드 알림(사진첩 사진·영상 · 시트 폴더 새 시트 → 사내 단체방 '워크스페이스' 글 + 바로가기 — workspace-notify.ts)
  try {
    const sent = await announceUploads(db, br, await sourcesOf(db), { mention: mentionPushPortFromEnv(), message: messagePushPortFromEnv() })
    if (sent) console.log('[office-ws] 업로드 알림', sent)
  } catch (e) {
    console.warn('[office-ws] 업로드 알림 건너뜀', e instanceof BridgeError ? e.code : pgCode(e) || (e as Error)?.name)
  }
  const ev = await q(db, `select count(*)::int as n from office.office_calendar_events where source = 'sheet' and deleted_at is null`)
  return { files: n, events: Number(ev.rows[0]?.n ?? 0) }
}

// ── 화면 모양 ────────────────────────────────────────────────────────────────

type FileRow = { role: string; file_id: string; title: string; url: string; folder: string | null; drive_updated_at: string | null; fetched_at: string | null; error: string | null }
async function filesOf(db: DiQueryable, role: string): Promise<FileRow[]> {
  const r = await q(db, `select f.exec_role, f.file_id, coalesce(nullif(c.title, ''), f.title) as title, coalesce(nullif(c.url, ''), f.url) as url, f.folder,
                                coalesce(c.drive_updated_at, f.drive_updated_at) as drive_updated_at, c.fetched_at, c.error
                           from office.office_ws_files f left join office.office_ws_cache c on c.file_id = f.file_id
                          where f.exec_role = $1 order by f.folder nulls first, title`, [role])
  return r.rows.map((x) => ({ role: String(x.exec_role), file_id: String(x.file_id), title: String(x.title ?? ''), url: String(x.url ?? ''), folder: x.folder ? String(x.folder) : null, drive_updated_at: iso(x.drive_updated_at), fetched_at: iso(x.fetched_at), error: x.error ? String(x.error) : null }))
}
const fileView = (f: FileRow) => ({ id: f.file_id, title: f.title || '이름 없는 시트', url: f.url || `https://docs.google.com/spreadsheets/d/${f.file_id}/edit`, role: f.role, folder: f.folder, updated_at: f.drive_updated_at, fetched_at: f.fetched_at, error: f.error })

type RowRef = {
  file_id: string; file_title: string; role: string; sheet: string; r: number; title: string; date: string | null; time: string | null; status: string | null; owner: string | null
  /** 홈 목록에서 바로 누르는 체크 · 전화 · 장소(workspace-use.ts) */
  steps: WsStep[]; phone: string | null; place: string | null
}
function refOf(fileId: string, fileTitle: string, role: string, s: ParsedSheet, row: WsRow): RowRef {
  const dc = colOf(s, 'date'), sc = colOf(s, 'status'), oc = colOf(s, 'owner'), tc = colOf(s, 'time')
  const d = dc != null ? row.d?.[dc] ?? null : null
  return {
    file_id: fileId, file_title: fileTitle, role, sheet: s.name, r: row.r, title: rowTitle(s, row).slice(0, 200),
    date: d ? d.slice(0, 10) : null,
    time: tc != null && row.cells[tc].trim() ? row.cells[tc].trim().slice(0, 20) : d && d.length > 10 && d.slice(11, 16) !== '00:00' ? d.slice(11, 16) : null,
    status: sc != null ? row.cells[sc].trim() || null : null,
    owner: oc != null ? row.cells[oc].trim() || null : null,
    steps: stepsOf(s, row, kstToday()), phone: phoneOf(s, row, kstToday()), place: placeOf(s, row),
  }
}

/** onlyRows = 이 줄들만 · whole = 시트를 통째로 볼 수 있는 사람(아니면 고를 값도 보이는 줄에 있는 것만 — 남의 줄 값이 새지 않게) */
function sheetOut(s: ParsedSheet, canEdit: boolean, onlyRows?: Set<number>, whole = !onlyRows) {
  const uses = usesOf(s, kstToday())
  const base = { name: s.name, header_row: s.header_row, headers: s.headers, kinds: s.kinds, uses, truncated: s.truncated, can_edit: canEdit }
  if (!onlyRows) return { ...base, rows: s.rows, formulas: s.formulas, statuses: s.statuses }
  const rows = s.rows.filter((r) => onlyRows.has(r.r))
  if (whole) return { ...base, rows, formulas: s.formulas.filter((k) => onlyRows.has(Number(k.split(',')[0]))), statuses: s.statuses }
  const seen = Object.fromEntries(Object.entries(uses).map(([c, u]): [string, WsUse] => [c, u.use !== 'choice' ? u : { use: 'choice', options: u.options.filter((o) => rows.some((r) => (r.cells[Number(c)] ?? '').trim() === o)) }]))
  const sc = colOf(s, 'status')
  return {
    ...base, uses: seen, rows,
    formulas: s.formulas.filter((k) => onlyRows.has(Number(k.split(',')[0]))),
    statuses: sc == null ? [] : [...new Set(rows.map((r) => r.cells[sc].trim()).filter(Boolean))],
  }
}

/** 이 사람(직함 + 이름)이 담당인 줄 */
function assignedRows(s: ParsedSheet, role: string | null, tokens: string[]): WsRow[] {
  const oc = colOf(s, 'owner')
  if (oc == null || (!role && !tokens.length)) return []
  return s.rows.filter((row) => ownerMatches(row.cells[oc], role ?? '', tokens))
}

// ── action ───────────────────────────────────────────────────────────────────

export async function handleWorkspaceAction(action: string, db: DiDb, auth: Auth, body: Record<string, unknown>): Promise<Response> {
  try {
    const v = await viewerOf(db, auth)
    switch (action) {
      case 'ws_home': return await actHome(db, v)
      case 'ws_role': return await actRole(db, v, body)
      case 'ws_file': return await actFile(db, v, body)
      case 'ws_row': return await actRow(db, v, body)
      case 'ws_row_save': return await actRowSave(db, v, body)
      case 'ws_row_add': return await actRowAdd(db, v, body)
      case 'ws_row_delete': return await actRowDelete(db, v, body)
      case 'ws_setup': return v.canSetup ? await actSetup(db) : NEED_SETUP()
      case 'ws_connect': return v.canSetup ? await actConnect(db, v, body) : NEED_SETUP()
      case 'ws_browse': return v.canSetup ? await actBrowse(db, body) : NEED_SETUP()
      case 'ws_source_add': return v.canSetup ? await actSourceAdd(db, v, body) : NEED_SETUP()
      case 'ws_source_remove': return v.canSetup ? await actSourceRemove(db, body) : NEED_SETUP()
      case 'ws_media': return await actMedia(db, v, body)
      case 'ws_media_list': return await actMediaList(db, v, body)
      case 'ws_cal_targets': return await actCalTargets(db, v)
      case 'ws_sync': {
        if (!v.canSetup) return NEED_SETUP()
        const p = runWorkspaceSync(db, true)
        p.catch((e) => console.warn('[office-ws] 동기화 실패', e instanceof BridgeError ? e.code : pgCode(e) || (e as Error)?.name))
        const r = await Promise.race([p, new Promise<null>((res) => setTimeout(() => res(null), 20_000))])
        return json(200, r ? { ok: true, ...r } : { ok: true, running: true, files: 0, events: 0 })
      }
    }
    return json(400, { ok: false, code: 'BAD_ACTION', error: '모르는 요청이에요' })
  } catch (e) {
    if (e instanceof BridgeError) return bridgeFail(e)
    if (isTableMissing(e) || pgCode(e) === '42703') return NOT_READY()
    throw e
  }
}

async function actHome(db: DiDb, v: Viewer): Promise<Response> {
  const [st, members, counts, srcRoles] = await Promise.all([
    settingsOf(db),
    roleMembers(db),
    q(db, `select exec_role, count(*)::int as n from office.office_ws_files group by exec_role`),
    q(db, `select distinct exec_role from office.office_ws_sources where deleted_at is null`),
  ])
  const n = new Map(counts.rows.map((x) => [String(x.exec_role), Number(x.n)]))
  const all = new Set<string>([...WS_ROLES.filter((r) => members.has(r) || n.has(r) || r === v.role), ...members.keys(), ...srcRoles.rows.map((x) => String(x.exec_role))])
  if (v.role) all.add(v.role)
  const roles = [...all].sort((a, b) => roleRank(a) - roleRank(b) || a.localeCompare(b)).map((role) => ({ role, names: members.get(role) ?? [], files: n.get(role) ?? 0, can_view: canView(v, role) }))
  return json(200, { ok: true, me: { exec_role: v.role, name: v.name, can_all: v.canAll, can_setup: v.canSetup }, bridge: bridgeView(st), roles })
}

async function actRole(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const role = str(body.role, 20)
  if (!role) return json(400, { ok: false, code: 'BAD_ROLE', error: '직함이 필요해요' })
  if (!canView(v, role)) return FORBID()
  const refresh = body.refresh === true
  const st = await settingsOf(db)
  const br = bridgeOf(st)
  const sources = await sourcesOf(db, role)
  // 새로 읽기(refresh)만 기다린다 — 평소엔 보관본으로 바로 답하고 구글 확인은 뒤에서
  let busy = false
  if (br && refresh) await refreshRole(db, br, role, sources, true)
  else if (br && sources.length) busy = checkLater(`role:${role}`, () => refreshRole(db, br, role, sources, false))
  const files = await filesOf(db, role)
  const members = await roleMembers(db)
  const names = members.get(role) ?? []
  const today = kstToday()
  const soon = addDays(today, 45)
  const past = addDays(today, -60)
  const upcoming: RowRef[] = []
  const overdue: RowRef[] = []
  const mine = await parsedMany(db, files.map((f) => f.file_id))
  for (const f of files) {
    const p = mine.get(f.file_id)
    if (!p) continue
    for (const s of p.sheets) {
      const dc = colOf(s, 'date')
      if (dc == null) continue
      const sc = colOf(s, 'status')
      for (const row of s.rows) {
        const d = row.d?.[dc]?.slice(0, 10)
        if (!d) continue
        const status = sc != null ? row.cells[sc] : ''
        if (d >= today && d <= soon && !isDone(status)) upcoming.push(refOf(f.file_id, f.title, role, s, row))
        else if (d < today && d >= past && sc != null && status.trim() && !isDone(status)) overdue.push(refOf(f.file_id, f.title, role, s, row))
      }
    }
  }
  upcoming.sort((a, b) => `${a.date}${a.time ?? ''}`.localeCompare(`${b.date}${b.time ?? ''}`))
  overdue.sort((a, b) => String(a.date).localeCompare(String(b.date)))
  // 서로 연동 — 다른 직함 시트에서 담당자가 이 직함·이름인 줄(보관본만 본다)
  const assigned: RowRef[] = []
  const tokens = tokensOf(names)
  const others = await q(db, `select distinct on (f.file_id) f.file_id, f.exec_role from office.office_ws_files f
                               where f.exec_role <> $1 and not exists (select 1 from office.office_ws_files g where g.file_id = f.file_id and g.exec_role = $1)`, [role])
  const theirs = await parsedMany(db, others.rows.map((o) => String(o.file_id)))
  for (const o of others.rows) {
    if (assigned.length >= 40) break
    const p = theirs.get(String(o.file_id))
    if (!p) continue
    for (const s of p.sheets) {
      const sc = colOf(s, 'status')
      const dc = colOf(s, 'date')
      for (const row of assignedRows(s, role, tokens)) {
        const status = sc != null ? row.cells[sc] : ''
        if (isDone(status)) continue
        // 지난 날짜는 '아직 안 끝났다' 고 적힌 줄만(상태 칸이 없는 배정표의 지난 예식이 할 일로 쌓이지 않게) · 먼 날짜는 그때 가서
        const d = dc != null ? row.d?.[dc]?.slice(0, 10) : undefined
        if (d && (d > soon || (d < today && (d < past || !status.trim())))) continue
        assigned.push(refOf(p.meta.file_id, p.meta.title, String(o.exec_role), s, row))
        if (assigned.length >= 40) break
      }
    }
  }
  return json(200, {
    ok: true, role, names,
    sources: sources.map((s) => ({ ...s, added_at: s.added_at ?? '' })),
    files: files.map(fileView),
    upcoming: upcoming.slice(0, 40), overdue: overdue.slice(-30), assigned,
    checking: busy,
  })
}

/** 직함의 폴더를 다시 풀고(10분마다) 드라이브에서 바뀐 시트만 다시 읽는다 — 처음 보는 시트도 읽는다 · 한 번에 최대 12개 */
async function refreshRole(db: DiDb, br: BridgeSettings, role: string, sources: SourceRow[], force: boolean): Promise<void> {
  await resolveSources(db, br, sources, force)
  const files = await filesOf(db, role)
  if (!files.length) return
  let changed: string[] = []
  try {
    const meta = await callBridge<{ files?: Array<{ id: string; updated?: string; error?: string }> }>(br, 'meta', { ids: files.map((f) => f.file_id).slice(0, 150) }, 30_000)
    const up = new Map((meta.files ?? []).map((f) => [f.id, f.error ? null : f.updated ?? null]))
    changed = files.filter((f) => force || !f.fetched_at || (up.get(f.file_id) && (!f.drive_updated_at || new Date(String(up.get(f.file_id))).getTime() !== new Date(f.drive_updated_at).getTime()))).map((f) => f.file_id)
    for (const f of files) if (!changed.includes(f.file_id) && up.get(f.file_id)) lastChecked.set(f.file_id, Date.now())
  } catch (e) {
    if (!(e instanceof BridgeError)) throw e
    await noteBridgeError(db, e)
  }
  const todo = changed.slice(0, 12)
  for (let i = 0; i < todo.length; i += 2) await Promise.all(todo.slice(i, i + 2).map((id) => loadFile(db, br, id, true).catch((e) => { if (e instanceof BridgeError) return null; throw e })))
}

type Access = { full: boolean; rows: Map<string, Set<number>> | null; role: string; tokens: string[] }
/**
 * 이 파일을 어디까지 — full(직함이 맞거나 CTO·루트) · 아니면 담당 줄만(이사 직함이 있을 때만 — 담당자 칸이 내 직함이거나
 * 같은 직함 사람 이름과 똑같은 줄 · ws_role '나에게 온 업무' 와 같은 셈).
 */
async function accessOf(db: DiQueryable, v: Viewer, fileId: string, sheets: ParsedSheet[] | null): Promise<Access | null> {
  const rr = await q(db, `select exec_role from office.office_ws_files where file_id = $1`, [fileId])
  const roles = rr.rows.map((x) => String(x.exec_role)).sort((a, b) => roleRank(a) - roleRank(b))
  if (!roles.length) return null
  if (v.canAll || (v.role && roles.includes(v.role))) return { full: true, rows: null, role: v.role && roles.includes(v.role) ? v.role : roles[0], tokens: [] }
  if (!v.role || !sheets) return null
  const tokens = tokensOf([...((await roleMembers(db)).get(v.role) ?? []), v.name])
  const rows = new Map<string, Set<number>>()
  for (const s of sheets) {
    const hit = assignedRows(s, v.role, tokens)
    if (hit.length) rows.set(s.name, new Set(hit.map((x) => x.r)))
  }
  return rows.size ? { full: false, rows, role: roles[0], tokens } : null
}

async function actFile(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const fileId = driveIdOf(str(body.file_id, 200))
  if (!fileId) return json(400, { ok: false, code: 'BAD_FILE', error: '시트가 필요해요' })
  const known = await q(db, `select 1 from office.office_ws_files where file_id = $1 limit 1`, [fileId])
  if (!known.rows.length) return json(404, { ok: false, code: 'NOT_FOUND', error: '워크스페이스에 없는 시트예요' })
  const br = bridgeOf(await settingsOf(db))
  const pre = await parsedFor(db, fileId)
  let acc = await accessOf(db, v, fileId, pre?.sheets ?? null)
  if (!acc) return FORBID()
  const refresh = acc.full && body.refresh === true
  let busy = false
  let c: CacheRow | null
  if (!refresh && pre) {
    c = await cacheRow(db, fileId)
    if (br) busy = checkLater(`file:${fileId}`, () => loadFile(db, br, fileId, false))
  } else c = await loadFile(db, br, fileId, refresh)
  if (!c?.data) return json(c?.error ? 502 : 409, { ok: false, code: c?.error ? 'BRIDGE_ERROR' : 'NOT_CONNECTED', error: c?.error ?? '구글 드라이브가 아직 연결되지 않았어요' })
  if (!acc.full) acc = await accessOf(db, v, fileId, parsedOf(c)) // 새로 읽었으면 담당 줄도 다시
  if (!acc) return FORBID()
  const a = acc
  const sheets = parsedOf(c)
    .map((s) => (a.full ? sheetOut(s, true) : a.rows?.has(s.name) ? sheetOut(s, true, a.rows.get(s.name)) : null))
    .filter((x): x is NonNullable<typeof x> => !!x)
  const fr = await q(db, `select folder from office.office_ws_files where file_id = $1 and exec_role = $2`, [fileId, a.role])
  return json(200, {
    ok: true,
    file: fileView({ role: a.role, file_id: fileId, title: c.title, url: c.url, folder: a.full && fr.rows[0]?.folder ? String(fr.rows[0].folder) : null, drive_updated_at: c.drive_updated_at, fetched_at: c.fetched_at, error: c.error }),
    sheets,
    limited: !a.full,
    checking: busy,
  })
}

/** 줄 하나만 — 홈 목록에서 눌렀을 때(큰 시트를 통째로 받지 않게). 보관본으로 답한다 */
async function actRow(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const fileId = driveIdOf(str(body.file_id, 200))
  const name = typeof body.sheet === 'string' ? noNul(body.sheet).slice(0, 200) : ''
  const r = Number(body.r)
  if (!fileId || !name || !Number.isInteger(r) || r < 1) return json(400, { ok: false, code: 'BAD_ROW', error: '시트 줄이 이상해요' })
  const p = await parsedFor(db, fileId)
  const acc = p ? await accessOf(db, v, fileId, p.sheets) : null
  if (!p || !acc) return FORBID()
  if (!acc.full && !acc.rows?.get(name)?.has(r)) return FORBID()
  const s = p.sheets.find((x) => x.name === name)
  if (!s || !s.rows.some((x) => x.r === r)) return json(404, { ok: false, code: 'NOT_FOUND', error: '그 줄을 찾지 못했어요' })
  return json(200, {
    ok: true,
    file: fileView({ role: acc.role, file_id: fileId, title: p.meta.title, url: p.meta.url, folder: null, drive_updated_at: p.meta.drive_updated_at, fetched_at: p.meta.fetched_at, error: p.meta.error }),
    sheet: sheetOut(s, true, new Set([r]), acc.full),
    limited: !acc.full,
  })
}

type CellEdit = { c: number; v: string; expect: string }
function editsOf(raw: unknown, withExpect: boolean): CellEdit[] | null {
  if (!Array.isArray(raw) || !raw.length || raw.length > 40) return null
  const out: CellEdit[] = []
  for (const x of raw) {
    if (!x || typeof x !== 'object') return null
    const o = x as Record<string, unknown>
    const c = Number(o.c)
    if (!Number.isInteger(c) || c < 0 || c >= 30) return null
    out.push({ c, v: sheetDay(wellFormed(noNul(typeof o.v === 'string' ? o.v : String(o.v ?? ''))).slice(0, 5000)), expect: withExpect ? (typeof o.expect === 'string' ? o.expect : String(o.expect ?? '')) : '' })
  }
  return out
}

/** 다리가 준 한 줄을 보관본에 덮는다(다시 읽지 않고 바로 보이게) — 그 보관본 줄을 잠그고 읽고 쓴다 */
async function patchCacheRow(db: DiDb, fileId: string, sheet: string, row0: { r: number; cells: string[]; dates?: Record<string, string> }): Promise<CacheRow | null> {
  const row = cleanRow(row0)
  parsedMemo.delete(fileId)
  return withTx(db, async (t) => {
    const r0 = await q(t, `select file_id, title, url, drive_updated_at, fetched_at, synced_at, data, error from office.office_ws_cache where file_id = $1 for update`, [fileId], 10_000)
    if (!r0.rows[0]) return null
    const c = cacheOf(r0.rows[0])
    const data = { ...(c.data ?? {}), sheets: (c.data?.sheets ?? []).map((s) => {
    if (s.name !== sheet) return s
    const display = (s.display ?? []).map((x) => [...x])
    while (display.length < row.r) display.push([])
    display[row.r - 1] = row.cells.map((x) => String(x ?? ''))
    const dates: Record<string, string> = {}
    for (const [k, val] of Object.entries(s.dates ?? {})) if (!k.startsWith(`${row.r - 1},`)) dates[k] = val
    for (const [col, val] of Object.entries(row.dates ?? {})) dates[`${row.r - 1},${col}`] = val
    return { ...s, display, dates, rows: Math.max(Number(s.rows ?? 0), row.r) }
  }) }
    const r = await q(t, `update office.office_ws_cache set data = $2::jsonb, fetched_at = clock_timestamp() where file_id = $1 returning file_id, title, url, drive_updated_at, fetched_at, synced_at, data, error`, [fileId, JSON.stringify(data)], 15_000)
    return r.rows[0] ? cacheOf(r.rows[0]) : c
  }, '20s')
}
function rowOut(c: CacheRow, sheet: string, r: number) {
  const s = parsedOf(c).find((x) => x.name === sheet)
  const row = s?.rows.find((x) => x.r === r)
  return row ?? { r, cells: [] }
}
const syncTimers = new Map<string, ReturnType<typeof setTimeout>>()
function laterSync(db: DiDb, fileId: string) {
  const old = syncTimers.get(fileId)
  if (old) clearTimeout(old)
  syncTimers.set(fileId, setTimeout(() => {
    syncTimers.delete(fileId)
    cacheRow(db, fileId)
      .then((c) => (c?.data ? syncCalendar(db, c) : 0))
      .catch((e) => console.warn('[office-ws] 캘린더 맞추기 실패', pgCode(e) || (e as Error)?.name))
  }, 1500))
}

async function editTarget(db: DiDb, v: Viewer, body: Record<string, unknown>, needFull: boolean) {
  const fileId = driveIdOf(str(body.file_id, 200))
  const sheet = typeof body.sheet === 'string' ? noNul(body.sheet).slice(0, 200) : ''
  if (!fileId || !sheet) return { res: json(400, { ok: false, code: 'BAD_TARGET', error: '시트·탭이 필요해요' }) }
  const br = bridgeOf(await settingsOf(db))
  if (!br) return { res: NOT_CONNECTED() }
  const p = await parsedFor(db, fileId)
  const acc = await accessOf(db, v, fileId, p?.sheets ?? null)
  if (!acc || !p) return { res: FORBID() }
  if (needFull && !acc.full) return { res: json(403, { ok: false, code: 'FORBIDDEN', error: '내 담당 줄만 고칠 수 있어요(줄 추가·지우기는 시트 주인만)' }) }
  return { fileId, sheet, br, sheets: p.sheets, acc }
}
/** 줄이 밀린 것 같으면 뒤에서 통째로 다시 읽기 */
function laterReload(db: DiDb, br: BridgeSettings, fileId: string) {
  setImmediate(() => { loadFile(db, br, fileId, true).catch((e) => console.warn('[office-ws] 다시 읽기 실패', e instanceof BridgeError ? e.code : pgCode(e) || (e as Error)?.name)) })
}

async function actRowSave(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const t = await editTarget(db, v, body, false)
  if ('res' in t) return t.res as Response
  const r = Number(body.r)
  const cells = editsOf(body.cells, true)
  if (!Number.isInteger(r) || r < 1 || !cells) return json(400, { ok: false, code: 'BAD_ROW', error: '고칠 줄·칸이 이상해요' })
  if (!t.acc.full && !t.acc.rows?.get(t.sheet)?.has(r)) return json(403, { ok: false, code: 'FORBIDDEN', error: '내 담당 줄만 고칠 수 있어요' })
  const sh = t.sheets.find((x) => x.name === t.sheet)
  const cur = sh?.rows.find((x) => x.r === r)
  if (!sh || !cur) return json(409, { ok: false, code: 'CONFLICT', error: '시트 줄이 바뀌었어요', current: [] })
  // 줄 지문 — 고치지 않는 제목·담당자 칸이 그대로여야(줄이 밀렸으면 남의 줄에 쓰지 않게)
  const editing = new Set(cells.map((x) => x.c))
  let guardCols = [colOf(sh, 'title'), colOf(sh, 'owner')].filter((c): c is number => c != null && !editing.has(c))
  if (!guardCols.length) guardCols = cur.cells.map((v0, c) => (v0.trim() && !editing.has(c) ? c : -1)).filter((c) => c >= 0).slice(0, 2)
  const guard = guardCols.map((c) => ({ c, expect: cur.cells[c] ?? '' }))
  const res = await callBridge<{ error?: string; row?: { r: number; cells: string[]; dates?: Record<string, string> } }>(t.br, 'write', { id: t.fileId, sheet: t.sheet, row: r, cells, guard }, 45_000)
  if (res.error === 'CONFLICT') {
    laterReload(db, t.br, t.fileId)
    let current = (res.row?.cells ?? []).map((x) => wellFormed(String(x ?? '')))
    // 담당 줄만 보는 사람 = 그 자리 줄이 아직 내 담당일 때만 보여 준다
    const oc = colOf(sh, 'owner')
    if (!t.acc.full && (oc == null || !ownerMatches(current[oc] ?? '', v.role ?? '', t.acc.tokens))) current = []
    // 제목·담당자가 바뀌었으면(줄 밀림) 통째로 다시
    if (guardCols.some((c) => (res.row?.cells?.[c] ?? '') !== (cur.cells[c] ?? ''))) current = []
    return json(409, { ok: false, code: 'CONFLICT', error: '다른 사람이 먼저 고쳤어요', current })
  }
  if (res.error === 'FORMULA') return json(409, { ok: false, code: 'FORMULA', error: '수식 칸은 구글 시트에서 고쳐 주세요' })
  const c = res.row ? await patchCacheRow(db, t.fileId, t.sheet, res.row) : null
  laterSync(db, t.fileId)
  return json(200, { ok: true, row: c ? rowOut(c, t.sheet, r) : { r, cells: res.row?.cells ?? [] } })
}

async function actRowAdd(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const t = await editTarget(db, v, body, true)
  if ('res' in t) return t.res as Response
  const cells = editsOf(body.cells, false)
  if (!cells || !cells.some((x) => x.v.trim())) return json(400, { ok: false, code: 'EMPTY', error: '내용을 하나 이상 적어 주세요' })
  const res = await callBridge<{ row?: { r: number; cells: string[]; dates?: Record<string, string> } }>(t.br, 'append', { id: t.fileId, sheet: t.sheet, cells: cells.map(({ c, v: val }) => ({ c, v: val })) }, 45_000)
  if (!res.row) return json(502, { ok: false, code: 'BRIDGE_ERROR', error: '줄을 넣지 못했어요' })
  const c = await patchCacheRow(db, t.fileId, t.sheet, res.row)
  laterSync(db, t.fileId)
  return json(200, { ok: true, row: c ? rowOut(c, t.sheet, res.row.r) : { r: res.row.r, cells: res.row.cells } })
}

/**
 * 캘린더 [+] › 구글 시트 일정(261221 사장 "+버튼으로 그 구글 시트에 일정 추가") — 내가 줄을 넣을 수 있는(full = 내 직함 시트 · CEO·CTO·루트 전부)
 * 시트 중 날짜 칸이 있는 탭만. 보관본으로만 답한다(구글 안 부름) · 최근에 고친 시트가 위.
 */
async function actCalTargets(db: DiDb, v: Viewer): Promise<Response> {
  const roles = v.canAll ? null : v.role ? [v.role] : []
  if (roles && !roles.length) return json(200, { ok: true, targets: [] })
  const r = await q(db, `select f.exec_role, f.file_id, coalesce(nullif(c.title, ''), f.title) as title, coalesce(nullif(c.url, ''), f.url) as url, f.folder,
                             coalesce(c.drive_updated_at, f.drive_updated_at) as updated_at
                        from office.office_ws_files f left join office.office_ws_cache c on c.file_id = f.file_id
                       where ($1::text[] is null or f.exec_role = any($1::text[]))`, [roles])
  const files = new Map<string, { title: string; url: string; folder: string | null; updated_at: string | null; roles: string[] }>()
  for (const x of r.rows) {
    const id = String(x.file_id)
    const f = files.get(id) ?? { title: String(x.title ?? ''), url: String(x.url ?? ''), folder: x.folder ? String(x.folder) : null, updated_at: iso(x.updated_at), roles: [] }
    if (!f.roles.includes(String(x.exec_role))) f.roles.push(String(x.exec_role))
    files.set(id, f)
  }
  const parsed = await parsedMany(db, [...files.keys()])
  const targets: Array<{ file_id: string; title: string; url: string; folder: string | null; roles: string[]; updated_at: string | null; sheets: Array<{ name: string; rows: number; date_head: string }> }> = []
  for (const [id, f] of files) {
    const p = parsed.get(id)
    if (!p) continue
    const sheets = p.sheets.flatMap((s) => {
      const dc = colOf(s, 'date')
      return dc == null ? [] : [{ name: s.name, rows: s.rows.length, date_head: String(s.headers[dc] ?? '').slice(0, 40) }]
    })
    if (!sheets.length) continue
    f.roles.sort((a, b) => roleRank(a) - roleRank(b))
    targets.push({ file_id: id, title: f.title || '이름 없는 시트', url: f.url || `https://docs.google.com/spreadsheets/d/${id}/edit`, folder: f.folder, roles: f.roles, updated_at: f.updated_at, sheets })
  }
  targets.sort((a, b) => String(b.updated_at ?? '').localeCompare(String(a.updated_at ?? '')) || a.title.localeCompare(b.title, 'ko'))
  return json(200, { ok: true, targets: targets.slice(0, 400) })
}

async function actRowDelete(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const t = await editTarget(db, v, body, true)
  if ('res' in t) return t.res as Response
  const r = Number(body.r)
  const expect = Array.isArray(body.expect) ? body.expect.slice(0, 30).map((x) => String(x ?? '')) : null
  if (!Number.isInteger(r) || r < 1 || !expect) return json(400, { ok: false, code: 'BAD_ROW', error: '지울 줄이 이상해요' })
  const res = await callBridge<{ error?: string; row?: { r: number; cells: string[] } }>(t.br, 'delete', { id: t.fileId, sheet: t.sheet, row: r, expect }, 45_000)
  if (res.error === 'CONFLICT') return json(409, { ok: false, code: 'CONFLICT', error: '다른 사람이 먼저 고쳤어요', current: res.row?.cells ?? [] })
  // 줄이 당겨지니 통째로 다시 읽는다
  const next = await loadFile(db, t.br, t.fileId, true)
  if (next?.data) await syncCalendar(db, next)
  return json(200, { ok: true })
}

async function actSetup(db: DiDb): Promise<Response> {
  const st = await settingsOf(db, true)
  if (!st) return NOT_READY()
  return json(200, { ok: true, bridge: bridgeView(st), script: bridgeScript(), sources: (await sourcesOf(db)).map((s) => ({ ...s, added_at: s.added_at ?? '' })) })
}

async function actConnect(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const url = str(body.url, 400).replace(/\/(dev|exec)?(\?.*)?$/, '/exec')
  if (!BRIDGE_URL_RE.test(url)) return json(400, { ok: false, code: 'BAD_URL', error: '웹 앱 주소(https://script.google.com/macros/s/…/exec)를 붙여 주세요' })
  const st = await settingsOf(db, true)
  if (!st) return NOT_READY()
  // 같은 다리를 다시 넣는 경우 = 지금 비밀값으로 통하면 그대로 · 아니면 처음 연결(claim — 다리가 만든 비밀값을 한 번 받아 온다)
  let secret = st.secret
  let ping: { email?: string } | null = null
  try {
    ping = await callBridge<{ email?: string }>({ url, secret }, 'ping', {}, 30_000)
  } catch (e) {
    if (!(e instanceof BridgeError) || (e.code !== 'BRIDGE_UNCLAIMED' && e.code !== 'BRIDGE_SECRET')) throw e
    if (e.code === 'BRIDGE_SECRET') throw new BridgeError('BRIDGE_CLAIMED', '이 다리는 이미 다른 곳과 연결됐어요 — 스크립트 편집기에서 resetLink_ 를 한 번 실행한 뒤 다시 연결해 주세요')
    const got = await callBridge<{ secret?: string; email?: string }>({ url, secret: '' }, 'claim', {}, 30_000)
    if (typeof got.secret !== 'string' || !/^[0-9a-f]{32,128}$/.test(got.secret)) throw new BridgeError('BRIDGE_ERROR', '구글 다리가 비밀값을 주지 않았어요')
    secret = got.secret
    ping = await callBridge<{ email?: string }>({ url, secret }, 'ping', {}, 30_000)
  }
  const email = ping?.email ? String(ping.email).slice(0, 200) : null
  await q(db, `update office.office_ws_settings set bridge_url = $1, bridge_secret = $4, bridge_email = $2, checked_at = now(), last_error = null, updated_by = $3, updated_at = now() where id = 1`, [url, email, v.id, secret])
  return json(200, { ok: true, bridge: bridgeView(await settingsOf(db)) })
}

async function actBrowse(db: DiDb, body: Record<string, unknown>): Promise<Response> {
  const br = bridgeOf(await settingsOf(db))
  if (!br) return NOT_CONNECTED()
  const folderId = body.folder_id ? driveIdOf(str(body.folder_id, 300)) : null
  const res = await callBridge<{ folder?: { id: string; title: string; url: string }; items?: BridgeFile[] }>(br, 'list', folderId ? { folderId } : {}, 40_000)
  const items = (res.items ?? []).map((x) => ({ id: String(x.id), title: String(x.title ?? ''), kind: x.kind === 'folder' || x.kind === 'sheet' || x.kind === 'excel' ? x.kind : 'other', url: String(x.url ?? ''), updated_at: x.updated ?? null }))
  items.sort((a, b) => (a.kind === 'folder' ? 0 : a.kind === 'sheet' ? 1 : 2) - (b.kind === 'folder' ? 0 : b.kind === 'sheet' ? 1 : 2) || a.title.localeCompare(b.title, 'ko'))
  return json(200, { ok: true, folder: res.folder ?? null, items })
}

async function actSourceAdd(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const role = str(body.role, 20)
  const id = driveIdOf(str(body.id_or_url, 500))
  if (!role) return json(400, { ok: false, code: 'BAD_ROLE', error: '직함을 골라 주세요' })
  if (!id) return json(400, { ok: false, code: 'BAD_URL', error: '구글 드라이브 폴더·시트 주소를 붙여 주세요' })
  const br = bridgeOf(await settingsOf(db))
  if (!br) return NOT_CONNECTED()
  const res = await callBridge<{ file?: BridgeFile }>(br, 'file', { id }, 30_000)
  const f = res.file
  if (!f) return json(404, { ok: false, code: 'NOT_FOUND', error: '드라이브에서 찾지 못했어요' })
  if (body.kind === 'media') {
    if (f.kind !== 'folder') return json(400, { ok: false, code: 'NOT_FOLDER', error: '사진·영상은 폴더로 넣어 주세요' })
    const m = await q(db, `insert into office.office_ws_sources (exec_role, kind, drive_id, title, url, added_by) values ($1, 'media', $2, $3, $4, $5)
                           on conflict (exec_role, kind, drive_id) where deleted_at is null do update set title = excluded.title, url = excluded.url
                           returning id, exec_role, kind, drive_id, title, url, created_at`,
      [role, f.id ? String(f.id) : id, String(f.title ?? '').slice(0, 300), String(f.url ?? ''), v.id])
    const ms = sourceOf(m.rows[0])
    forgetAlbum(ms.drive_id)
    return json(200, { ok: true, source: { ...ms, added_at: ms.added_at ?? '' } })
  }
  if (f.kind === 'excel') return json(400, { ok: false, code: 'EXCEL', error: '엑셀 파일이에요 — 구글 시트에서 열고 [파일 › Google Sheets로 저장] 한 뒤 그 시트를 넣어 주세요' })
  if (f.kind !== 'folder' && f.kind !== 'sheet') return json(400, { ok: false, code: 'NOT_SHEET', error: '폴더나 구글 시트만 넣을 수 있어요' })
  const r = await q(db, `insert into office.office_ws_sources (exec_role, kind, drive_id, title, url, added_by) values ($1, $2, $3, $4, $5, $6)
                         on conflict (exec_role, kind, drive_id) where deleted_at is null do update set title = excluded.title, url = excluded.url
                         returning id, exec_role, kind, drive_id, title, url, created_at`,
    [role, f.kind, f.id ? String(f.id) : id, String(f.title ?? '').slice(0, 300), String(f.url ?? ''), v.id])
  const src = sourceOf(r.rows[0])
  lastResolved.delete(src.id)
  await resolveSources(db, br, [src], true)
  // 시트 내용 · 캘린더는 응답 뒤에(폴더면 오래 걸린다)
  setImmediate(() => {
    void (async () => {
      const files = await q(db, `select file_id from office.office_ws_files where source_id = $1`, [src.id])
      for (const x of files.rows) {
        const c = await loadFile(db, br, String(x.file_id), false).catch(() => null)
        if (c?.data) await syncCalendar(db, c).catch(() => 0)
      }
    })().catch((e) => console.warn('[office-ws] 새 폴더 읽기 실패', pgCode(e) || (e as Error)?.name))
  })
  return json(200, { ok: true, source: { ...src, added_at: src.added_at ?? '' } })
}

// ── 사진·영상(사진첩 = kind 'media' · workspace-media.ts) ─────────────────────

async function actMedia(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const role = str(body.role, 20)
  if (!role) return json(400, { ok: false, code: 'BAD_ROLE', error: '직함이 필요해요' })
  if (!canView(v, role)) return FORBID()
  const sources = (await sourcesOf(db, role)).filter((s) => s.kind === 'media')
  if (!sources.length) return json(200, { ok: true, role, albums: [] })
  const br = bridgeOf(await settingsOf(db))
  if (!br) return NOT_CONNECTED()
  const albums = await mediaAlbums(br, sources)
  return json(200, { ok: true, role, albums })
}

async function actMediaList(db: DiDb, v: Viewer, body: Record<string, unknown>): Promise<Response> {
  const sid = uuidOf(body.source_id)
  if (!sid) return json(400, { ok: false, code: 'BAD_ID', error: '사진첩 id 가 필요해요' })
  const r = await q(db, `select id, exec_role, kind, drive_id, title, url, created_at from office.office_ws_sources where id = $1 and kind = 'media' and deleted_at is null`, [sid])
  if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '사진첩이 없어요 — 연결이 빠졌을 수 있어요' })
  const src = sourceOf(r.rows[0])
  // 같은 폴더가 내 직함에도 사진첩으로 걸려 있으면 볼 수 있다(채팅 업로드 알림의 바로가기는 그중 한 사진첩을 가리킨다)
  if (!canView(v, src.role)) {
    const mine = v.role ? await q(db, `select 1 from office.office_ws_sources where kind = 'media' and drive_id = $1 and exec_role = $2 and deleted_at is null limit 1`, [src.drive_id, v.role]) : null
    if (!mine?.rows[0]) return FORBID()
  }
  // 하위 폴더 = 이 사진첩 목록에서 받은 폴더 열쇠가 맞을 때만
  const sub = str(body.folder_id, 200)
  if (sub && (!DRIVE_ID_RX.test(sub) || !verifyFolderToken(src.id, sub, str(body.ft, 64)))) return json(403, { ok: false, code: 'BAD_FOLDER', error: '이 사진첩 밖 폴더예요' })
  const folderId = sub || src.drive_id
  const cursor = str(body.cursor, 1000) || null
  const br = bridgeOf(await settingsOf(db))
  if (!br) return NOT_CONNECTED()
  const [page, folderName] = await Promise.all([mediaPage(br, src.id, folderId, cursor), sub && !cursor ? folderTitle(br, sub).catch(() => '') : Promise.resolve('')])
  return json(200, { ok: true, source: { id: src.id, role: src.role, title: src.title, url: src.url, drive_id: src.drive_id }, folder_id: folderId, folder_name: folderName || null, ...page })
}

// ── 캘린더(server.ts 가 부른다) ──────────────────────────────────────────────

let wsReadyAt = 0
let wsReady = false
async function wsTablesReady(db: DiQueryable): Promise<boolean> {
  if (Date.now() - wsReadyAt < (wsReady ? 600_000 : 30_000)) return wsReady
  const r = await q(db, `select to_regclass('office.office_ws_files') is not null as ok`)
  wsReady = r.rows[0]?.ok === true
  wsReadyAt = Date.now()
  return wsReady
}

/**
 * 일정 목록·검색에 붙일 조각 — 시트에서 온 일정(source 'sheet')은 그 시트 직함을 볼 수 있는 사람에게만.
 * n = 이 조각이 쓸 자리 번호($n) · cols = 시트 칸(0004 적용 뒤에만).
 */
export async function wsEventFilter(db: DiQueryable, auth: Auth, n: number): Promise<{ sql: string; params: unknown[]; cols: string }> {
  try {
    if (!(await wsTablesReady(db))) return { sql: '', params: [], cols: '' }
    const cols = ', ws_file_id, ws_sheet, ws_row, ws_role'
    const roles = await wsVisibleRoles(db, auth)
    if (roles === null) return { sql: '', params: [], cols }
    return {
      sql: ` and (source <> 'sheet' or exists (select 1 from office.office_ws_files f where f.file_id = office_calendar_events.ws_file_id and f.exec_role = any($${n}::text[])))`,
      params: [roles],
      cols,
    }
  } catch {
    return { sql: ` and source <> 'sheet'`, params: [], cols: '' }
  }
}

/** 일정 행 → 시트 자리(화면이 워크스페이스로 보낼 때) */
export function wsRefOf(r: Record<string, unknown>): { file_id: string; sheet: string; r: number; role: string } | null {
  if (r.source !== 'sheet' || !r.ws_file_id) return null
  return { file_id: String(r.ws_file_id), sheet: String(r.ws_sheet ?? ''), r: Number(r.ws_row ?? 0), role: String(r.ws_role ?? '') }
}

async function actSourceRemove(db: DiDb, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const gone = await q(db, `update office.office_ws_sources set deleted_at = now() where id = $1 and deleted_at is null returning exec_role`, [id])
  await q(db, `delete from office.office_ws_files where source_id = $1`, [id])
  lastResolved.delete(id)
  const role = gone.rows[0]?.exec_role ? String(gone.rows[0].exec_role) : null
  const br = bridgeOf(await settingsOf(db))
  if (br && role) await resolveSources(db, br, await sourcesOf(db, role), true).catch((e) => { if (!(e instanceof BridgeError)) throw e })
  await sweepOrphans(db)
  return json(200, { ok: true })
}
