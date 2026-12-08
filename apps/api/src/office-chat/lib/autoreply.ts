/**
 * 사내 채팅 **자동응답(김정훈 말투 · 00372)** — 2026-11-16 사장 지시:
 *   "말투를 학습해서 내가 자동응답을 하는 시스템을 만들어줘 채팅에 · master@aa.aa 에서 채팅방에서 내가 키고 켤 수 있게 ·
 *    버그면 원라인 어떤 부분이냐 분석해서 어떻게 발생했냐고 물어보고 자동으로 클로드가 처리할 수 있도록 ·
 *    추가개발은 일단 대답만 하고 어떤 식으로 하면 좋을지 물어봐서 master@aa.aa 투두리스트에 넣어줘"
 *
 * 흐름(보냄 → 응답 뒤 after()):
 *   ① 켜진 방(office_chat_rooms.auto_reply — 사장만 켬)에 사장 아닌 사람이 글을 보내면 scheduleAutoReply.
 *   ② 잠깐 기다림(AUTOREPLY_DELAY_MS — 이어 보내는 글을 한 번에) → 그 사이 새 글이 왔거나 · 사장이 5분 안에 직접 썼거나 ·
 *      방이 꺼졌거나 · 이 방 자동응답이 한 시간 40개를 넘었으면 아무것도 안 함.
 *      (사장 직접 = 켠 뒤 · 5분 안 · GIF·예약 글 빼고 — AUTOREPLY_BOSS_QUIET_MS)
 *   ③ 이 방 최근 대화(12시간 · 24개 · 비번 가림) + 진행 중 묶음(3일 · 5개)을 Gemini 에(autoreply-style AUTOREPLY_SYSTEM).
 *   ④ 답을 받는 동안 새 글이 왔으면 버림(새 글의 작업이 답한다). 아니면 말풍선을 사장 계정으로(auto_reply 표지 · client_id `ar:<글 id>` 로 한 번만).
 *   ⑤ 묶음(office_chat_bot_threads):
 *      · 버그 — 어디(area)·어떻게(detail)가 모이면(bugReady) 카톡 제보함(dev_inbox_items)에 넣는다. 지시문은 서버가 정한 꼴(bugPrompt — AI 가 쓰지 않음).
 *        위험 표시(promptWarnings — 비번·외부·삭제)가 없으면 'submitted'(러너가 바로 집음 = 방 켜기 = 사장의 상시 승인), 있으면 'new'(사장이 제보함에서 확인).
 *        러너 보고 뒤 결과 글은 autoreply-notify.notifyOfficeBotResult(정해 둔 글).
 *      · 추가개발 — 처음 알아챌 때 사내 캘린더 할 일(item_type 'todo' · source 'manual' = 다시 분석이 지우지 않음)에 넣고, 방식(how)을 들으면 메모를 고친다.
 * 안전: 대화는 데이터(시스템 프롬프트) · 비번 가림(redactSecrets) · 봇 글엔 반응 안 함(auto_reply · 사장 계정) · 나와의 채팅 제외 ·
 *       Gemini 를 기다리는 동안 연결을 쥐지 않는다(q 질의마다) · 실패는 조용히(글을 안 보낼 뿐).
 */
import { iso, pgCode, q, type DiDb, type DiQueryable } from '../shims/db'
import { finalizePrompt } from './dev-inbox/analyze'
import { promptWarnings, stripEvidenceMarker } from './dev-inbox/risk'
import type { DevInboxEvidence, DevInboxWarning } from './dev-inbox/contract'
import { callGemini, readGeminiEnv } from './ai/gemini'
import { canHandOff, OFFICE_HANDOFF_LOGINS } from './access'
import { redactSecrets, shortTitle } from './rules'
import { AUTOREPLY_SYSTEM, BUG_PROMPT, bugDigest, bugReady, parseAutoReply, sensitiveHit, todoNote, todoTitle, type AutoReplyPlan } from './autoreply-style'
import { bossAccount, insertBotLines, pushBotLines, type BossAccount } from './autoreply-notify'
import { clip, officeSchema } from './server-util'
import type { OfficeDeps } from './server'

/** 이어 보내는 글을 기다리는 시간 */
export const AUTOREPLY_DELAY_MS = 6_000
/**
 * 사장이 이 안에 직접 썼으면 자동응답은 쉰다.
 * 261116 사장 "자동응답 동작안해" — 켜기 2분 전에 보낸 GIF 하나로 15분을 쉬어 켜자마자 안 되는 것처럼 보였다 →
 * 5분으로 줄이고 · **켠 뒤** 글만 센다(켜기 = '이제 대신 답해') · GIF 만 보낸 글 · 예약 글은 '직접 대화 중'으로 안 센다.
 * (사장이 직원 글 **뒤에** 보낸 GIF 는 그대로 사장 반응이다 — newer())
 */
export const AUTOREPLY_BOSS_QUIET_MS = 5 * 60_000
/** 한 방 한 시간 자동응답 글 상한(말풍선 수) */
export const AUTOREPLY_HOURLY_MAX = 40
/** 읽는 대화 · 진행 중 묶음 */
export const AUTOREPLY_CONTEXT_MAX = 24
export const AUTOREPLY_CONTEXT_HOURS = 12
export const AUTOREPLY_THREAD_DAYS = 3
export const AUTOREPLY_THREAD_MAX = 5
/** 한 번에 답할 상대 글 최대 */
export const AUTOREPLY_NEW_MAX = 8

const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms))

export function scheduleAutoReply(deps: OfficeDeps, db: DiDb, messageId: string): void {
  // 결과(쉰 이유·답함)를 한 줄 남긴다 — 운영에서 '왜 안 답했나'를 로그로 바로 본다(글 내용·id 없음)
  const run = () => runAutoReply(deps, db, messageId)
    .then((r) => { console.info('[office-chat] 자동응답', r); return r })
    .catch((e) => console.warn('[office-chat] 자동응답 실패', pgCode(e) || (e as Error)?.name))
  if (deps.schedule) deps.schedule(run)
  else void run()
}

type Row = Record<string, unknown>
type ThreadRow = { id: string; kind: 'bug' | 'feature'; status: string; title: string; area: string | null; detail: string | null; how: string | null
  requester_id: string | null; message_ids: string[]; dev_inbox_item_id: string | null; todo_event_id: string | null }

const MSG_SEL = `id, room_id, sender_id, sender_login, sender_name, body, attachment, image_summary, created_at, deleted_at,
  coalesce(scheduled_at, created_at) as eff_at, auto_reply`

/** 사장 글인가(직접·자동응답 둘 다) */
const isBossRow = (r: Row, boss: BossAccount | null) => (boss && String(r.sender_id) === boss.id) || canHandOff(String(r.sender_login ?? ''))

function lineOf(r: Row, boss: BossAccount | null): string {
  const who = isBossRow(r, boss) ? (r.auto_reply === true ? '나(자동응답)' : '나(김정훈)') : String(r.sender_name || r.sender_login || '직원').replace(/[<>"]/g, '')
  const t = redactSecrets(String(r.body ?? '')).text.replace(/\s+\n/g, '\n').trim()
  const a = r.attachment && typeof r.attachment === 'object' ? (r.attachment as Row) : null
  // GIF(GIPHY 움짤)는 이름이 늘 'GIF' — '[파일 GIF]'로 적으면 AI 가 직원이 'GIF'라는 파일을 첨부했다고 읽었다(리뷰)
  const att = a ? (a.kind === 'image' ? '[사진]' : a.kind === 'gif' ? '[GIF 이모티콘]' : `[파일 ${String(a.name ?? '').slice(0, 60)}]`) : ''
  const img = r.image_summary ? ` [사진 AI 요약: ${clip(String(r.image_summary), 200)}]` : ''
  const at = iso(r.eff_at) ?? iso(r.created_at) ?? ''
  const kst = at ? new Date(new Date(at).getTime() + 9 * 3600_000).toISOString().slice(5, 16).replace('T', ' ') : ''
  return `${kst} ${who}: ${clip([t, att].filter(Boolean).join(' '), 600)}${img}`
}

/**
 * 자동응답 한 번 — 글 하나(가장 마지막으로 온 글)에 대해. 시험에서 직접 부른다(deps.autoReplyDelayMs = 0).
 * 돌려주는 값 = 무엇을 했나(시험·로그용): skip 이유 · 'replied' 등.
 */
export async function runAutoReply(deps: OfficeDeps, db: DiDb, messageId: string): Promise<string> {
  const { v2, auto } = await officeSchema(db)
  if (!v2 || !auto) return 'skip:schema'
  const src0 = (await q(db, `select ${MSG_SEL} from office.office_chat_messages where id = $1`, [messageId])).rows[0]
  if (!src0 || src0.deleted_at || src0.auto_reply === true || canHandOff(String(src0.sender_login ?? ''))) return 'skip:source'
  const roomId = String(src0.room_id)
  const roomOn = async () => {
    const r = (await q(db, `select name, auto_reply, private_owner, deleted_at from office.office_chat_rooms where id = $1`, [roomId])).rows[0]
    return r && r.auto_reply === true && r.private_owner == null && r.deleted_at == null ? String(r.name ?? '') : null
  }
  if ((await roomOn()) == null) return 'skip:off'
  const boss = await bossAccount(db)
  if (!boss) return 'skip:no_boss'

  const delay = deps.autoReplyDelayMs ?? AUTOREPLY_DELAY_MS
  if (delay > 0) await sleep(delay)

  // 이 글보다 뒤에 온 사람 글(사장 직접 포함 · 자동응답 글 빼고)이 있으면 그 글의 작업이 답한다.
  // 비교 기준은 DB 안의 원본 행 그대로(µs) — JS Date 로 꺼냈다 넣으면 ms 로 잘려 원본 자신이 '뒤 글'로 잡힌다(운영 created_at = µs).
  // 직원이 보낸 GIF 만 있는 글은 '뒤 글'로 안 센다 — GIF 글은 자동응답 작업을 만들지 않아(server actSend skipAi), 질문 뒤에 '부탁해요' GIF 를
  // 붙이면 질문의 답이 통째로 사라졌다(리뷰). 사장이 보낸 GIF 는 사장이 직접 반응한 것이라 그대로 센다(자동응답은 쉰다).
  const newer = async () => (await q(db, `select 1 from office.office_chat_messages m
      where m.room_id = $1 and m.id <> $2::uuid and m.deleted_at is null and m.auto_reply = false and (m.scheduled_at is null or m.scheduled_at <= now())
        and (coalesce(m.attachment ->> 'kind', '') <> 'gif' or lower(trim(m.sender_login)) = any($3::text[]))
        and (coalesce(m.scheduled_at, m.created_at), m.id) > (select coalesce(s.scheduled_at, s.created_at), s.id from office.office_chat_messages s where s.id = $2::uuid)
      limit 1`, [roomId, messageId, [...OFFICE_HANDOFF_LOGINS]])).rows.length > 0
  if (await newer()) return 'skip:newer'
  const roomName = await roomOn()
  if (roomName == null) return 'skip:off'
  const gate = (await q(db, `select
        exists (select 1 from office.office_chat_messages b where b.room_id = $1 and b.sender_id = $2 and b.auto_reply = false and b.deleted_at is null
                  and b.scheduled_at is null and coalesce(b.attachment ->> 'kind', '') <> 'gif'
                  and b.created_at > greatest(now() - make_interval(secs => $3::int),
                        coalesce((select r.auto_reply_at from office.office_chat_rooms r where r.id = $1), '-infinity'::timestamptz))) as boss_active,
        (select count(*) from office.office_chat_messages where room_id = $1 and auto_reply = true and created_at > now() - interval '1 hour')::int as hourly,
        exists (select 1 from office.office_chat_messages where sender_id = $2 and client_id = $4) as done`,
  [roomId, boss.id, Math.round(AUTOREPLY_BOSS_QUIET_MS / 1000), `ar:${messageId}:0`])).rows[0] ?? {}
  if (gate.done === true) return 'skip:done'
  if (gate.boss_active === true) return 'skip:boss_active'
  if (Number(gate.hourly) >= AUTOREPLY_HOURLY_MAX) return 'skip:rate'

  // 대화 · 진행 중 묶음
  const ctx = (await q(db, `select ${MSG_SEL} from office.office_chat_messages
      where room_id = $1 and deleted_at is null and (scheduled_at is null or scheduled_at <= now())
        and coalesce(scheduled_at, created_at) > now() - make_interval(hours => $2::int)
      order by coalesce(scheduled_at, created_at) desc, id desc limit $3`, [roomId, AUTOREPLY_CONTEXT_HOURS, AUTOREPLY_CONTEXT_MAX])).rows.reverse()
  let srcIdx = ctx.findIndex((r) => String(r.id) === messageId)
  if (srcIdx < 0) { ctx.push(src0); srcIdx = ctx.length - 1 }
  // 답할 글 = 이 글 **앞**의 마지막 사장 글(직접·자동) 뒤 ~ 이 글까지의 사람 글들(최대 8).
  // 이 글 뒤에 붙은 사장 계정 글(러너 결과 알림 등)은 경계로 안 친다 — 치면 답할 글이 0개가 돼 조용히 넘어간다.
  let lastBoss = -1
  for (let i = 0; i < srcIdx; i++) if (isBossRow(ctx[i], boss)) lastBoss = i
  const fresh = ctx.slice(lastBoss + 1, srcIdx + 1).filter((r) => !isBossRow(r, boss)).slice(-AUTOREPLY_NEW_MAX)
  if (!fresh.length) return 'skip:nothing'
  const threads = await loadThreads(db, roomId)

  const env = deps.gemini ?? readGeminiEnv(deps.env ?? process.env)
  if (!env.key) return 'skip:no_key'
  const threadBlock = threads.length
    ? threads.map((t) => `- ${t.id} · ${t.kind === 'bug' ? '버그' : '추가개발'} · ${statusLabel(t.status)} · 제목: ${t.title || '(없음)'} · 어디: ${t.area ?? '(모름)'} · 어떻게: ${t.detail ?? '(모름)'}${t.kind === 'feature' ? ` · 방식: ${t.how ?? '(아직)'}` : ''}`).join('\n')
    : '(없음)'
  const user = `<chat room="${roomName.replace(/["<>]/g, '')}">\n${ctx.map((r) => lineOf(r, boss)).join('\n')}\n</chat>\n<threads>\n${threadBlock}\n</threads>\n<new>\n${fresh.map((r) => lineOf(r, boss)).join('\n')}\n</new>`
  const ai = await callGemini({ system: AUTOREPLY_SYSTEM, user, env, fetchImpl: deps.fetchImpl, budgetMs: 20_000, maxOutputTokens: 1024, temperature: 0.6 })
  const plan = ai.ok ? parseAutoReply(ai.text) : null
  if (!plan) return ai.ok ? 'skip:parse' : `skip:ai_${ai.code}`

  // 답을 받는 사이 새 글·꺼짐·사장 직접 답 → 버림
  if (await newer()) return 'skip:newer_late'
  if ((await roomOn()) == null) return 'skip:off_late'

  let lines = plan.reply
  if (!lines.length && plan.kind === 'bug') lines = ['넵넵', '확인해볼게여']
  if (!lines.length && plan.kind === 'feature') lines = ['넵넵']
  if (lines.length) {
    const ids: string[] = []
    const n = await insertBotLines(db, boss, roomId, `ar:${messageId}`, lines, ids)
    if (n === 0) return 'skip:claimed'
    // 사장 계정 글이라 사람 글처럼 폰 알림(새 글 — 261119). 이미 응답 뒤(after) 안이라 바로 기다린다 · 던지지 않는다
    await pushBotLines(db, { mention: deps.mentionPush ?? null, message: deps.messagePush ?? null }, ids)
  } else if (plan.kind === 'chat') return 'chat:silent'

  if (plan.kind === 'chat') return 'replied'
  try {
    return await applyThread(db, boss, roomId, roomName, plan, threads, fresh, src0)
  } catch (e) {
    console.warn('[office-chat] 자동응답 묶음 실패', pgCode(e) || (e as Error)?.name)
    return 'replied:thread_failed'
  }
}

const statusLabel = (s: string) => (s === 'asking' ? '모으는 중' : s === 'handed' ? '작업으로 넘김' : s === 'todo' ? '할 일에 넣음' : s)

async function loadThreads(db: DiQueryable, roomId: string): Promise<ThreadRow[]> {
  const r = await q(db, `select id, kind, status, title, area, detail, how, requester_id, message_ids, dev_inbox_item_id, todo_event_id from office.office_chat_bot_threads
      where room_id = $1 and status <> 'closed' and updated_at > now() - make_interval(days => $2::int)
      order by updated_at desc limit $3`, [roomId, AUTOREPLY_THREAD_DAYS, AUTOREPLY_THREAD_MAX])
  return r.rows.map((x) => ({
    id: String(x.id), kind: x.kind === 'feature' ? 'feature' : 'bug', status: String(x.status), title: String(x.title ?? ''),
    area: x.area == null ? null : String(x.area), detail: x.detail == null ? null : String(x.detail), how: x.how == null ? null : String(x.how),
    requester_id: x.requester_id == null ? null : String(x.requester_id),
    message_ids: Array.isArray(x.message_ids) ? (x.message_ids as unknown[]).map(String) : [],
    dev_inbox_item_id: x.dev_inbox_item_id == null ? null : String(x.dev_inbox_item_id), todo_event_id: x.todo_event_id == null ? null : String(x.todo_event_id),
  }))
}

/** 묶음 고르기·만들기 → 버그면 제보함 · 추가개발이면 할 일 */
async function applyThread(db: DiDb, boss: BossAccount, roomId: string, roomName: string, plan: AutoReplyPlan, threads: ThreadRow[], fresh: Row[], src: Row): Promise<string> {
  const kind = plan.kind as 'bug' | 'feature'
  const freshIds = fresh.map((r) => String(r.id))
  const requester = String(src.sender_name || src.sender_login || '직원')
  let th = plan.thread && plan.thread !== 'new' ? threads.find((t) => t.id === plan.thread && t.kind === kind) ?? null : null
  // 새 묶음은 AI 가 'new' 라고 했을 때만. id 를 틀리게·안 적었으면 같은 종류·같은 사람의 가장 최근 열린 묶음에 붙인다
  // (모으는 중 먼저 · 이미 넘긴 묶음이면 붙기만 하고 다시 넘기지 않음 — 검토 260116: id=<uuid> 로 적어 새 묶음 → 두 번 넘김 재현).
  if (!th && plan.thread !== 'new') {
    const mine = threads.filter((t) => t.kind === kind && t.requester_id === String(src.sender_id))
    th = mine.find((t) => t.status === 'asking') ?? mine[0] ?? null
    if (!th) {
      // 다른 직원이 이어 답한 흐름 — 같은 종류로 모으는 중인 묶음이 하나뿐이면 그것
      const asking = threads.filter((t) => t.kind === kind && t.status === 'asking')
      if (asking.length === 1) th = asking[0]
    }
  }
  const merged = {
    title: clip((th?.title || plan.title || shortTitle(redactSecrets(String(src.body ?? '')).text, 40) || (kind === 'bug' ? '버그 제보' : '추가개발 요청')).trim(), 200),
    area: plan.area ?? th?.area ?? null,
    detail: plan.detail ?? th?.detail ?? null,
    how: plan.how ?? th?.how ?? null,
  }
  const ids = [...new Set([...(th?.message_ids ?? []), ...freshIds])].slice(-60)
  if (!th) {
    const ins = await q(db, `insert into office.office_chat_bot_threads (room_id, kind, status, title, area, detail, how, requester_id, requester_name, message_ids)
        values ($1, $2, 'asking', $3, $4, $5, $6, $7, $8, $9::uuid[]) returning id`,
    [roomId, kind, merged.title, clip2(merged.area, 400), clip2(merged.detail, 2000), clip2(merged.how, 1000), String(src.sender_id), clip(requester, 60), ids])
    th = { id: String(ins.rows[0].id), kind, status: 'asking', title: merged.title, area: merged.area, detail: merged.detail, how: merged.how, requester_id: String(src.sender_id), message_ids: ids, dev_inbox_item_id: null, todo_event_id: null }
  } else {
    await q(db, `update office.office_chat_bot_threads set title = $2, area = $3, detail = $4, how = $5, message_ids = $6::uuid[], updated_at = now() where id = $1`,
      [th.id, merged.title, clip2(merged.area, 400), clip2(merged.detail, 2000), clip2(merged.how, 1000), ids])
  }

  if (kind === 'bug') {
    if (th.status !== 'asking' || !bugReady({ ready: plan.ready, area: merged.area, detail: merged.detail })) return 'replied:bug_asking'
    const devId = await handToDevInbox(db, boss, th.id, requester, merged, ids)
    if (!devId) return 'replied:bug_dup'
    await q(db, `update office.office_chat_bot_threads set status = 'handed', dev_inbox_item_id = $2, updated_at = now() where id = $1 and status = 'asking'`, [th.id, devId])
    return 'replied:bug_handed'
  }

  // 추가개발 — 할 일(처음 1번) · 방식 들으면 메모 고침 · 묶음 = todo
  const note = todoNote({ detail: merged.detail, how: merged.how, requester, roomName })
  if (!th.todo_event_id) {
    const ev = await insertTodo(db, boss, todoTitle(merged.title), note, freshIds[0] ?? String(src.id))
    if (ev) await q(db, `update office.office_chat_bot_threads set todo_event_id = $2, status = case when $3 then 'todo' else status end, updated_at = now() where id = $1`, [th.id, ev, !!merged.how && plan.ready])
    return ev ? 'replied:feature_todo' : 'replied:feature_no_todo'
  }
  await q(db, `update office.office_calendar_events set title = $2, note = $3, updated_at = now() where id = $1 and deleted_at is null`, [th.todo_event_id, todoTitle(merged.title), note])
  if (merged.how && plan.ready) await q(db, `update office.office_chat_bot_threads set status = 'todo', updated_at = now() where id = $1 and status = 'asking'`, [th.id])
  return 'replied:feature_updated'
}

const clip2 = (s: string | null, n: number) => (s == null ? null : clip(s, n))

/** 경고 합치기(같은 종류·라벨은 한 번 · 최대 10) */
function mergeWarnings(...lists: DevInboxWarning[][]): DevInboxWarning[] {
  const out: DevInboxWarning[] = []
  const seen = new Set<string>()
  for (const w of lists.flat()) {
    const k = `${w.code}|${w.label.replace(/^근거 카톡 속 /, '')}`
    if (seen.has(k) || out.length >= 10) continue
    seen.add(k)
    out.push(w)
  }
  return out
}

/** 사내 캘린더 할 일(오늘 · 만든 사람 = 사장 계정 · source 'manual' — 다시 분석이 안 지움). 00370 칸 없으면 null */
async function insertTodo(db: DiQueryable, boss: BossAccount, title: string, note: string, sourceMessageId: string): Promise<string | null> {
  try {
    const r = await q(db, `insert into office.office_calendar_events (title, note, kind, start_date, end_date, approximate, source, source_message_id, created_by, created_by_login, item_type, category)
        values ($1, $2, 'manual', (now() at time zone 'Asia/Seoul')::date, (now() at time zone 'Asia/Seoul')::date, false, 'manual', $3, $4, $5, 'todo', 'dev')
        returning id`, [clip(title, 120), clip(note, 2000), sourceMessageId, boss.id, boss.login])
    return r.rows[0] ? String(r.rows[0].id) : null
  } catch (e) {
    if (pgCode(e) === '42703' || pgCode(e) === '23514') return null
    throw e
  }
}

/**
 * 카톡 제보함에 넣기(러너가 집는 줄) — 같은 묶음이 열려 있으면(dedupe) null.
 * 지시문 = 고정 글(BUG_PROMPT) · 제보 내용(제목·어디·어떻게·제보자) = 근거 칸 '자동응답 정리' 줄 + 직원 글 원문(데이터).
 * 'submitted'(러너가 바로 집음)는 ① 제보함 위험 표시 없음 ② 사람·AI 가 쓴 글자 전부에 위험 규칙 **전체**를 걸어도 없음 ③ 보안 쪽 제보 아님 — 셋 다일 때만. 아니면 'new'(사장 확인).
 */
async function handToDevInbox(db: DiDb, boss: BossAccount, threadId: string, requester: string,
  t: { title: string; area: string | null; detail: string | null }, messageIds: string[]): Promise<string | null> {
  const rows = (await q(db, `select id, sender_name, sender_login, body, attachment, image_summary, created_at, auto_reply from office.office_chat_messages
      where id = any($1::uuid[]) and deleted_at is null order by created_at`, [messageIds])).rows
  // GIF 만 있는 글은 근거가 아니다(글자 '' 빈 근거 줄이 생겼다 · 리뷰)
  const gifOnly = (r: Row) => String(r.body ?? '').trim() === '' && (r.attachment as Row | null)?.kind === 'gif'
  const human: DevInboxEvidence[] = rows.filter((r) => r.auto_reply !== true && !gifOnly(r)).slice(-11).map((r) => {
    const created = iso(r.created_at) ?? new Date().toISOString()
    const text = redactSecrets(String(r.body ?? '')).text
    return {
      room_id: 'office-chat', room_name: '프리티풀 사내 채팅', log_id: String(new Date(created).getTime()),
      sender: String(r.sender_name || r.sender_login || '사내'), is_self: false, sent_at: created,
      text: clip([text, r.image_summary ? `[이미지 AI 요약] ${String(r.image_summary)}` : ''].filter(Boolean).join('\n'), 1500),
    }
  })
  const title = clip(t.title, 120)
  const summary = clip(`어디: ${t.area ?? '(모름)'}\n어떻게: ${t.detail ?? '(모름)'}\n(사내 채팅 자동응답이 되물어 모음 · 제보 ${requester})`, 1000)
  const digest: DevInboxEvidence = {
    room_id: 'office-chat', room_name: '프리티풀 사내 채팅', log_id: `ar-${threadId}`, sender: '자동응답 정리(AI)', is_self: false,
    sent_at: new Date().toISOString(), text: clip(bugDigest({ title, area: t.area, detail: t.detail, requester }), 1500),
  }
  const evidence = [...human, digest]
  const prompt = finalizePrompt(BUG_PROMPT, { kind: 'bug', title, summary }, evidence)
  const userText = stripEvidenceMarker([title, summary, ...evidence.map((e) => e.text)].join('\n'))
  const warnings = mergeWarnings(promptWarnings(prompt), promptWarnings(userText))
  const sens = sensitiveHit(userText)
  if (sens && warnings.length < 10) warnings.push({ code: 'secret', label: '보안·권한 쪽 제보(자동 넘김 안 함)', match: sens.slice(0, 48) })
  const status = warnings.length ? 'new' : 'submitted'
  try {
    const ins = await q(db, `insert into office.dev_inbox_items (kind, title, summary, evidence, relevance, prompt, warnings, needs_clarification, status,
          room_id, room_name, model, dedupe_key, seen_at, submitted_by, submitted_by_login, submitted_at, updated_at)
        values ('bug', $1, $2, $3::jsonb, $4::jsonb, $5, $6::jsonb, false, $7, 'office-chat', '프리티풀 사내 채팅', 'office-autoreply', $8,
          case when $7 = 'submitted' then now() end, $9, 'autoreply', case when $7 = 'submitted' then now() end, now())
        on conflict do nothing returning id`,
    [title, summary, JSON.stringify(evidence), JSON.stringify({ relevant: true, reason: '사내 채팅 자동응답(사장이 켠 방)' }), prompt, JSON.stringify(warnings), status, `office-bot:${threadId}`, boss.id])
    const devId = ins.rows[0] ? String(ins.rows[0].id) : null
    if (devId && status === 'submitted') {
      // 그 글들의 이슈 카드(첫 분석이 만든 것)를 같이 '넘김'으로 — 사장이 한 번 더 넘기지 않게
      await q(db, `update office.office_chat_issues set status = 'submitted', dev_inbox_item_id = $2, submitted_by = $3, submitted_by_login = 'autoreply', submitted_at = now(), updated_at = now()
          where message_id = any($1::uuid[]) and status = 'new'`, [messageIds, devId, boss.id])
    }
    return devId
  } catch (e) {
    const c = pgCode(e)
    if (c === '42P01') return null // 제보함 표(00289) 없음
    throw e
  }
}
