/**
 * 사내 채팅 **태그(언급)** 서버 손잡이 — server.ts(send·list) · room-server.ts(rooms) 가 한 줄씩 부른다. 서버 전용. 순수 규칙 = mentions.ts.
 * (2026-11-16 사장 "태그(언급) 기능도 추가해줘")
 *
 * ── 보낼 때 ─────────────────────────────────────────────────────────────────────────
 *  sendMentions — 화면이 보낸 mentions(대화상대만) + @전체(mention_all + 글에 '@전체')를 **서버가** 펼친다: 사내 채팅을 쓰는 계정 전원 − 보낸 사람
 *    − 그 방 '초대 거부·나가기'(member_prefs.left_at = infinity). 나와의 채팅 = 늘 []. 새 칸 없음(mentions text[] 에 펼쳐 저장).
 * ── 알림(폰 푸시) ──────────────────────────────────────────────────────────────────────
 *  scheduleOfficePush(옛 이름 scheduleMentionPush) — 응답 뒤(deps.schedule) 한 번 = ① 멘션 알림 + ② **새 글 알림**(261119 — 아래 pushOfficeMessage 주석).
 *  ① 멘션: 글이 **지금 보이는** 때만(예약 글은 보일 때 — claimDueScheduled 가 집을 때 · 아래 sweep · 매분 크론),
 *    방 알림 끔은 **무시**(멘션은 늘 울린다) · GIF·글 없음·나와의 채팅·지운 글/방·10분 넘게 지난 글은 보내지 않는다.
 *    받는 사람 = 멘션 ∩ 지금 대화상대 − 보낸 사람 − 그 방 거부·나간 사람. 같은 방에서 같은 사람에게는 **30초 칸마다 한 번**
 *    (칸 안에 먼저 보인 멘션 글이 있으면 건너뜀 — DB 로 판정해 서버 인스턴스가 여럿이어도 같다).
 *    자기 제외 = 보낸 **기기**만(화면이 준 device_onesignal_id → exclude_onesignal_ids). 계정 단위 제외·구독 지우기 없음(메모 push-multi-account).
 *    실패는 로그만(코드만 — 글 내용·키는 찍지 않는다) — 보내기는 늘 그대로 성공.
 *  ② 새 글: 모든 공용 방 글 → 대화상대 − 보낸 사람 − 그 방 거부·알림 끔 − ①을 받은 사람. 같은 가림·같은 기기 제외·같은 주소.
 *  보내는 길 = MentionPushPort(시험은 가짜) 둘 — deps.mentionPush(event office_mention) · deps.messagePush(event office_chat_message).
 *    운영 라우트·크론만 mentionPushPortFromEnv()·messagePushPortFromEnv() 를 넘긴다 — 주입이 없으면(시험·옛 deps) 그 알림은 안 보낸다.
 *  받는 쪽: 사내 계정(platform_master_accounts.id)이 OneSignal external_id — 직원앱 로그인 때 registerOneSignalExternalId(=계정 id)로 앱에 심긴다
 *    (긴급쪽지·워크키퍼 마스터 푸시와 같은 길: sendPush company_id 'platform-master'). 앱(iOS·안드 셸)에 로그인한 적 없는 계정(웹만)은 받을 길이 없다.
 *    사내 계정 폰 행 = 00385 platform_master_onesignal_subscriptions(lib/push/master-push-devices — 직원 표는 employees FK 라 못 넣던 것, 261119).
 *      앱에서 사내 계정으로 한 번 들어가면(본인 세션 토큰으로 등록) 그 폰은 다른 계정으로 바꿔도 계속 받고, 보낸 기기 빼기(exclude_onesignal_ids)도 먹는다.
 *      그 전(등록 전 폰·웹만)은 종전처럼 external_id 폴백으로만 간다.
 * ── 읽을 때 ─────────────────────────────────────────────────────────────────────────
 *  MENTION_UNREAD_SQL — 방 목록 안 읽은 멘션 수(ROOM_LIST_SQL 한 칸 · 안 읽은 최근 1000행 창 안에서만 — 폴마다 방 전체를 훑지 않게) · unreadMentionHits — 방을 열 때(mark_read 전) 같은 창의 안 읽은 멘션 글 id.
 * ⚠ 풀 안전: 질의마다 q(시간 상한) · 세션 SET 없음 · 연결을 쥔 채 기다리지 않는다(푸시는 질의가 끝난 뒤).
 */
import { iso, pgCode, q, type DiDb, type DiQueryable } from '../shims/db'
import { officePushPortFromEnv } from '../shims/push'
import { effSql, officeMembers, roomDmSql, roomKindOf, uuidOf, type RoomRow } from './server-util'
import {
  hasMentionAll,
  mentionHref,
  mentionPushBody,
  mentionPushRecipients,
  mentionPushTitle,
  messagePushBody,
  officeAttachmentLabel,
  resolveSendMentions,
  type MentionHit,
} from './mentions'
import { stripWsLinks } from './ws-link'

// ── 포트 ─────────────────────────────────────────────────────────────────────

export const OFFICE_MENTION_EVENT = 'office_mention'

export type MentionPushMsg = {
  employee_ids: string[]
  title: string
  body: string
  /** href = 누르면 열 주소(/chat?office=chat&room=…&m=… — 프리티풀) · room_id · message_id */
  data: Record<string, string>
  /** 보낸 기기 1대만 뺀다 */
  exclude_onesignal_ids?: string[]
  /** sendPush 10초 중복 거르기 열쇠 — 글 id */
  dedupe_tag: string
}
export interface MentionPushPort {
  send(m: MentionPushMsg): Promise<void>
}

/** 새 글 알림(멘션 아님) event — 직원 단체방 chat_message(notification_settings) 와 묶지 않는다. 끄기는 방 알림 끔(member_prefs.muted)만 */
export const OFFICE_MESSAGE_EVENT = 'office_chat_message'

/** OneSignal 키가 둘 다 있으면 프리티풀 OneSignal 포트(event 고정 — shims/push), 아니면 null. 운영 라우트·크론만 부른다 */
function sendPushPortFromEnv(event: string, env: Record<string, string | undefined>): MentionPushPort | null {
  return officePushPortFromEnv(event, env)
}

/** 멘션 알림 포트 — 새 event 이름(단체방 알림 끔 chat_message 와 묶지 않는다 · 멘션은 방 알림 끔도 지나간다) */
export function mentionPushPortFromEnv(env: Record<string, string | undefined> = process.env): MentionPushPort | null {
  return sendPushPortFromEnv(OFFICE_MENTION_EVENT, env)
}

/** 새 글 알림 포트(OFFICE_MESSAGE_EVENT) — 운영 라우트·크론만 넘긴다. 없으면(시험·키 없음) 새 글 알림은 안 간다 */
export function messagePushPortFromEnv(env: Record<string, string | undefined> = process.env): MentionPushPort | null {
  return sendPushPortFromEnv(OFFICE_MESSAGE_EVENT, env)
}

/** 알림 포트 둘 — mention = 멘션 알림(방 알림 끔 무시) · message = 새 글 알림(방 알림 끔 존중). 한 사람에게 같은 글로 둘 다 가지 않는다(멘션이 이긴다) */
export type OfficePushPorts = { mention?: MentionPushPort | null; message?: MentionPushPort | null }
type MentionDeps = { mentionPush?: MentionPushPort | null; messagePush?: MentionPushPort | null; schedule?: (fn: () => Promise<unknown>) => void }
const portsOf = (deps: MentionDeps): OfficePushPorts => ({ mention: deps.mentionPush ?? null, message: deps.messagePush ?? null })

// ── 보낼 때 ───────────────────────────────────────────────────────────────────

/** 그 방을 '초대 거부·나가기'(다시 안 보임) 한 계정 */
async function rejectedMembers(db: DiQueryable, roomId: string, among?: readonly string[]): Promise<string[]> {
  const r = among
    ? await q(db, `select member_id::text as id from office.office_chat_member_prefs where room_id = $1 and left_at = 'infinity'::timestamptz and member_id::text = any($2::text[])`, [roomId, [...among]])
    : await q(db, `select member_id::text as id from office.office_chat_member_prefs where room_id = $1 and left_at = 'infinity'::timestamptz`, [roomId])
  return r.rows.map((x) => String(x.id))
}

/** send 의 멘션 확정(맨 위 주석) — 2단계(00369)에서만 부른다 */
export async function sendMentions(db: DiQueryable, room: RoomRow, senderId: string, body: Record<string, unknown>, text: string): Promise<string[]> {
  const wantAll = body.mention_all === true && hasMentionAll(text)
  const picked = Array.isArray(body.mentions) && body.mentions.length > 0
  // 1:1(00390)은 멘션 없음 — 받는 사람이 상대 하나뿐이고(새 글 알림이 간다), 멘션은 알림 끔을 뚫으며, '@전체'를 펼치면 1:1 글이 전원에게 간다
  if (room.is_memo || room.is_dm || (!wantAll && !picked)) return []
  const validIds = (await officeMembers(db)).map((m) => m.id)
  let allIds: string[] | undefined
  if (wantAll) {
    const rejected = new Set(await rejectedMembers(db, room.id))
    allIds = validIds.filter((id) => !rejected.has(id))
  }
  return resolveSendMentions({ explicit: body.mentions, mentionAll: body.mention_all, text, senderId, isMemo: room.is_memo, validIds, allIds })
}

/** 화면이 준 이 기기 OneSignal 구독 id(없으면 null) */
export function deviceOf(body: Record<string, unknown>): string | null {
  const d = typeof body.device_onesignal_id === 'string' ? body.device_onesignal_id.trim() : ''
  return /^[\w-]{8,64}$/.test(d) ? d : null
}

// ── 알림 ──────────────────────────────────────────────────────────────────────

/** 이보다 오래전에 보인 글이면 알림을 보내지 않는다(예약 글을 한참 뒤 누가 열어 처음 집었을 때 옛 알림이 울리지 않게) */
export const MENTION_PUSH_MAX_AGE_SEC = 600
/** 같은 방 · 같은 사람 알림 칸(초) */
export const MENTION_PUSH_SLOT_SEC = 30

/**
 * 응답 뒤 한 번 — 글 하나의 알림(멘션 + 새 글). 포트가 둘 다 없으면(시험·키 없음) 아무것도 안 한다. 던지지 않는다.
 * 부르는 곳: 보냄(actSend · 지금 보이는 글) · 예약 글이 보일 때(목록 claimDueScheduled · 방 목록 폴 sweep · 매분 크론) · 자동응답 글(autoreply).
 */
export function scheduleOfficePush(deps: MentionDeps, db: DiDb, messageId: string, device: string | null = null): void {
  const ports = portsOf(deps)
  if (!ports.mention && !ports.message) return
  const run = () => pushOfficeMessage(db, ports, messageId, device)
  if (deps.schedule) deps.schedule(run)
  else void run()
}

/** 옛 이름(멘션만 보내던 때) — 이제 새 글 알림까지 같이 */
export const scheduleMentionPush = scheduleOfficePush

/** 글 하나의 멘션 알림만(맨 위 주석 · 시험·옛 호출). 보낸 사람 수 — 던지지 않는다 */
export async function pushMentionMessage(db: DiQueryable, port: MentionPushPort, messageId: string, device: string | null = null): Promise<number> {
  return (await pushOfficeMessage(db, { mention: port }, messageId, device)).mention
}

/**
 * 글 하나의 알림 — ① 멘션 알림(맨 위 주석 그대로) ② **새 글 알림**(2026-11-19 사장 "master 에서 채팅 보내면 푸시가 안 감 · master 에도 전부").
 *  ② 받는 사람 = 사내 채팅 대화상대(officeMembers — 모든 공용 방의 대화상대) − 보낸 사람 − 그 방 '초대 거부·나가기'(left_at infinity) − **그 방 알림 끔**(muted)
 *     − ①로 멘션 알림을 **실제로 받은** 사람(같은 글로 두 번 울리지 않게 — 멘션이 이긴다. 30초 칸에 걸려 멘션이 안 간 사람은 ②로 받는다).
 *     제목 = 방 이름(멘션과 같다) · 본문 = '{보낸 사람}: {글 앞 60자}'(비번 꼴이면 글 빼고 · 글 없으면 '사진'·'동영상'·'파일'·'GIF')
 *     **1:1(00390)** = 받는 사람 두 사람 안에서만(→ 상대 한 명 − 알림 끔) · 제목 = 보낸 사람 · 본문 = 글만(dmPushBody) · 멘션은 1:1 에 없다(sendMentions).
 *     · 누르면 그 방·그 글(?room=&m=) · 자기 제외 = 보낸 **기기**만(device → exclude_onesignal_ids) · dedupe = 글 id.
 *  공통: 나와의 채팅·지운 글/방·아직 안 보이는 예약 글·10분 넘게 지난 글은 안 보낸다. 포트·질의 실패는 로그만(코드만 — 글·키 안 찍음).
 */
export async function pushOfficeMessage(db: DiQueryable, ports: OfficePushPorts, messageId: string, device: string | null = null): Promise<{ mention: number; message: number }> {
  const out = { mention: 0, message: 0 }
  if (!ports.mention && !ports.message) return out
  try {
    const r = await q(db, `select m.id, m.room_id, m.sender_id, m.sender_name, m.body, m.attachment, m.mentions, m.deleted_at,
          coalesce(m.scheduled_at, m.created_at) as eff,
          (coalesce(m.scheduled_at, m.created_at) <= now()) as visible,
          (coalesce(m.scheduled_at, m.created_at) > now() - make_interval(secs => $2::int)) as fresh,
          rm.name as room_name, rm.private_owner, rm.deleted_at as room_deleted, to_jsonb(rm) ->> 'dm_a' as dm_a, to_jsonb(rm) ->> 'dm_b' as dm_b
        from office.office_chat_messages m join office.office_chat_rooms rm on rm.id = m.room_id where m.id = $1`, [messageId, MENTION_PUSH_MAX_AGE_SEC])
    const x = r.rows[0]
    if (!x) return out
    // 1:1(00390) = 두 사람만 — 받는 사람은 그 둘 ∩ 사내 채팅 쓰는 사람(아래 ②가 보낸 사람·알림 끔·나감을 뺀다 → 상대 한 명)
    const pair = roomKindOf(x, '').dm_members
    if (x.deleted_at || x.room_deleted || (x.private_owner != null && !pair) || x.visible !== true || x.fresh !== true) return out
    const att = x.attachment as Record<string, unknown> | null
    // 워크스페이스 알림 글의 바로가기 주소 줄은 폰 알림에서 뺀다(화면은 [바로가기] 단추로 그린다 — lib/ws-link)
    const text = stripWsLinks(String(x.body ?? '').trim())
    const roomId = String(x.room_id)
    const senderId = String(x.sender_id)
    const senderName = String(x.sender_name ?? '')
    // 1:1 제목 = 보낸 사람(카톡 1:1) · 본문 = 글만(이름 머리 없이)
    const title = pair ? mentionPushTitle(senderName) : mentionPushTitle(String(x.room_name ?? ''))
    const data = { href: mentionHref(roomId, messageId), room_id: roomId, message_id: messageId }
    const exclude = device ? { exclude_onesignal_ids: [device] } : {}
    const activeIds = (await officeMembers(db)).map((m) => m.id).filter((id) => !pair || pair.includes(id.toLowerCase()))

    // ① 멘션
    let mentioned: string[] = []
    const mentions = Array.isArray(x.mentions) ? (x.mentions as unknown[]).map(String) : []
    if (ports.mention && text && att?.kind !== 'gif' && mentions.length) {
      const rejectedIds = await rejectedMembers(db, roomId, mentions)
      let ids = mentionPushRecipients({ mentions, senderId, activeIds, rejectedIds })
      if (ids.length) {
        // 30초 칸 — 같은 칸 안에 이 글보다 먼저 보인(같은 시각이면 id 가 앞선) 그 사람 멘션 글이 있으면 그 사람은 건너뛴다
        const effIso = iso(x.eff) ?? new Date().toISOString()
        const keep = await q(db, `select x.rid from unnest($2::text[]) as x(rid) where not exists (
            select 1 from office.office_chat_messages m2
             where m2.room_id = $1 and m2.id <> $3::uuid and m2.deleted_at is null
               and x.rid = any(m2.mentions) and m2.sender_id::text <> x.rid
               and coalesce(m2.scheduled_at, m2.created_at) <= now()
               and coalesce(m2.scheduled_at, m2.created_at) >= to_timestamp(floor(extract(epoch from $4::timestamptz) / $5::int) * $5::int)
               and (coalesce(m2.scheduled_at, m2.created_at) < $4::timestamptz
                 or (coalesce(m2.scheduled_at, m2.created_at) = $4::timestamptz and m2.id::text < ($3::uuid)::text)))`,
        [roomId, ids, messageId, effIso, MENTION_PUSH_SLOT_SEC])
        const pass = new Set(keep.rows.map((k) => String(k.rid)))
        ids = ids.filter((id) => pass.has(id))
      }
      if (ids.length) {
        // 보내기에 실패해도 이 사람들은 멘션 몫 — 같은 글로 새 글 알림을 또 보내지 않는다
        mentioned = ids
        try {
          await ports.mention.send({ employee_ids: ids, title, body: mentionPushBody(String(x.sender_name ?? ''), text), data, ...exclude, dedupe_tag: `office-mention:${messageId}` })
          out.mention = ids.length
        } catch (e) {
          console.warn('[office-chat] 멘션 알림 건너뜀', pgCode(e) || (e as Error)?.name)
        }
      }
    }

    // ② 새 글
    if (ports.message) {
      const off = await q(db, `select member_id::text as id from office.office_chat_member_prefs
          where room_id = $1 and (muted = true or left_at = 'infinity'::timestamptz)`, [roomId])
      const skip = new Set<string>([senderId, ...mentioned, ...off.rows.map((o) => String(o.id))])
      const ids = activeIds.filter((id) => !skip.has(id))
      if (ids.length) {
        try {
          await ports.message.send({
            employee_ids: ids, title, body: pair ? dmPushBody(senderName, text, officeAttachmentLabel(att)) : messagePushBody(senderName, text, officeAttachmentLabel(att)), data, ...exclude,
            dedupe_tag: `office-message:${messageId}`,
          })
          out.message = ids.length
        } catch (e) {
          console.warn('[office-chat] 새 글 알림 건너뜀', pgCode(e) || (e as Error)?.name)
        }
      }
    }
    return out
  } catch (e) {
    console.warn('[office-chat] 알림 건너뜀', pgCode(e) || (e as Error)?.name)
    return out
  }
}

/** 1:1 새 글 알림 본문 — 새 글 알림 본문(비번 꼴 가림·첨부 이름표 그대로)에서 '{보낸 사람}: ' 머리만 뗀다(제목이 보낸 사람) */
export function dmPushBody(senderName: string, text: string, attachmentLabel = ''): string {
  const full = messagePushBody(senderName, text, attachmentLabel)
  const head = `${String(senderName ?? '').trim() || '누군가'}: `
  return full.startsWith(head) ? full.slice(head.length) : full
}

// ── 예약 글 — 보이는 때 ─────────────────────────────────────────────────────────

let lastSweep = 0
/** 방 목록 폴에서 이만큼마다 한 번(인스턴스마다) */
export const MENTION_SWEEP_EVERY_MS = 15_000

export function resetMentionSweep(): void {
  lastSweep = 0
}

/**
 * 예약 글이 막 보이게 됐는데(10분 안) 아직 아무도 그 방을 안 열어 claimDueScheduled 가 못 집은 것을 **집는다**(멘션 유무 상관없이 — 261119 새 글 알림).
 * 집는 표지는 claimDueScheduled 와 같은 'scheduled-claimed'(한 번만 — 누가 먼저 집든) → 부르는 쪽이 분석(analyze)과 알림을 함께 건다.
 * **살아 있는 공용 방 + 1:1**(지운 방·나와의 채팅 제외 — 1:1 은 알림만 · 분석은 analyzeMessage 가 건너뛴다, 00390) — 종전엔 지운 방 예약 글은 resolveRoom(NO_ROOM) 때문에 아무도 못 집었는데, 여기서 집어 분석하면
 * 그 글의 계정·일정·이슈가 공용 판에 올라갔다(리뷰). analyzeMessage 도 지운 방 글을 건너뛴다(이중). 한 번에 20개.
 * 분석 대기(ai_status 'pending')인 글만 — 나와의 채팅·GIF 예약 글은 'skipped' 로 들어가 여기 안 잡힌다(GIF 예약은 화면에 없다).
 * 부르는 곳 = 방 목록 폴 sweep(인스턴스마다 15초) · 매분 크론(/api/cron/office-chat-scheduled → server.runDueScheduledPush).
 */
export async function claimDueScheduledForPush(db: DiQueryable): Promise<string[]> {
  const r = await q(db, `update office.office_chat_messages set ai_error = 'scheduled-claimed'
      where id in (select m.id from office.office_chat_messages m join office.office_chat_rooms rm on rm.id = m.room_id
          where m.scheduled_at is not null and m.scheduled_at <= now() and m.scheduled_at > now() - make_interval(secs => $1::int)
            and m.deleted_at is null and m.ai_status = 'pending' and m.ai_error is distinct from 'scheduled-claimed'
            and rm.deleted_at is null and (rm.private_owner is null or ${roomDmSql('rm')})
          order by m.scheduled_at asc limit 20)
        and ai_status = 'pending' and ai_error is distinct from 'scheduled-claimed'
      returning id`, [MENTION_PUSH_MAX_AGE_SEC])
  return r.rows.map((x) => String(x.id))
}

/**
 * 방 목록 폴(rooms) 뒤 — 막 보이게 된 예약 글을 집어(claimDueScheduledForPush) 분석과 알림(멘션 + 새 글)을 건다.
 * 알림 포트가 없으면(시험·키 없음) 종전처럼 아무것도 안 한다(그때 예약 글은 방을 열 때 집힌다). 인스턴스마다 15초에 한 번만 질의한다(풀 안전). 던지지 않는다.
 */
export function scheduleDueSweep(deps: MentionDeps, db: DiDb, analyze: (id: string) => void): void {
  if (!deps.mentionPush && !deps.messagePush) return
  const now = Date.now()
  if (now - lastSweep < MENTION_SWEEP_EVERY_MS) return
  lastSweep = now
  const run = async () => {
    try {
      for (const id of await claimDueScheduledForPush(db)) {
        analyze(id)
        scheduleOfficePush(deps, db, id)
      }
    } catch (e) {
      console.warn('[office-chat] 예약 글 집기 건너뜀', pgCode(e) || (e as Error)?.name)
    }
  }
  if (deps.schedule) deps.schedule(run)
  else void run()
}

/** 옛 이름(멘션 달린 예약 글만 집던 때) */
export const scheduleMentionSweep = scheduleDueSweep

// ── 읽을 때 ───────────────────────────────────────────────────────────────────

/**
 * 안 읽은 멘션을 찾는 창 — **안 읽은 글 가운데 최근 이만큼만** 본다(room-server UNREAD_CAP 과 같은 1000).
 * 멘션 조건을 안쪽 where 에 두면 'limit' 이 맞은 행에만 걸려, 한 번도 안 연 방(읽은 시각 없음)은 5초 방 목록 폴마다 방 글 전부를 훑었다(리뷰 — 리뷰 G 가 막은 것과 같은 꼴).
 * 그래서 안쪽 = 안 읽은 수와 같은 경계·idx_office_chat_messages_room_eff(room_id, eff desc) 로 최근 1000행에서 멈추고, 멘션은 바깥에서 거른다.
 * 1000개 넘게 안 읽은 방은 그보다 옛 멘션을 세지 않는다(화면 표시는 '@' 하나 · 방 안 알약도 같은 창).
 */
export const MENTION_UNREAD_WINDOW = 1000
const EFF_M = effSql(true, 'm.')

/**
 * ROOM_LIST_SQL 한 칸 — 안 읽은 수(unread)와 같은 경계(읽은 시각·나간 시각)·같은 색인의 최근 MENTION_UNREAD_WINDOW 행 안에서 멘션에 내가 있는 글 수.
 * $1 = 나(uuid) · rd·p = 그 질의의 읽음·내 설정. mentions 는 text[] 라 ($1::uuid)::text 로 맞춘다($1 의 형은 uuid 로 이미 정해져 있다).
 */
export const MENTION_UNREAD_SQL = `(select count(*)::int from (select m.mentions from office.office_chat_messages m where m.room_id = r.id and m.deleted_at is null and m.sender_id <> $1
        and ${EFF_M} <= now()
        and ${EFF_M} > greatest(coalesce(rd.last_read_at, '-infinity'::timestamptz), coalesce(p.left_at, '-infinity'::timestamptz))
        order by ${EFF_M} desc limit ${MENTION_UNREAD_WINDOW}) mu where ($1::uuid)::text = any(mu.mentions)) as mention_unread`

/** 방을 열 때(읽음으로 바꾸기 **전**) 안 읽은 멘션 글 — 같은 창(최근 안 읽은 1000행) 안에서 옛 글부터 50개 */
export async function unreadMentionHits(db: DiQueryable, roomId: string, memberId: string): Promise<MentionHit[]> {
  const me = uuidOf(memberId)
  if (!me) return []
  const r = await q(db, `select w.id, w.at from (select m.id, m.mentions, ${EFF_M} as at from office.office_chat_messages m
        left join office.office_chat_reads rd on rd.room_id = m.room_id and rd.member_id = $2::uuid
        left join office.office_chat_member_prefs p on p.room_id = m.room_id and p.member_id = $2::uuid
        where m.room_id = $1 and m.deleted_at is null and m.sender_id <> $2::uuid
          and ${EFF_M} <= now()
          and ${EFF_M} > greatest(coalesce(rd.last_read_at, '-infinity'::timestamptz), coalesce(p.left_at, '-infinity'::timestamptz))
        order by ${EFF_M} desc limit ${MENTION_UNREAD_WINDOW}) w
      where ($2::uuid)::text = any(w.mentions)
      order by w.at asc, w.id asc limit 50`, [roomId, me])
  return r.rows.map((x) => ({ id: String(x.id), at: iso(x.at) ?? '' })).filter((h) => h.at)
}
