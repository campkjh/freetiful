import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Cron, CronExpression } from '@nestjs/schedule';
import type { MatchAlimtalkDelivery, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { isTestLeadUserId } from '../match/test-lead';
import { MatchAlimtalkProvider } from './match-alimtalk-provider';
import { chatAlimtalkKind, isMatchAlimtalkKind, isReminder, koreanMobile, kstDayStart, matchEventRegion, nextReminderHour, reminderDecision, type MatchAlimtalkContext, type MatchAlimtalkKind } from './match-alimtalk-policy';

const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;
const KST_MESSAGE_DATE = new Intl.DateTimeFormat('ko-KR', {
  timeZone: 'Asia/Seoul', year: 'numeric', month: '2-digit', day: '2-digit',
  hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
});
const REQUEST = {
  id: true, userId: true, status: true, rawUserInput: true, eventDate: true, eventTime: true, eventLocation: true,
  category: { select: { name: true } }, eventCategory: { select: { name: true } }, user: { select: { name: true } },
} as const;
type RequestInfo = Prisma.MatchRequestGetPayload<{ select: typeof REQUEST }>;
type Job = MatchAlimtalkDelivery & { kind: MatchAlimtalkKind };
type Target = { phone: string; context: MatchAlimtalkContext };
const notice: Record<MatchAlimtalkKind, string> = {
  request_received: '사회자 섭외 신청이 접수되었습니다.',
  pro_message: '사회자 메시지가 도착했습니다.',
  unread_reminder: '아직 확인하지 않은 사회자 메시지가 있습니다.',
  no_reply_reminder: '사회자에게 답장이 필요한 대화가 있습니다.',
  new_quote_request: '새로운 견적 요청이 도착했습니다.',
  customer_reply: '고객의 답장이 도착했습니다.',
  chat_started: '고객과 채팅이 시작되었습니다.',
};

function metadata(value: unknown) {
  return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : {};
}

function validRequest(request: RequestInfo) {
  return request.status !== 'cancelled' && request.status !== 'expired' &&
    !isTestLeadUserId(request.userId) && metadata(request.rawUserInput).suppressedAsTestLead !== true;
}

@Injectable()
export class MatchAlimtalkService implements OnModuleInit {
  private readonly logger = new Logger(MatchAlimtalkService.name);
  private draining = false;
  private queued = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
    private readonly provider: MatchAlimtalkProvider,
  ) {}

  get enabled() { return this.provider.missingSettings().length === 0; }

  onModuleInit() {
    const missing = this.provider.missingSettings();
    if (missing.length) this.logger.log(`Matching Alimtalk inactive (${this.provider.providerName}): ${missing.join(', ')}`);
    else this.logger.log(`Matching Alimtalk enabled (${this.provider.providerName})`);
  }

  private delay(key: string, fallback: number) {
    const minutes = Number(this.config.get<string>(key));
    return (Number.isInteger(minutes) && minutes >= 15 && minutes <= 2880 ? minutes : fallback) * MINUTE;
  }

  private get replyDelay() { return this.delay('NCP_MATCH_NO_REPLY_MINUTES', 1440); }

  async enqueue(kind: 'request_received' | 'new_quote_request' | 'chat_started', userId: string, requestId: string) {
    if (!this.enabled || !userId || !requestId || isTestLeadUserId(userId)) return;
    await this.insert([{ kind, userId, subjectId: requestId, dueAt: new Date() }]);
  }

  async enqueueChat(userId: string, roomId: string, messageId: string) {
    if (!this.enabled || isTestLeadUserId(userId)) return;
    const message = await this.prisma.message.findUnique({
      where: { id: messageId },
      select: { roomId: true, senderId: true, type: true, createdAt: true, isDeleted: true, metadata: true, room: {
        select: { userId: true, proProfile: { select: { userId: true } } },
      } },
    });
    if (!message || message.roomId !== roomId || message.isDeleted || message.type === 'system' ||
        isTestLeadUserId(message.senderId) || Number(metadata(message.metadata).autoReplyPart || 0) > 0) return;
    const kind = chatAlimtalkKind(message.senderId, userId, message.room.userId, message.room.proProfile.userId);
    if (!kind) return;
    const jobs: { kind: MatchAlimtalkKind; userId: string; subjectId: string; dueAt: Date }[] = [
      { kind, userId, subjectId: messageId, dueAt: message.createdAt },
    ];
    if (kind === 'pro_message') {
      jobs.push(
        { kind: 'unread_reminder', userId, subjectId: messageId, dueAt: new Date(message.createdAt.getTime() + this.delay('NCP_MATCH_UNREAD_MINUTES', 60)) },
        { kind: 'no_reply_reminder', userId, subjectId: messageId, dueAt: new Date(message.createdAt.getTime() + this.replyDelay) },
      );
    }
    await this.insert(jobs);
  }

  private async insert(jobs: { kind: MatchAlimtalkKind; userId: string; subjectId: string; dueAt: Date }[]) {
    const data = jobs.filter(job => this.provider.templateCode(job.kind)).map(job => ({ ...job, id: `${job.kind}:${job.userId}:${job.subjectId}` }));
    if (!data.length) return;
    await this.prisma.matchAlimtalkDelivery.createMany({
      data,
      skipDuplicates: true,
    });
    if (this.queued || this.draining) return;
    this.queued = true;
    setImmediate(() => {
      this.queued = false;
      void this.drain();
    });
  }

  @Cron(CronExpression.EVERY_MINUTE)
  async drain() {
    if (!this.enabled || this.draining) return;
    this.draining = true;
    try {
      const jobs = await this.prisma.matchAlimtalkDelivery.findMany({
        where: { status: 'pending', dueAt: { lte: new Date() } },
        orderBy: [{ dueAt: 'asc' }, { id: 'asc' }], take: 40,
      });
      for (let i = 0; i < jobs.length; i += 5) {
        await Promise.all(jobs.slice(i, i + 5).map(async job => {
          if (!isMatchAlimtalkKind(job.kind)) return;
          try { await this.process({ ...job, kind: job.kind }); }
          catch { this.logger.warn(`Matching Alimtalk job processing failed kind=${job.kind}`); }
        }));
      }
    } catch {
      this.logger.warn('Matching Alimtalk delivery queue unavailable');
    } finally {
      this.draining = false;
    }
  }

  @Cron(CronExpression.EVERY_DAY_AT_4AM, { timeZone: 'Asia/Seoul' })
  async cleanHistory() {
    if (!this.enabled) return;
    await this.prisma.matchAlimtalkDelivery.deleteMany({ where: { updatedAt: { lt: new Date(Date.now() - 30 * DAY) } } })
      .catch(() => this.logger.warn('Matching Alimtalk delivery history cleanup failed'));
  }

  private async claim(job: Job, now: Date) {
    // 고객에게 가는 '사회자 메시지 도착'(pro_message) = 고객 한 명에게 하루(한국 날짜) 최대 1회(261217 — 사회자 말마다 가서 너무 많다).
    //   방·사회자 상관없이 그날 첫 번째만 보낸다. 나머지는 1시간 뒤 '안 읽은 메시지 알림'(사회자 수 포함, 하루 1회)이 이어 받는다.
    const dailyLimit = job.kind === 'pro_message';
    const cooldown = isReminder(job.kind) ? DAY : job.kind === 'customer_reply' ? 10 * MINUTE : 0;
    return this.prisma.$transaction(async tx => {
      if (cooldown || dailyLimit) {
        // 사회자에게 가는 고객 답장(customer_reply)은 방마다 따로 센다 — 사회자 한 명 기준으로 세면 10분 안에 두 번째 고객이 말을 걸어도
        //   알림톡이 안 갔다(261201 사장 '자동응답되면 사회자한테 알람이 안 온다'). 같은 방 연타만 10분에 한 번.
        const roomId = job.kind === 'customer_reply'
          ? (await tx.message.findUnique({ where: { id: job.subjectId }, select: { roomId: true } }))?.roomId ?? null
          : null;
        const key = `match-alimtalk:${job.userId}:${job.kind}${roomId ? `:${roomId}` : ''}`;
        await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${key}))`;
        const recent = await tx.matchAlimtalkDelivery.findMany({
          where: { id: { not: job.id }, userId: job.userId, kind: job.kind, status: { in: ['accepted', 'processing'] },
            updatedAt: { gte: dailyLimit ? kstDayStart(now) : new Date(now.getTime() - cooldown) } },
          select: { subjectId: true },
          take: 200,
        });
        const previous = roomId && recent.length
          ? await tx.message.findFirst({ where: { id: { in: recent.map(row => row.subjectId) }, roomId }, select: { id: true } })
          : recent[0];
        if (previous) {
          await tx.matchAlimtalkDelivery.updateMany({ where: { id: job.id, status: 'pending' }, data: { status: 'skipped', reason: dailyLimit ? 'daily_limit' : 'cooldown' } });
          return false;
        }
      }
      const { count } = await tx.matchAlimtalkDelivery.updateMany({
        where: { id: job.id, status: 'pending', dueAt: { lte: now } },
        data: { status: 'processing' },
      });
      return count === 1;
    });
  }

  private async process(job: Job) {
    const now = new Date();
    const reminder = isReminder(job.kind);
    const quietUntil = reminder ? nextReminderHour(now) : null;
    const target = now.getTime() - job.createdAt.getTime() > (reminder ? 3 * DAY : 2 * 60 * MINUTE)
      ? null : quietUntil ?? await this.target(job, now);
    if (target instanceof Date) {
      await this.prisma.matchAlimtalkDelivery.updateMany({ where: { id: job.id, status: 'pending' }, data: { dueAt: target } });
      return;
    }
    if (!target) {
      await this.prisma.matchAlimtalkDelivery.updateMany({ where: { id: job.id, status: 'pending' }, data: { status: 'skipped', reason: 'recipient_or_state_changed' } });
      return;
    }
    if (!(await this.claim(job, now))) return;
    const result = await this.provider.send(job.kind, target.phone, target.context, async () => {
      if (reminder && nextReminderHour(new Date())) return false;
      const latest = await this.target(job, new Date());
      return !!latest && !(latest instanceof Date) && latest.phone === target.phone;
    }).catch(() => ({ status: 'failed', reason: 'processing_error' } as const));
    await this.prisma.matchAlimtalkDelivery.update({
      where: { id: job.id },
      data: {
        status: result.status,
        providerId: result.status === 'accepted' ? result.providerId : null,
        reason: result.status === 'accepted' ? null : result.reason,
      },
    });
    if (result.status === 'failed') this.logger.warn(`Matching Alimtalk ${job.kind}: ${result.reason}${'unknown' in result && result.unknown?.length ? ` (${result.unknown.join(', ')})` : ''}`);
  }

  private context(job: Job, recipientName: string, customerName: string, proName: string, request: RequestInfo | null, path: string,
    details: { roomId?: string; proCount?: number; lastMessageAt?: Date } = {}): MatchAlimtalkContext {
    const raw = metadata(request?.rawUserInput);
    return {
      recipientName, customerName, proName, path, roomId: details.roomId ?? '', requestId: request?.id ?? '',
      category: request?.eventCategory?.name ?? request?.category.name ?? '사회자 섭외',
      eventDate: request?.eventDate?.toISOString().slice(0, 10).replace(/-/g, '.') ?? '미정',
      eventTime: request?.eventTime?.toISOString().slice(11, 16) ?? '미정',
      eventLocation: request?.eventLocation?.trim() || '미정',
      eventRegion: matchEventRegion(raw.eventRegion, raw.region, raw.sido, raw.address, raw.location, request?.eventLocation),
      proCount: details.proCount,
      lastMessageAt: details.lastMessageAt && KST_MESSAGE_DATE.format(details.lastMessageAt),
      notice: notice[job.kind],
    };
  }

  private async unreadProCount(requestId: string, customerId: string) {
    const rooms = await this.prisma.chatRoom.findMany({
      where: {
        matchRequestId: requestId, userId: customerId, userDeletedAt: null, lastMessageId: { not: null },
        members: { some: { userId: customerId, isMuted: false } },
        quotations: { none: { status: 'paid' } },
      },
      select: { lastMessageId: true, proProfileId: true, proProfile: { select: { userId: true } },
        members: { where: { userId: customerId }, select: { lastReadAt: true } } },
    });
    const ids = rooms.flatMap(room => room.lastMessageId ? [room.lastMessageId] : []);
    if (!ids.length) return 1;
    const messages = await this.prisma.message.findMany({
      where: { id: { in: ids }, isDeleted: false, type: { not: 'system' } },
      select: { id: true, senderId: true, createdAt: true },
    });
    const byId = new Map(messages.map(message => [message.id, message]));
    return Math.max(1, new Set(rooms.flatMap(room => {
      const message = room.lastMessageId && byId.get(room.lastMessageId);
      const readAt = room.members[0]?.lastReadAt;
      return message && message.senderId === room.proProfile.userId && (!readAt || readAt < message.createdAt)
        ? [room.proProfileId] : [];
    })).size);
  }

  private async target(job: Job, now: Date): Promise<Target | Date | null> {
    if (isTestLeadUserId(job.userId)) return null;
    const user = await this.prisma.user.findUnique({
      where: { id: job.userId },
      select: {
        phone: true, name: true, isActive: true, isBanned: true, deletedAt: true, mergedToUserId: true,
        notificationSettings: { select: { chatPush: true, systemPush: true } },
      },
    });
    const phone = koreanMobile(user?.phone);
    if (!user?.isActive || user.isBanned || user.deletedAt || user.mergedToUserId || !phone) return null;
    const matchEvent = job.kind === 'request_received' || job.kind === 'new_quote_request' || job.kind === 'chat_started';
    // chat_started 는 새 요청 알림을 대신한다 — 채팅·시스템 알림을 둘 다 끈 사회자에게만 안 보낸다
    if (job.kind === 'chat_started') {
      if (user.notificationSettings?.chatPush === false && user.notificationSettings?.systemPush === false) return null;
    } else {
      const settingKey = job.kind === 'request_received' || job.kind === 'new_quote_request' ? 'systemPush' : 'chatPush';
      if (user.notificationSettings?.[settingKey] === false) return null;
    }
    if (matchEvent) {
      const request = await this.prisma.matchRequest.findUnique({ where: { id: job.subjectId }, select: REQUEST });
      if (!request || !validRequest(request)) return null;
      if (job.kind === 'request_received' ? request.userId !== job.userId : request.userId === job.userId) return null;
      if (job.kind === 'chat_started') {
        // 이 요청으로 열린 이 사회자의 방 — 방을 지웠거나·알림을 껐거나·이미 방을 열어 봤으면 보내지 않는다
        const room = await this.prisma.chatRoom.findFirst({
          where: { matchRequestId: request.id, proProfile: { userId: job.userId } },
          select: { id: true, proDeletedAt: true, members: { where: { userId: job.userId }, select: { isMuted: true, lastReadAt: true } } },
        });
        const member = room?.members[0];
        if (!room || room.proDeletedAt || !member || member.isMuted) return null;
        if (member.lastReadAt && member.lastReadAt >= job.createdAt) return null;
        return { phone, context: this.context(job, user.name, request.user.name, user.name, request, `/chat/${encodeURIComponent(room.id)}`, { roomId: room.id }) };
      }
      if (job.kind === 'new_quote_request') {
        const delivery = await this.prisma.matchDelivery.findFirst({
          where: { matchRequestId: request.id, proProfile: { userId: job.userId }, status: { in: ['pending', 'viewed', 'replied'] } }, select: { id: true },
        });
        if (!delivery) return null;
      }
      const path = job.kind === 'request_received' ? '/inquiries' : '/pro-dashboard/inquiries';
      let proCount: number | undefined;
      if (job.kind === 'request_received' && this.provider.usesSolapi(job.kind)) {
        const recipients = await this.prisma.matchDelivery.findMany({
          where: { matchRequestId: request.id }, select: { proProfileId: true }, distinct: ['proProfileId'],
        });
        proCount = recipients.length;
        if (!proCount) return null;
      }
      return { phone, context: this.context(job, user.name, request.user.name, job.kind === 'new_quote_request' ? user.name : '사회자', request, path, { proCount }) };
    }

    const message = await this.prisma.message.findUnique({
      where: { id: job.subjectId },
      select: { id: true, senderId: true, createdAt: true, isDeleted: true, type: true, metadata: true,
        room: { select: { id: true, userId: true, userDeletedAt: true, proDeletedAt: true,
          user: { select: { name: true } }, proProfile: { select: { userId: true, user: { select: { name: true } } } },
          matchRequest: { select: REQUEST },
          members: { where: { userId: job.userId }, select: { isMuted: true, lastReadAt: true } },
        } },
      },
    });
    if (!message || message.isDeleted || message.type === 'system' || isTestLeadUserId(message.senderId)) return null;
    const { room } = message;
    if (room.matchRequest && !validRequest(room.matchRequest)) return null;
    const senderKind = chatAlimtalkKind(message.senderId, job.userId, room.userId, room.proProfile.userId);
    if (senderKind !== (isReminder(job.kind) ? 'pro_message' : job.kind)) return null;
    if (job.userId === room.userId ? room.userDeletedAt : room.proDeletedAt) return null;
    const member = room.members[0];
    if (!member || member.isMuted) return null;

    let lastMessageAt = message.createdAt;
    if (isReminder(job.kind)) {
      const [latest, paid] = await Promise.all([
        this.prisma.message.findFirst({
          where: { roomId: room.id, isDeleted: false, type: { not: 'system' } },
          orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], select: { id: true, senderId: true, createdAt: true, metadata: true },
        }),
        this.prisma.quotation.findFirst({ where: { chatRoomId: room.id, status: 'paid' }, select: { id: true } }),
      ]);
      if (!latest || paid || latest.senderId !== message.senderId) return null;
      lastMessageAt = latest.createdAt;
      const latestMeta = metadata(latest.metadata);
      // A segmented automated reply belongs to the first message for scheduling.
      const sameReply = Number(latestMeta.autoReplyPart || 0) > 0 && latestMeta.autoReplyId &&
        latestMeta.autoReplyId === metadata(message.metadata).autoReplyId &&
        Math.abs(latest.createdAt.getTime() - message.createdAt.getTime()) < MINUTE;
      if (latest.id !== message.id && !sameReply) return null;
      if (sameReply && await this.prisma.message.findFirst({
        where: { roomId: room.id, senderId: job.userId, createdAt: { gt: message.createdAt }, type: { not: 'system' }, isDeleted: false }, select: { id: true },
      })) return null;
      const readAt = member.lastReadAt && member.lastReadAt >= latest.createdAt ? member.lastReadAt : null;
      if (job.kind === 'no_reply_reminder' && !readAt) return new Date(now.getTime() + 60 * MINUTE);
      const decision = reminderDecision(job.kind, readAt, now, this.replyDelay);
      if (decision !== 'send') return decision === 'skip' ? null : decision;
    } else if (member.lastReadAt && member.lastReadAt >= message.createdAt) {
      return null;
    }
    const proCount = job.kind === 'unread_reminder' && this.provider.usesSolapi(job.kind)
      ? room.matchRequest ? await this.unreadProCount(room.matchRequest.id, job.userId) : 1
      : undefined;
    return { phone, context: this.context(job, user.name, room.user.name, room.proProfile.user.name, room.matchRequest, `/chat/${encodeURIComponent(room.id)}`, { roomId: room.id, proCount, lastMessageAt }) };
  }
}
