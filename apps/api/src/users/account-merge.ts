import type { Prisma, PrismaClient } from '@prisma/client';

/* ─────────────────────────────────────────────────────────────
 * 비회원(번호만으로 신청해 생긴 '고객XXXX') 계정 → 실제 로그인 계정으로 합치기(261207).
 *  고객이 카카오·네이버로 로그인해 있는데 견적이 예전 비회원 계정으로 쌓이던 문제(박초롱 고객 문의).
 *
 *  · 한 트랜잭션 — 중간에 실패하면 아무것도 안 옮겨진다.
 *  · 회원을 가리키는 칸 전부(스키마 전수, 261207 기준 48곳)를 옮긴다. 같은 키가 이미 있는 줄(같은 방 멤버·같은 날 출석 등)은
 *    비회원 쪽에 남겨 둔다(비회원 계정은 지우지 않고 보관 — mergedToUserId 로 묶임).
 *  · 전화번호도 실제 계정으로 옮긴다 → 그 번호로 오는 알림톡·퀵매칭 신청이 이제 실제 계정으로 간다.
 *  · 비회원 토큰은 AuthService.validateUser 의 별칭 처리로 실제 계정으로 이어진다(기존 mergeLegacyUserData 와 같은 규칙).
 *  · 스키마에 회원 칸이 생기면 아래 표에 같이 넣는다.
 * ──────────────────────────────────────────────────────────── */

type Tx = Prisma.TransactionClient | PrismaClient;

/** 그냥 옮기면 되는 칸 [표, 칸] */
const PLAIN: Array<[string, string]> = [
  ['auth_providers', 'userId'],
  ['terms_agreements', 'userId'],
  ['match_requests', 'userId'],
  ['landing_visits', 'userId'],
  ['chat_rooms', 'userId'],
  ['messages', 'senderId'],
  ['frequent_messages', 'userId'],
  ['quotations', 'userId'],
  ['payments', 'userId'],
  ['settlement_logs', 'settledByUserId'],
  ['reviews', 'reviewerId'],
  ['review_reports', 'reporterId'],
  ['notifications', 'userId'],
  ['match_alimtalk_deliveries', 'userId'],
  ['reports', 'reporterId'],
  ['community_posts', 'userId'],
  ['community_posts', 'postedById'],
  ['community_comments', 'userId'],
  ['community_comments', 'postedById'],
  ['community_reports', 'targetUserId'],
  ['community_quiz_post_logs', 'userId'],
  ['wedding_run_scores', 'userId'],
  ['wedding_run_sessions', 'userId'],
  ['wedding_run_players', 'userId'],
  ['reception_guests', 'userId'],
  ['reception_tickets', 'userId'],
];

/** 회원+다른 칸이 유일 키인 표 [표, 회원 칸, 함께 묶인 칸들] — 실제 계정에 같은 키가 없을 때만 옮긴다 */
const KEYED: Array<[string, string, string[]]> = [
  ['chat_room_members', 'userId', ['roomId']],
  ['message_reads', 'userId', ['messageId']],
  ['message_reactions', 'userId', ['messageId', 'emoji']],
  ['push_tokens', 'userId', ['token']],
  ['push_subscriptions', 'userId', ['endpoint']],
  ['referral_event_claims', 'userId', ['campaignKey']],
  ['referral_event_rewards', 'userId', ['campaignKey', 'step']],
  ['community_post_likes', 'userId', ['postId']],
  ['community_comment_likes', 'userId', ['commentId']],
  ['community_poll_votes', 'userId', ['postId']],
  ['community_quiz_answers', 'userId', ['questionId']],
  ['community_reports', 'userId', ['targetType', 'postId', 'commentId']],
  ['community_blocks', 'blockerId', ['blockedId']],
  ['community_blocks', 'blockedId', ['blockerId']],
  ['user_attendances', 'userId', ['day']],
];

/** 회원당 한 줄인 표 — 실제 계정에 없을 때만 옮긴다 */
const SINGLE: string[] = [
  'refund_accounts',
  'notification_settings',
  'community_operator_profiles',
  'community_score_bonuses',
  'community_nicknames',
  'welcome_mission_claims',
  'welcome_secret_entries',
];

const q = (name: string) => `"${name.replace(/"/g, '')}"`;

export type GuestCheck =
  | { ok: true; guest: GuestInfo; target: { id: string; phone: string | null } }
  | { ok: false; reason: MergeRefusal };

export type MergeRefusal =
  | 'same_account'
  | 'guest_missing'
  | 'not_guest'
  | 'target_not_member'
  | 'phone_mismatch';

export type GuestInfo = {
  id: string;
  name: string;
  phone: string | null;
  createdAt: Date;
  counts: { requests: number; chats: number; quotations: number; payments: number };
};

/**
 * 합칠 수 있는지 — 비회원: 일반 회원 · 로그인 수단 없음 · 사회자/사업자 프로필 없음 · 살아 있고 아직 안 합쳐짐.
 * 실제 계정: 일반 회원 · 로그인 수단 있음. 번호: 실제 계정에 번호가 없거나 같은 번호일 때만(다른 번호면 다른 사람일 수 있다).
 */
export async function checkGuestMerge(db: Tx, guestId: string, targetId: string): Promise<GuestCheck> {
  if (!guestId || !targetId || guestId === targetId) return { ok: false, reason: 'same_account' };
  const [guest, target] = await Promise.all([
    db.user.findUnique({
      where: { id: guestId },
      select: {
        id: true, name: true, phone: true, role: true, isActive: true, isBanned: true, deletedAt: true,
        mergedToUserId: true, createdAt: true,
        authProviders: { select: { id: true }, take: 1 },
        proProfile: { select: { id: true } },
        businessProfile: { select: { id: true } },
      },
    }),
    db.user.findUnique({
      where: { id: targetId },
      select: {
        id: true, phone: true, role: true, isActive: true, isBanned: true, deletedAt: true, mergedToUserId: true,
        authProviders: { select: { id: true }, take: 1 },
      },
    }),
  ]);
  if (!guest || !guest.isActive || guest.isBanned || guest.deletedAt || guest.mergedToUserId) return { ok: false, reason: 'guest_missing' };
  if (String(guest.role) !== 'general' || guest.authProviders.length > 0 || guest.proProfile || guest.businessProfile) {
    return { ok: false, reason: 'not_guest' };
  }
  if (!target || !target.isActive || target.isBanned || target.deletedAt || target.mergedToUserId
    || String(target.role) !== 'general' || target.authProviders.length === 0) {
    return { ok: false, reason: 'target_not_member' };
  }
  const digits = (v: string | null) => (v || '').replace(/\D/g, '');
  if (target.phone && guest.phone && digits(target.phone) !== digits(guest.phone)) return { ok: false, reason: 'phone_mismatch' };

  const [requests, chats, quotations, payments] = await Promise.all([
    db.matchRequest.count({ where: { userId: guestId } }),
    db.chatRoom.count({ where: { userId: guestId } }),
    db.quotation.count({ where: { userId: guestId } }),
    db.payment.count({ where: { userId: guestId } }),
  ]);
  return {
    ok: true,
    guest: { id: guest.id, name: guest.name, phone: guest.phone, createdAt: guest.createdAt, counts: { requests, chats, quotations, payments } },
    target: { id: target.id, phone: target.phone },
  };
}

export type MergeResult = {
  guestId: string;
  targetId: string;
  phoneMoved: boolean;
  moved: Record<string, number>;
  leftOnGuest: Record<string, number>;
};

/** 합치기 실행 — 반드시 트랜잭션 안에서 부른다(mergeGuestAccount 가 감싼다) */
export async function mergeGuestAccountInTx(tx: Prisma.TransactionClient, guestId: string, targetId: string): Promise<MergeResult> {
  const check = await checkGuestMerge(tx, guestId, targetId);
  if (check.ok === false) throw new Error(`merge_refused:${(check as { reason: string }).reason}`);
  const moved: Record<string, number> = {};
  const left: Record<string, number> = {};
  const run = (sql: string) => tx.$executeRawUnsafe(sql, guestId, targetId);

  // 차단 목록: 실제 계정 ↔ 비회원끼리의 차단은 합치면 '자기 자신 차단'이 되므로 먼저 지운다
  await run(`DELETE FROM "community_blocks" WHERE ("blockerId" = $1 AND "blockedId" = $2) OR ("blockerId" = $2 AND "blockedId" = $1)`);

  for (const [table, col] of PLAIN) {
    const n = await run(`UPDATE ${q(table)} SET ${q(col)} = $2 WHERE ${q(col)} = $1`);
    if (n) moved[`${table}.${col}`] = n;
  }
  for (const [table, col, keys] of KEYED) {
    const same = keys.map((k) => `t2.${q(k)} IS NOT DISTINCT FROM t.${q(k)}`).join(' AND ');
    const n = await run(
      `UPDATE ${q(table)} AS t SET ${q(col)} = $2 WHERE t.${q(col)} = $1 AND NOT EXISTS (SELECT 1 FROM ${q(table)} AS t2 WHERE t2.${q(col)} = $2 AND ${same})`,
    );
    if (n) moved[`${table}.${col}`] = n;
    const rest = await tx.$queryRawUnsafe<Array<{ n: bigint }>>(`SELECT count(*)::bigint AS n FROM ${q(table)} WHERE ${q(col)} = $1`, guestId);
    if (Number(rest[0]?.n || 0)) left[`${table}.${col}`] = Number(rest[0].n);
  }
  for (const table of SINGLE) {
    const n = await run(
      `UPDATE ${q(table)} SET "userId" = $2 WHERE "userId" = $1 AND NOT EXISTS (SELECT 1 FROM ${q(table)} WHERE "userId" = $2)`,
    );
    if (n) moved[`${table}.userId`] = n;
  }
  // 다른 회원의 추천인·예전에 이 비회원으로 합쳐진 계정 → 실제 계정
  const ref = await run(`UPDATE "users" SET "referredByUserId" = $2 WHERE "referredByUserId" = $1 AND "id" <> $2`);
  if (ref) moved['users.referredByUserId'] = ref;
  const chain = await run(`UPDATE "users" SET "mergedToUserId" = $2 WHERE "mergedToUserId" = $1`);
  if (chain) moved['users.mergedToUserId'] = chain;
  // 비회원 세션은 끊는다(접속 토큰은 별칭 처리로 실제 계정으로 이어짐)
  const sessions = await run(`DELETE FROM "sessions" WHERE "userId" = $1`);
  if (sessions) moved['sessions(deleted)'] = sessions;

  // 번호: 비회원에서 먼저 빼고(유일 키) 실제 계정에 없으면 넣는다
  const guest = await tx.user.findUniqueOrThrow({ where: { id: guestId }, select: { name: true, phone: true, email: true, referredByUserId: true } });
  const target = await tx.user.findUniqueOrThrow({ where: { id: targetId }, select: { phone: true, referredByUserId: true } });
  await tx.user.update({
    where: { id: guestId },
    data: {
      phone: null,
      email: guest.email ? `merged-${Date.now()}-${guest.email}`.slice(0, 200) : null,
      isActive: false,
      mergedToUserId: targetId,
      name: `[merged] ${guest.name}`.slice(0, 100),
    },
  });
  const phoneMoved = !target.phone && !!guest.phone;
  await tx.user.update({
    where: { id: targetId },
    data: {
      ...(phoneMoved && { phone: guest.phone }),
      ...(!target.referredByUserId && guest.referredByUserId && guest.referredByUserId !== targetId && { referredByUserId: guest.referredByUserId }),
    },
  });
  return { guestId, targetId, phoneMoved, moved, leftOnGuest: left };
}

export async function mergeGuestAccount(prisma: PrismaClient, guestId: string, targetId: string): Promise<MergeResult> {
  return prisma.$transaction((tx) => mergeGuestAccountInTx(tx, guestId, targetId), { timeout: 60_000, maxWait: 10_000 });
}
