/**
 * 사내 채팅 자동응답(00372) — **DB 만 쓰는 작은 손잡이**(Gemini·저장소 없음). 자동응답 작업(autoreply.ts)과 카톡 제보함 러너 보고(dev-inbox/server.ts report)가 같이 쓴다.
 *  · bossAccount — 자동응답 글을 보낼 사장 계정(access OFFICE_HANDOFF_LOGINS 첫째 = master@aa.aa)
 *  · insertBotLines — 말풍선 여러 개를 사장 계정 + auto_reply 표지로(client_id 로 한 번만 — 같은 열쇠 두 번이면 첫 줄에서 멈춤)
 *  · notifyOfficeBotResult — 러너가 제보함 건을 끝내면(done·failed) 그 건을 만든 자동응답 묶음의 방에 정해 둔 글(resultLines)을 남기고 묶음을 닫는다
 * ⚠ 풀 안전: 질의마다 q(시간 상한) · 세션 SET 없음 · 연결을 쥔 채 기다리지 않는다.
 */
import { pgCode, q, type DiQueryable } from '../shims/db'
import { OFFICE_HANDOFF_LOGINS } from './access'
import { resultLines } from './autoreply-style'
import { pushOfficeMessage, type OfficePushPorts } from './mention-server'

export type BossAccount = { id: string; login: string; name: string }

let bossCache: { v: BossAccount | null; at: number } | null = null

/** 사장 계정(1분 캐시) — 없거나 꺼졌으면 null(자동응답은 아무것도 보내지 않는다) */
export async function bossAccount(db: DiQueryable): Promise<BossAccount | null> {
  const now = Date.now()
  if (bossCache && now - bossCache.at < 60_000) return bossCache.v
  const login = OFFICE_HANDOFF_LOGINS[0]
  const r = await q(db, `select id, login_id, nickname from office.office_members
      where lower(login_id) = $1 and is_active = true and deleted_at is null limit 1`, [login])
  const x = r.rows[0]
  const v = x ? { id: String(x.id), login: String(x.login_id ?? login).toLowerCase(), name: String(x.nickname ?? '').trim() || String(x.login_id ?? login) } : null
  bossCache = { v, at: now }
  return v
}

export function resetBossCache(): void {
  bossCache = null
}

/**
 * 말풍선들을 차례로 넣는다(각 줄 = 글 하나 · client_id = `${key}:${i}`). 첫 줄이 이미 있으면(같은 열쇠로 누가 먼저 보냄) 아무것도 안 넣고 0.
 * 돌려주는 값 = 넣은 줄 수. insertedIds 를 주면 넣은 글 id 를 차례로 담는다(폰 알림용 — 261119).
 */
export async function insertBotLines(db: DiQueryable, boss: BossAccount, roomId: string, key: string, lines: readonly string[], insertedIds?: string[]): Promise<number> {
  let n = 0
  for (let i = 0; i < lines.length; i++) {
    // created_at = now() + i ms — 같은 시각(ms 해상도·빠른 연속 넣기)이면 id 순으로 말풍선 차례가 뒤섞여서
    const r = await q(db, `insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, client_id, ai_status, auto_reply, created_at)
        values ($1, $2, $3, $4, $5, 'free', 'default', $6, 'skipped', true, now() + make_interval(secs => $7::int / 1000.0))
        on conflict (sender_id, client_id) where client_id is not null do nothing returning id`,
    [roomId, boss.id, boss.login, boss.name, lines[i], `${key}:${i}`.slice(0, 64), i])
    if (!r.rows[0]) {
      if (i === 0) return 0
      continue
    }
    insertedIds?.push(String(r.rows[0].id))
    n++
  }
  return n
}

/**
 * 사장 계정으로 넣은 글(자동응답·러너 결과)의 폰 알림 — 사람이 보낸 글처럼(mention-server pushOfficeMessage: 새 글 알림 · 방 알림 끔 존중 · 사장 계정은 보낸 사람이라 빠짐).
 * 글마다 하나(사람이 말풍선을 이어 보낼 때와 같다). 포트가 없으면 아무것도 안 한다. 던지지 않는다(pushOfficeMessage 가 로그만).
 */
export async function pushBotLines(db: DiQueryable, ports: OfficePushPorts | null | undefined, ids: readonly string[]): Promise<void> {
  if (!ports || (!ports.mention && !ports.message)) return
  for (const id of ids) await pushOfficeMessage(db, ports, id)
}

/** 러너 결과 글 알림 — ports(러너 라우트만 · 없으면 안 보냄) · schedule(응답 뒤 — 러너 보고 응답을 OneSignal 이 붙잡지 않게. 없으면 바로 기다림) */
export type BotPush = { ports?: OfficePushPorts | null; schedule?: (fn: () => Promise<unknown>) => void }

/**
 * 러너 보고(done·failed) 뒤 — 그 제보함 건을 만든 자동응답 묶음(handed)을 닫고, 방 자동응답이 아직 켜져 있으면 결과 글을 남긴다.
 * 실패해도 보고는 그대로(부르는 쪽이 catch) · 00372 전(표 없음)이면 조용히 끝. push.ports 를 주면(러너 라우트) 결과 글도 폰 알림(261119).
 */
export async function notifyOfficeBotResult(db: DiQueryable, devInboxItemId: string, status: 'done' | 'failed', push?: BotPush): Promise<boolean> {
  try {
    const t = await q(db, `update office.office_chat_bot_threads set status = 'closed', updated_at = now()
        where dev_inbox_item_id = $1 and status = 'handed' returning id, room_id, title`, [devInboxItemId])
    const th = t.rows[0]
    if (!th) return false
    const room = await q(db, `select auto_reply, private_owner, deleted_at from office.office_chat_rooms where id = $1`, [th.room_id])
    const rr = room.rows[0]
    if (!rr || rr.auto_reply !== true || rr.private_owner != null || rr.deleted_at != null) return false
    const boss = await bossAccount(db)
    if (!boss) return false
    const ids: string[] = []
    const n = await insertBotLines(db, boss, String(th.room_id), `arr:${String(th.id)}`, resultLines(status, String(th.title ?? '') || '말씀하신 건'), ids)
    const ports = push?.ports
    if (ports && ids.length) {
      const run = () => pushBotLines(db, ports, ids)
      if (push?.schedule) push.schedule(run)
      else await run()
    }
    return n > 0
  } catch (e) {
    const c = pgCode(e)
    if (c === '42P01' || c === '42703') return false
    throw e
  }
}
