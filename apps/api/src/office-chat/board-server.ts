/**
 * 프리티풀 사내 채팅 서랍 '노션' 탭 = 회사 판(261208 사장 "채팅방 내용을 분석해서 어떤 사람이 해야 하는 일들을 todo 리스트로 · 요청 진행중 완료 · 이사별").
 * 원라인 QA 보드(qa-server) 자리를 대신한다. 표 = office.office_board_todos · office.office_board_briefs(0003).
 *
 *  · board_get{room_id}                    — 회사 현황·타임라인·이사진 히스토리 + 할 일 전부 + 이사 명단 + 아직 안 읽은 글 수(pending)
 *  · todo_save{id?, room_id, title, detail?, exec_role?, status?} — 할 일 넣기(id 없음)·고치기(id)
 *  · todo_set{id, status}                  — 요청 → 진행중 → 완료(빠른 바꾸기)
 *  · todo_delete{id}                       — 숨김(deleted_at)
 *  · board_analyze{room_id}                — AI(Gemini)가 마지막으로 읽은 뒤의 글을 읽어 새 할 일·상태 바뀜·타임라인을 더한다. 한 번에 최대 400글 — 남으면 more:true
 *
 * 공용 방만(나와의 채팅·1:1 은 AI 가 읽지 않는다 — roomSharedSql). 사내 채팅 권한이 있는 계정이면 누구나.
 * 로그에 이름·글 내용을 찍지 않는다. AI 에 보내기 전에 비밀번호·키 같은 것은 가린다(redactSecrets).
 */
import { q, iso, type DiDb, type DiQueryable } from './shims/db'
import { json, uuidOf, noNul, roomSharedSql, type OfficeAuthed } from './lib/server-util'
import { callGemini, readGeminiEnv, type GeminiEnv } from './lib/ai/gemini'
import { redactSecrets } from './lib/rules'

export const BOARD_ACTIONS = new Set(['board_get', 'todo_save', 'todo_set', 'todo_delete', 'board_analyze'])

export const EXEC_ROLES = ['CEO', 'COO', 'CSO', 'CTO', 'CMO', 'CPO', 'CFO', '본부장'] as const
const STATUSES = ['requested', 'in_progress', 'done', 'dropped'] as const
type Status = (typeof STATUSES)[number]

const ANALYZE_MAX_MSGS = 400
const ANALYZE_MAX_CHARS = 45_000
const LOCK_MS = 120_000

const str = (v: unknown, max: number) => (typeof v === 'string' ? noNul(v).trim().slice(0, max) : '')
const roleOf = (v: unknown): string | null => {
  const t = str(v, 20)
  if (!t) return null
  const up = t.toUpperCase()
  return (EXEC_ROLES as readonly string[]).includes(up) ? up : t === '본부장' ? '본부장' : t
}
const statusOf = (v: unknown): Status | null => ((STATUSES as readonly string[]).includes(String(v)) ? (String(v) as Status) : null)
const dateOf = (v: unknown): string | null => (typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v.trim()) ? v.trim() : null)

function todoOf(x: Record<string, unknown>) {
  return {
    id: String(x.id),
    exec_role: x.exec_role == null ? null : String(x.exec_role),
    assignee: String(x.assignee ?? ''),
    title: String(x.title ?? ''),
    detail: String(x.detail ?? ''),
    status: String(x.status ?? 'requested'),
    area: x.area == null ? null : String(x.area),
    requested_by: x.requested_by == null ? null : String(x.requested_by),
    first_date: x.first_date == null ? null : String(x.first_date).slice(0, 10),
    last_date: x.last_date == null ? null : String(x.last_date).slice(0, 10),
    evidence: Array.isArray(x.evidence) ? x.evidence : [],
    source: String(x.source ?? 'ai'),
    created_at: iso(x.created_at),
    updated_at: iso(x.updated_at),
    done_at: x.done_at == null ? null : iso(x.done_at),
  }
}

const TODO_COLS = `id, exec_role, assignee, title, detail, status, area, requested_by, first_date::text as first_date, last_date::text as last_date, evidence, source, created_at, updated_at, done_at`

async function sharedRoom(db: DiQueryable, roomId: string | null): Promise<boolean> {
  if (!roomId) return false
  const r = await q(db, `select 1 from office.office_chat_rooms r where r.id = $1 and r.deleted_at is null and ${roomSharedSql('r')}`, [roomId])
  return !!r.rows[0]
}

async function roster(db: DiQueryable): Promise<Array<{ id: string; name: string; exec_role: string | null }>> {
  const r = await q(db, `select id, nickname, login_id, exec_role from office.office_members where is_active = true and deleted_at is null order by created_at asc`)
  return r.rows.map((x) => ({ id: String(x.id), name: String(x.nickname ?? '').trim() || String(x.login_id ?? ''), exec_role: x.exec_role == null ? null : String(x.exec_role) }))
}

export async function handleBoardAction(action: string, db: DiDb, auth: OfficeAuthed, body: Record<string, unknown>, gemini?: GeminiEnv): Promise<Response> {
  switch (action) {
    case 'board_get': return boardGet(db, body)
    case 'todo_save': return todoSave(db, auth, body)
    case 'todo_set': return todoSet(db, body)
    case 'todo_delete': return todoDelete(db, body)
    case 'board_analyze': return boardAnalyze(db, body, gemini)
  }
  return json(400, { ok: false, code: 'BAD_ACTION', error: '모르는 action' })
}

async function boardGet(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const roomId = uuidOf(body.room_id)
  if (!(await sharedRoom(db, roomId))) return json(404, { ok: false, code: 'NOT_FOUND', error: '이 방에서는 판을 쓸 수 없어요' })
  const [b, t, members] = await Promise.all([
    q(db, `select overview, timeline, people, analyzed_until, analyzed_at, analyzing_since, model from office.office_board_briefs where room_id = $1`, [roomId]),
    q(db, `select ${TODO_COLS} from office.office_board_todos where room_id = $1 and deleted_at is null order by coalesce(last_date, created_at::date) desc, created_at desc limit 3000`, [roomId]),
    roster(db),
  ])
  const brief = b.rows[0] ?? null
  const since = brief?.analyzed_until ?? null
  const p = await q(db, `select count(*)::int as n from office.office_chat_messages where room_id = $1 and deleted_at is null and created_at <= now()
      and ($2::timestamptz is null or created_at > $2::timestamptz)`, [roomId, since])
  const analyzing = !!brief?.analyzing_since && Date.now() - new Date(String(brief.analyzing_since)).getTime() < LOCK_MS
  return json(200, {
    ok: true,
    roles: EXEC_ROLES,
    brief: brief ? {
      overview: brief.overview ?? {},
      timeline: Array.isArray(brief.timeline) ? brief.timeline : [],
      people: Array.isArray(brief.people) ? brief.people : [],
      analyzed_until: brief.analyzed_until == null ? null : iso(brief.analyzed_until),
      analyzed_at: brief.analyzed_at == null ? null : iso(brief.analyzed_at),
    } : null,
    todos: t.rows.map(todoOf),
    members,
    pending: Number(p.rows[0]?.n ?? 0),
    analyzing,
  })
}

async function todoSave(db: DiQueryable, auth: OfficeAuthed, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  const title = str(body.title, 200)
  const detail = str(body.detail, 2000)
  const role = roleOf(body.exec_role)
  const status = statusOf(body.status) ?? 'requested'
  if (!title) return json(400, { ok: false, code: 'BAD', error: '할 일을 적어 주세요' })
  const members = await roster(db)
  const owner = role ? members.find((m) => m.exec_role === role) : null
  if (id) {
    const r = await q(db, `update office.office_board_todos t set title = $2, detail = $3, exec_role = $4, assignee = coalesce($5, t.assignee), assignee_id = coalesce($6::uuid, t.assignee_id),
        status = $7, done_at = case when $7 = 'done' then coalesce(t.done_at, now()) else null end, last_date = (now() at time zone 'Asia/Seoul')::date, updated_at = now()
      where t.id = $1 and t.deleted_at is null
        and exists (select 1 from office.office_chat_rooms r where r.id = t.room_id and r.deleted_at is null and ${roomSharedSql('r')})
      returning ${TODO_COLS}`, [id, title, detail, role, owner?.name ?? null, owner?.id ?? null, status])
    if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 할 일이에요' })
    return json(200, { ok: true, todo: todoOf(r.rows[0]) })
  }
  const roomId = uuidOf(body.room_id)
  if (!(await sharedRoom(db, roomId))) return json(404, { ok: false, code: 'NOT_FOUND', error: '이 방에서는 판을 쓸 수 없어요' })
  const r = await q(db, `insert into office.office_board_todos (room_id, exec_role, assignee, assignee_id, title, detail, status, requested_by, first_date, last_date, source, created_by, done_at)
      values ($1, $2, $3, $4::uuid, $5, $6, $7, $8, (now() at time zone 'Asia/Seoul')::date, (now() at time zone 'Asia/Seoul')::date, 'user', $9::uuid, case when $7 = 'done' then now() end)
      returning ${TODO_COLS}`, [roomId, role, owner?.name ?? '', owner?.id ?? null, title, detail, status, auth.name || null, auth.accountId])
  return json(200, { ok: true, todo: todoOf(r.rows[0]) })
}

async function todoSet(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  const status = statusOf(body.status)
  if (!id || !status) return json(400, { ok: false, code: 'BAD', error: 'id·status 가 필요해요' })
  const r = await q(db, `update office.office_board_todos t set status = $2, done_at = case when $2 = 'done' then coalesce(t.done_at, now()) else null end,
      last_date = (now() at time zone 'Asia/Seoul')::date, updated_at = now()
    where t.id = $1 and t.deleted_at is null
      and exists (select 1 from office.office_chat_rooms r where r.id = t.room_id and r.deleted_at is null and ${roomSharedSql('r')})
    returning ${TODO_COLS}`, [id, status])
  if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 할 일이에요' })
  return json(200, { ok: true, todo: todoOf(r.rows[0]) })
}

async function todoDelete(db: DiQueryable, body: Record<string, unknown>): Promise<Response> {
  const id = uuidOf(body.id)
  if (!id) return json(400, { ok: false, code: 'BAD_ID', error: 'id 가 필요해요' })
  const r = await q(db, `update office.office_board_todos t set deleted_at = now(), updated_at = now() where t.id = $1 and t.deleted_at is null
      and exists (select 1 from office.office_chat_rooms r where r.id = t.room_id and r.deleted_at is null and ${roomSharedSql('r')}) returning id`, [id])
  if (!r.rows[0]) return json(404, { ok: false, code: 'NOT_FOUND', error: '없는 할 일이에요' })
  return json(200, { ok: true })
}

// ── AI 이어 읽기 ──────────────────────────────────────────────────────────────

const SYSTEM = `너는 프리티풀(웨딩·행사 사회자 매칭 플랫폼) 임원 단톡방을 읽고 회사 판을 관리하는 비서다.
새로 올라온 대화만 읽고 아래 JSON 하나만 답한다(설명 금지).
{"new_todos":[{"exec_role":"CEO|COO|CTO|CMO|CPO|CFO|본부장|null","assignee":"담당자 이름","title":"40자 이내 동사형","detail":"무엇을·왜 1~2문장","status":"requested|in_progress|done","requested_by":"요청한 사람 또는 null","date":"YYYY-MM-DD","quote":"근거 원문 60자 이내"}],
 "updates":[{"id":"기존 할 일 id","status":"in_progress|done|dropped","date":"YYYY-MM-DD","quote":"근거 원문 60자 이내"}],
 "events":[{"date":"YYYY-MM-DD","title":"30자 이내","detail":"1문장","kind":"milestone|launch|decision|contract|partnership|hire|leave|issue|meeting|metric|finance|marketing|product","people":["이름"]}],
 "status_note":"회사 현황에 더할 새 사실 1~2문장(없으면 빈 문자열)"}
규칙:
- 누가 누구에게 일을 맡기거나(해 주세요·부탁·확인 바랍니다·~까지), 스스로 하겠다고 한 일만 할 일로 뽑는다. 잡담·인사·단순 공유는 뺀다.
- 이미 있는 할 일(아래 목록)과 같은 일이면 new_todos 에 넣지 말고, 진행/완료 증거가 있으면 updates 로 상태만 바꾼다.
- 담당 이사 직함은 명단을 따른다. 명단에 없는 사람이면 exec_role 은 null.
- 고객 전화번호·계좌·주민번호·비밀번호는 절대 적지 않는다. 사실만, 추측 금지.`

async function boardAnalyze(db: DiQueryable, body: Record<string, unknown>, gemini?: GeminiEnv): Promise<Response> {
  const roomId = uuidOf(body.room_id)
  if (!(await sharedRoom(db, roomId))) return json(404, { ok: false, code: 'NOT_FOUND', error: '이 방에서는 판을 쓸 수 없어요' })
  // 자리 잡기(동시에 두 번 돌지 않게) — 2분 넘은 자리는 풀린 것으로 본다
  await q(db, `insert into office.office_board_briefs (room_id) values ($1) on conflict (room_id) do nothing`, [roomId])
  const lock = await q(db, `update office.office_board_briefs set analyzing_since = now()
      where room_id = $1 and (analyzing_since is null or analyzing_since < now() - interval '2 minutes') returning analyzed_until, timeline, people`, [roomId])
  if (!lock.rows[0]) return json(409, { ok: false, code: 'BUSY', error: '지금 정리하는 중이에요' })
  const release = () => q(db, `update office.office_board_briefs set analyzing_since = null where room_id = $1`, [roomId]).catch(() => null)
  try {
    const since = lock.rows[0].analyzed_until ?? null
    const m = await q(db, `select created_at, sender_name, body from office.office_chat_messages
        where room_id = $1 and deleted_at is null and created_at <= now() and ($2::timestamptz is null or created_at > $2::timestamptz)
        order by created_at asc limit ${ANALYZE_MAX_MSGS + 1}`, [roomId, since])
    if (!m.rows.length) { await release(); return json(200, { ok: true, added: 0, updated: 0, events: 0, more: false }) }
    // 글자 수 한도 안에서 자른다(시각 순 — 자른 곳까지가 '읽은 곳')
    const lines: string[] = []
    let chars = 0
    let lastAt: unknown = null
    let used = 0
    for (const x of m.rows.slice(0, ANALYZE_MAX_MSGS)) {
      const at = new Date(String(x.created_at))
      const kst = new Date(at.getTime() + 9 * 3600_000).toISOString().slice(0, 16).replace('T', ' ')
      const text = redactSecrets(String(x.body ?? '')).text.replace(/\s+/g, ' ').slice(0, 1200)
      const line = `[${kst}] ${String(x.sender_name ?? '')}: ${text}`
      if (used > 0 && chars + line.length > ANALYZE_MAX_CHARS) break
      lines.push(line); chars += line.length; lastAt = x.created_at; used += 1
    }
    const more = used < m.rows.length
    const members = await roster(db)
    const people = Array.isArray(lock.rows[0].people) ? (lock.rows[0].people as Array<Record<string, unknown>>) : []
    const names = new Map<string, string | null>()
    for (const x of members) names.set(x.name, x.exec_role)
    for (const x of people) if (typeof x.person === 'string' && !names.has(x.person)) names.set(x.person, typeof x.exec_role === 'string' ? x.exec_role : null)
    const open = await q(db, `select id, exec_role, assignee, title, status from office.office_board_todos where room_id = $1 and deleted_at is null and status in ('requested', 'in_progress')
        order by coalesce(last_date, created_at::date) desc limit 150`, [roomId])
    const user = [
      `[명단] ${[...names].map(([n, r]) => `${n}=${r ?? '직함 없음'}`).join(' · ')}`,
      `[열린 할 일] ${open.rows.length ? open.rows.map((x) => `{id:${x.id}, ${x.exec_role ?? '-'} ${x.assignee}, ${x.status}, "${String(x.title)}"}`).join('\n') : '없음'}`,
      `[새 대화 ${used}개]`,
      lines.join('\n'),
    ].join('\n\n')
    const res = await callGemini({ system: SYSTEM, user, env: gemini ?? readGeminiEnv(), maxOutputTokens: 8192, temperature: 0.2 })
    if (!res.ok) { await release(); return json(502, { ok: false, code: 'AI', error: res.code === 'credits' ? '푸리링 크레딧이 떨어졌어요' : '푸리링이 답하지 않았어요 — 잠시 뒤 다시' }) }
    let out: Record<string, unknown> = {}
    try { out = JSON.parse(res.text.replace(/^```(?:json)?\s*|\s*```$/g, '')) } catch { await release(); return json(502, { ok: false, code: 'AI_JSON', error: '푸리링 답을 읽지 못했어요 — 다시 해 주세요' }) }

    const openIds = new Set(open.rows.map((x) => String(x.id)))
    const openTitles = new Set(open.rows.map((x) => `${x.exec_role ?? ''}|${String(x.title).replace(/\s+/g, '')}`))
    let added = 0
    for (const t of (Array.isArray(out.new_todos) ? out.new_todos : []).slice(0, 60) as Array<Record<string, unknown>>) {
      const title = str(t.title, 200)
      if (!title) continue
      const role = roleOf(t.exec_role === 'null' ? null : t.exec_role)
      const key = `${role ?? ''}|${title.replace(/\s+/g, '')}`
      if (openTitles.has(key)) continue
      openTitles.add(key)
      const status = statusOf(t.status) ?? 'requested'
      const assignee = str(t.assignee, 40)
      const owner = members.find((x) => x.name === assignee) ?? (role ? members.find((x) => x.exec_role === role) : undefined)
      const date = dateOf(t.date)
      const quote = str(t.quote, 120)
      await q(db, `insert into office.office_board_todos (room_id, exec_role, assignee, assignee_id, title, detail, status, requested_by, first_date, last_date, evidence, source, done_at)
          values ($1, $2, $3, $4::uuid, $5, $6, $7, $8, $9::date, $9::date, $10::jsonb, 'ai', case when $7 = 'done' then now() end)`,
        [roomId, role, assignee || owner?.name || '', owner?.id ?? null, title, str(t.detail, 2000), status, str(t.requested_by, 40) || null, date, JSON.stringify(quote ? [{ date, quote }] : [])])
      added += 1
    }
    let updated = 0
    for (const u of (Array.isArray(out.updates) ? out.updates : []).slice(0, 100) as Array<Record<string, unknown>>) {
      const id = uuidOf(u.id)
      const status = statusOf(u.status)
      if (!id || !status || !openIds.has(id)) continue
      const quote = str(u.quote, 120)
      const date = dateOf(u.date)
      const r = await q(db, `update office.office_board_todos set status = $2, done_at = case when $2 = 'done' then coalesce(done_at, now()) else done_at end,
          last_date = coalesce($3::date, last_date), evidence = case when $4 = '' then evidence else evidence || jsonb_build_array(jsonb_build_object('date', $3::text, 'quote', $4::text)) end, updated_at = now()
        where id = $1 and room_id = $5 and deleted_at is null`, [id, status, date, quote, roomId])
      updated += r.rowCount ?? 0
    }
    const events = (Array.isArray(out.events) ? out.events : []).slice(0, 40) as Array<Record<string, unknown>>
    const newEvents = events.map((e) => ({ date: dateOf(e.date), title: str(e.title, 60), detail: str(e.detail, 300), kind: str(e.kind, 20) || 'milestone', people: Array.isArray(e.people) ? e.people.map((p) => str(p, 20)).filter(Boolean).slice(0, 6) : [] }))
      .filter((e) => e.date && e.title)
    const note = str(out.status_note, 400)
    await q(db, `update office.office_board_briefs set
        timeline = (select coalesce(jsonb_agg(x order by x->>'date'), '[]'::jsonb) from (select x from jsonb_array_elements(timeline || $2::jsonb) x order by x->>'date' desc limit 600) s),
        overview = case when $3 = '' then overview else jsonb_set(overview, '{notes}', coalesce(overview->'notes', '[]'::jsonb) || jsonb_build_array(jsonb_build_object('at', now()::text, 'text', $3::text))) end,
        analyzed_until = $4::timestamptz, analyzed_at = now(), analyzing_since = null, model = $5, updated_at = now()
      where room_id = $1`, [roomId, JSON.stringify(newEvents), note, lastAt, res.model])
    return json(200, { ok: true, added, updated, events: newEvents.length, read: used, more })
  } catch (e) {
    await release()
    throw e
  }
}
