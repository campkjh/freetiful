/**
 * 워크스페이스 새 업로드 알림(261221 사장 "새로운 게 업로드되면 사내 채팅방에 누가 올렸는지 나오게 · 바로가기 버튼으로 이동").
 *  · 10분 동기화(workspace-server doSync) 끝에 — 업무용 드라이브에서 '지난번 본 때 ~ 3분 전' 사이에 새로 생긴 사진·영상·구글 시트를 찾는다(Drive files.list createdTime).
 *    (3분 = 드라이브 검색에 막 올라온 파일이 늦게 잡히는 몫 · 오래 꺼져 있었어도 최대 3일 전까지만)
 *  · 그 파일 위 폴더들을 거슬러 올라가 연결된 사진첩(media · 사진·영상) / 시트 폴더(folder · 구글 시트, 3단 안)에 들었으면 →
 *    사내 단체방(env OFFICE_WS_NOTICE_ROOM · 없으면 가장 오래된 단체방 = '프리티풀 사내')에 '워크스페이스' 이름으로 글 하나:
 *      김정훈이사님이 사진 12장 · 영상 1개를 올렸어요
 *      본부장 › 행사진행중인 사진/영상들 › 송년회
 *      https://freetiful.com/chat?office=workspace&ws_m=…   ← 화면은 이 줄을 숨기고 [바로가기] 단추로 그린다(lib/ws-link)
 *  · 올린 사람 = 드라이브 '마지막 수정자'(없으면 소유자) — 구글 메일이 사내 계정 아이디와 같으면 사내 이름, 아니면 구글 이름(메일은 안 싣는다).
 *    다리 계정(업무용 공용 계정)이 올린 것은 사람을 알 수 없으니 '프리티풀 계정에서 … 올렸어요'.
 *  · 묶음 = (연결 · 올린 사람 · 사진영상/시트) 하나에 글 하나 — 압축을 풀어 하위 폴더 여러 곳에 한꺼번에 올려도 글 하나(폴더 n곳),
 *    바로가기 = 그 파일들의 공통 상위 폴더 · client_id(ws-up:해시) 로 두 번 안 넣는다 · 폰 알림 = 사람이 보낸 새 글과 같은 길.
 *  · 본 때(uploads_seen_at · 0006) — 처음(null)엔 지금으로만 적고 옛 파일은 알리지 않는다 · 드라이브가 실패하면 그대로 두고 다음 회차에 다시.
 */
import { createHash } from 'node:crypto'
import { pgCode, q, type DiQueryable } from './shims/db'
import type { BridgeSettings } from './workspace-bridge'
import { driveJson, folderToken, DRIVE_ID_RX } from './workspace-media'
import { pushOfficeMessage, type OfficePushPorts } from './lib/mention-server'

const WEB = (process.env.OFFICE_WEB_ORIGIN || 'https://freetiful.com').replace(/\/+$/, '').replace(/\\n/g, '').trim()
const SETTLE_MS = 3 * 60_000
const MAX_BACK_MS = 3 * 86_400_000
const SHEET = 'application/vnd.google-apps.spreadsheet'
const BOT_LOGIN = 'bot:workspace'
const BOT_NAME = '워크스페이스'
/** 시트 폴더는 3단 안만(resolveSources 의 sheets_in depth 3 과 같게 — 더 깊으면 워크스페이스에 안 뜬다) */
const SHEET_DEPTH = 3

export type NotifySource = { id: string; role: string; kind: 'folder' | 'sheet' | 'media'; drive_id: string; title: string }
type DriveUser = { displayName?: string; emailAddress?: string }
type NewFile = { id: string; name?: string; mimeType?: string; parents?: string[]; createdTime?: string; lastModifyingUser?: DriveUser; owners?: DriveUser[] }

// ── 폴더 거슬러 오르기(30분 보관) ─────────────────────────────────────────────

const FOLDER_MS = 30 * 60_000
const folderCache = new Map<string, { at: number; name: string; parent: string | null }>()
async function folderInfo(br: BridgeSettings, id: string): Promise<{ name: string; parent: string | null } | null> {
  const have = folderCache.get(id)
  if (have && Date.now() - have.at < FOLDER_MS) return have
  try {
    const f = await driveJson<{ name?: string; parents?: string[] }>(br, `/files/${id}?fields=name,parents&supportsAllDrives=true`, 15_000)
    const v = { at: Date.now(), name: String(f.name ?? ''), parent: f.parents?.[0] && DRIVE_ID_RX.test(f.parents[0]) ? f.parents[0] : null }
    folderCache.set(id, v)
    if (folderCache.size > 2000) for (const k of folderCache.keys()) { folderCache.delete(k); if (folderCache.size <= 1500) break }
    return v
  } catch {
    return null
  }
}

/** 파일 위 폴더 줄(바로 위부터 · 최대 12단) — [{id, name}] */
async function chainOf(br: BridgeSettings, parent: string | undefined): Promise<Array<{ id: string; name: string }>> {
  const out: Array<{ id: string; name: string }> = []
  let cur = parent && DRIVE_ID_RX.test(parent) ? parent : null
  for (let i = 0; i < 12 && cur; i++) {
    const f = await folderInfo(br, cur)
    if (!f) break
    out.push({ id: cur, name: f.name })
    cur = f.parent
  }
  return out
}

// ── 사람 · 방 ────────────────────────────────────────────────────────────────

type Who = { name: string; shared: boolean }
async function whoOf(db: DiQueryable, f: NewFile, sharedEmail: string): Promise<Who> {
  const u = f.lastModifyingUser?.displayName || f.lastModifyingUser?.emailAddress ? f.lastModifyingUser : f.owners?.[0]
  const email = String(u?.emailAddress ?? '').trim().toLowerCase()
  const display = String(u?.displayName ?? '').trim().slice(0, 40)
  if (email && sharedEmail && email === sharedEmail) return { name: display || '업무용', shared: true }
  if (email) {
    const r = await q(db, `select nickname from office.office_members where lower(login_id) = $1 and is_active = true and deleted_at is null limit 1`, [email])
    const nick = String(r.rows[0]?.nickname ?? '').trim()
    if (nick) return { name: nick, shared: false }
  }
  return { name: display || '누군가', shared: false }
}

async function noticeRoom(db: DiQueryable): Promise<string | null> {
  const env = String(process.env.OFFICE_WS_NOTICE_ROOM ?? '').trim()
  if (/^[0-9a-f-]{36}$/i.test(env)) return env
  const r = await q(db, `select id from office.office_chat_rooms where deleted_at is null and private_owner is null and dm_a is null order by created_at limit 1`)
  return r.rows[0] ? String(r.rows[0].id) : null
}

// ── 글 ──────────────────────────────────────────────────────────────────────

const josa = (word: string, withBatchim: string, without: string) => {
  const c = word.charCodeAt(word.length - 1)
  if (c < 0xac00 || c > 0xd7a3) return without
  return (c - 0xac00) % 28 ? withBatchim : without
}

type Crumb = { id: string; name: string }
type Group = {
  key: string; kind: 'media' | 'sheet'; src: NotifySource; roles: Set<string>; who: string; shared: boolean
  /** 연결 바로 아래부터 파일들의 공통 상위 폴더까지(빈 배열 = 연결 맨 위) */
  common: Crumb[]; folders: Set<string>; images: number; videos: number; sheets: Array<{ id: string; name: string }>
  /** 묶음에 든 파일 id — 두 번 안 넣는 열쇠(같은 파일 묶음 = 같은 글) */
  ids: string[]
}

/** 두 폴더 줄(위→아래)의 공통 앞부분 */
function commonPrefix(a: Crumb[], b: Crumb[]): Crumb[] {
  let i = 0
  while (i < a.length && i < b.length && a[i].id === b[i].id) i++
  return a.slice(0, i)
}
const num = (n: number) => n.toLocaleString('ko-KR')

function bodyOf(g: Group): string {
  // 사람 = '김정훈이사님이' · 공용 계정 = '프리티풀 계정에서'
  const who = g.shared ? `${g.who} 계정에서` : `${g.who}님이`
  let head: string
  if (g.kind === 'media') {
    const parts = [g.images ? `사진 ${num(g.images)}장` : null, g.videos ? `영상 ${num(g.videos)}개` : null].filter(Boolean) as string[]
    const last = parts[parts.length - 1]
    head = `${who} ${parts.join(' · ')}${josa(last, '을', '를')} 올렸어요${g.folders.size > 1 ? ` (폴더 ${g.folders.size}곳)` : ''}`
  } else {
    const names = g.sheets.slice(0, 3).map((s) => `‘${s.name.slice(0, 40)}’`).join(', ')
    head = g.sheets.length === 1 ? `${who} 새 시트 ${names}${josa(g.sheets[0].name.replace(/[^가-힣A-Za-z0-9]+$/, '') || '시트', '을', '를')} 올렸어요`
      : `${who} 새 시트 ${g.sheets.length}개를 올렸어요 — ${names}${g.sheets.length > 3 ? ' 외' : ''}`
  }
  const where = [[...g.roles].join('·'), g.src.title, ...g.common.map((c) => c.name)].filter(Boolean).join(' › ')
  const folder = g.common.length ? g.common[g.common.length - 1] : null
  let link: string
  if (g.kind === 'media') {
    const qs = new URLSearchParams({ office: 'workspace', ws_m: g.src.id })
    if (folder) { qs.set('ws_f', folder.id); qs.set('ws_t', folderToken(g.src.id, folder.id)) }
    link = `${WEB}/chat?${qs.toString()}`
  } else {
    link = `${WEB}/chat?${new URLSearchParams({ office: 'workspace', ws_file: g.sheets[0].id }).toString()}`
  }
  return `${head}\n${where}\n${link}`.slice(0, 3900)
}

// ── 본몸 ─────────────────────────────────────────────────────────────────────

/**
 * 새 업로드를 찾아 알린다 — 돌려주는 값 = 넣은 글 수. 던지지 않는 쪽이 아니다(부르는 쪽이 catch — 동기화는 그대로).
 * sources = 지금 살아 있는 연결 전부(시트 폴더 · 사진첩).
 */
export async function announceUploads(db: DiQueryable, br: BridgeSettings, sources: NotifySource[], ports: OfficePushPorts | null): Promise<number> {
  let seen: Date | null
  let sharedEmail = ''
  try {
    const r = await q(db, `select uploads_seen_at, bridge_email from office.office_ws_settings where id = 1`)
    seen = r.rows[0]?.uploads_seen_at instanceof Date ? r.rows[0].uploads_seen_at : null
    sharedEmail = String(r.rows[0]?.bridge_email ?? '').trim().toLowerCase()
  } catch (e) {
    if (pgCode(e) === '42703') return 0 // 0006 전
    throw e
  }
  const until = new Date(Math.floor((Date.now() - SETTLE_MS) / 1000) * 1000)
  const mark = () => q(db, `update office.office_ws_settings set uploads_seen_at = $1 where id = 1`, [until])
  if (!seen) { await mark(); return 0 }
  const since = new Date(Math.max(seen.getTime(), Date.now() - MAX_BACK_MS))
  if (since >= until) return 0
  const watched = sources.filter((s) => s.kind === 'media' || s.kind === 'folder')
  if (!watched.length) { await mark(); return 0 }

  // ① 새 파일(사진·영상·구글 시트)
  const t = (d: Date) => d.toISOString().slice(0, 19)
  const query = encodeURIComponent(`createdTime > '${t(since)}' and createdTime <= '${t(until)}' and trashed = false and (mimeType contains 'image/' or mimeType contains 'video/' or mimeType = '${SHEET}')`)
  const fields = encodeURIComponent('nextPageToken,files(id,name,mimeType,parents,createdTime,lastModifyingUser(displayName,emailAddress),owners(displayName,emailAddress))')
  const files: NewFile[] = []
  let cursor = ''
  for (let i = 0; i < 5; i++) {
    const r = await driveJson<{ files?: NewFile[]; nextPageToken?: string }>(br,
      `/files?q=${query}&fields=${fields}&pageSize=1000&orderBy=createdTime&supportsAllDrives=true&includeItemsFromAllDrives=true${cursor ? `&pageToken=${encodeURIComponent(cursor)}` : ''}`, 40_000)
    files.push(...(r.files ?? []).filter((f) => f && DRIVE_ID_RX.test(f.id)))
    cursor = r.nextPageToken ? String(r.nextPageToken) : ''
    if (!cursor) break
  }

  // ② 어느 연결에 들었나 → 묶기
  const byDrive = new Map<string, NotifySource[]>()
  for (const s of watched) byDrive.set(s.drive_id, [...(byDrive.get(s.drive_id) ?? []), s])
  const groups = new Map<string, Group>()
  const whoCache = new Map<string, Promise<Who>>()
  for (const f of files) {
    const mime = String(f.mimeType ?? '')
    const kind: 'media' | 'sheet' = mime === SHEET ? 'sheet' : 'media'
    const chain = await chainOf(br, f.parents?.[0])
    // 가장 가까운 연결(사진첩은 media · 시트는 folder)
    let hit: { srcs: NotifySource[]; depth: number } | null = null
    for (let d = 0; d < chain.length; d++) {
      const srcs = (byDrive.get(chain[d].id) ?? []).filter((s) => (kind === 'media' ? s.kind === 'media' : s.kind === 'folder'))
      if (srcs.length) { hit = { srcs, depth: d }; break }
    }
    if (!hit) continue
    if (kind === 'sheet' && hit.depth >= SHEET_DEPTH) continue
    const u = f.lastModifyingUser?.displayName || f.lastModifyingUser?.emailAddress ? f.lastModifyingUser : f.owners?.[0]
    const wk = `${u?.emailAddress ?? ''}|${u?.displayName ?? ''}`
    if (!whoCache.has(wk)) whoCache.set(wk, whoOf(db, f, sharedEmail))
    const who = await whoCache.get(wk)!
    const parent = chain[0]
    const src = hit.srcs[0]
    // 연결 바로 아래 → 파일 바로 위 폴더(위→아래)
    const below = chain.slice(0, hit.depth).reverse()
    const key = `${kind}|${src.drive_id}|${who.shared ? '@' : ''}${who.name}`
    let g = groups.get(key)
    if (!g) {
      g = { key, kind, src, roles: new Set(hit.srcs.map((s) => s.role)), who: who.name, shared: who.shared, common: below, folders: new Set(), images: 0, videos: 0, sheets: [], ids: [] }
      groups.set(key, g)
    } else g.common = commonPrefix(g.common, below)
    g.folders.add(parent.id)
    g.ids.push(f.id)
    for (const s of hit.srcs) g.roles.add(s.role)
    if (kind === 'sheet') {
      g.sheets.push({ id: f.id, name: String(f.name ?? '시트') })
      // 바로가기가 바로 열리게 — 워크스페이스 목록에 먼저 넣어 둔다(다음 동기화의 폴더 풀기와 같은 줄)
      for (const s of hit.srcs) {
        await q(db, `insert into office.office_ws_files (exec_role, file_id, source_id, title, url, folder, seen_at) values ($1, $2, $3, $4, $5, $6, now())
                     on conflict (exec_role, file_id) do nothing`,
        [s.role, f.id, s.id, String(f.name ?? '').slice(0, 300), `https://docs.google.com/spreadsheets/d/${f.id}/edit`, hit.depth > 0 ? parent.name.slice(0, 300) : null])
      }
    } else if (mime.startsWith('video/')) g.videos++
    else g.images++
  }

  // ③ 글 넣기
  let n = 0
  if (groups.size) {
    const room = await noticeRoom(db)
    if (room) {
      for (const g of groups.values()) {
        const cid = `ws-up:${createHash('sha256').update(`${g.key}|${[...g.ids].sort().join(',')}`).digest('base64url').slice(0, 40)}`
        const r = await q(db, `insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, client_id, ai_status)
            values ($1, md5('office-workspace-bot')::uuid, $2, $3, $4, 'free', 'default', $5, 'skipped')
            on conflict (sender_id, client_id) where client_id is not null do nothing returning id`,
        [room, BOT_LOGIN, BOT_NAME, bodyOf(g), cid])
        const id = r.rows[0]?.id ? String(r.rows[0].id) : null
        if (!id) continue
        n++
        if (ports && (ports.mention || ports.message)) await pushOfficeMessage(db, ports, id)
      }
    }
  }
  await mark()
  return n
}
