/**
 * 사내 채팅 QA 보드(서랍 '노션' 탭 · 00387) — 서버 몸통. server.ts handleOffice 가 qa_* action 을 여기로 넘긴다(인증·권한은 거기서 이미 — authOffice).
 * 계약·순수 함수 = ./qa.ts.
 *
 * 읽을 때 채우기(syncQaBoard — qa_list·qa_get 마다, 질의 4개 · 바뀐 행만 쓴다):
 *  ① 아직 카드가 없는 사내 채팅 이슈(넘김 안 된 것 포함 · '아니에요' 제외 · 나와의 채팅·지운 방·예약 전 글 제외) → source 'issue' 카드
 *  ② 아직 카드가 없는 작업(dev_inbox_items — 맡겨진 것만: submitted·in_progress·done·failed · 버그·요청 · 60일 안) → source 'dev_inbox' 카드
 *     카톡 제보함에서 온 것(dev_origin kakao)은 '카톡 제보함' 권한(staff dev_inbox) 계정만 — 사내 채팅 자동응답이 넘긴 것(office)은 모두.
 *     이슈가 이미 그 작업을 물고 있으면 안 만든다(이슈 카드가 그 작업을 따라간다 — 같은 버그 두 장 없음).
 *     채팅 이슈 넘기기(model 'office-chat')·보드 맡기기(model 'office-qa')가 만든 작업은 처음부터 이슈·카드에 붙어 있어 출처 카드를 만들지 않는다
 *     (실패 뒤 다시 맡기면 옛 작업이 떨어져 나와도 따로 카드가 생기지 않게).
 *  ③ 이슈 카드는 이슈의 작업 id 를 따라 붙인다(채팅에서 넘김 · 실패 뒤 다시 넘김)
 *  ④ 작업 상태가 마지막으로 반영한 값(dev_status_seen)과 다르면 칸을 옮긴다(QA_DEV_TO_STATUS) — 손으로 옮긴 뒤라도 작업 상태가 **새로** 바뀌면 그게 이긴다.
 * 동시에 두 번 읽어도 한 장(유일 색인 + on conflict do nothing).
 *
 * 작업 맡기기(qa_handoff) = 사장 계정(access.ts canHandOff)만 · 이슈 카드는 그 이슈의 넘기기(server.ts actHandoff) 그대로 · 직접 등록 카드는 같은 작업함 표에
 * submitted 로 넣고 카드에 붙인다(한 트랜잭션) · 작업함 출처 카드는 작업함에서 다시 맡긴다.
 * ⚠ 풀 안전: 공용 풀만 · 세션 SET 없음 · 질의마다 시간 상한(q). 로그에 글 내용을 찍지 않는다.
 */
import { finalizePrompt } from './dev-inbox/analyze'
import { iso, isTableMissing, pgCode, q, withTx, type DiDb, type DiQueryable } from '../shims/db'
import { promptWarnings } from './dev-inbox/risk'
import type { DevInboxEvidence } from './dev-inbox/contract'
import { staffCan } from '../shims/staff-perms'
import { canHandOff } from './access'
import { redactSecrets } from './rules'
import { clip, json, noNul, officeSchema, uuidOf, type OfficeAuthed } from './server-util'
import {
  isQaStatus, qaCanRehand, qaCardText, qaCleanPatch, qaDevices, qaLines, qaPhotos, qaProject, qaRecheck, qaStatusAfterRecheck,
  QA_DEV_TO_STATUS, QA_LIMITS, type QaCard, type QaComment, type QaOrigin, type QaPatch, type QaStatus,
} from './qa'

/** server.ts 가 넘기는 것 — 저장소(사진 서명) · 이슈 넘기기(같은 길) */
export interface QaPorts {
  storage?: { signedUrls(paths: string[], seconds: number): Promise<Map<string, string>> } | null
  handoffIssue: (issueId: string, edited: string) => Promise<Response>
}

export type QaAuth = OfficeAuthed & { staffPerms?: unknown }

const NOT_READY_QA = () => json(503, { ok: false, code: 'NOT_READY_QA', error: 'QA 보드 표가 아직 없어요(00387 미적용) — 준비 중' })
const NOT_FOUND = () => json(404, { ok: false, code: 'NOT_FOUND', error: '없는 카드예요' })

export const QA_ACTIONS = new Set(['qa_list', 'qa_get', 'qa_save', 'qa_move', 'qa_delete', 'qa_comment', 'qa_comment_delete', 'qa_handoff'])

/** 카톡 제보함에서 온 카드를 볼 수 있나 — 제보함과 같은 권한(staff dev_inbox · master@aa.aa 는 늘) */
export const qaCanKakao = (auth: QaAuth) => staffCan({ login_id: auth.loginId, staff_perms: auth.staffPerms ?? undefined }, 'dev_inbox')

/** 작업 상태 → 칸 SQL(CASE) — 순수 함수 qa.ts QA_DEV_TO_STATUS 한 곳에서 만든다 */
const DEV_CASE = (devCol: string, cur: string) =>
  `case ${devCol} ${Object.entries(QA_DEV_TO_STATUS).map(([d, s]) => `when '${d}' then '${s}'`).join(' ')} else ${cur} end`

/**
 * 보이는 카드 조건(c = office_qa_cards). v2 = 00369(방 지움·나와의 채팅 칸). $kakao = 카톡 제보함 카드 보기 권한(불리언 자리표 번호).
 *  · 이슈 카드 = 그 이슈가 '아니에요'가 아니고, 글이 지금 보이는 방(지움·나와의 채팅 아님)·보이는 시각(예약 전 아님)
 *  · 작업함 카드 = 자동응답(office) 또는 권한 있을 때 카톡(kakao) · 같은 작업을 이슈가 물고 있으면 숨김(이슈 카드가 그 작업을 따라간다)
 */
function visibleCardSql(v2: boolean, kakaoParam: string): string {
  const room = v2 ? `and r.deleted_at is null and r.private_owner is null and (m.scheduled_at is null or m.scheduled_at <= now())` : ''
  return `c.deleted_at is null
    and (c.source <> 'issue' or exists (select 1 from office.office_chat_issues i
          join office.office_chat_messages m on m.id = i.message_id
          join office.office_chat_rooms r on r.id = m.room_id
          where i.id = c.office_chat_issue_id and i.status <> 'dismissed' ${room}))
    and (c.source <> 'dev_inbox' or ((c.dev_origin = 'office' or ${kakaoParam}::boolean)
          and not exists (select 1 from office.office_chat_issues i2 where i2.dev_inbox_item_id = c.dev_inbox_item_id)))`
}

const CARD_COLS = `c.id, c.title, c.kind, c.status, c.feature, c.sub_feature, c.devices, to_char(c.test_date, 'YYYY-MM-DD') as test_date, c.project, c.steps, c.photos,
  c.requests, c.recheck, c.source, c.office_chat_issue_id, c.dev_inbox_item_id, c.dev_origin, c.dev_status_seen, c.status_by_login, c.status_at,
  c.handed_by_login, c.handed_at, c.created_by, c.created_by_name, c.created_at, c.updated_at`

/** 작업함 표(00289)가 있나 — 없으면 작업 칸 없이(시험·옛 DB). 한 번 보면 프로세스 동안 기억(있다고 본 것만) */
let devTable: boolean | null = null
async function hasDevTable(db: DiQueryable): Promise<boolean> {
  if (devTable) return true
  const r = await q(db, `select to_regclass('office.dev_inbox_items') is not null as ok`)
  devTable = r.rows[0]?.ok === true
  return devTable
}
export function resetQaDevTableCache(): void { devTable = null }

// ── 읽을 때 채우기 ──────────────────────────────────────────────────────────

export async function syncQaBoard(db: DiQueryable, v2: boolean, canKakao: boolean): Promise<void> {
  const room = v2 ? `and r.deleted_at is null and r.private_owner is null and (m.scheduled_at is null or m.scheduled_at <= now())` : ''
  // ① 이슈 → 카드
  await q(db, `insert into office.office_qa_cards (source, office_chat_issue_id, kind, title, feature, status, created_by_name, created_at, updated_at)
      select 'issue', i.id, case when i.category = 'feature' then 'feature' else 'bug' end, left(btrim(i.title), 200),
        left(coalesce(case when jsonb_typeof(i.features) = 'array' then btrim(i.features ->> 0) end, ''), 40), 'todo',
        left(coalesce(m.sender_name, ''), 60), i.created_at, now()
      from office.office_chat_issues i
      join office.office_chat_messages m on m.id = i.message_id
      join office.office_chat_rooms r on r.id = m.room_id
      where i.status <> 'dismissed' ${room} and char_length(btrim(i.title)) between 1 and 200
        and not exists (select 1 from office.office_qa_cards c where c.office_chat_issue_id = i.id)
      order by i.created_at desc limit 200
      on conflict do nothing`)
  if (!(await hasDevTable(db))) return
  // ② 맡겨진 작업 → 카드(이슈가 문 작업 · 이미 카드가 문 작업 제외)
  await q(db, `insert into office.office_qa_cards (source, dev_inbox_item_id, dev_origin, kind, title, status, created_by_name, created_at, updated_at)
      select 'dev_inbox', d.id, case when d.room_id = 'office-chat' then 'office' else 'kakao' end,
        case when d.kind = 'request' then 'feature' else 'bug' end, left(btrim(d.title), 200), 'todo',
        case when d.room_id = 'office-chat' then '자동응답' else '카톡 제보함' end, d.created_at, now()
      from office.dev_inbox_items d
      where d.kind in ('bug', 'request') and d.status in ('submitted', 'in_progress', 'done', 'failed')
        and d.created_at > now() - interval '60 days' and char_length(btrim(d.title)) between 1 and 200
        and ($1::boolean or d.room_id = 'office-chat')
        and coalesce(d.model, '') not in ('office-chat', 'office-qa')
        and not exists (select 1 from office.office_qa_cards c where c.dev_inbox_item_id = d.id)
        and not exists (select 1 from office.office_chat_issues i where i.dev_inbox_item_id = d.id)
      order by d.created_at desc limit 200
      on conflict do nothing`, [canKakao])
  // ③ 이슈 카드 ← 이슈의 작업 id
  await q(db, `update office.office_qa_cards c set dev_inbox_item_id = i.dev_inbox_item_id, updated_at = now()
      from office.office_chat_issues i
      where c.office_chat_issue_id = i.id and c.deleted_at is null and i.dev_inbox_item_id is not null
        and c.dev_inbox_item_id is distinct from i.dev_inbox_item_id`)
  // ④ 작업 상태가 새로 바뀐 카드만 옮긴다
  await q(db, `update office.office_qa_cards c set
        status = x.next, dev_status_seen = x.dev,
        status_by_login = case when x.next <> c.status then 'dev' else c.status_by_login end,
        status_at = case when x.next <> c.status then now() else c.status_at end,
        updated_at = case when x.next <> c.status then now() else c.updated_at end
      from (select c2.id, d.status as dev, ${DEV_CASE('d.status', 'c2.status')} as next
            from office.office_qa_cards c2 join office.dev_inbox_items d on d.id = c2.dev_inbox_item_id
            where c2.deleted_at is null and c2.dev_status_seen is distinct from d.status) x
      where c.id = x.id`)
}

// ── 행 → 화면 꼴 ────────────────────────────────────────────────────────────

const arr = (v: unknown) => (Array.isArray(v) ? v : [])

export function qaCardOf(r: Record<string, unknown>, urls?: Map<string, string>): QaCard {
  const dev = r.dev_status == null ? null : String(r.dev_status)
  const photos = qaPhotos(r.photos).map((p) => ({ ...p, url: urls?.get(p.path) ?? null }))
  const recheck = qaRecheck(r.recheck)
  return {
    id: String(r.id),
    title: String(r.title ?? ''),
    kind: r.kind === 'feature' ? 'feature' : 'bug',
    status: isQaStatus(r.status) ? r.status : 'todo',
    feature: String(r.feature ?? ''),
    sub_feature: String(r.sub_feature ?? ''),
    devices: qaDevices(r.devices),
    test_date: r.test_date == null ? null : String(r.test_date),
    source: r.source === 'issue' || r.source === 'dev_inbox' ? r.source : 'manual',
    dev_status: dev,
    auto: r.status_by_login === 'dev',
    photo_count: arr(r.photos).length,
    comment_count: Number(r.comment_count ?? 0) || 0,
    recheck_result: recheck.result ?? null,
    created_by_name: String(r.created_by_name ?? ''),
    created_at: iso(r.created_at) ?? '',
    updated_at: iso(r.updated_at) ?? '',
    project: qaProject(r.project),
    steps: qaLines(r.steps),
    photos,
    requests: qaLines(r.requests),
    recheck,
    handed_by_login: r.handed_by_login == null ? null : String(r.handed_by_login),
    handed_at: iso(r.handed_at),
    status_by_login: r.status_by_login == null ? null : String(r.status_by_login),
    status_at: iso(r.status_at),
    dev_result: r.dev_result == null ? null : redactSecrets(String(r.dev_result)).text.slice(0, 2000),
    dev_finished_at: iso(r.dev_finished_at),
    can_handoff_state: r.source !== 'dev_inbox' && qaCanRehand(dev),
  }
}

/** 목록 꼴(글 칸 빼고) */
export function qaSummaryOf(r: Record<string, unknown>) {
  const c = qaCardOf(r)
  return {
    id: c.id, title: c.title, kind: c.kind, status: c.status, feature: c.feature, sub_feature: c.sub_feature, devices: c.devices, test_date: c.test_date,
    source: c.source, dev_status: c.dev_status, auto: c.auto, photo_count: c.photo_count, comment_count: c.comment_count, recheck_result: c.recheck_result,
    created_by_name: c.created_by_name, created_at: c.created_at, updated_at: c.updated_at,
  }
}

async function selectCards(db: DiQueryable, v2: boolean, canKakao: boolean, where: string, params: unknown[], tail = ''): Promise<Record<string, unknown>[]> {
  const kakaoParam = `$${params.length + 1}`
  const vis = visibleCardSql(v2, kakaoParam)
  const count = `(select count(*) from office.office_qa_comments k where k.card_id = c.id and k.deleted_at is null)::int as comment_count`
  if (await hasDevTable(db)) {
    const r = await q(db, `select ${CARD_COLS}, ${count}, d.status as dev_status, d.result_note as dev_result, d.finished_at as dev_finished_at
        from office.office_qa_cards c left join office.dev_inbox_items d on d.id = c.dev_inbox_item_id
        where ${vis} ${where} ${tail}`, [...params, canKakao])
    return r.rows
  }
  // 작업함 표가 없으면 작업함 카드도 없다(이슈 카드 = 작업 칸 비움)
  const r = await q(db, `select ${CARD_COLS}, ${count}, null::text as dev_status, null::text as dev_result, null::timestamptz as dev_finished_at
      from office.office_qa_cards c where ${vis} ${where} ${tail}`, [...params, canKakao])
  return r.rows
}

async function loadCard(db: DiQueryable, v2: boolean, canKakao: boolean, id: string): Promise<Record<string, unknown> | null> {
  return (await selectCards(db, v2, canKakao, 'and c.id = $1', [id], 'limit 1'))[0] ?? null
}

async function signPhotos(ports: QaPorts, row: Record<string, unknown>): Promise<Map<string, string>> {
  const paths = qaPhotos(row.photos).map((p) => p.path)
  if (!paths.length || !ports.storage) return new Map()
  try { return await ports.storage.signedUrls(paths, 3600) } catch { return new Map() }
}

async function commentsOf(db: DiQueryable, cardId: string, me: string): Promise<QaComment[]> {
  const r = await q(db, `select id, author_id, author_name, body, created_at from office.office_qa_comments where card_id = $1 and deleted_at is null order by created_at asc limit 200`, [cardId])
  return r.rows.map((x) => ({ id: String(x.id), author_id: String(x.author_id), author_name: String(x.author_name ?? ''), body: String(x.body ?? ''), created_at: iso(x.created_at) ?? '', mine: String(x.author_id) === me }))
}

async function originOf(db: DiQueryable, row: Record<string, unknown>): Promise<QaOrigin | null> {
  if (row.source === 'issue' && row.office_chat_issue_id) {
    const r = await q(db, `select i.explanation, m.body, m.sender_name, m.sender_login, m.created_at, rm.name as room_name
        from office.office_chat_issues i join office.office_chat_messages m on m.id = i.message_id join office.office_chat_rooms rm on rm.id = m.room_id
        where i.id = $1`, [String(row.office_chat_issue_id)])
    const x = r.rows[0]
    if (!x) return null
    return {
      kind: 'issue',
      who: String(x.sender_name || x.sender_login || ''),
      at: iso(x.created_at),
      place: String(x.room_name ?? ''),
      // 채팅 글 그대로 — 비번 꼴은 가린다(계정 공유가 버그 글에 섞여도 보드엔 안 남게)
      text: clip(redactSecrets(String(x.body ?? '')).text, 2000),
      explanation: clip(String(x.explanation ?? ''), 1000),
    }
  }
  if (row.source === 'dev_inbox' && row.dev_inbox_item_id && (await hasDevTable(db))) {
    const r = await q(db, `select summary, room_name, created_at from office.dev_inbox_items where id = $1`, [String(row.dev_inbox_item_id)])
    const x = r.rows[0]
    if (!x) return null
    return { kind: 'dev_inbox', who: row.dev_origin === 'office' ? '사내 채팅 자동응답' : '카톡 제보함', at: iso(x.created_at), place: String(x.room_name ?? ''),
      text: clip(redactSecrets(String(x.summary ?? '')).text, 2000), explanation: '' }
  }
  return null
}

// ── 고치기 ──────────────────────────────────────────────────────────────────

const JSON_COLS = new Set(['devices', 'project', 'steps', 'photos', 'requests', 'recheck'])
const PATCH_COLS = ['title', 'kind', 'status', 'feature', 'sub_feature', 'devices', 'test_date', 'project', 'steps', 'photos', 'requests', 'recheck'] as const

/** patch → 칸·식·값(칸 이름은 위 목록에서만 — 화면이 보낸 키를 SQL 에 넣지 않는다). start = 첫 자리표 번호 */
function patchSql(patch: QaPatch, start: number): { cols: string[]; exprs: string[]; values: unknown[] } {
  const cols: string[] = []
  const exprs: string[] = []
  const values: unknown[] = []
  for (const col of PATCH_COLS) {
    if (!(col in patch)) continue
    const v = patch[col]
    values.push(JSON_COLS.has(col) ? JSON.stringify(v) : v ?? null)
    const p = `$${start + values.length - 1}`
    cols.push(col)
    exprs.push(JSON_COLS.has(col) ? `${p}::jsonb` : col === 'test_date' ? `${p}::date` : p)
  }
  return { cols, exprs, values }
}

async function actSave(db: DiQueryable, v2: boolean, canKakao: boolean, auth: QaAuth, body: Record<string, unknown>, ports: QaPorts): Promise<Response> {
  const { patch, bad } = qaCleanPatch(body.patch)
  if (bad) return json(400, { ok: false, code: 'BAD', error: bad })
  const id = body.id == null || body.id === '' ? null : uuidOf(body.id)
  if (body.id != null && body.id !== '' && !id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 틀렸어요' })
  if (!id) {
    // 새 카드 — 제목 필수 · 직접 등록 · 고른 칸(없으면 수정 요청)
    if (!patch.title) return json(400, { ok: false, code: 'BAD', error: '제목을 적어 주세요' })
    const status: QaStatus = patch.status ?? 'todo'
    const { cols, exprs, values } = patchSql({ ...patch, status }, 5)
    const r = await q(db, `insert into office.office_qa_cards (source, created_by, created_by_login, created_by_name, status_by_login, status_at, ${cols.join(', ')})
        values ('manual', $1, $2, $3, $4, now(), ${exprs.join(', ')}) returning id`,
    [auth.accountId, auth.loginId, clip(auth.name, 60), auth.loginId, ...values])
    const newId = String(r.rows[0].id)
    const row = await loadCard(db, v2, canKakao, newId)
    return json(200, { ok: true, card: row ? qaCardOf(row, await signPhotos(ports, row)) : null })
  }
  const cur = await loadCard(db, v2, canKakao, id)
  if (!cur) return NOT_FOUND()
  const curStatus: QaStatus = isQaStatus(cur.status) ? cur.status : 'todo'
  // 재확인 결과 = 작업 완료 카드에 미해결·부분 해결이면 재수정 요청으로(qa.ts qaStatusAfterRecheck)
  if (patch.recheck && !patch.status) {
    const next = qaStatusAfterRecheck(curStatus, qaRecheck(cur.recheck).result ?? null, patch.recheck.result ?? null)
    if (next !== curStatus) patch.status = next
  }
  const moved = patch.status !== undefined && patch.status !== curStatus
  const { cols, exprs, values } = patchSql(patch, moved ? 3 : 2)
  if (!cols.length) return json(200, { ok: true, card: qaCardOf(cur, await signPhotos(ports, cur)) })
  const sets = cols.map((c, i) => `${c} = ${exprs[i]}`)
  if (moved) sets.push('status_by_login = $2', 'status_at = now()')
  await q(db, `update office.office_qa_cards set ${sets.join(', ')}, updated_at = now() where id = $1 and deleted_at is null`, moved ? [id, auth.loginId, ...values] : [id, ...values])
  const row = await loadCard(db, v2, canKakao, id)
  return json(200, { ok: true, card: row ? qaCardOf(row, await signPhotos(ports, row)) : null })
}

// ── 작업 맡기기 ─────────────────────────────────────────────────────────────

const QA_ROOM_NAME = '프리티풀 사내 QA 보드'

async function actHandoff(db: DiDb, v2: boolean, canKakao: boolean, auth: QaAuth, body: Record<string, unknown>, ports: QaPorts): Promise<Response> {
  if (!canHandOff(auth.loginId)) return json(403, { ok: false, code: 'FORBIDDEN', error: '작업 맡기기는 사장 계정만 할 수 있어요' })
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const edited = typeof body.edited === 'string' ? noNul(body.edited).replace(/\r\n/g, '\n').trim().slice(0, QA_LIMITS.edited) : ''
  const row = await loadCard(db, v2, canKakao, id)
  if (!row) return NOT_FOUND()
  const card = qaCardOf(row)
  if (card.source === 'dev_inbox') return json(409, { ok: false, code: 'SOURCE', error: '작업함에서 온 카드예요 — 다시 맡기기는 작업함에서 해 주세요' })
  if (card.source === 'issue') {
    // 사내 채팅 이슈 = 그 이슈의 넘기기 그대로(같은 검사 · 같은 작업 꼴) → 뒤에 카드가 그 작업을 따라 붙는다
    const res = await ports.handoffIssue(String(row.office_chat_issue_id), edited)
    if (res.status !== 200) return res
    await syncQaBoard(db, v2, canKakao)
    await q(db, `update office.office_qa_cards set handed_by = $2, handed_by_login = $3, handed_at = now() where id = $1`, [id, auth.accountId, auth.loginId])
    const after = await loadCard(db, v2, canKakao, id)
    return json(200, { ok: true, card: after ? qaCardOf(after, await signPhotos(ports, after)) : null })
  }
  if (!qaCanRehand(card.dev_status)) return json(409, { ok: false, code: 'STATE', error: '이미 작업으로 넘겼어요', status: card.dev_status })
  if (!(await hasDevTable(db))) return json(503, { ok: false, code: 'NO_DEV_INBOX', error: '작업함 표(00289)가 없어 작업을 넘길 수 없어요' })
  const kind = card.kind === 'feature' ? 'request' : 'bug'
  const text = redactSecrets(qaCardText(card)).text
  const summary = clip(text.split('\n').slice(1).join('\n').trim() || card.title, 1000)
  const evidence: DevInboxEvidence[] = [{
    room_id: 'office-chat', room_name: QA_ROOM_NAME, log_id: String(Date.now()), sender: auth.name || auth.loginId, is_self: false,
    sent_at: new Date().toISOString(), text: clip(text, 1500),
  }]
  const head = [
    `목표: ${card.title}`,
    '',
    '배경: 사내 QA 보드 카드 — 테스트한 사람이 적은 내용(아래 근거)을 읽고 프리티풀 저장소에서 원인을 찾아 고친다. 사진은 QA 보드에만 있다(여기엔 번호만).',
    '',
    '할 일: 재현 → 고침 → 검증.',
  ].join('\n')
  const aiPrompt = finalizePrompt(head, { kind, title: card.title, summary }, evidence)
  const editedPrompt = edited ? finalizePrompt(`${edited}\n\n(참고 — QA 카드 원래 내용: ${clip(summary, 600)})`, { kind, title: card.title, summary }, evidence) : null
  const finalPrompt = editedPrompt ?? aiPrompt
  const devId = await withTx(db, async (c) => {
    // 같은 카드를 두 번 눌러도 한 번만 — 카드 행을 잠그고 다시 본다
    const lock = await q(c, `select c.dev_inbox_item_id, d.status from office.office_qa_cards c left join office.dev_inbox_items d on d.id = c.dev_inbox_item_id
        where c.id = $1 and c.deleted_at is null for update of c`, [id])
    if (!lock.rows[0]) return null
    if (!qaCanRehand(lock.rows[0].status == null ? null : String(lock.rows[0].status))) return 'busy'
    const ins = await q(c, `insert into office.dev_inbox_items (kind, title, summary, evidence, relevance, prompt, edited_prompt, warnings, needs_clarification, status,
          room_id, room_name, model, dedupe_key, seen_at, submitted_by, submitted_by_login, submitted_at, updated_at)
        values ($1, $2, $3, $4::jsonb, $5::jsonb, $6, $7, $8::jsonb, false, 'submitted', 'office-chat', $9, 'office-qa', $10, now(), $11, $12, now(), now())
        returning id`,
    [kind, clip(card.title, 120), summary, JSON.stringify(evidence), JSON.stringify({ relevant: true, reason: '사내 QA 보드에서 사장이 맡김' }), aiPrompt, editedPrompt,
      JSON.stringify(promptWarnings(finalPrompt)), QA_ROOM_NAME, `qa:${id}:${Date.now()}`, auth.accountId, auth.loginId])
    const dev = String(ins.rows[0].id)
    await q(c, `update office.office_qa_cards set dev_inbox_item_id = $2, dev_status_seen = 'submitted', status = 'doing', status_by_login = 'dev', status_at = now(),
        handed_by = $3, handed_by_login = $4, handed_at = now(), updated_at = now() where id = $1`, [id, dev, auth.accountId, auth.loginId])
    return dev
  })
  if (devId === null) return NOT_FOUND()
  if (devId === 'busy') return json(409, { ok: false, code: 'STATE', error: '이미 작업으로 넘겼어요' })
  const after = await loadCard(db, v2, canKakao, id)
  return json(200, { ok: true, dev_inbox_item_id: devId, card: after ? qaCardOf(after, await signPhotos(ports, after)) : null })
}

// ── 들머리 ──────────────────────────────────────────────────────────────────

/** qa_* 가 아니면 null(다음 처리기로) */
export async function handleQaAction(action: string, db: DiDb, auth: QaAuth, body: Record<string, unknown>, ports: QaPorts): Promise<Response | null> {
  if (!QA_ACTIONS.has(action)) return null
  try {
    const { v2 } = await officeSchema(db)
    const canKakao = qaCanKakao(auth)
    switch (action) {
      case 'qa_list': {
        await syncQaBoard(db, v2, canKakao)
        const rows = await selectCards(db, v2, canKakao, '', [], 'order by c.updated_at desc limit 400')
        return json(200, { ok: true, cards: rows.map(qaSummaryOf), can_handoff: canHandOff(auth.loginId), can_kakao: canKakao })
      }
      case 'qa_get': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        await syncQaBoard(db, v2, canKakao)
        const row = await loadCard(db, v2, canKakao, id)
        if (!row) return NOT_FOUND()
        const [urls, comments, origin] = await Promise.all([signPhotos(ports, row), commentsOf(db, id, auth.accountId), originOf(db, row)])
        return json(200, { ok: true, card: qaCardOf(row, urls), comments, origin, can_handoff: canHandOff(auth.loginId) })
      }
      case 'qa_save': return await actSave(db, v2, canKakao, auth, body, ports)
      case 'qa_move': {
        const id = uuidOf(body.id)
        if (!id || !isQaStatus(body.status)) return json(400, { ok: false, code: 'BAD', error: 'id·status 가 필요해요' })
        const cur = await loadCard(db, v2, canKakao, id)
        if (!cur) return NOT_FOUND()
        if (cur.status !== body.status) {
          await q(db, `update office.office_qa_cards set status = $2, status_by_login = $3, status_at = now(), updated_at = now() where id = $1 and deleted_at is null`,
            [id, body.status, auth.loginId])
        }
        const row = await loadCard(db, v2, canKakao, id)
        return json(200, { ok: true, card: row ? qaSummaryOf(row) : null })
      }
      case 'qa_delete': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        if (!(await loadCard(db, v2, canKakao, id))) return NOT_FOUND()
        await q(db, `update office.office_qa_cards set deleted_at = now(), updated_at = now() where id = $1 and deleted_at is null`, [id])
        return json(200, { ok: true })
      }
      case 'qa_comment': {
        const id = uuidOf(body.card_id)
        const text = noNul(String(body.body ?? '')).replace(/\r\n/g, '\n').trim().slice(0, QA_LIMITS.comment)
        if (!id || !text) return json(400, { ok: false, code: 'BAD', error: '댓글을 적어 주세요' })
        if (!(await loadCard(db, v2, canKakao, id))) return NOT_FOUND()
        await q(db, `insert into office.office_qa_comments (card_id, author_id, author_login, author_name, body) values ($1, $2, $3, $4, $5)`,
          [id, auth.accountId, auth.loginId, clip(auth.name, 60), text])
        await q(db, `update office.office_qa_cards set updated_at = now() where id = $1`, [id])
        return json(200, { ok: true, comments: await commentsOf(db, id, auth.accountId) })
      }
      case 'qa_comment_delete': {
        const id = uuidOf(body.id)
        if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
        const r = await q(db, `select k.card_id, k.author_id from office.office_qa_comments k where k.id = $1 and k.deleted_at is null`, [id])
        const x = r.rows[0]
        if (!x || !(await loadCard(db, v2, canKakao, String(x.card_id)))) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 댓글이에요' })
        // 내 댓글만(사장은 모두)
        if (String(x.author_id) !== auth.accountId && !canHandOff(auth.loginId)) return json(403, { ok: false, code: 'FORBIDDEN', error: '내 댓글만 지울 수 있어요' })
        await q(db, `update office.office_qa_comments set deleted_at = now() where id = $1`, [id])
        return json(200, { ok: true, comments: await commentsOf(db, String(x.card_id), auth.accountId) })
      }
      case 'qa_handoff': return await actHandoff(db, v2, canKakao, auth, body, ports)
    }
    return null
  } catch (e) {
    // 표 없음(00387 미적용) = 보드만 '준비 중' — 채팅 전체를 '준비 중'으로 만들지 않는다
    if (isTableMissing(e)) return NOT_READY_QA()
    if (pgCode(e) === '23514') return json(400, { ok: false, code: 'BAD', error: '값이 너무 길거나 틀렸어요' })
    throw e
  }
}
