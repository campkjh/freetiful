/**
 * 사내 채팅·캘린더 — 라우트 몸통 (원라인 00368 → 프리티풀 261208 이식). 서버 전용. Nest 컨트롤러(office-chat.controller.ts)는 이걸 부르기만 한다. 계약 = contract.ts 머리 주석.
 *
 * 인증(프리티풀): 컨트롤러가 JwtAuthGuard 로 확인한 사용자 id 를 deps.authUserId 로 넘긴다(본문으로는 못 바꾼다 — employee_id·session_token 은 본문에서 지운다)
 *       → office.office_members 살아 있는 행 + access.ts canUseOffice(login, feature) **한 곳**.
 * DB: 전용 pg 풀(shims/db, max 4) — 세션 SET 없음 · 질의마다 시간 상한 · Gemini 를 기다리는 동안 연결을 쥐지 않는다.
 * 표가 없으면(prisma/office/0001_office_chat.sql 미적용) 503 NOT_READY → 화면은 '준비 중'.
 * 비번: 로그에 찍지 않는다 · AI 로 보내지 않는다(rules.redactSecrets) · 목록엔 가린 값, reveal 로 하나씩.
 */
import { randomUUID, createHash } from 'node:crypto'
import { iso, isTableMissing, pgCode, q, withTx, DiTimeoutError, type DiDb, type DiQueryable } from '../shims/db'
import { finalizePrompt } from './dev-inbox/analyze'
import { promptWarnings } from './dev-inbox/risk'
import { callGemini, readGeminiEnv, type CallGeminiOptions, type GeminiEnv } from './ai/gemini'
import { canHandOff, canUseOffice, type OfficeFeature } from './access'
import {
  isOfficeCategory,
  OFFICE_BUCKET,
  OFFICE_CATEGORIES,
  OFFICE_FILE_MAX_BYTES,
  OFFICE_SCHEDULE_MAX_MS,
  OFFICE_SCHEDULE_MIN_MS,
  OFFICE_TEXT_MAX,
  type OfficeAttachment,
  type OfficeCategory,
  type OfficeCategorySource,
  type OfficeCredential,
  OFFICE_EVENT_CATEGORIES,
  type OfficeAttendee,
  type OfficeEvent,
  type OfficeEventCategory,
  type OfficeIssue,
  type OfficeMessage,
  type OfficeMessageV2,
  type OfficeReplyRef,
  type OfficeStaff,
} from './contract'
import { ANALYZE_SYSTEM, IMAGE_SYSTEM, parseAnalysis, parseImage, parseSuggest, SUGGEST_SYSTEM, type ParsedAnalysis } from './parse'
import {
  accountCredentials, classifyCategory, credentialKey, extractCredentials, extractSchedule, FOLDER_ETC, joinSplitCredential, maskSecret, prevHintsAccount,
  redactForAi, redactSecrets, ruleFolder, shortTitle, splitLoginOf, splitSecretOf, type RawCredential,
} from './rules'
import { normalizeReactions } from './room-logic'
import { handleRoomAction, attachReplies, claimDueScheduled, upsertRead, readsOf } from './room-server'
import { actGifs, gifAttachmentFromInput, gifAttachmentOfRow, type GifFetch } from './gifs'
import { clip, effSql, isSchemaMissing, json, loginLabel, NEED_V2, noNul, NO_ROOM, officeAutoReady, officeSchema, resolveRoom, roomAccessSql, roomSharedSql, uuidOf, visibleSql } from './server-util'
import { scheduleAutoReply } from './autoreply'
import { isVideoAttachment, videoDurOf } from './video'
import { claimDueScheduledForPush, deviceOf, scheduleOfficePush, sendMentions, unreadMentionHits, type MentionPushPort } from './mention-server'
import { inlineSafeMime } from './file-kind'
import { handleQaAction } from './qa-server'
import { actLinkPreview, actOfficeMe, actProfileGet, handleStaffAction, STAFF_ACTIONS } from '../staff-server'
import { BOARD_ACTIONS, handleBoardAction } from '../board-server'
import { WS_ACTIONS, handleWorkspaceAction, wsEventFilter, wsRefOf } from '../workspace-server'

// ── 주입 ────────────────────────────────────────────────────────────────────

export interface OfficeStorage {
  ensureBucket(): Promise<void>
  signedUpload(path: string): Promise<{ token: string; signedUrl: string } | null>
  signedUrls(paths: string[], seconds: number): Promise<Map<string, string>>
  signedDownload(path: string, seconds: number, name: string): Promise<string | null>
  download(path: string): Promise<{ bytes: Buffer; mime: string } | null>
  /** 저장소에 적힌 Content-Type(올린 사람이 정한다) — 못 알면 null. 없으면(시험 주입) 늘 모름 */
  objectMime?(path: string): Promise<string | null>
}

export type OfficeDeps = {
  db: DiDb | null
  storage?: OfficeStorage | null
  env?: Record<string, string | undefined>
  schedule?: (fn: () => Promise<unknown>) => void
  fetchImpl?: CallGeminiOptions['fetchImpl']
  gemini?: GeminiEnv
  /** GIPHY 위 서버(바방) 부르기 — 시험이 가짜로 바꾼다(없으면 fetch) */
  gifFetch?: GifFetch
  /** 자동응답 기다림(ms — 이어 보내는 글을 한 번에 받으려고). 시험은 0 */
  autoReplyDelayMs?: number
  /** 멘션 폰 알림(mention-server) — 운영 라우트만 넘긴다. 없으면 안 보낸다(시험은 가짜) */
  mentionPush?: MentionPushPort | null
  /** 새 글 폰 알림(mention-server pushOfficeMessage ② — 261119) — 운영 라우트·크론만 넘긴다. 없으면 안 보낸다(시험은 가짜) */
  messagePush?: MentionPushPort | null
  /** 프리티풀: JwtAuthGuard 가 확인한 사용자 id(public.users.id = office.office_members.id) — 컨트롤러만 넣는다. 본문 employee_id 는 '나'가 아니다 */
  authUserId?: string | null
}

const NOT_READY = () => json(503, { ok: false, code: 'NOT_READY', error: '사내 채팅 표가 아직 없어요(office 스키마 미적용) — 준비 중' })
const DB_DOWN = () => json(503, { ok: false, code: 'DB', error: 'DB 가 잠깐 흔들려요 — 잠시 뒤 다시' })

function dbError(e: unknown): Response {
  // 표·칸 없음 — 2단계 판정 캐시를 버린다(되돌린 00369 등). 표 없음(42P01)은 종전대로 '준비 중', 칸 없음(42703)은 잠깐 뒤 다시
  if (isSchemaMissing(e) && !isTableMissing(e)) return json(503, { ok: false, code: 'RETRY', error: '잠깐 뒤 다시 시도해 주세요' })
  if (isTableMissing(e)) return NOT_READY()
  if (e instanceof DiTimeoutError) return DB_DOWN()
  console.warn('[office-chat] DB 오류', pgCode(e)) // 메시지는 안 찍는다(값이 섞일 수 있다)
  return DB_DOWN()
}


// ── 인증 ────────────────────────────────────────────────────────────────────

/** staffPerms = 그 계정 staff_perms 칸 그대로(jsonb · 없으면 null) · isRoot = 사내 계정 관리(staff_*) 권한 */
type Auth = { ok: true; accountId: string; loginId: string; name: string; staffPerms?: unknown; isRoot: boolean } | { ok: false; res: Response }

/**
 * 프리티풀 인증 — userId = 컨트롤러가 JWT 로 확인한 사용자 id(본문 값이 아니다). 사내 계정(office.office_members 살아 있는 행)이 아니면 403.
 */
export async function authOffice(db: DiDb | null, userId: string | null | undefined, feature: OfficeFeature): Promise<Auth> {
  if (!db) return { ok: false, res: DB_DOWN() }
  const employeeId = uuidOf(userId)
  const forbidden = { ok: false as const, res: json(403, { ok: false, code: 'FORBIDDEN', error: '사내 계정만 쓸 수 있어요' }) }
  if (!userId) return { ok: false, res: json(401, { ok: false, code: 'LOGIN', error: '다시 로그인해 주세요' }) }
  if (!employeeId) return forbidden
  try {
    // root = 늘 전부(staff_perms 안 봄) · loginId = loginLabel(전화번호면 가린 값 — 글 sender_login 으로 남아 남에게 보인다)
    const r = await q(db, `select m.id, m.login_id, m.nickname, m.is_root, case when m.is_root then null else to_jsonb(m) -> 'staff_perms' end as staff_perms
        from office.office_members m where m.id = $1 and m.is_active = true and m.deleted_at is null limit 1`, [employeeId])
    const login = loginLabel(r.rows[0]?.login_id)
    if (!canUseOffice(login, feature, r.rows[0]?.staff_perms)) return forbidden
    const name = String(r.rows[0]?.nickname ?? '').trim() || login
    return { ok: true, accountId: employeeId, loginId: login, name, staffPerms: r.rows[0]?.staff_perms ?? null, isRoot: r.rows[0]?.is_root === true }
  } catch (e) {
    if (isTableMissing(e)) return { ok: false, res: NOT_READY() }
    return { ok: false, res: DB_DOWN() }
  }
}

// ── 행 → 화면 꼴 ────────────────────────────────────────────────────────────

const MSG_COLS = `id, room_id, sender_id, sender_login, sender_name, body, category, category_source, attachment, image_summary, ai_status, client_id, created_at, updated_at, deleted_at`
/** 2단계(00369) 칸까지 */
export const msgCols = (v2: boolean) => (v2 ? `${MSG_COLS}, reply_to_id, reactions, mentions, scheduled_at${officeAutoReady() ? ', auto_reply' : ''}` : MSG_COLS)

export function attachmentOf(v: unknown): OfficeAttachment | null {
  if (!v || typeof v !== 'object') return null
  const a = v as Record<string, unknown>
  const path = String(a.path ?? '')
  if (!path) return null
  // GIF(GIPHY) — 읽을 때도 다시 검사(주소가 GIPHY 가 아니면 첨부 없음). 저장소 경로가 아니라 서명·받기·AI 대상이 아니다
  if (a.kind === 'gif') return gifAttachmentOfRow(a)
  const dims = dimsOf(a)
  const out: OfficeAttachment = { path, name: String(a.name ?? 'file'), size: Number(a.size ?? 0), mime: String(a.mime ?? 'application/octet-stream'), kind: a.kind === 'image' ? 'image' : 'file', ...dims }
  // 동영상 길이(261116) — 동영상 파일에만(그 밖엔 버림)
  return isVideoAttachment(out) ? { ...out, ...videoDurOf(a) } : out
}

/** 사진 픽셀 크기 — 둘 다 1~20000 정수일 때만(아니면 없음 = 화면이 받은 뒤 크기를 정한다) */
export function dimsOf(a: Record<string, unknown>): { w: number; h: number } | Record<string, never> {
  const w = Number(a.w)
  const h = Number(a.h)
  return Number.isInteger(w) && Number.isInteger(h) && w >= 1 && h >= 1 && w <= 20000 && h <= 20000 ? { w, h } : {}
}

/** 행 → 화면 꼴. 2단계 칸이 있으면 공감·멘션·예약·답장 원문(refs)도. created_at = 실제로 보인 시각(예약 글은 예약 시각). */
export function messageOf(r: Record<string, unknown>, urls: Map<string, string>, refs?: Map<string, OfficeReplyRef>): OfficeMessageV2 & { deleted?: boolean; updated_at: string } {
  const att = attachmentOf(r.attachment)
  const scheduled = 'scheduled_at' in r ? iso(r.scheduled_at) : null
  const replyId = r.reply_to_id == null ? null : String(r.reply_to_id)
  return {
    id: String(r.id),
    room_id: String(r.room_id),
    sender_id: String(r.sender_id),
    sender_login: String(r.sender_login ?? ''),
    sender_name: String(r.sender_name ?? ''),
    body: r.deleted_at ? '' : String(r.body ?? ''),
    category: isOfficeCategory(r.category) ? r.category : 'free',
    category_source: (['user', 'ai', 'rule', 'default'].includes(String(r.category_source)) ? r.category_source : 'default') as OfficeCategorySource,
    attachment: r.deleted_at ? null : att,
    // GIF 는 GIPHY 주소 그대로(서명 없음)
    attachment_url: att && !r.deleted_at ? (att.kind === 'gif' ? att.url ?? null : urls.get(att.path) ?? null) : null,
    image_summary: r.deleted_at || r.image_summary == null ? null : String(r.image_summary),
    ai_status: (['pending', 'done', 'failed', 'skipped'].includes(String(r.ai_status)) ? r.ai_status : 'pending') as OfficeMessage['ai_status'],
    created_at: scheduled ?? iso(r.created_at) ?? '',
    updated_at: iso(r.updated_at) ?? '',
    client_id: r.client_id == null ? null : String(r.client_id),
    ...(r.auto_reply === true ? { auto_reply: true } : {}),
    ...('reactions' in r ? {
      reactions: normalizeReactions(r.reactions),
      mentions: Array.isArray(r.mentions) ? (r.mentions as unknown[]).map(String) : [],
      scheduled_at: scheduled,
      reply_to: replyId ? refs?.get(replyId) ?? { id: replyId, sender_id: '', sender_name: '', body: '', kind: 'text' as const, deleted: true } : null,
    } : {}),
    ...(r.deleted_at ? { deleted: true } : {}),
  }
}

export async function signFor(storage: OfficeStorage | null | undefined, rows: Record<string, unknown>[]): Promise<Map<string, string>> {
  // GIF 는 저장소에 없다 — 서명하지 않는다
  const paths = rows.map((r) => {
    const a = r.deleted_at ? null : attachmentOf(r.attachment)
    return a && a.kind !== 'gif' ? a.path : null
  }).filter((p): p is string => !!p)
  if (!storage || !paths.length) return new Map()
  try { return await storage.signedUrls([...new Set(paths)], 3600) } catch { return new Map() }
}

export function issueOf(r: Record<string, unknown>, devStatus: Map<string, string>): OfficeIssue {
  const devId = r.dev_inbox_item_id == null ? null : String(r.dev_inbox_item_id)
  return {
    id: String(r.id),
    message_id: String(r.message_id),
    category: isOfficeCategory(r.category) ? r.category : 'bug',
    title: String(r.title ?? ''),
    explanation: String(r.explanation ?? ''),
    features: Array.isArray(r.features) ? (r.features as unknown[]).map(String) : [],
    prompt: String(r.prompt ?? ''),
    status: (['new', 'submitted', 'dismissed'].includes(String(r.status)) ? r.status : 'new') as OfficeIssue['status'],
    dev_inbox_item_id: devId,
    dev_inbox_status: devId ? devStatus.get(devId) ?? null : null,
    submitted_by_login: r.submitted_by_login == null ? null : String(r.submitted_by_login),
    submitted_at: iso(r.submitted_at),
    created_at: iso(r.created_at) ?? '',
    ai: r.ai === true,
  }
}

export const ISSUE_COLS = `id, message_id, category, title, explanation, features, prompt, ai, status, dev_inbox_item_id, submitted_by_login, submitted_at, created_at, updated_at`
const ISSUE_COLS_I = ISSUE_COLS.split(', ').map((c) => `i.${c}`).join(', ')

export async function devStatuses(db: DiQueryable, rows: Record<string, unknown>[]): Promise<Map<string, string>> {
  const ids = rows.map((r) => r.dev_inbox_item_id).filter(Boolean).map(String)
  if (!ids.length) return new Map()
  try {
    const r = await q(db, `select id, status from office.dev_inbox_items where id = any($1::uuid[])`, [ids])
    return new Map(r.rows.map((x) => [String(x.id), String(x.status)]))
  } catch {
    return new Map() // 제보함 표가 없어도 채팅은 돈다
  }
}

function credentialOf(r: Record<string, unknown>): OfficeCredential {
  return {
    id: String(r.id),
    folder: String(r.folder ?? FOLDER_ETC),
    login: String(r.login ?? ''),
    // 비번 없이 아이디만 공유된 계정(secret '') = 빈 칸 — 화면은 '비번 없음'(보기·복사 단추 없음)
    secret_masked: String(r.secret ?? '') === '' ? '' : maskSecret(String(r.secret ?? '')),
    url: r.url == null ? null : String(r.url),
    note: r.note == null ? null : String(r.note),
    folder_source: r.folder_source === 'ai' ? 'ai' : 'rule',
    count: Array.isArray(r.message_ids) ? r.message_ids.length : 1,
    first_seen: iso(r.first_seen) ?? '',
    last_seen: iso(r.last_seen) ?? '',
  }
}

const EVENT_COLS_V1 = `id, title, note, kind, to_char(start_date, 'YYYY-MM-DD') as start_date, to_char(end_date, 'YYYY-MM-DD') as end_date, start_time, approximate, source, source_message_id, created_by_login, created_at, updated_at`
/** 00370 칸까지 — 미적용(42703)이면 V1 로 */
const EVENT_COLS = `${EVENT_COLS_V1}, item_type, done, done_dates, end_time, location, attendees, remind_minutes, repeat, category, color`

const HM_RE = /^([01]\d|2[0-3]):[0-5]\d$/
const YMD_RE = /^\d{4}-\d{2}-\d{2}$/
function attendeesOf(v: unknown): OfficeAttendee[] {
  if (!Array.isArray(v)) return []
  const out: OfficeAttendee[] = []
  for (const a of v.slice(0, 50)) {
    if (!a || typeof a !== 'object') continue
    const id = uuidOf((a as Record<string, unknown>).id)
    const name = noNul(String((a as Record<string, unknown>).name ?? '')).trim().slice(0, 40)
    if (id && name && !out.some((x) => x.id === id)) out.push({ id, name })
  }
  return out
}

function eventOf(r: Record<string, unknown>): OfficeEvent {
  const remind = r.remind_minutes == null ? null : Number(r.remind_minutes)
  return {
    id: String(r.id),
    title: String(r.title ?? ''),
    note: r.note == null ? null : String(r.note),
    kind: r.kind === 'meeting' || r.kind === 'eta' ? r.kind : 'manual',
    start_date: String(r.start_date),
    end_date: String(r.end_date),
    start_time: r.start_time == null ? null : String(r.start_time),
    approximate: r.approximate === true,
    source: r.source === 'ai' || r.source === 'rule' || r.source === 'sheet' ? r.source : 'manual',
    source_message_id: r.source_message_id == null ? null : String(r.source_message_id),
    created_by_login: r.created_by_login == null ? null : String(r.created_by_login),
    created_at: iso(r.created_at) ?? '',
    updated_at: iso(r.updated_at) ?? '',
    item_type: r.item_type === 'todo' ? 'todo' : 'event',
    done: r.done === true,
    done_dates: Array.isArray(r.done_dates) ? r.done_dates.filter((d): d is string => typeof d === 'string' && YMD_RE.test(d)) : [],
    end_time: typeof r.end_time === 'string' && HM_RE.test(r.end_time) ? r.end_time : null,
    location: r.location == null || r.location === '' ? null : String(r.location),
    attendees: attendeesOf(r.attendees),
    remind_minutes: remind != null && Number.isInteger(remind) && remind >= 0 ? remind : null,
    repeat: r.repeat === 'daily' || r.repeat === 'weekly' || r.repeat === 'monthly' || r.repeat === 'yearly' ? r.repeat : 'none',
    category: (OFFICE_EVENT_CATEGORIES as readonly string[]).includes(String(r.category)) ? (r.category as OfficeEventCategory) : null,
    color: typeof r.color === 'string' && /^#[0-9a-f]{6}$/i.test(r.color) ? r.color.toUpperCase() : null,
    ws: wsRefOf(r),
  }
}

// ── 본문 읽기 ───────────────────────────────────────────────────────────────

async function readBody(req: Request): Promise<Record<string, unknown> | Response> {
  const text = await req.text().catch(() => '')
  if (text.length > 200_000) return json(413, { ok: false, code: 'TOO_LARGE', error: '본문이 너무 커요' })
  if (!text.trim()) return {}
  try {
    const j = JSON.parse(text)
    return j && typeof j === 'object' && !Array.isArray(j) ? (j as Record<string, unknown>) : {}
  } catch {
    return json(400, { ok: false, code: 'BAD_JSON', error: 'JSON 이 아니에요' })
  }
}

const CAL_ACTIONS = new Set(['events', 'event_save', 'event_delete', 'todo_done', 'event_search', 'event_staff'])

export async function handleOffice(req: Request, deps: OfficeDeps): Promise<Response> {
  const body = await readBody(req)
  if (body instanceof Response) return body
  const action = String(body.action ?? '')
  // 프리티풀: '나'는 deps.authUserId(JWT)뿐 — 본문 employee_id·session_token 은 지운다(원라인 화면이 그대로 실어 보낸다).
  // profile_get 만 employee_id 를 '볼 사람'으로 읽는다(화면 KakaoProfile 이 params 로 덮어 보낸다 — 없거나 이상하면 나)
  const lookupId = uuidOf(body.employee_id)
  delete body.employee_id
  delete body.session_token
  const feature: OfficeFeature = CAL_ACTIONS.has(action) ? 'calendar' : 'chat'
  const db = deps.db
  // 채팅 탭이 열 때마다 묻는 '나 사내 계정이야?'(칩 보이기) — 사내 계정이 아니어도 403 이 아니라 member:false(staff-server.ts)
  if (action === 'office_me') return actOfficeMe(db, deps.authUserId)
  const auth = await authOffice(db, deps.authUserId, feature)
  if (!auth.ok) return auth.res
  if (!db) return DB_DOWN()
  try {
    // 프리티풀 action(staff-server.ts) — 사내 계정 관리(staff_*, root 만) · 프로필(profile_get) · 링크 카드(link_preview)
    if (STAFF_ACTIONS.has(action)) return await handleStaffAction(action, db, auth, body)
    // 서랍 '노션' 탭 = 회사 판(board-server.ts — 현황·타임라인·이사별 할 일 · AI 이어 읽기, 261208)
    if (BOARD_ACTIONS.has(action)) return await handleBoardAction(action, db, auth, body, deps.gemini ?? readGeminiEnv(deps.env ?? process.env))
    // 워크스페이스 = 이사진별 구글 시트(workspace-server.ts — 드라이브 다리 · 캘린더 저절로, 261221)
    if (WS_ACTIONS.has(action)) return await handleWorkspaceAction(action, db, auth, body)
    if (action === 'profile_get') return await actProfileGet(db, auth, lookupId)
    if (action === 'link_preview') return await actLinkPreview(auth, body)
    switch (action) {
      case 'list': return await actList(db, deps, auth, body)
      case 'send': return await actSend(db, deps, auth, body)
      case 'suggest': return await actSuggest(db, deps, auth, body)
      case 'delete': return await actDelete(db, auth, body)
      case 'reanalyze': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        // 내가 들어갈 수 있는 방의 지금 보이는 글만(남의 나와의 채팅·지운 방·예약 전 글 = 없음) — 리뷰 B
        const { v2 } = await officeSchema(db)
        const hit = await accessibleMessage(db, auth, id, v2)
        if (!hit) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 글이에요' })
        // 나와의 채팅·1:1 은 AI 가 읽지 않는다(공용 계정판·일정·이슈로 새어 나간다) — 리뷰 A · 00390
        if (hit.room.is_memo) return json(400, { ok: false, code: 'PRIVATE', error: '나와의 채팅 글은 푸리링이 읽지 않아요' })
        if (hit.room.is_dm) return json(400, { ok: false, code: 'PRIVATE', error: '1:1 채팅 글은 푸리링이 읽지 않아요' })
        // GIF 는 AI 가 보지 않는다(261116)
        if (attachmentOf(hit.row.attachment)?.kind === 'gif' || (hit.row.attachment as Record<string, unknown> | null)?.kind === 'gif') return json(400, { ok: false, code: 'GIF', error: 'GIF 는 푸리링이 보지 않아요' })
        // 'scheduled-claimed' 표식을 같이 — 폴의 claimDueScheduled 가 이 글을 한 번 더 잡아 두 번 분석하지 않게(리뷰 H). 분석 끝 update 가 지운다
        const u = await q(db, `update office.office_chat_messages set ai_status = 'pending', ai_error = 'scheduled-claimed', updated_at = now()
            where id = $1 and deleted_at is null returning id`, [id])
        if (u.rows[0]) scheduleAnalyze(deps, db, id)
        return json(200, { ok: true })
      }
      case 'upload_url': return await actUploadUrl(deps, body)
      case 'gifs': return await actGifs(deps, body)
      case 'file_url': return await actFileUrl(db, deps, auth, body)
      case 'board': return await actBoard(db, deps, auth, body)
      case 'reveal': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        const r = await q(db, `select secret from office.office_chat_credentials where id = $1 and deleted_at is null`, [id])
        if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 계정이에요' })
        return json(200, { ok: true, secret: String(r.rows[0].secret ?? '') })
      }
      case 'credential_folder': {
        const id = uuidOf(body.id)
        const folder = noNul(String(body.folder ?? '')).trim().slice(0, 60)
        if (!id || !folder) return json(400, { ok: false, code: 'BAD', error: 'id·folder 가 필요해요' })
        await q(db, `update office.office_chat_credentials set folder = $2, folder_source = 'user' where id = $1`, [id, folder])
        return json(200, { ok: true })
      }
      case 'credential_delete': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        await q(db, `update office.office_chat_credentials set deleted_at = now() where id = $1`, [id])
        return json(200, { ok: true })
      }
      case 'issues': {
        // room_id 를 주면 그 방 글의 카드만(서랍 '이슈') — 방 권한은 resolveRoom 이 본다(리뷰 B)
        const { v2 } = await officeSchema(db)
        let r: { rows: Record<string, unknown>[] }
        if (body.room_id != null && body.room_id !== '') {
          const room = await resolveRoom(db, auth, body.room_id, v2)
          if (!room) return NO_ROOM()
          r = await q(db, `select ${ISSUE_COLS} from office.office_chat_issues where message_id in (
              select id from office.office_chat_messages where room_id = $1 and ${visibleSql(v2)}) order by created_at desc limit 60`, [room.id])
        } else if (v2) {
          // 전체 목록 — 나와의 채팅(비공개 방)·지운 방·예약 전 글의 카드는 뺀다
          r = await q(db, `select ${ISSUE_COLS_I} from office.office_chat_issues i
              join office.office_chat_messages m on m.id = i.message_id
              join office.office_chat_rooms rm on rm.id = m.room_id
              where rm.deleted_at is null and rm.private_owner is null and ${visibleSql(true, 'm.')}
              order by i.created_at desc limit 60`)
        } else {
          r = await q(db, `select ${ISSUE_COLS} from office.office_chat_issues order by created_at desc limit 60`)
        }
        const dev = await devStatuses(db, r.rows)
        return json(200, { ok: true, issues: r.rows.map((x) => issueOf(x, dev)), can_handoff: canHandOff(auth.loginId) })
      }
      case 'handoff': return await actHandoff(db, auth, body)
      case 'dismiss_issue': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        await q(db, `update office.office_chat_issues set status = 'dismissed', updated_at = now() where id = $1 and status = 'new'`, [id])
        await q(db, `update office.office_chat_messages set updated_at = now() where id = (select message_id from office.office_chat_issues where id = $1)`, [id])
        return json(200, { ok: true })
      }
      case 'events': return await actEvents(db, auth, body)
      case 'event_save': return await actEventSave(db, auth, body)
      case 'todo_done': return await actTodoDone(db, body)
      case 'event_search': return await actEventSearch(db, auth, body)
      case 'event_staff': return await actEventStaff(db)
      case 'event_delete': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        await q(db, `update office.office_calendar_events set deleted_at = now(), updated_at = now() where id = $1 and source <> 'sheet'`, [id])
        return json(200, { ok: true })
      }
      default: {
        // QA 보드(서랍 '노션' 탭 · 00387 — qa-server.ts). 이슈 카드 맡기기는 위 actHandoff 그대로 넘긴다(같은 사장 전용 검사·같은 작업 꼴)
        const qa = await handleQaAction(action, db, auth, body, {
          storage: deps.storage ?? null,
          handoffIssue: (issueId, edited) => actHandoff(db, auth, { id: issueId, ...(edited ? { edited } : {}) }),
        })
        if (qa) return qa
        // 2단계(00369) — 방·공감·답장·예약·AI 도구(room-server.ts)
        const res = await handleRoomAction(action, db, deps, auth, body)
        return res ?? json(400, { ok: false, code: 'BAD_ACTION', error: '모르는 action' })
      }
    }
  } catch (e) {
    return dbError(e)
  }
}

// ── 채팅 ────────────────────────────────────────────────────────────────────

async function actList(db: DiDb, deps: OfficeDeps, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const { v2 } = await officeSchema(db)
  const room = await resolveRoom(db, auth, body.room_id, v2)
  if (!room) return NO_ROOM()
  const after = body.after ? new Date(String(body.after)) : null
  const before = body.before ? new Date(String(body.before)) : null
  const from = body.from ? new Date(String(body.from)) : null
  // 화면이 가진 가장 옛 글 시각 — 그보다 옛 글이 공감·다시 분석으로 바뀌어도 '새 글'로 내려보내지 않는다(리뷰 F)
  const oldest = body.oldest ? new Date(String(body.oldest)) : null
  const useOldest = !!oldest && Number.isFinite(oldest.getTime())
  const cols = msgCols(v2)
  const eff = effSql(v2)
  const vis = visibleSql(v2)
  // 방을 열 때 — 읽음으로 바꾸기 전에 안 읽은 멘션 글(방 안 '@ 나를 언급한 메시지' 알약)
  const mentionHits = v2 && body.mark_read === true ? await unreadMentionHits(db, room.id, auth.accountId) : null
  if (v2 && body.mark_read === true) await upsertRead(db, room.id, auth.accountId)
  const serverNow = await q(db, `select now() as now`)
  let rows: Record<string, unknown>[]
  let reached: boolean | undefined
  if (after && Number.isFinite(after.getTime())) {
    // reset 을 알아듣는 화면 = 200 넘으면 reset · 옛 화면(can_reset 없음) = 1500 까지 한 번에(넘치면 앞 1500 + now 커서 — 그 뒤는 방을 다시 열 때까지 빈다, 3차 3)
    const canReset = body.can_reset === true
    const cap = canReset ? AFTER_LIMIT : FROM_LIMIT
    // 새 글 + 바뀐 글(AI 카테고리·이미지 요약·지움·공감) + 예약 시각이 막 지난 글 — 2초 겹쳐 읽어 시계 틈을 메운다(화면은 id 로 합친다)
    const r = await q(db, `select ${cols} from office.office_chat_messages where room_id = $1 and ${vis}
        and (updated_at > $2::timestamptz - interval '2 seconds'${v2 ? ` or (scheduled_at is not null and scheduled_at > $2::timestamptz - interval '2 seconds')` : ''})
        ${useOldest ? `and ${eff} >= $3::timestamptz - interval '1 millisecond'` : ''}
        order by ${eff} asc limit ${cap + 1}`, useOldest ? [room.id, after.toISOString(), oldest!.toISOString()] : [room.id, after.toISOString()])
    // 밀린 변화가 한 번에 못 받을 만큼이면 커서를 now() 로 넘기지 않고 '처음부터 다시'(최신 80개)를 시킨다 — 앞 200개만 주고 뒤를 건너뛰던 것(리뷰 L).
    // reset 은 알아듣는 화면(can_reset)에만 — 배포 전 화면(옛 JS)은 reset 을 몰라 같은 커서로 영영 멈췄다(2차 17).
    // 옛 화면은 reset 대신 상한을 1500 으로 — 밀린 변화가 1500 을 넘을 때만 뒤가 빈다(배포 직후 옛 화면이 남아 있는 동안의 절충, 무손실은 아님).
    if (r.rows.length > cap) {
      if (canReset) return json(200, { ok: true, reset: true, messages: [], issues: [], cursor: null, has_more: false, room_rev: room.rev, features: { v2 } })
      rows = r.rows.slice(0, cap)
    } else rows = r.rows
  } else if (before && Number.isFinite(before.getTime())) {
    const useFrom = from && Number.isFinite(from.getTime()) && from < before
    const limit = useFrom ? FROM_LIMIT : 60
    // before 는 화면 머리 시각(JS Date = ms) — 1ms 겹쳐 읽는다. 엄격히 '<' 로 자르면 머리와 같은 시각(같은 시각 예약 두 개)·
    // 같은 ms 안 더 이른 µs 글이 페이지 경계에서 영영 빠졌다(4차). 겹친 머리는 화면이 id 로 걸러 합친다
    const r = await q(db, `select ${cols} from office.office_chat_messages where room_id = $1 and deleted_at is null and ${vis} and ${eff} < $2::timestamptz + interval '1 millisecond'
        ${useFrom ? `and ${eff} >= $3` : ''} order by ${eff} desc limit ${limit}`, useFrom ? [room.id, before.toISOString(), from!.toISOString()] : [room.id, before.toISOString()])
    rows = r.rows.reverse()
    // 이어 받기(from)가 상한에 걸리면 from 까지 못 닿았다 — 화면이 한 번 더 받든지 '못 찾음'을 띄운다(리뷰 E)
    if (useFrom) reached = r.rows.length < limit
  } else {
    const r = await q(db, `select ${cols} from office.office_chat_messages where room_id = $1 and deleted_at is null and ${vis}
        order by ${eff} desc limit 80`, [room.id])
    rows = r.rows.reverse()
  }
  // 예약 글이 막 보임 — 분석 + 알림(멘션·새 글 — 보이는 때 한 번)
  if (v2) for (const id of await claimDueScheduled(db, rows)) { scheduleAnalyze(deps, db, id); scheduleOfficePush(deps, db, id) }
  const urls = await signFor(deps.storage, rows)
  const refs = v2 ? await attachReplies(db, rows) : undefined
  const ids = rows.map((r) => String(r.id))
  const iss = ids.length ? await q(db, `select ${ISSUE_COLS} from office.office_chat_issues where message_id = any($1::uuid[])`, [ids]) : { rows: [] }
  const dev = await devStatuses(db, iss.rows)
  return json(200, {
    ok: true,
    messages: rows.map((r) => messageOf(r, urls, refs)),
    issues: iss.rows.map((r) => issueOf(r, dev)),
    cursor: iso(serverNow.rows[0]?.now),
    has_more: !after && !(from && before) && rows.length >= 60,
    ...(reached === undefined ? {} : { reached }),
    room_rev: room.rev,
    features: { v2 },
    ...(v2 ? { reads: await readsOf(db, room.id) } : {}),
    ...(mentionHits ? { mention_hits: mentionHits } : {}),
  })
}

/** after 폴 한 번에 주는 변화 수 — 넘치면 reset */
export const AFTER_LIMIT = 200
/** from 이어 받기 한 번 상한 */
export const FROM_LIMIT = 1500

/**
 * 글 id → 지금 보이고(안 지움·예약 시각 지남) 내가 들어갈 수 있는 방(지운 방·남의 나와의 채팅 = 없음)의 글일 때만 { room, row }.
 * locate 와 같은 판정 — file_url·reanalyze 가 id 만으로 남의 비공개 글을 건드리던 것(리뷰 B).
 */
async function accessibleMessage(db: DiDb, auth: Extract<Auth, { ok: true }>, id: string, v2: boolean) {
  const r = await q(db, `select room_id, attachment from office.office_chat_messages where id = $1 and deleted_at is null and ${visibleSql(v2)}`, [id])
  const row = r.rows[0]
  if (!row) return null
  const room = await resolveRoom(db, auth, String(row.room_id), v2)
  return room ? { room, row } : null
}

/**
 * 저장소 경로 = actUploadUrl 이 만드는 꼴 그대로만(소문자 uuid · 파일 이름 ASCII [A-Za-z0-9_.-]).
 * '%2E' 같은 이스케이프·유니코드 별칭이 통과하면 문자열 비교인 재전송 검사를 비켜 남의 파일에 서명을 받는다(2차 리뷰 1).
 */
export const PATH_RX = /^office\/\d{4}-\d{2}\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/[A-Za-z0-9_.-]{1,140}$/

async function actSend(db: DiDb, deps: OfficeDeps, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const { v2 } = await officeSchema(db)
  // 1단계 서버에서 예약·답장은 못 지킨다 — 조용히 '지금 보냄'으로 바꾸지 않고 거절(리뷰 C)
  if (!v2 && (body.scheduled_at || uuidOf(body.reply_to_id))) return NEED_V2()
  const room = await resolveRoom(db, auth, body.room_id, v2)
  if (!room) return NO_ROOM()
  const text = noNul(String(body.text ?? '')).replace(/\r\n/g, '\n').trim()
  if (text.length > OFFICE_TEXT_MAX) return json(400, { ok: false, code: 'TOO_LONG', error: `${OFFICE_TEXT_MAX}자까지` })
  let attachment: OfficeAttachment | null = null
  if (body.attachment && typeof body.attachment === 'object' && (body.attachment as Record<string, unknown>).kind === 'gif') {
    // GIF(GIPHY) — 글 없이 · 주소·id·크기 다시 검사(GIPHY 미디어 주소만)
    attachment = gifAttachmentFromInput(body.attachment as Record<string, unknown>)
    if (!attachment) return json(400, { ok: false, code: 'BAD_GIF', error: 'GIF 가 이상해요' })
    if (text) return json(400, { ok: false, code: 'BAD_GIF', error: 'GIF 는 글 없이 보내요' })
  } else if (body.attachment && typeof body.attachment === 'object') {
    const a = body.attachment as Record<string, unknown>
    const path = String(a.path ?? '')
    if (!PATH_RX.test(path)) return json(400, { ok: false, code: 'BAD_FILE', error: '파일 경로가 이상해요' })
    const mime = String(a.mime ?? 'application/octet-stream').slice(0, 120)
    attachment = {
      path,
      name: noNul(String(a.name ?? path.split('/').pop() ?? 'file')).slice(0, 140),
      size: Math.max(0, Math.min(OFFICE_FILE_MAX_BYTES, Number(a.size) || 0)),
      mime,
      kind: /^image\/(png|jpe?g|gif|webp|heic|heif)$/i.test(mime) ? 'image' : 'file',
    }
    if (attachment.kind === 'image') Object.assign(attachment, dimsOf(a))
    // 동영상(저장 꼴은 file) — 화면이 잰 크기·길이(261116 · 크기 = 사진과 같은 검사 · 길이 0 초과 24시간 이하)
    else if (isVideoAttachment(attachment)) Object.assign(attachment, dimsOf(a), videoDurOf(a))
  }
  if (!text && !attachment) return json(400, { ok: false, code: 'EMPTY', error: '빈 글이에요' })
  // 이미 다른 글에 붙은 파일 경로를 다시 보낼 때 — 그중 하나라도 내가 보낸 글이거나, file_url 이 받아 주는 글(안 지움·예약 시각 지남·들어갈 수 있는 방)이어야 한다
  // (리뷰 T: 남의 나와의 채팅 파일 · 2차 2·16: 지운 글·아직 안 보이는 예약 글의 파일 다시 올리기 막기)
  // GIF 는 누구나 다시 보낼 수 있는 공개 움짤이라 이 검사를 건너뛴다(경로 'giphy:<id>' 는 저장소 경로가 될 수 없다)
  if (attachment && attachment.kind !== 'gif' && v2) {
    // 같은 경로 옛 글의 사진 크기(가장 최근 · 크기 있는 것) — 크기 없이 다시 보낸 사진('최근에 보낸 파일'·옛 화면)도 처음부터 제 자리로(리뷰)
    const seen = await q(db, `select count(*)::int as n,
          coalesce(bool_or(m.sender_id = $2 or (m.deleted_at is null and ${visibleSql(true, 'm.')} and r.deleted_at is null and ${roomAccessSql('r', '$2')})), false) as ok,
          (array_agg(jsonb_build_object('w', m.attachment->'w', 'h', m.attachment->'h') order by m.created_at desc, m.id desc)
            filter (where jsonb_typeof(m.attachment->'w') = 'number' and jsonb_typeof(m.attachment->'h') = 'number'))[1] as dims
        from office.office_chat_messages m join office.office_chat_rooms r on r.id = m.room_id
        where m.attachment is not null and m.attachment->>'path' = $1`, [attachment.path, auth.accountId])
    if (Number(seen.rows[0]?.n) > 0 && seen.rows[0]?.ok !== true) return json(403, { ok: false, code: 'BAD_FILE', error: '보낼 수 없는 파일이에요' })
    const prev = seen.rows[0]?.dims
    if (attachment.kind === 'image' && attachment.w == null && prev && typeof prev === 'object') Object.assign(attachment, dimsOf(prev as Record<string, unknown>))
  }
  // 2단계: 답장 원문(같은 방) · 멘션(대화상대만) · 예약(1분 뒤 ~ 1년 안)
  let replyTo: string | null = null
  let mentions: string[] = []
  let scheduledAt: string | null = null
  if (v2) {
    const rid = uuidOf(body.reply_to_id)
    if (rid) {
      const ok = await q(db, `select 1 from office.office_chat_messages where id = $1 and room_id = $2 and deleted_at is null`, [rid, room.id])
      if (ok.rows[0]) replyTo = rid
    }
    // 대화상대만 · @전체는 서버가 펼친다(mention-server.sendMentions)
    mentions = await sendMentions(db, room, auth.accountId, body, text)
    if (body.scheduled_at) {
      const t = new Date(String(body.scheduled_at)).getTime()
      const now = Date.now()
      if (!Number.isFinite(t) || t < now + OFFICE_SCHEDULE_MIN_MS - 5_000 || t > now + OFFICE_SCHEDULE_MAX_MS) {
        return json(400, { ok: false, code: 'BAD_TIME', error: '예약은 1분 뒤부터 1년 안으로 정해 주세요' })
      }
      scheduledAt = new Date(t).toISOString()
    }
  }
  const isGif = attachment?.kind === 'gif'
  const userPicked = !isGif && body.category_source === 'user' && isOfficeCategory(body.category)
  let category: OfficeCategory = 'free'
  let source: OfficeCategorySource = 'default'
  if (userPicked) { category = body.category as OfficeCategory; source = 'user' }
  else if (text) {
    category = classifyCategory(text)
    source = category === 'free' ? 'default' : 'rule'
  }
  const clientId = typeof body.client_id === 'string' && /^[\w-]{6,64}$/.test(body.client_id) ? body.client_id : null
  const cols = msgCols(v2)
  // 나와의 채팅은 AI 분석 안 함(계정·일정·이슈가 공용 표로 새던 것, 리뷰 A) — 'skipped' 라 예약 글도 claimDueScheduled 에 안 잡힌다.
  // GIF 도 분석 안 함(자유 · 이미지 분석·AI 분류 없음, 261116)
  // 1:1(00390)도 분석 안 함 — 다만 **예약 1:1 글은 'pending'** 으로 넣는다: 예약 글이 보일 때 알림을 거는 집기 세 길(목록 claimDueScheduled · 방 목록 sweep ·
  // 매분 크론 claimDueScheduledForPush)이 'pending' 만 집기 때문(skipped 면 상대에게 영영 알림이 안 간다). 집힌 뒤 analyzeMessage 가 1:1 을 보고 skipped 로 바꾼다.
  const memo = v2 && room.is_memo
  const dm = v2 && room.is_dm
  const skipAi = memo || isGif || (dm && !scheduledAt)
  const ins = v2
    ? await q(db, `insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, attachment, client_id, ai_status,
          reply_to_id, mentions, scheduled_at)
        values ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, $9, $13, $10, $11::text[], $12)
        on conflict (sender_id, client_id) where client_id is not null do nothing
        returning ${cols}`,
    [room.id, auth.accountId, auth.loginId, auth.name, text, category, source, attachment ? JSON.stringify(attachment) : null, clientId, replyTo, mentions, scheduledAt, skipAi ? 'skipped' : 'pending'])
    : await q(db, `insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, attachment, client_id, ai_status)
        values ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, $9, $10)
        on conflict (sender_id, client_id) where client_id is not null do nothing
        returning ${cols}`,
    [room.id, auth.accountId, auth.loginId, auth.name, text, category, source, attachment ? JSON.stringify(attachment) : null, clientId, isGif ? 'skipped' : 'pending'])
  let row = ins.rows[0]
  if (!row && clientId) {
    const ex = await q(db, `select ${cols} from office.office_chat_messages where sender_id = $1 and client_id = $2`, [auth.accountId, clientId])
    row = ex.rows[0]
    if (row) return json(200, { ok: true, message: messageOf(row, await signFor(deps.storage, [row]), v2 ? await attachReplies(db, [row]) : undefined), duplicate: true })
  }
  if (!row) return DB_DOWN()
  // 예약 글은 보일 때(예약 시각 뒤 첫 목록)에 분석한다 — 아직 아무도 못 보는 글로 일정·이슈 카드를 만들지 않는다
  if (!scheduledAt && !skipAi) scheduleAnalyze(deps, db, String(row.id))
  // 자동응답(00372) — 켜진 방 · 사장 아닌 사람 글 · 지금 보이는 글만(예약 글은 보일 때 사람이 본다) · GIF 만 보낸 글엔 답하지 않는다
  if (v2 && !scheduledAt && !skipAi && !dm && room.auto_reply && !canHandOff(auth.loginId)) scheduleAutoReply(deps, db, String(row.id))
  // 폰 알림(멘션 + 새 글, 261119) — 지금 보이는 글만(예약 글은 보일 때 — 목록·sweep·크론이 집을 때) · 나와의 채팅 제외(1:1 = 상대 한 명, mention-server) · 응답 뒤
  // 멘션 알림은 GIF·글 없는 글을 mention-server 가 거른다(종전 그대로) · 자기 기기 = 화면이 준 device_onesignal_id(lib/office-chat/client officeCall 'send')
  if (v2 && !scheduledAt && !memo) scheduleOfficePush(deps, db, String(row.id), deviceOf(body))
  if (v2 && !scheduledAt) await upsertRead(db, room.id, auth.accountId)
  return json(200, { ok: true, message: messageOf(row, await signFor(deps.storage, [row]), v2 ? await attachReplies(db, [row]) : undefined) })
}

async function actSuggest(db: DiDb, deps: OfficeDeps, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const text = noNul(String(body.text ?? '')).slice(0, 1500).trim()
  const rule = classifyCategory(text)
  // 비번 꼴 낱말 하나뿐인 입력('abcd1234!' — 아이디를 먼저 보내고 비번을 따로 치는 중일 수 있다)은 AI 로 안 보낸다(리뷰 T3-4) — 낱말 하나라 AI 추천도 쓸모가 적다
  if (text.length < 4 || rule === 'account' || splitSecretOf(text)) return json(200, { ok: true, category: rule, source: 'rule' })
  // 나와의 채팅(또는 못 여는 방)에서 치는 글은 Gemini 로 보내지 않는다(규칙만) — 방을 모르면(옛 화면) 종전대로.
  // 1단계(00369 전)엔 나와의 채팅이 없다 — 방과 상관없이 종전대로 AI(3차 R1: v2=false 면 모든 방에서 추천이 꺼지던 것)
  if (body.room_id != null && body.room_id !== '') {
    const { v2 } = await officeSchema(db)
    if (v2) {
      const room = await resolveRoom(db, auth, body.room_id, v2)
      // 1:1(00390)도 나와의 채팅처럼 규칙만 — 1:1 에서 친 글은 Gemini 로 보내지 않는다
      if (!room || room.is_memo || room.is_dm) return json(200, { ok: true, category: rule, source: 'rule' })
    }
  }
  const env = deps.gemini ?? readGeminiEnv(deps.env ?? process.env)
  if (!env.key) return json(200, { ok: true, category: rule, source: 'rule' })
  const ai = await callGemini({
    system: SUGGEST_SYSTEM,
    user: `<msg>\n${redactSecrets(text).text}\n</msg>`,
    env,
    fetchImpl: deps.fetchImpl,
    budgetMs: 4500,
    perModelMs: 4000,
    minLeftMs: 800,
    maxOutputTokens: 64,
  })
  const cat = ai.ok ? parseSuggest(ai.text) : null
  return json(200, { ok: true, category: cat ?? rule, source: cat ? 'ai' : 'rule' })
}

async function actDelete(db: DiDb, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  // 사장(master@aa.aa)은 남의 글도 지울 수 있지만 **공용 방 글만** — 나와의 채팅·1:1(00390, 두 사람만 보는 방) 글은 보낸 사람만
  const r = await q(db, `update office.office_chat_messages m set deleted_at = now(), updated_at = now()
      where m.id = $1 and m.deleted_at is null and (m.sender_id = $2 or ($3::boolean and exists (
        select 1 from office.office_chat_rooms r where r.id = m.room_id and ${roomSharedSql('r')}))) returning m.id`, [id, auth.accountId, canHandOff(auth.loginId)])
  if (!r.rows[0]) return json(403, { ok: false, code: 'FORBIDDEN', error: '내 글만 지울 수 있어요' })
  // 이 글에서 AI 가 뽑은 일정·새 카드는 같이 거둔다(손으로 고친 일정 = manual 은 남긴다)
  await q(db, `update office.office_calendar_events set deleted_at = now(), updated_at = now() where source_message_id = $1 and source <> 'manual' and deleted_at is null`, [id])
  await q(db, `update office.office_chat_issues set status = 'dismissed', updated_at = now() where message_id = $1 and status = 'new'`, [id])
  return json(200, { ok: true })
}

function safeName(name: string): string {
  const base = noNul(name).replace(/[\\/:*?"<>|#%{}^~[\]`]+/g, '_').replace(/\s+/g, '_').replace(/^\.+/, '').slice(-120)
  return base || 'file'
}

async function actUploadUrl(deps: OfficeDeps, body: Record<string, unknown>): Promise<Response> {
  const size = Number(body.size) || 0
  if (size <= 0) return json(400, { ok: false, code: 'EMPTY', error: '빈 파일이에요' })
  if (size > OFFICE_FILE_MAX_BYTES) return json(400, { ok: false, code: 'TOO_LARGE', error: `${Math.round(OFFICE_FILE_MAX_BYTES / 1024 / 1024)}MB 까지 올릴 수 있어요` })
  if (!deps.storage) return json(503, { ok: false, code: 'NO_STORAGE', error: '파일 저장소 설정이 없어요' })
  // 저장소 키는 ASCII 만 안전 — 한글 이름은 화면 표시용 name 에만 두고 경로는 확장자만 살린다
  const name = safeName(String(body.name ?? 'file'))
  const ext = /\.([A-Za-z0-9]{1,8})$/.exec(name)?.[1]?.toLowerCase() ?? 'bin'
  const ascii = /^[\w.-]+$/.test(name) ? name : `file.${ext}`
  const month = new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 7)
  const path = `office/${month}/${randomUUID()}/${ascii}`
  try {
    await deps.storage.ensureBucket()
    const s = await deps.storage.signedUpload(path)
    if (!s) return json(502, { ok: false, code: 'STORAGE', error: '업로드 주소를 못 받았어요' })
    // 프리티풀: signedUrl = 화면이 파일을 그대로 PUT 할 주소(Content-Type = 파일 mime · 본문 = 파일 바이트 · 50MB 까지 — shims/storage)
    return json(200, { ok: true, path, token: s.token, bucket: OFFICE_BUCKET, signedUrl: s.signedUrl })
  } catch {
    return json(502, { ok: false, code: 'STORAGE', error: '업로드 주소를 못 받았어요' })
  }
}

async function actFileUrl(db: DiDb, deps: OfficeDeps, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const { v2 } = await officeSchema(db)
  const hit = await accessibleMessage(db, auth, id, v2)
  const att = attachmentOf(hit?.row.attachment)
  if (!att) return json(404, { ok: false, code: 'NOT_FOUND', error: '파일이 없어요' })
  // GIF 는 저장소 파일이 아니다 — 경로('giphy:<id>')로 서명을 받지 않는다(크게 보기로 연다)
  if (att.kind === 'gif') return json(400, { ok: false, code: 'GIF', error: 'GIF 는 받을 파일이 없어요' })
  if (!deps.storage) return json(503, { ok: false, code: 'NO_STORAGE', error: '파일 저장소 설정이 없어요' })
  // inline:true = 재생용 새 주소(목록 attachment_url 과 같은 1시간 서명 · 받기 이름 없음) — 동영상 주소가 끝나 갈 때 화면이 갈아 끼운다(lib/office-chat/video.ts)
  const url = body.inline === true ? (await deps.storage.signedUrls([att.path], FILE_INLINE_SECONDS).catch(() => null))?.get(att.path) ?? null
    : await deps.storage.signedDownload(att.path, FILE_DOWNLOAD_SECONDS, att.name).catch(() => null)
  if (!url) return json(502, { ok: false, code: 'STORAGE', error: '받기 주소를 못 받았어요' })
  const meta = { name: att.name, mime: att.mime, size: att.size, kind: att.kind }
  if (body.mode !== 'preview') return json(200, { ok: true, url, ...meta })
  // 미리보기(261116 사장: "엑셀이나 ppt pdf 같은거 미리보기") — 받기 주소에 더해 '바로 보기' 주소(Content-Disposition 없음)를 준다.
  // 같은 판정(accessibleMessage)을 지난 뒤에만 · 기간은 말풍선 사진 주소와 같은 1시간(동영상을 보다가 끊기지 않게). 받기 주소는 그대로 5분
  // inline_safe = 저장소에 **적힌** 종류(올린 사람이 정함 — 첨부 이름·mime 과 다를 수 있다)가 화면에 띄워도 되는 꼴인가(html·svg·xml·js 아님).
  // false 면 화면은 바로 보기 주소를 새 창·사파리로 열지 않는다(바이트 받기·동영상 재생에만 쓴다 — 리뷰 고침)
  const [inline, stored] = await Promise.all([
    deps.storage.signedUrls([att.path], FILE_INLINE_SECONDS).then((m) => m.get(att.path) ?? null).catch(() => null),
    deps.storage.objectMime ? deps.storage.objectMime(att.path).catch(() => null) : Promise.resolve(null),
  ])
  if (!inline) return json(502, { ok: false, code: 'STORAGE', error: '미리보기 주소를 못 받았어요' })
  return json(200, { ok: true, url, download_url: url, inline_url: inline, inline_safe: inlineSafeMime(stored), download_expires_in: FILE_DOWNLOAD_SECONDS, inline_expires_in: FILE_INLINE_SECONDS, ...meta })
}

/** 받기 주소(attachment) 5분 · 미리보기 주소(inline) 1시간 */
export const FILE_DOWNLOAD_SECONDS = 300
export const FILE_INLINE_SECONDS = 3600

async function actBoard(db: DiDb, deps: OfficeDeps, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const { v2 } = await officeSchema(db)
  const room = await resolveRoom(db, auth, body.room_id, v2)
  if (!room) return NO_ROOM()
  const vis = visibleSql(v2)
  const counts = await q(db, `select category, count(*)::int as n from office.office_chat_messages where room_id = $1 and deleted_at is null and ${vis} group by category`, [room.id])
  const recent = await q(db, `select * from (
      select ${MSG_COLS}, row_number() over (partition by category order by created_at desc) as rn
        from office.office_chat_messages where room_id = $1 and deleted_at is null and ${vis}) x where rn <= 40 order by created_at desc`, [room.id])
  // 파일 칸 = 올린 사진·파일만(GIF 는 파일이 아니다)
  const files = await q(db, `select ${MSG_COLS} from office.office_chat_messages where room_id = $1 and deleted_at is null and ${vis} and attachment is not null
      and coalesce(attachment ->> 'kind', '') <> 'gif' order by created_at desc limit 60`, [room.id])
  // 아이디만 공유된 줄(secret '')은 같은 로그인의 비번 있는 줄이 생기면 숨긴다(지우지 않는다 — 그 줄을 지우면 다시 보인다)
  const creds = await q(db, `select c.id, c.folder, c.folder_source, c.login, c.secret, c.url, c.note, c.message_ids, c.first_seen, c.last_seen from office.office_chat_credentials c
      where c.deleted_at is null and not (c.secret = '' and exists (select 1 from office.office_chat_credentials f
        where f.deleted_at is null and f.secret <> '' and lower(btrim(f.login)) = lower(btrim(c.login))))
      order by c.folder asc, c.last_seen desc limit 500`)
  const urls = await signFor(deps.storage, [...recent.rows, ...files.rows])
  const countMap = Object.fromEntries(OFFICE_CATEGORIES.map((c) => [c, 0])) as Record<OfficeCategory, number>
  for (const r of counts.rows) if (isOfficeCategory(r.category)) countMap[r.category] = Number(r.n)
  const recentMap = Object.fromEntries(OFFICE_CATEGORIES.map((c) => [c, [] as OfficeMessage[]])) as Record<OfficeCategory, OfficeMessage[]>
  for (const r of recent.rows) if (isOfficeCategory(r.category)) recentMap[r.category].push(messageOf(r, urls))
  const folderMap = new Map<string, OfficeCredential[]>()
  for (const r of creds.rows) {
    const c = credentialOf(r)
    const list = folderMap.get(c.folder) ?? []
    list.push(c)
    folderMap.set(c.folder, list)
  }
  const folders = [...folderMap.entries()]
    .sort((a, b) => (a[0] === FOLDER_ETC ? 1 : b[0] === FOLDER_ETC ? -1 : a[0].localeCompare(b[0], 'ko')))
    .map(([folder, items]) => ({ folder, items }))
  return json(200, { ok: true, board: { counts: countMap, recent: recentMap, folders, files: files.rows.map((r) => messageOf(r, urls)) } })
}

// ── 작업 맡기기 (dev-inbox) ─────────────────────────────────────────────────

/** 사내 채팅 글을 제보함 근거 꼴로 — 비번은 가린다 */
function evidenceFrom(msg: Record<string, unknown>, imageSummary: string | null) {
  const t = redactSecrets(String(msg.body ?? '')).text
  const created = iso(msg.created_at) ?? new Date().toISOString()
  return [{
    room_id: 'office-chat',
    room_name: '프리티풀 사내 채팅',
    log_id: String(new Date(created).getTime()),
    sender: String(msg.sender_name || msg.sender_login || '사내'),
    is_self: false,
    sent_at: created,
    text: clip([t, imageSummary ? `[이미지 AI 요약] ${imageSummary}` : ''].filter(Boolean).join('\n'), 1500),
  }]
}

async function actHandoff(db: DiDb, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  if (!canHandOff(auth.loginId)) return json(403, { ok: false, code: 'FORBIDDEN', error: '작업 맡기기는 사장 계정만 할 수 있어요' })
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const edited = typeof body.edited === 'string' ? noNul(body.edited).replace(/\r\n/g, '\n').trim().slice(0, 8000) : ''
  const cur = await q(db, `select i.${ISSUE_COLS.split(', ').join(', i.')}, m.body, m.sender_name, m.sender_login, m.created_at as m_created_at, m.image_summary
      from office.office_chat_issues i join office.office_chat_messages m on m.id = i.message_id where i.id = $1`, [id])
  const row = cur.rows[0]
  if (!row) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 카드예요' })
  if (row.status === 'submitted' && row.dev_inbox_item_id) {
    const dev = await devStatuses(db, [row])
    const st = dev.get(String(row.dev_inbox_item_id))
    if (st && !['failed', 'dismissed'].includes(st)) return json(409, { ok: false, code: 'STATE', error: '이미 작업으로 넘겼어요', status: st })
  }
  if (officeAutoReady()) {
    // 00372 — 자동응답이 이 글을 묶음으로 이미 넘겼으면(제보함에서 사장 확인 대기 'new' 포함) 두 번 넘기지 않는다
    let bt: Record<string, unknown> | undefined
    try {
      bt = (await q(db, `select d.status from office.office_chat_bot_threads t join office.dev_inbox_items d on d.id = t.dev_inbox_item_id
          where $1::uuid = any(t.message_ids) and t.status = 'handed' and d.status not in ('failed', 'dismissed') limit 1`, [String(row.message_id)])).rows[0]
    } catch (e) {
      if (!isTableMissing(e)) throw e
    }
    if (bt) return json(409, { ok: false, code: 'STATE', error: '자동응답이 이미 작업으로 넘겼어요', status: String(bt.status) })
  }
  const title = clip(String(row.title ?? '사내 채팅 제보'), 120)
  const summary = clip(String(row.explanation ?? ''), 1000)
  const kind = row.category === 'feature' ? 'request' : 'bug'
  const evidence = evidenceFrom({ body: row.body, sender_name: row.sender_name, sender_login: row.sender_login, created_at: row.m_created_at }, row.image_summary == null ? null : String(row.image_summary))
  const aiPrompt = finalizePrompt(String(row.prompt ?? ''), { kind, title, summary }, evidence)
  const editedPrompt = edited ? finalizePrompt(`${edited}\n\n(참고 — AI 원래 설명: ${clip(summary, 600)})`, { kind, title, summary }, evidence) : null
  const finalPrompt = editedPrompt ?? aiPrompt
  try {
    const out = await withTx(db, async (c) => {
      const ins = await q(c, `insert into office.dev_inbox_items (kind, title, summary, evidence, relevance, prompt, edited_prompt, warnings, needs_clarification, status,
            room_id, room_name, model, dedupe_key, seen_at, submitted_by, submitted_by_login, submitted_at, updated_at)
          values ($1, $2, $3, $4::jsonb, $5::jsonb, $6, $7, $8::jsonb, false, 'submitted', 'office-chat', '프리티풀 사내 채팅', 'office-chat', $9, now(), $10, $11, now(), now())
          returning id`,
      [kind, title, summary, JSON.stringify(evidence), JSON.stringify({ relevant: true, reason: '사내 채팅에서 사장이 확인' }), aiPrompt, editedPrompt,
        JSON.stringify(promptWarnings(finalPrompt)), `office:${id}:${Date.now()}`, auth.accountId, auth.loginId])
      const devId = String(ins.rows[0].id)
      await q(c, `update office.office_chat_issues set status = 'submitted', dev_inbox_item_id = $2, submitted_by = $3, submitted_by_login = $4, submitted_at = now(), updated_at = now() where id = $1`,
        [id, devId, auth.accountId, auth.loginId])
      await q(c, `update office.office_chat_messages set updated_at = now() where id = $1`, [String(row.message_id)])
      return devId
    })
    return json(200, { ok: true, dev_inbox_item_id: out })
  } catch (e) {
    if (isTableMissing(e)) return json(503, { ok: false, code: 'NO_DEV_INBOX', error: '카톡 제보함 표(00289)가 없어 작업을 넘길 수 없어요' })
    throw e
  }
}

// ── 캘린더 ──────────────────────────────────────────────────────────────────

const isYmd = (v: unknown): v is string => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(new Date(`${v}T00:00:00Z`).getTime())

/** 00370 칸이 없을 때(42703) 잠깐 예전 칸으로 — 1분마다 다시 확인 */
let calV2MissingAt = 0
const CAL_V2_RETRY_MS = 60_000
const NOT_READY_370 = () => json(503, { ok: false, code: 'NOT_READY_370', error: '캘린더 새 칸(00370)이 아직 없어요 — 할 일·반복·장소는 준비 중' })
const isColumnMissing = (e: unknown) => pgCode(e) === '42703'

/** v2(00370) 질의 → 칸 없으면 v1. v1 이 없으면(새 칸이 꼭 필요한 일) null */
async function calQ(db: DiDb, v2: [string, unknown[]], v1: [string, unknown[]] | null): Promise<{ rows: Record<string, unknown>[] } | null> {
  if (Date.now() - calV2MissingAt > CAL_V2_RETRY_MS) {
    try { return await q(db, v2[0], v2[1]) } catch (e) {
      if (!isColumnMissing(e)) throw e
      calV2MissingAt = Date.now()
    }
  }
  return v1 ? await q(db, v1[0], v1[1]) : null
}

async function actEvents(db: DiDb, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const from = isYmd(body.from) ? body.from : null
  const to = isYmd(body.to) ? body.to : null
  if (!from || !to) return json(400, { ok: false, code: 'BAD_RANGE', error: 'from·to(YYYY-MM-DD) 가 필요해요' })
  // 반복 일정은 시작이 범위 앞이어도 · 열린 할 일(open_todos)은 180일 안 밀린 것까지
  // 시트에서 온 할 일은 빼기 — 지난 시트 할 일은 워크스페이스 '놓친 업무'에 있다(800개 한도를 옛 시트 줄이 채우지 않게)
  const openTodos = body.open_todos === true ? ` or (item_type = 'todo' and done = false and start_date >= $1::date - 180 and source <> 'sheet')` : ''
  // 시트에서 온 일정은 그 시트를 볼 수 있는 이사에게만(workspace-server.ts)
  const ws = await wsEventFilter(db, auth, 3)
  const r = await calQ(db,
    [`select ${EVENT_COLS}${ws.cols} from office.office_calendar_events
        where deleted_at is null and ((start_date <= $2::date and end_date >= $1::date) or (repeat <> 'none' and start_date <= $2::date)${openTodos})${ws.sql}
        order by start_date asc, start_time asc nulls first, created_at asc limit 800`, [from, to, ...ws.params]],
    [`select ${EVENT_COLS_V1} from office.office_calendar_events
        where deleted_at is null and start_date <= $2::date and end_date >= $1::date and source <> 'sheet' order by start_date asc, start_time asc nulls first, created_at asc limit 500`, [from, to]])
  return json(200, { ok: true, events: (r?.rows ?? []).map(eventOf), v2: Date.now() - calV2MissingAt > CAL_V2_RETRY_MS })
}

type Sql = [string, unknown[]]
export type EventSavePlan = { bad: { code: string; error: string } } | { bad: null; id: string | null; v2: Sql; v1: Sql | null }

/**
 * event_save 의 질의 짜기(순수 — DB 안 봄, 시험에서 진짜 Postgres 로 돌려 본다).
 * v2 = 00370 칸까지 · v1 = 00370 전 칸만(새 칸이 꼭 필요하면 null → NOT_READY_370).
 */
export function planEventSave(e: Record<string, unknown>, who: { accountId: string; loginId: string }): EventSavePlan {
  const id = e.id ? uuidOf(e.id) : null
  const title = noNul(String(e.title ?? '')).trim().slice(0, 120)
  const note = noNul(String(e.note ?? '')).trim().slice(0, 2000) || null
  const start = isYmd(e.start_date) ? e.start_date : null
  const itemType = e.item_type === 'todo' ? 'todo' : 'event'
  let end = itemType === 'todo' ? start : isYmd(e.end_date) ? e.end_date : start
  const time = typeof e.start_time === 'string' && HM_RE.test(e.start_time) ? e.start_time : null
  const kind = itemType === 'todo' ? 'manual' : e.kind === 'meeting' || e.kind === 'eta' ? e.kind : 'manual'
  if (!title || !start) return { bad: { code: 'BAD', error: '제목과 날짜가 필요해요' } }
  if (end! < start) end = start
  if ((new Date(end!).getTime() - new Date(start).getTime()) / 86_400_000 > 366) return { bad: { code: 'BAD_RANGE', error: '기간이 너무 길어요' } }
  const approximate = itemType === 'event' && e.approximate === true
  // ── 00370 칸 ──
  let endTime = itemType === 'event' && time && typeof e.end_time === 'string' && HM_RE.test(e.end_time) ? e.end_time : null
  if (endTime && end === start && endTime < time!) endTime = null
  const location = itemType === 'event' ? noNul(String(e.location ?? '')).trim().slice(0, 200) || null : null
  const attendees = itemType === 'event' ? attendeesOf(e.attendees) : []
  const rm = e.remind_minutes == null || e.remind_minutes === '' ? null : Number(e.remind_minutes)
  const remind = rm != null && Number.isInteger(rm) && rm >= 0 && rm <= 10080 ? rm : null
  const repeat = e.repeat === 'daily' || e.repeat === 'weekly' || e.repeat === 'monthly' || e.repeat === 'yearly' ? e.repeat : 'none'
  const category = itemType === 'event' && (OFFICE_EVENT_CATEGORIES as readonly string[]).includes(String(e.category)) ? String(e.category) : null
  const color = typeof e.color === 'string' && /^#[0-9a-f]{6}$/i.test(e.color) ? e.color.toUpperCase() : null
  const done = itemType === 'todo' && e.done === true
  // 00370 칸 — 고칠 때는 보낸 칸만 덮는다(옛 화면은 item_type 등 새 칸을 안 보냄 → 할 일·반복·장소가 기본값으로 지워지지 않게)
  const has = (k: string) => Object.prototype.hasOwnProperty.call(e, k)
  const v2: Array<{ col: string; val: unknown; cast?: string }> = []
  const put = (key: string, col: string, val: unknown, cast?: string) => { if (!id || has(key)) v2.push({ col, val, cast }) }
  put('item_type', 'item_type', itemType)
  put('done', 'done', done)
  put('end_time', 'end_time', endTime)
  put('location', 'location', location)
  put('attendees', 'attendees', JSON.stringify(attendees), '::jsonb')
  put('remind_minutes', 'remind_minutes', remind)
  put('repeat', 'repeat', repeat)
  put('category', 'category', category)
  put('color', 'color', color)
  // 00370 없이도 저장되는 몫: 새 칸이 안 왔거나 기본값이면. 끝 시각은 버려도 되는 덧붙임이라 옛 칸 길에선 빠진다.
  const setsV2 = (col: string) => v2.some((x) => x.col === col)
  const needsV2 = (setsV2('item_type') && itemType === 'todo') || (setsV2('done') && done) || (setsV2('location') && !!location)
    || (setsV2('attendees') && attendees.length > 0) || (setsV2('remind_minutes') && remind != null) || (setsV2('repeat') && repeat !== 'none')
    || (setsV2('category') && !!category) || (setsV2('color') && !!color)
  if (id) {
    // 손으로 고친 일정은 manual — 글을 다시 분석해도 덮지 않는다
    const base = [id, title, note, kind, start, end, time, approximate]
    const sets = v2.map((x, k) => `${x.col} = $${base.length + 1 + k}${x.cast ?? ''}`)
    // 끝 시각을 안 보낸 옛 화면이 시작 시각을 바꿨으면 어긋난 끝 시각은 비운다
    if (!has('end_time')) sets.push(`end_time = case when $7::text is null then null when end_time is not null and $5::date = $6::date and end_time < $7::text then null else end_time end`)
    return {
      bad: null, id,
      v2: [`update office.office_calendar_events set title = $2, note = $3, kind = $4, start_date = $5, end_date = $6, start_time = $7, approximate = $8,
            ${sets.join(', ')}, source = 'manual', updated_at = now() where id = $1 and deleted_at is null and source <> 'sheet' returning ${EVENT_COLS}`, [...base, ...v2.map((x) => x.val)]],
      v1: needsV2 ? null : [`update office.office_calendar_events set title = $2, note = $3, kind = $4, start_date = $5, end_date = $6, start_time = $7, approximate = $8,
            source = 'manual', updated_at = now() where id = $1 and deleted_at is null and source <> 'sheet' returning ${EVENT_COLS_V1}`, base],
    }
  }
  return {
    bad: null, id: null,
    v2: [`insert into office.office_calendar_events (title, note, kind, start_date, end_date, start_time, approximate, source, created_by, created_by_login,
          item_type, done, end_time, location, attendees, remind_minutes, repeat, category, color)
        values ($1, $2, $3, $4, $5, $6, $7, 'manual', $8, $9, $10, $11, $12, $13, $14::jsonb, $15, $16, $17, $18) returning ${EVENT_COLS}`,
    [title, note, kind, start, end, time, approximate, who.accountId, who.loginId, ...v2.map((x) => x.val)]],
    v1: needsV2 ? null : [`insert into office.office_calendar_events (title, note, kind, start_date, end_date, start_time, approximate, source, created_by, created_by_login)
        values ($1, $2, $3, $4, $5, $6, $7, 'manual', $8, $9) returning ${EVENT_COLS_V1}`, [title, note, kind, start, end, time, approximate, who.accountId, who.loginId]],
  }
}

async function actEventSave(db: DiDb, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const e = (body.event && typeof body.event === 'object' ? body.event : body) as Record<string, unknown>
  const plan = planEventSave(e, auth)
  if (plan.bad) return json(400, { ok: false, ...plan.bad })
  const r = await calQ(db, plan.v2, plan.v1)
  if (!r) return NOT_READY_370()
  if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 일정이에요' })
  return json(200, { ok: true, event: eventOf(r.rows[0]) })
}

/** todo_done(그 날) — 넣을 땐 최근 400 날만 남긴다(00370 제약 ≤ 400 — 오래 쓴 매일 할 일도 체크가 막히지 않게). 시험에서 진짜 Postgres 로 돌린다. */
export const TODO_DONE_DATE_SQL = `update office.office_calendar_events set
          done_dates = case when $3 then (select coalesce(jsonb_agg(x order by x), '[]'::jsonb) from (
                              select distinct x from jsonb_array_elements_text(done_dates || to_jsonb($2::text)) as t(x) order by x desc limit 400) s)
                            else (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements_text(done_dates) x where x <> $2) end,
          updated_at = now()
        where id = $1 and deleted_at is null and item_type = 'todo' and source <> 'sheet' returning ${EVENT_COLS}`

/** 할 일 완료 — 반복 할 일은 그 날(date)만, 아니면 done */
async function actTodoDone(db: DiDb, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const done = body.done === true
  const date = isYmd(body.date) ? body.date : null
  const r = await calQ(db, date
    ? [TODO_DONE_DATE_SQL, [id, date, done]]
    : [`update office.office_calendar_events set done = $2, updated_at = now() where id = $1 and deleted_at is null and item_type = 'todo' and source <> 'sheet' returning ${EVENT_COLS}`, [id, done]],
  null)
  if (!r) return NOT_READY_370()
  if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 할 일이에요' })
  return json(200, { ok: true, event: eventOf(r.rows[0]) })
}

async function actEventSearch(db: DiDb, auth: Extract<Auth, { ok: true }>, body: Record<string, unknown>): Promise<Response> {
  const raw = noNul(String(body.q ?? '')).trim().slice(0, 60)
  if (!raw) return json(200, { ok: true, events: [] })
  const like = `%${raw.replace(/[\\%_]/g, (c) => `\\${c}`)}%`
  const ws = await wsEventFilter(db, auth, 2)
  const r = await calQ(db,
    [`select ${EVENT_COLS}${ws.cols} from office.office_calendar_events where deleted_at is null and (title ilike $1 or note ilike $1 or location ilike $1)${ws.sql}
        order by start_date desc, start_time asc nulls first limit 60`, [like, ...ws.params]],
    [`select ${EVENT_COLS_V1} from office.office_calendar_events where deleted_at is null and (title ilike $1 or note ilike $1) and source <> 'sheet'
        order by start_date desc, start_time asc nulls first limit 60`, [like]])
  return json(200, { ok: true, events: (r?.rows ?? []).map(eventOf) })
}

/** 참석자로 고를 사내 계정 — 캘린더 권한 있는 활성 계정만 */
async function actEventStaff(db: DiDb): Promise<Response> {
  const r = await q(db, `select m.id, m.login_id, m.nickname, case when m.is_root then null else to_jsonb(m) -> 'staff_perms' end as staff_perms from office.office_members m
      where m.is_active = true and m.deleted_at is null order by m.nickname asc nulls last, m.login_id asc limit 100`)
  const staff: OfficeStaff[] = []
  for (const x of r.rows) {
    const login = loginLabel(x.login_id)
    if (!login || !canUseOffice(login, 'calendar', x.staff_perms)) continue
    staff.push({ id: String(x.id), login, name: String(x.nickname ?? '').trim() || login })
  }
  return json(200, { ok: true, staff })
}

// ── 분석(응답 뒤) ───────────────────────────────────────────────────────────

/**
 * 매분 크론(/api/cron/office-chat-scheduled) — 예약 시각이 막 지난 글(10분 안)을 집어 분석 + 알림(멘션·새 글)을 건다(아무도 사내 채팅을 안 열어 둬도 제때 울리게).
 * 방 목록 폴 sweep·목록 claimDueScheduled 와 같은 'scheduled-claimed' 표지라 누가 먼저 집든 한 번만. 알림 포트가 없으면 아무것도 안 집는다(그때는 방을 열 때 집힌다).
 * 돌려주는 값 = 집은 글 수. 표가 없으면(00369 전) 0. 질의 하나(연결을 쥔 채 기다리지 않음).
 */
export async function runDueScheduledPush(deps: OfficeDeps): Promise<number> {
  const db = deps.db
  if (!db || (!deps.mentionPush && !deps.messagePush)) return 0
  if (!(await officeSchema(db)).v2) return 0
  const ids = await claimDueScheduledForPush(db)
  for (const id of ids) {
    scheduleAnalyze(deps, db, id)
    scheduleOfficePush(deps, db, id)
  }
  return ids.length
}

export function scheduleAnalyze(deps: OfficeDeps, db: DiDb, id: string) {
  const run = () => analyzeMessage(deps, db, id).catch((e) => console.warn('[office-chat] 분석 실패', pgCode(e) || (e as Error)?.name))
  if (deps.schedule) deps.schedule(run)
  else void run()
}

const KST_DOW = ['일', '월', '화', '수', '목', '금', '토']
export function kstLabel(isoText: string): string {
  const d = new Date(new Date(isoText).getTime() + 9 * 3600_000)
  return `${d.toISOString().slice(0, 10)} (${KST_DOW[d.getUTCDay()]}) ${d.toISOString().slice(11, 16)}`
}

const sha = (s: string) => createHash('sha256').update(s, 'utf8').digest('hex')

/** 계정 병합 열쇠(표 dedupe_key) — 분석과 되살리기 스크립트가 같은 값을 쓴다 */
export const credentialDedupeKey = (login: string, secret: string) => sha(credentialKey(login, secret))

/**
 * 계정 한 줄 저장 문장 — analyzeMessage 와 scripts/office-chat-backfill-credentials.mjs 가 **같은 문장·같은 dedupe_key** 를 쓴다.
 *  · 같은 열쇠 = 한 행(message_ids 합침 · 폴더는 사람이 고친 것 > AI > 규칙 · url/note 는 먼저 것)
 *  · seenAt = 처음/마지막 공유 시각(되살리기는 글 시각 — 없으면 지금) · revive = 지운 줄을 되살리나(새로 공유 = 되살림, 되살리기 스크립트 = 안 되살림)
 */
export function credentialUpsert(c: { login: string; secret: string; folder: string; folderSource: 'ai' | 'rule'; url?: string | null; note?: string | null;
  messageId: string; seenAt?: string | null; revive?: boolean }): [string, unknown[]] {
  return [`insert into office.office_chat_credentials (dedupe_key, folder, folder_source, login, secret, url, note, message_ids, first_seen, last_seen)
        values ($1, $2, $3, $4, $5, $6, $7, array[$8::uuid], coalesce($9::timestamptz, now()), coalesce($9::timestamptz, now()))
        on conflict (dedupe_key) do update set
          first_seen = least(office.office_chat_credentials.first_seen, excluded.first_seen),
          last_seen = greatest(office.office_chat_credentials.last_seen, excluded.last_seen),
          deleted_at = case when $10::boolean then null else office.office_chat_credentials.deleted_at end,
          message_ids = (select array(select distinct x from unnest(office.office_chat_credentials.message_ids || excluded.message_ids) as x)),
          folder = case when office.office_chat_credentials.folder_source = 'user' then office.office_chat_credentials.folder
                        when office.office_chat_credentials.folder_source = 'rule' and (excluded.folder_source = 'ai' or office.office_chat_credentials.folder = '${FOLDER_ETC}') then excluded.folder
                        else office.office_chat_credentials.folder end,
          folder_source = case when office.office_chat_credentials.folder_source = 'user' then 'user'
                        when office.office_chat_credentials.folder_source = 'rule' and excluded.folder_source = 'ai' then 'ai'
                        else office.office_chat_credentials.folder_source end,
          url = coalesce(office.office_chat_credentials.url, excluded.url),
          note = coalesce(office.office_chat_credentials.note, excluded.note)`,
  [credentialDedupeKey(c.login, c.secret), clip(c.folder, 60), c.folderSource, c.login.slice(0, 200), c.secret.slice(0, 200), c.url ?? null, c.note ?? null, c.messageId,
    c.seenAt ?? null, c.revive !== false]]
}

/** 계정 글의 저장 목록 — 계정 글(account)이면 넓게(accountCredentials), 아니면 좁게 + 앞 글과 이은 짝 */
export function credentialsToSave(body: string, category: OfficeCategory, joined: RawCredential | null): RawCredential[] {
  const list = category === 'account' ? accountCredentials(body) : extractCredentials(body)
  if (joined && !list.some((c) => credentialKey(c.login, c.secret) === credentialKey(joined.login, joined.secret))) list.push(joined)
  return list
}

export async function analyzeMessage(deps: OfficeDeps, db: DiDb, id: string): Promise<void> {
  const { v2 } = await officeSchema(db)
  const r = await q(db, `select ${msgCols(v2)} from office.office_chat_messages where id = $1 and deleted_at is null`, [id])
  const msg = r.rows[0]
  if (!msg) return
  // 나와의 채팅(비공개 방) 글은 Gemini 에도, 공용 표(계정·일정·이슈)에도 보내지 않는다 — 보냄·예약 도착·다시 분석 세 길이 다 여기를 지난다(리뷰 A)
  if (v2) {
    // 지운 방 글도 같다 — 방을 지운 뒤 보이게 된 예약 글이 공용 판에 오르지 않게(리뷰 멘션 sweep)
    const pr = await q(db, `select private_owner, deleted_at from office.office_chat_rooms where id = $1`, [msg.room_id])
    if (pr.rows[0]?.private_owner != null || pr.rows[0]?.deleted_at != null) {
      await q(db, `update office.office_chat_messages set ai_status = 'skipped', ai_error = null, updated_at = now()
          where id = $1 and (ai_status <> 'skipped' or ai_error is not null)`, [id])
      return
    }
  }
  const body = String(msg.body ?? '')
  // 예약 글은 실제로 보인 시각 기준('내일 3시' 같은 말)
  const createdAt = iso(msg.scheduled_at) ?? iso(msg.created_at) ?? new Date().toISOString()
  const att = attachmentOf(msg.attachment)
  // GIF 글은 AI 가 보지 않는다(Gemini 로 아무것도 안 보냄 · 카테고리 자유 그대로, 261116) — 보냄은 이미 skipped 로 넣지만 다시 분석·예약 길도 여기서 막는다
  if ((att?.kind === 'gif' || (msg.attachment as Record<string, unknown> | null)?.kind === 'gif') && !body.trim()) {
    await q(db, `update office.office_chat_messages set ai_status = 'skipped', ai_error = null, updated_at = now()
        where id = $1 and (ai_status <> 'skipped' or ai_error is not null)`, [id])
    return
  }
  const env = deps.gemini ?? readGeminiEnv(deps.env ?? process.env)
  let aiError: string | null = null

  // 비번만 보낸 글('abcd1234!')이면 바로 앞 글(같은 사람·같은 방·3분 안)이 아이디만 보낸 글인지 본다 — 이은 짝은 AI(이미지·글 둘 다)로 보내기 전에 가린다.
  // 짝을 못 지어도(앞 글 분석이 아직이라 이름표 붙은 앞 글이 계정 글로 안 보일 때 — 리뷰 T3-1 경쟁) 앞 글이 계정 얘기였으면 그 비번은 가린다.
  // 보낼 때 계정 글이면(사람이 고름·규칙) 넓은 꼴 비번도 전부 가린다(redactForAi — 리뷰 T3-2)
  const lone = splitSecretOf(body)
  const prev = lone ? await prevMessageOf(db, v2, String(msg.id)) : null
  const joined = prev && !msg.scheduled_at ? joinSplitCredential(prev, body) : null
  const red = redactForAi(body, { category: isOfficeCategory(msg.category) ? msg.category : null, extra: [joined?.secret, prevHintsAccount(prev) ? lone : null] })

  // ① 이미지 — Gemini 비전(4MB 까지)
  let imageSummary: string | null = msg.image_summary == null ? null : String(msg.image_summary)
  let imageCategory: OfficeCategory | null = null
  if (att?.kind === 'image' && deps.storage && env.key && att.size <= 4 * 1024 * 1024) {
    const file = await deps.storage.download(att.path).catch(() => null)
    if (file && file.bytes.length <= 4 * 1024 * 1024) {
      const mime = /^image\/(png|jpe?g|gif|webp|heic|heif)$/i.test(file.mime) ? file.mime : att.mime
      const ai = await callGemini({
        system: IMAGE_SYSTEM,
        user: `보낸 시각 ${kstLabel(createdAt)}${body ? `\n같이 보낸 글(데이터): ${red.text.slice(0, 800)}` : ''}`,
        images: [{ mimeType: mime, data: file.bytes.toString('base64') }],
        env,
        fetchImpl: deps.fetchImpl,
        budgetMs: 20_000, // 이미지 20초 + 글 30초 = 라우트 maxDuration 60 안
        maxOutputTokens: 1024,
      })
      const p = ai.ok ? parseImage(ai.text) : null
      if (p) {
        imageSummary = p.problem ? `${p.summary}\n문제: ${p.problem}` : p.summary
        imageCategory = p.category
      } else aiError = ai.ok ? 'parse' : ai.code
    }
  }

  // ② 글 — 비번을 가린 채 한 번에(카테고리·계정 폴더·일정·이슈)
  let parsed: ParsedAnalysis | null = null
  if ((body.trim() || imageSummary) && env.key) {
    const ai = await callGemini({
      system: ANALYZE_SYSTEM,
      user: `<msg sent_at_kst="${kstLabel(createdAt)}" sender="${String(msg.sender_name ?? '').replace(/["<>]/g, '')}">\n${red.text}${imageSummary ? `\n[이미지 AI 요약] ${imageSummary}` : ''}\n</msg>`,
      env,
      fetchImpl: deps.fetchImpl,
      budgetMs: 30_000,
      maxOutputTokens: 4096,
    })
    parsed = ai.ok ? parseAnalysis(ai.text) : null
    if (!parsed && !aiError) aiError = ai.ok ? 'parse' : ai.code
  } else if (!env.key) aiError = 'no_key'

  // ③ 카테고리 — 사람이 고른 건 그대로
  let category: OfficeCategory = isOfficeCategory(msg.category) ? msg.category : 'free'
  let source = String(msg.category_source) as OfficeCategorySource
  if (source !== 'user') {
    if (parsed?.category) { category = parsed.category; source = 'ai' }
    else if (!body.trim() && imageCategory) { category = imageCategory; source = 'ai' }
    else if (body.trim()) { category = classifyCategory(body); source = category === 'free' ? 'default' : 'rule' }
    // 앞 글과 이어 계정 짝이 됐으면 계정 글(AI 는 비번 표식 하나만 봤다)
    if (joined && category !== 'account') { category = 'account'; source = 'rule' }
  }

  // ④ 계정 — 규칙으로 뽑은 짝(원문) + AI 폴더(표식으로 짝짓기). 계정 글이면 넓게(표식 없는 짝·아이디만) — 261116 운영: 계정 글 4개가 전부 0건이던 것
  const creds = credentialsToSave(body, category, joined)
  const refOf = new Map<string, string>()
  for (const [ref, secret] of red.refs) refOf.set(secret, ref)
  let credFail = false
  for (const c of creds) {
    const ref = c.secret ? refOf.get(c.secret) : undefined
    const aiC = (ref ? parsed?.credentials.find((x) => x.ref === ref && x.folder) : undefined) ?? parsed?.credentials.find((x) => x.login.toLowerCase() === c.login.toLowerCase() && x.folder)
    const folder = aiC?.folder ? clip(aiC.folder, 60) : ruleFolder(`${c.line}\n${body}`, c.login)
    try {
      const [sql, params] = credentialUpsert({ login: c.login, secret: c.secret, folder, folderSource: aiC?.folder ? 'ai' : 'rule', url: aiC?.url, note: aiC?.note, messageId: id })
      await q(db, sql, params)
    } catch (e) {
      // 한 줄이 안 들어가도 일정·이슈·상태는 마저 — 대신 로그와 ai_error('cred_save')로 남긴다(값은 안 찍는다)
      if (e instanceof DiTimeoutError) throw e
      credFail = true
      console.warn('[office-chat] 계정 저장 실패', pgCode(e) || (e as Error)?.name, id.slice(0, 8))
    }
  }
  // 계정 글인데 하나도 못 뽑음 — 다음에 꼴을 넓힐 근거(글 내용은 안 찍는다)
  if (category === 'account' && creds.length === 0) console.info('[office-chat] 계정 글 — 뽑은 계정 없음', id.slice(0, 8), `len=${body.length}`, `lines=${body.split('\n').length}`)

  // ⑤ 일정 — AI 가 낸 것, 없으면 규칙. 다시 분석이면 이 글의 AI/규칙 일정을 갈아 끼운다(손으로 고친 것은 남긴다)
  if (category !== 'account') {
    const events = parsed?.events.length ? parsed.events.map((e) => ({ ...e, source: 'ai' as const })) : (() => {
      const g = extractSchedule(body, createdAt)
      return g ? [{ title: shortTitle(body, 30) || (g.kind === 'meeting' ? '미팅' : '완료 예상'), kind: g.kind, start_date: g.start_date, end_date: g.end_date, start_time: g.start_time, approximate: g.approximate, note: g.phrase ? `"${g.phrase}" 에서 짐작` : null, source: 'rule' as const }] : []
    })()
    await q(db, `update office.office_calendar_events set deleted_at = now(), updated_at = now() where source_message_id = $1 and source <> 'manual' and deleted_at is null`, [id])
    for (const e of events) {
      await q(db, `insert into office.office_calendar_events (title, note, kind, start_date, end_date, start_time, approximate, source, source_message_id, created_by, created_by_login)
          values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)`,
      [clip(e.title, 120), e.note ? clip(redactSecrets(e.note).text, 2000) : null, e.kind, e.start_date, e.end_date, e.start_time, e.approximate, e.source, id, msg.sender_id, msg.sender_login])
    }
  }

  // ⑥ 이슈 카드 — 버그제보·추가개발. 이미 넘긴 카드는 건드리지 않는다
  if (category === 'bug' || category === 'feature') {
    const issue = parsed?.issue ?? {
      title: shortTitle(red.text || imageSummary || '사내 채팅 제보', 60),
      explanation: `푸리링 분석을 못 해 원문 그대로 보여 드려요(${aiError ?? '규칙'}). ${clip(red.text, 400)}${imageSummary ? `\n이미지: ${clip(imageSummary, 300)}` : ''}`,
      features: [] as string[],
      prompt: '',
    }
    await q(db, `insert into office.office_chat_issues (message_id, category, title, explanation, features, prompt, ai)
        values ($1, $2, $3, $4, $5::jsonb, $6, $7)
        on conflict (message_id) do update set category = excluded.category, title = excluded.title, explanation = excluded.explanation,
          features = excluded.features, prompt = excluded.prompt, ai = excluded.ai, updated_at = now()
        where office.office_chat_issues.status = 'new'`,
    [id, category, clip(issue.title, 200), clip(issue.explanation, 4000), JSON.stringify(issue.features), clip(issue.prompt, 20000), !!parsed?.issue])
    if (officeAutoReady()) {
      // 00372 — 분석이 자동응답 넘김보다 늦게 끝나 카드가 뒤늦게 생겼으면, 그 글이 든 넘긴 묶음의 작업에 카드를 붙인다(사장이 또 넘기지 않게)
      await q(db, `update office.office_chat_issues i set status = 'submitted', dev_inbox_item_id = t.dev_inbox_item_id, submitted_by = d.submitted_by,
          submitted_by_login = 'autoreply', submitted_at = now(), updated_at = now()
          from office.office_chat_bot_threads t join office.dev_inbox_items d on d.id = t.dev_inbox_item_id
          where i.message_id = $1::uuid and i.status = 'new' and t.status in ('handed', 'closed') and $1::uuid = any(t.message_ids)
            and d.status not in ('new', 'dismissed')`, [id]).catch((e) => console.warn('[office-chat] 자동응답 카드 연결 실패', pgCode(e)))
    }
  } else {
    await q(db, `update office.office_chat_issues set status = 'dismissed', updated_at = now() where message_id = $1 and status = 'new'`, [id])
  }

  await q(db, `update office.office_chat_messages set category = $2, category_source = $3, image_summary = $4, ai_status = $5, ai_error = $6, updated_at = now()
      where id = $1`, [id, category, source, imageSummary, aiError && !parsed && !imageSummary ? (aiError === 'no_key' ? 'skipped' : 'failed') : 'done',
    [aiError, credFail ? 'cred_save' : null].filter(Boolean).join(',') || null])

  // ⑦ 거꾸로 잇기 — 이 글(아이디만)이 계정 글로 정해졌는데 뒤 글(비번만)의 분석이 먼저 끝났으면 그때는 못 이었다(리뷰 T3-1).
  // 카테고리를 적은 **뒤에** 본다: 그 뒤에 들어온 비번 글은 앞 방향(joinSplitCredential)이 이 글을 계정 글로 읽는다 — 어느 순서든 한쪽이 잇는다.
  const soloLogin = category === 'account' ? splitLoginOf(body) : null
  if (soloLogin) {
    try {
      const aiFolder = parsed?.credentials.find((x) => x.login.toLowerCase() === soloLogin.toLowerCase() && x.folder)?.folder ?? null
      await joinFollowing(db, v2, String(msg.id), body, aiFolder)
    } catch (e) {
      if (e instanceof DiTimeoutError) throw e
      console.warn('[office-chat] 계정 거꾸로 잇기 실패', pgCode(e) || (e as Error)?.name, id.slice(0, 8))
      await q(db, `update office.office_chat_messages set ai_error = case when ai_error is null or ai_error = '' then 'cred_save'
          when position('cred_save' in ai_error) > 0 then ai_error else ai_error || ',cred_save' end where id = $1`, [id]).catch(() => {})
    }
  }
}

type PrevMessage = { id: string; body: string; category: string | null }

/** 글 바로 앞의 같은 사람·같은 방 글(3분 안 · 보이는 글 · 지운 글 제외) — 두 글로 나눠 보낸 계정의 앞 글 */
async function prevMessageOf(db: DiDb, v2: boolean, id: string): Promise<PrevMessage | null> {
  // 시각 비교는 DB 안에서(ISO 문자열은 ms 까지라 같은 ms 안 글을 놓친다)
  const r = await q(db, `select p.id, p.body, p.category from office.office_chat_messages m join office.office_chat_messages p
        on p.room_id = m.room_id and p.sender_id = m.sender_id and p.id <> m.id
      where m.id = $1 and p.deleted_at is null and ${visibleSql(v2, 'p.')}
        and p.created_at <= m.created_at and p.created_at >= m.created_at - interval '3 minutes'
      order by p.created_at desc, p.id desc limit 1`, [id])
  const p = r.rows[0]
  return p ? { id: String(p.id), body: String(p.body ?? ''), category: p.category == null ? null : String(p.category) } : null
}

/**
 * 거꾸로 잇기 — 계정 글(아이디만)의 바로 뒤 같은 사람 글(3분 안 · 예약 아님 · 지운 글 제외)이 비번 하나뿐이고, 그 글 쪽에서 본 바로 앞 글도 이 글이면 한 짝.
 * 앞 방향과 같은 짝(같은 dedupe_key · message_ids = 비번 글) — 둘 다 돌아도 한 줄. 뒤 글 카테고리는 사람이 고른 게 아니면 계정으로.
 */
async function joinFollowing(db: DiDb, v2: boolean, id: string, body: string, aiFolder: string | null): Promise<void> {
  const r = await q(db, `select n.id, n.body, n.category, n.category_source from office.office_chat_messages m join office.office_chat_messages n
        on n.room_id = m.room_id and n.sender_id = m.sender_id and n.id <> m.id
      where m.id = $1 and n.deleted_at is null ${v2 ? 'and n.scheduled_at is null' : ''}
        and n.created_at >= m.created_at and n.created_at <= m.created_at + interval '3 minutes'
      order by n.created_at asc, n.id asc limit 1`, [id])
  const next = r.rows[0]
  if (!next || !splitSecretOf(String(next.body ?? ''))) return
  const back = await prevMessageOf(db, v2, String(next.id))
  if (!back || back.id !== id) return
  const joined = joinSplitCredential({ body, category: 'account' }, String(next.body ?? ''))
  if (!joined) return
  const folder = aiFolder ? clip(aiFolder, 60) : ruleFolder(joined.line, joined.login)
  const [sql, params] = credentialUpsert({ login: joined.login, secret: joined.secret, folder, folderSource: aiFolder ? 'ai' : 'rule', messageId: String(next.id) })
  await q(db, sql, params)
  if (next.category !== 'account' && next.category_source !== 'user') {
    await q(db, `update office.office_chat_messages set category = 'account', category_source = 'rule', updated_at = now()
        where id = $1 and category_source <> 'user' and category <> 'account'`, [next.id])
    // 앞 방향(analyzeMessage ⑥)과 같게 — 계정 글이 된 비번 글의 새 이슈 카드는 접는다
    await q(db, `update office.office_chat_issues set status = 'dismissed', updated_at = now() where message_id = $1 and status = 'new'`, [next.id])
  }
}
