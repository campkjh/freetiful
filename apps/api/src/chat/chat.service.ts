import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  OnModuleInit,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationService } from '../notification/notification.service';
import { ChatReplySuggestService, type ReplyRole, type ReplyTurn } from './chat-reply-suggest.service';
import { ImageService } from '../image/image.service';
import { VideoCompressService } from '../image/video-compress.service';
import { Cron, CronExpression } from '@nestjs/schedule';
import { ChatRealtimeService } from './chat-realtime.service';
import { AutoReplyService } from '../auto-reply/auto-reply.service';
import { FIXED_REPLY_KEY, fixedReplyFor, isHumanProMessage } from '../auto-reply/fixed-reply';
import { customerContactMethod, rawForPro, sharedCustomerPhone } from '../match/quick-match.config';
import { isTestLeadUserId } from '../match/test-lead';
import { CONTACT_BLOCK_CODE, CONTACT_KINDS_ALLOWED_AFTER_PAYMENT, PRO_SUSPENDED_CODE, checkOutboundContact, contactBlockMessage } from './contact-guard';
import { VOICE_MAX_BYTES, looksLikeVoiceUpload, normalizeVoiceMime, transcodeVoiceToM4a } from './chat-voice';
import {
  CreateChatRoomDto,
  CreateRoomAsProDto,
  SendMessageDto,
  EditMessageDto,
  ReactToMessageDto,
  CreateFrequentMessageDto,
  UpdateFrequentMessageDto,
  ChatRoomQueryDto,
  MessageQueryDto,
  PhotoGalleryQueryDto,
} from './dto/chat.dto';

/**
 * 위치 메시지 metadata 정리(261012) — DTO 는 metadata 안쪽을 검사하지 않고 소켓 경로는 검증이 아예 없다.
 * address:{} 같은 값이 그대로 저장되면 받는 쪽 위치 카드가 터져 방이 열리지 않았다.
 * 장소명·주소 = 200자 안쪽 글자만, 좌표 = 유한한 숫자만(옛 앱의 숫자 글자 좌표는 숫자로). 다른 키(clientMessageId 등)는 그대로.
 */
function sanitizeLocationMetadata(meta: Record<string, unknown>): Record<string, unknown> {
  const out: Record<string, unknown> = { ...meta };
  for (const key of ['placeName', 'address'] as const) {
    const v = out[key];
    const text = typeof v === 'string' ? v.trim().slice(0, 200) : '';
    if (text) out[key] = text;
    else delete out[key];
  }
  for (const key of ['latitude', 'longitude'] as const) {
    const v = out[key];
    const n = typeof v === 'number' ? v : typeof v === 'string' && v.trim() ? Number(v) : NaN;
    if (Number.isFinite(n)) out[key] = n;
    else delete out[key];
  }
  return out;
}

@Injectable()
export class ChatService implements OnModuleInit {
  constructor(
    private prisma: PrismaService,
    private notificationService: NotificationService,
    private imageService: ImageService,
    private chatRealtimeService: ChatRealtimeService,
    private videoCompress: VideoCompressService,
    private autoReplyService: AutoReplyService,
    private replySuggest: ChatReplySuggestService,
  ) {}

  private roomCache = new Map<string, { data: any; ts: number }>();
  private CACHE_TTL = 10_000; // 실시간 이벤트로 갱신하고, 목록 API는 짧게 버퍼링
  private repairCache = new Map<string, number>(); // userId → last repair ts
  private REPAIR_THROTTLE = 30 * 60_000; // 30분 (한 번 repair 후 30분 동안은 skip)
  private participantCache = new Map<string, { ids: string[]; ts: number }>();
  private PARTICIPANT_CACHE_TTL = 10 * 60_000;
  private roomParticipantCache = new Map<string, { ids: string[]; ts: number }>();
  private ROOM_PARTICIPANT_CACHE_TTL = 10 * 60_000;
  private membershipCache = new Map<string, number>();
  private MEMBERSHIP_CACHE_TTL = 5 * 60_000;
  private recentClientMessageCache = new Map<string, { data: any; ts: number }>();
  private RECENT_CLIENT_MESSAGE_TTL = 2 * 60_000;

  onModuleInit() {
    this.ensurePerformanceIndexes().catch(() => undefined);
  }

  private async ensurePerformanceIndexes() {
    await Promise.allSettled([
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "chat_room_members_userId_roomId_idx" ON "chat_room_members" ("userId", "roomId")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "messages_senderId_roomId_createdAt_idx" ON "messages" ("senderId", "roomId", "createdAt")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "messages_roomId_isDeleted_createdAt_idx" ON "messages" ("roomId", "isDeleted", "createdAt")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "chat_rooms_userId_lastMessageAt_idx" ON "chat_rooms" ("userId", "lastMessageAt")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "chat_rooms_proProfileId_lastMessageAt_idx" ON "chat_rooms" ("proProfileId", "lastMessageAt")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "chat_rooms_matchRequestId_idx" ON "chat_rooms" ("matchRequestId")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "pro_categories_categoryId_proProfileId_idx" ON "pro_categories" ("categoryId", "proProfileId")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "match_deliveries_matchRequestId_proProfileId_idx" ON "match_deliveries" ("matchRequestId", "proProfileId")',
      ),
      this.prisma.$executeRawUnsafe(
        'CREATE INDEX CONCURRENTLY IF NOT EXISTS "match_deliveries_proProfileId_status_deliveredAt_idx" ON "match_deliveries" ("proProfileId", "status", "deliveredAt" DESC)',
      ),
    ]);
  }

  private getRoomCached(key: string) {
    const hit = this.roomCache.get(key);
    return hit && Date.now() - hit.ts < this.CACHE_TTL ? hit.data : null;
  }

  private setRoomCached(key: string, data: any) {
    // 빈 결과는 캐시하지 않는다 — 일시적 빈 응답이 60초 동안 굳혀져
    // 채팅 리스트가 통째로 안 보이는 현상을 막기 위함.
    const dataArr = Array.isArray(data?.data) ? data.data : Array.isArray(data) ? data : null;
    if (dataArr && dataArr.length === 0) return;
    this.roomCache.set(key, { data, ts: Date.now() });
    if (this.roomCache.size > 100) {
      const oldest = this.roomCache.keys().next().value;
      if (oldest) this.roomCache.delete(oldest);
    }
  }

  /** 백그라운드에서 repair 실행 — 응답을 막지 않고 다음 요청 때 캐시 invalidate 되도록 */
  private maybeBackgroundRepair(userId: string) {
    Promise.resolve().then(() => this.ensureRoomsRepaired(userId).catch(() => undefined));
  }

  /** 특정 유저의 룸 목록 캐시 무효화 (새 룸 생성/메시지 전송 시 호출) */
  private invalidateRoomsCache(userId: string) {
    this.repairCache.delete(userId);
    this.participantCache.delete(userId);
    this.participantCache.delete(`legacy:${userId}`);
    for (const key of this.roomCache.keys()) {
      if (key.startsWith(`rooms:${userId}:`) || key.includes(`"userId":"${userId}"`)) {
        this.roomCache.delete(key);
      }
    }
  }

  /** 목록 캐시만 비운다(참여자·repair 캐시는 그대로) — 읽음 처리처럼 자주 불리는 곳용 */
  private invalidateRoomsListCache(userId: string) {
    for (const key of this.roomCache.keys()) {
      if (key.startsWith(`rooms:${userId}:`)) this.roomCache.delete(key);
    }
  }

  private cacheRoomParticipants(roomId: string, userIds: Array<string | null | undefined>) {
    const ids = Array.from(new Set(userIds.filter(Boolean) as string[]));
    if (ids.length > 0) {
      this.roomParticipantCache.set(roomId, { ids, ts: Date.now() });
      for (const userId of ids) this.cacheMembership(roomId, userId);
    }
    return ids;
  }

  private cacheMembership(roomId: string, userId: string) {
    const key = `${roomId}:${userId}`;
    this.membershipCache.set(key, Date.now());
    if (this.membershipCache.size > 2000) {
      const oldest = this.membershipCache.keys().next().value;
      if (oldest) this.membershipCache.delete(oldest);
    }
  }

  private hasCachedMembership(roomId: string, userId: string) {
    const key = `${roomId}:${userId}`;
    const ts = this.membershipCache.get(key);
    if (!ts) return false;
    if (Date.now() - ts > this.MEMBERSHIP_CACHE_TTL) {
      this.membershipCache.delete(key);
      return false;
    }
    return true;
  }

  private getRecentClientMessage(cacheKey: string) {
    const hit = this.recentClientMessageCache.get(cacheKey);
    if (!hit) return null;
    if (Date.now() - hit.ts > this.RECENT_CLIENT_MESSAGE_TTL) {
      this.recentClientMessageCache.delete(cacheKey);
      return null;
    }
    return hit.data;
  }

  private setRecentClientMessage(cacheKey: string, data: any) {
    this.recentClientMessageCache.set(cacheKey, { data, ts: Date.now() });
    if (this.recentClientMessageCache.size > 500) {
      const oldest = this.recentClientMessageCache.keys().next().value;
      if (oldest) this.recentClientMessageCache.delete(oldest);
    }
  }

  private acceptMatchDeliveryInBackground(
    delivery: { id: string; matchRequestId: string; status: string } | null,
    customerUserId: string,
    proUserId: string,
  ) {
    if (!delivery || !['pending', 'viewed'].includes(delivery.status)) return;
    this.prisma.matchDelivery.updateMany({
      where: { id: delivery.id, status: { in: ['pending', 'viewed'] } },
      data: { status: 'replied', repliedAt: new Date() },
    }).then(() => {
      this.invalidateRoomsCache(customerUserId);
      this.invalidateRoomsCache(proUserId);
      this.chatRealtimeService.emitMatchUpdated([customerUserId, proUserId], {
        kind: 'match-request-accepted',
        matchDeliveryId: delivery.id,
        matchRequestId: delivery.matchRequestId,
      });
    }).catch(() => undefined);
  }

  private async findLegacyChatUserIds(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: {
        id: true,
        name: true,
        email: true,
        authProviders: {
          select: { provider: true, providerUserId: true, providerEmail: true },
        },
      },
    });
    if (!user) return [];

    const identifiers = new Set<string>();
    for (const provider of user.authProviders) {
      if (provider.provider !== 'kakao') continue;
      const providerUserId = provider.providerUserId?.trim();
      if (!providerUserId) continue;
      identifiers.add(`kakao_${providerUserId}`);
      identifiers.add(`kakao_${providerUserId}@kakao.freetiful.com`);
      identifiers.add(`${providerUserId}@kakao.freetiful.com`);
      if (providerUserId.startsWith('kakao_')) {
        identifiers.add(providerUserId);
        identifiers.add(`${providerUserId}@kakao.freetiful.com`);
      }
    }
    for (const value of [user.id, user.email, user.name]) {
      const raw = value?.trim();
      if (!raw) continue;
      const local = raw.split('@')[0];
      if (!local.startsWith('kakao_')) continue;
      identifiers.add(local);
      identifiers.add(`${local}@kakao.freetiful.com`);
      identifiers.add(local.replace(/^kakao_/, ''));
      identifiers.add(`${local.replace(/^kakao_/, '')}@kakao.freetiful.com`);
    }

    const candidates = Array.from(identifiers).filter((value) => value && value !== user.email && value !== user.id);
    if (candidates.length === 0) return [];

    const legacyUsers = await this.prisma.user.findMany({
      where: {
        id: { not: userId },
        OR: [
          { id: { in: candidates } },
          { email: { in: candidates } },
          { name: { in: candidates } },
        ],
      },
      select: { id: true },
      take: 20,
    });
    return legacyUsers.map((legacyUser) => legacyUser.id);
  }

  private async getChatParticipantUserIds(userId: string, options: { includeLegacy?: boolean } = {}) {
    const includeLegacy = options.includeLegacy === true;
    const cacheKey = includeLegacy ? `legacy:${userId}` : userId;
    const cached = this.participantCache.get(cacheKey);
    if (cached && Date.now() - cached.ts < this.PARTICIPANT_CACHE_TTL) return cached.ids;

    if (!includeLegacy) {
      const ids = [userId];
      this.participantCache.set(cacheKey, { ids, ts: Date.now() });
      return ids;
    }

    const legacyUserIds = await this.findLegacyChatUserIds(userId);
    const ids = Array.from(new Set([userId, ...legacyUserIds].filter(Boolean)));
    this.participantCache.set(cacheKey, { ids, ts: Date.now() });
    return ids;
  }

  private fastChatRoomParticipantWhere(participantUserIds: string[]) {
    return [
      { userId: { in: participantUserIds } },
      { proProfile: { userId: { in: participantUserIds } } },
      { members: { some: { userId: { in: participantUserIds } } } },
    ];
  }

  private chatRoomParticipantWhere(participantUserIds: string[]) {
    return [
      { userId: { in: participantUserIds } },
      { proProfile: { userId: { in: participantUserIds } } },
      { members: { some: { userId: { in: participantUserIds } } } },
      { messages: { some: { senderId: { in: participantUserIds } } } },
      { quotations: { some: { userId: { in: participantUserIds } } } },
      { matchRequest: { is: { userId: { in: participantUserIds } } } },
    ];
  }

  private chatRoomVisibleWhere(participantUserIds: string[]) {
    return {
      OR: [
        { userId: { in: participantUserIds }, userDeletedAt: null },
        { proProfile: { userId: { in: participantUserIds } }, proDeletedAt: null },
        {
          AND: [
            {
              OR: [
                { members: { some: { userId: { in: participantUserIds } } } },
                { messages: { some: { senderId: { in: participantUserIds } } } },
                { quotations: { some: { userId: { in: participantUserIds } } } },
                { matchRequest: { is: { userId: { in: participantUserIds } } } },
              ],
            },
            { userDeletedAt: null },
            { proDeletedAt: null },
          ],
        },
      ],
    };
  }

  private fastChatRoomVisibleWhere(participantUserIds: string[]) {
    return {
      OR: [
        { userId: { in: participantUserIds }, userDeletedAt: null },
        { proProfile: { userId: { in: participantUserIds } }, proDeletedAt: null },
        {
          AND: [
            { members: { some: { userId: { in: participantUserIds } } } },
            { userDeletedAt: null },
            { proDeletedAt: null },
          ],
        },
      ],
    };
  }

  private async refreshRoomLastVisibleMessage(roomId: string) {
    const latestVisible = await this.prisma.message.findFirst({
      where: { roomId, isDeleted: false },
      orderBy: { createdAt: 'desc' },
      select: { id: true, createdAt: true },
    });

    await this.prisma.chatRoom.update({
      where: { id: roomId },
      data: {
        lastMessageId: latestVisible?.id ?? null,
        lastMessageAt: latestVisible?.createdAt ?? null,
      },
    });
  }

  private async ensureRoomsRepaired(userId: string) {
    const last = this.repairCache.get(userId) || 0;
    if (Date.now() - last <= this.REPAIR_THROTTLE) return;
    this.repairCache.set(userId, Date.now());
    await this.repairRoomsForUser(userId);
    await this.reviveRoomsWithNewerMessagesForUser(userId);
  }

  private async getRoomParticipantUserIds(roomId: string) {
    const cached = this.roomParticipantCache.get(roomId);
    if (cached && Date.now() - cached.ts < this.ROOM_PARTICIPANT_CACHE_TTL) return cached.ids;

    const room = await this.prisma.chatRoom.findUnique({
      where: { id: roomId },
      select: {
        userId: true,
        proProfile: { select: { userId: true } },
        matchRequest: { select: { userId: true } },
        members: { select: { userId: true } },
      },
    });
    if (!room) return [];

    return this.cacheRoomParticipants(roomId, [
      room.userId,
      room.proProfile?.userId,
      room.matchRequest?.userId,
      ...room.members.map((member) => member.userId),
    ]);
  }

  private async mergeLegacyChatData(fromUserId: string, toUserId: string) {
    if (fromUserId === toUserId) return false;

    let changed = false;
    const rooms = await this.prisma.chatRoom.findMany({
      where: {
        OR: [
          ...this.chatRoomParticipantWhere([fromUserId]),
        ],
      },
      select: {
        id: true,
        userId: true,
        proProfile: { select: { userId: true } },
      },
      take: 500,
    });
    if (rooms.length === 0) return false;

    const roomIds = rooms.map((room) => room.id);
    const existingToMembers = await this.prisma.chatRoomMember.findMany({
      where: { userId: toUserId, roomId: { in: roomIds } },
      select: { roomId: true },
    });
    const alreadyIn = new Set(existingToMembers.map((member) => member.roomId));

    await this.prisma.$transaction(async (tx) => {
      if (alreadyIn.size > 0) {
        const deleted = await tx.chatRoomMember.deleteMany({
          where: { userId: fromUserId, roomId: { in: Array.from(alreadyIn) } },
        });
        changed ||= deleted.count > 0;
      }

      const memberUpdate = await tx.chatRoomMember.updateMany({
        where: { userId: fromUserId, roomId: { in: roomIds } },
        data: { userId: toUserId },
      });
      changed ||= memberUpdate.count > 0;

      const roomUpdate = await tx.chatRoom.updateMany({
        where: { userId: fromUserId },
        data: { userId: toUserId, userDeletedAt: null },
      });
      changed ||= roomUpdate.count > 0;

      const messageUpdate = await tx.message.updateMany({
        where: { senderId: fromUserId, roomId: { in: roomIds } },
        data: { senderId: toUserId },
      });
      changed ||= messageUpdate.count > 0;

      await tx.chatRoomMember.createMany({
        data: rooms.flatMap((room) => {
          const memberIds = Array.from(new Set([toUserId, room.proProfile.userId].filter(Boolean)));
          return memberIds.map((memberId) => ({ roomId: room.id, userId: memberId }));
        }),
        skipDuplicates: true,
      });
    });

    for (const room of rooms) {
      this.invalidateRoomsCache(room.userId);
      this.invalidateRoomsCache(room.proProfile.userId);
    }
    this.invalidateRoomsCache(fromUserId);
    this.invalidateRoomsCache(toUserId);
    return changed;
  }

  private async repairRoomsForUser(userId: string) {
    const participantUserIds = await this.getChatParticipantUserIds(userId, { includeLegacy: true });
    for (const legacyUserId of participantUserIds.filter((id) => id !== userId)) {
      await this.mergeLegacyChatData(legacyUserId, userId).catch(() => false);
    }

    const rooms = await this.prisma.chatRoom.findMany({
      where: {
        OR: this.chatRoomParticipantWhere(participantUserIds),
      },
      select: {
        id: true,
        userId: true,
        proProfileId: true,
        lastMessageId: true,
        lastMessageAt: true,
        userDeletedAt: true,
        proDeletedAt: true,
        proProfile: { select: { userId: true } },
        matchRequest: { select: { userId: true } },
        quotations: {
          where: { userId: { in: participantUserIds } },
          take: 1,
          select: { userId: true },
        },
        members: { select: { userId: true } },
        messages: {
          orderBy: { createdAt: 'desc' },
          take: 1,
          select: { id: true, senderId: true, createdAt: true },
        },
      },
      take: 500,
    });

    const roomsWithParticipantMessages = rooms.length > 0
      ? new Set((await this.prisma.message.findMany({
          where: {
            roomId: { in: rooms.map((room) => room.id) },
            senderId: { in: participantUserIds },
          },
          select: { roomId: true },
          distinct: ['roomId'],
        })).map((message) => message.roomId))
      : new Set<string>();

    const writes: Promise<unknown>[] = [];
    for (const room of rooms) {
      const hasParticipantMessage = roomsWithParticipantMessages.has(room.id);
      const userSideBelongsToCurrent = participantUserIds.includes(room.userId);
      const proSideBelongsToCurrent = participantUserIds.includes(room.proProfile.userId);
      const requestSideBelongsToCurrent = Boolean(
        (room.matchRequest?.userId && participantUserIds.includes(room.matchRequest.userId)) ||
        room.quotations.some((quotation) => participantUserIds.includes(quotation.userId)),
      );
      const shouldMoveCustomerSideToCurrent =
        userSideBelongsToCurrent ||
        requestSideBelongsToCurrent ||
        (hasParticipantMessage && !proSideBelongsToCurrent);
      const effectiveCustomerUserId = shouldMoveCustomerSideToCurrent ? userId : room.userId;
      const effectiveProUserId = proSideBelongsToCurrent ? userId : room.proProfile.userId;
      const expectedMembers = Array.from(new Set([effectiveCustomerUserId, effectiveProUserId].filter(Boolean)));
      const existingMembers = new Set(room.members.map((member) => member.userId));
      const missingMembers = expectedMembers.filter((memberId) => !existingMembers.has(memberId));
      if (missingMembers.length > 0) {
        writes.push(this.prisma.chatRoomMember.createMany({
          data: missingMembers.map((memberId) => ({ roomId: room.id, userId: memberId })),
          skipDuplicates: true,
        }));
      }

      const latest = room.messages[0];
      if (!latest) continue;

      const updateData: any = {};
      if (shouldMoveCustomerSideToCurrent && room.userId !== userId) {
        updateData.userId = userId;
      }
      if (!room.lastMessageAt || latest.createdAt.getTime() > room.lastMessageAt.getTime()) {
        updateData.lastMessageId = latest.id;
        updateData.lastMessageAt = latest.createdAt;
      }
      if (shouldMoveCustomerSideToCurrent && room.userDeletedAt) {
        updateData.userDeletedAt = null;
      }
      if (proSideBelongsToCurrent && room.proDeletedAt) {
        updateData.proDeletedAt = null;
      }
      if (Object.keys(updateData).length > 0) {
        writes.push(this.prisma.chatRoom.update({
          where: { id: room.id },
          data: updateData,
        }));
      }
    }

    if (writes.length === 0) return;
    await Promise.all(writes);
    for (const room of rooms) {
      this.invalidateRoomsCache(room.userId);
      this.invalidateRoomsCache(room.proProfile.userId);
    }
  }

  private async reviveRoomsWithNewerMessagesForUser(userId: string) {
    const candidates = await this.prisma.chatRoom.findMany({
      where: {
        members: { some: { userId } },
        OR: [
          { userId, userDeletedAt: { not: null } },
          { proProfile: { userId }, proDeletedAt: { not: null } },
        ],
      },
      select: {
        id: true,
        userId: true,
        userDeletedAt: true,
        proDeletedAt: true,
        lastMessageAt: true,
        proProfile: { select: { userId: true } },
      },
      take: 100,
    });

    const updates = candidates
      .map((room) => {
        const lastMessageAt = room.lastMessageAt?.getTime();
        if (!lastMessageAt) return null;
        if (room.userId === userId && room.userDeletedAt && lastMessageAt > room.userDeletedAt.getTime()) {
          return this.prisma.chatRoom.update({
            where: { id: room.id },
            data: { userDeletedAt: null },
          });
        }
        if (room.proProfile.userId === userId && room.proDeletedAt && lastMessageAt > room.proDeletedAt.getTime()) {
          return this.prisma.chatRoom.update({
            where: { id: room.id },
            data: { proDeletedAt: null },
          });
        }
        return null;
      })
      .filter(Boolean) as Promise<unknown>[];

    if (updates.length === 0) return;
    await Promise.all(updates);
    this.invalidateRoomsCache(userId);
  }

  // ─── Chat Rooms ──────────────────────────────────────────────────────────

  async createRoom(userId: string, dto: CreateChatRoomDto) {
    // 자기 자신과 채팅방 만들지 못하게 방어 (프로 본인이 자기 상세페이지를 본 경우)
    const targetPro = await this.prisma.proProfile.findUnique({
      where: { id: dto.proProfileId },
      select: { userId: true },
    });
    if (!targetPro) throw new NotFoundException('전문가를 찾을 수 없습니다');
    if (targetPro.userId === userId) {
      throw new NotFoundException('본인과는 채팅을 시작할 수 없습니다');
    }
    // 점검용 테스트 계정(match/test-lead)은 사회자와 대화를 열 수 없다 — 방을 만들면 사회자에게 인사말·알림·알림톡이 간다(261008 사장 '테스트는 사회자에게 연락 안 가게')
    if (isTestLeadUserId(userId)) {
      throw new BadRequestException('테스트 계정은 사회자와 대화를 시작할 수 없어요');
    }

    const participantUserIds = await this.getChatParticipantUserIds(userId);

    // 기존 룸 체크 + 필요한 joins을 한 번에 가져옴 (삭제 표시된 방도 재문의 시 복구)
    const existingWithJoins = await this.prisma.chatRoom.findFirst({
      where: {
        proProfileId: dto.proProfileId,
        OR: this.fastChatRoomParticipantWhere(participantUserIds),
      },
      include: {
        proProfile: {
          include: {
            user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
            images: { where: { isPrimary: true }, take: 1 },
          },
        },
        user: { select: { id: true, name: true, profileImageUrl: true } },
        members: { where: { userId } },
      },
    });
    if (existingWithJoins) {
      await this.prisma.chatRoom.update({
        where: { id: existingWithJoins.id },
        data: {
          userId,
          userDeletedAt: null,
          proDeletedAt: null,
        },
      });
      await this.prisma.chatRoomMember.createMany({
        data: [
          { roomId: existingWithJoins.id, userId },
          { roomId: existingWithJoins.id, userId: existingWithJoins.proProfile.userId },
        ],
        skipDuplicates: true,
      });
      this.invalidateRoomsCache(userId);
      this.invalidateRoomsCache(existingWithJoins.proProfile.userId);
      this.cacheRoomParticipants(existingWithJoins.id, [userId, existingWithJoins.proProfile.userId]);

      const isProUser = existingWithJoins.proProfile.userId === userId;
      const otherUser = isProUser
        ? existingWithJoins.user
        : {
            id: existingWithJoins.proProfile.user.id,
            name: existingWithJoins.proProfile.user.name,
            profileImageUrl:
              existingWithJoins.proProfile.user.profileImageUrl ??
              existingWithJoins.proProfile.images[0]?.imageUrl,
            isActive: existingWithJoins.proProfile.user.isActive,
          };
      return {
        id: existingWithJoins.id,
        otherUser,
        unreadCount: existingWithJoins.members[0]?.unreadCount ?? 0,
        proProfileId: existingWithJoins.proProfileId,
        iAmPro: isProUser,
        matchRequestId: existingWithJoins.matchRequestId,
        latestQuotationStatus: null,
      };
    }

    // 신규 룸 생성 - user 정보도 함께 fetch (병렬)
    const [pro, inquiryUser] = await Promise.all([
      this.prisma.proProfile.findUnique({
        where: { id: dto.proProfileId },
        include: {
          user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
          images: { where: { isPrimary: true }, take: 1 },
        },
      }),
      this.prisma.user.findUnique({
        where: { id: userId },
        select: { name: true },
      }),
    ]);
    if (!pro) throw new NotFoundException('전문가를 찾을 수 없습니다');

    const room = await this.prisma.chatRoom.create({
      data: {
        userId,
        proProfileId: dto.proProfileId,
        matchRequestId: dto.matchRequestId,
        members: {
          createMany: {
            data: [
              { userId },
              { userId: pro.userId },
            ],
          },
        },
      },
    });
    const systemMessage = await this.prisma.message.create({
      data: {
        roomId: room.id,
        senderId: userId,
        type: 'system',
        content: '견적 요청으로 대화가 시작되었습니다.',
      },
      select: { id: true, createdAt: true },
    });
    await this.prisma.chatRoom.update({
      where: { id: room.id },
      data: { lastMessageId: systemMessage.id, lastMessageAt: systemMessage.createdAt },
    });

    // 사회자 인사말 자동응답 — 첫 문의에 몇 시간씩 답이 없는 게 이탈의 가장 큰 이유였다.
    // 사회자가 따로 적어 두지 않았으면 기본 문구로 나간다. 실패해도 방 생성은 그대로 진행.
    this.sendGreetingInBackground(room.id, dto.proProfileId, pro.userId, pro.user.name);

    // 룸 목록 캐시 무효화 (고객 + 전문가 양쪽)
    this.invalidateRoomsCache(userId);
    this.invalidateRoomsCache(pro.userId);
    this.cacheRoomParticipants(room.id, [userId, pro.userId]);

    // 새 문의 알림 → 전문가에게 (fire-and-forget)
    // 섭외요청(matchRequest)에서 시작된 견적이면 채팅방이 아니라 새요청 목록으로 보낸다 —
    // 전문가가 요청 내용을 먼저 보고 수락/거절할 수 있어야 한다.
    // 새요청 목록은 matchDelivery 만 렌더하므로(GET /match/pro/requests), matchRequest 가 없는
    // 순수 채팅 문의는 그대로 채팅방으로 보낸다. 안 그러면 빈 목록에 떨어진다.
    this.notificationService.createNotification(
      pro.userId,
      'chat' as any,
      '새 문의가 도착했습니다 💬',
      `${inquiryUser?.name || '고객'}님이 채팅 문의를 보냈습니다.`,
      dto.matchRequestId
        ? { roomId: room.id, matchRequestId: dto.matchRequestId, url: '/pro-dashboard/inquiries', matchAlimtalkEvent: 'room_opened' }
        : { roomId: room.id, matchAlimtalkEvent: 'room_opened' },
    ).catch(() => {});

    // 추가 쿼리 없이 응답 조립 (이미 pro join을 받아놨음)
    return {
      id: room.id,
      otherUser: {
        id: pro.user.id,
        name: pro.user.name,
        profileImageUrl: pro.user.profileImageUrl ?? pro.images[0]?.imageUrl,
        isActive: pro.user.isActive,
      },
      unreadCount: 0,
      proProfileId: room.proProfileId,
      iAmPro: false, // createRoom 호출자는 항상 고객 측 (proProfile.userId === userId 면 위에서 차단됨)
      matchRequestId: room.matchRequestId,
      latestQuotationStatus: null,
    };
  }

  /** 전문가가 매칭 요청을 받고 먼저 고객에게 채팅을 거는 경우 */
  async createRoomAsPro(proUserId: string, dto: CreateRoomAsProDto) {
    // 호출자의 proProfile 확인
    const proProfile = await this.prisma.proProfile.findUnique({
      where: { userId: proUserId },
      select: {
        id: true,
        userId: true,
        user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
        images: { where: { isPrimary: true }, take: 1 },
      },
    });
    if (!proProfile) throw new ForbiddenException('전문가 프로필이 없습니다');
    if (proProfile.userId === dto.customerUserId) {
      throw new BadRequestException('본인과는 채팅을 시작할 수 없습니다');
    }

    // 순차 조회 — Supabase 작은 커넥션 풀에서 동시(Promise.all) 쿼리는 풀 고갈→P2024 타임아웃(500) 유발.
    // 딜리버리 select 에 고객 user 까지 포함해 별도 customer 조회(아래)는 제거(왕복 1회 절약, 동시성 증가 없음).
    const deliveryToAccept = (dto.matchDeliveryId || dto.matchRequestId)
      ? await this.prisma.matchDelivery.findFirst({
          where: {
            ...(dto.matchDeliveryId ? { id: dto.matchDeliveryId } : {}),
            ...(dto.matchRequestId ? { matchRequestId: dto.matchRequestId } : {}),
            proProfileId: proProfile.id,
          },
          select: {
            id: true,
            matchRequestId: true,
            status: true,
            matchRequest: {
              select: {
                userId: true,
                user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
              },
            },
          },
        })
      : null;
    if (dto.matchDeliveryId || dto.matchRequestId) {
      if (!deliveryToAccept) {
        throw new ForbiddenException('해당 매칭 요청에 대한 권한이 없습니다');
      }
      if (deliveryToAccept.matchRequest.userId !== dto.customerUserId) {
        throw new ForbiddenException('요청 고객 정보가 일치하지 않습니다');
      }
    }
    const effectiveMatchRequestId = dto.matchRequestId ?? deliveryToAccept?.matchRequestId;

    const customerParticipantUserIds = await this.getChatParticipantUserIds(dto.customerUserId);
    const existing = await this.prisma.chatRoom.findFirst({
      where: {
        proProfileId: proProfile.id,
        OR: this.fastChatRoomParticipantWhere(customerParticipantUserIds),
      },
      include: {
        user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
        members: { where: { userId: proUserId } },
      },
    });
    if (existing) {
      await this.prisma.chatRoom.update({
        where: { id: existing.id },
        data: {
          userId: dto.customerUserId,
          userDeletedAt: null,
          proDeletedAt: null,
          ...(effectiveMatchRequestId ? { matchRequestId: effectiveMatchRequestId } : {}),
        },
      });
      await this.prisma.chatRoomMember.createMany({
        data: [
          { roomId: existing.id, userId: dto.customerUserId },
          { roomId: existing.id, userId: proUserId },
        ],
        skipDuplicates: true,
      });
      this.invalidateRoomsCache(dto.customerUserId);
      this.invalidateRoomsCache(proUserId);
      this.cacheRoomParticipants(existing.id, [dto.customerUserId, proUserId]);
      this.acceptMatchDeliveryInBackground(deliveryToAccept, dto.customerUserId, proUserId);

      return {
        id: existing.id,
        otherUser: {
          id: existing.user.id,
          name: existing.user.name,
          profileImageUrl: existing.user.profileImageUrl,
          isActive: existing.user.isActive,
        },
        unreadCount: existing.members[0]?.unreadCount ?? 0,
        proProfileId: existing.proProfileId,
        iAmPro: true,
        matchRequestId: effectiveMatchRequestId ?? existing.matchRequestId,
        latestQuotationStatus: null,
      };
    }

    // 딜리버리에서 이미 고객 정보를 받았으면 재사용(왕복 1회 절약), 없으면 조회
    const customer = deliveryToAccept?.matchRequest?.user
      ?? await this.prisma.user.findUnique({
        where: { id: dto.customerUserId },
        select: { id: true, name: true, profileImageUrl: true, isActive: true },
      });
    if (!customer) throw new NotFoundException('고객을 찾을 수 없습니다');

    const room = await this.prisma.chatRoom.create({
      data: {
        userId: dto.customerUserId,
        proProfileId: proProfile.id,
        matchRequestId: effectiveMatchRequestId,
        members: {
          createMany: {
            data: [
              { userId: dto.customerUserId },
              { userId: proUserId },
            ],
          },
        },
      },
    });
    const systemMessage = await this.prisma.message.create({
      data: {
        roomId: room.id,
        senderId: proUserId,
        type: 'system',
        content: `${proProfile.user.name || '사회자'}님이 매칭 요청을 보고 먼저 연락드렸습니다.`,
      },
      select: { id: true, createdAt: true },
    });
    await this.prisma.chatRoom.update({
      where: { id: room.id },
      data: { lastMessageId: systemMessage.id, lastMessageAt: systemMessage.createdAt },
    });

    this.invalidateRoomsCache(dto.customerUserId);
    this.invalidateRoomsCache(proUserId);
    this.cacheRoomParticipants(room.id, [dto.customerUserId, proUserId]);
    this.acceptMatchDeliveryInBackground(deliveryToAccept, dto.customerUserId, proUserId);

    // 고객에게 알림
    this.notificationService.createNotification(
      dto.customerUserId,
      'chat' as any,
      '새 채팅이 도착했습니다 💬',
      `${proProfile.user.name || '사회자'}님이 매칭 요청을 보고 먼저 연락드렸습니다.`,
      { roomId: room.id, proProfileId: proProfile.id, matchAlimtalkEvent: 'room_opened' },
    ).catch(() => {});

    return {
      id: room.id,
      otherUser: {
        id: customer.id,
        name: customer.name,
        profileImageUrl: customer.profileImageUrl,
        isActive: customer.isActive,
      },
      unreadCount: 0,
      proProfileId: room.proProfileId,
      iAmPro: true,
      matchRequestId: room.matchRequestId,
      latestQuotationStatus: null,
    };
  }

  async getRooms(userId: string, query: ChatRoomQueryDto) {
    const { dateFrom, dateTo, page = 1, limit = 20 } = query;
    const take = Math.min(Number(limit) || 20, 50);
    const withTotal = query.withTotal === undefined
      ? true
      : query.withTotal === true || String(query.withTotal).toLowerCase() === 'true';

    const cacheKey = `rooms:${userId}:${JSON.stringify({
      page,
      limit: take,
      dateFrom: dateFrom || '',
      dateTo: dateTo || '',
      withTotal,
    })}`;
    // 1) cache fastpath — repair 보다 먼저 확인 (cache hit 시 repair 스킵)
    const cached = this.getRoomCached(cacheKey);
    if (cached) {
      return cached;
    }

    const participantUserIds = await this.getChatParticipantUserIds(userId);

    const memberWhere: any = {
      AND: [
        { members: { some: { userId: { in: participantUserIds } } } },
        this.fastChatRoomVisibleWhere(participantUserIds),
      ],
    };

    const legacyWhere: any = {
      AND: [
        { OR: this.fastChatRoomParticipantWhere(participantUserIds) },
        this.fastChatRoomVisibleWhere(participantUserIds),
      ],
    };

    if (dateFrom || dateTo) {
      memberWhere.lastMessageAt = {};
      legacyWhere.lastMessageAt = {};
      if (dateFrom) {
        memberWhere.lastMessageAt.gte = new Date(dateFrom);
        legacyWhere.lastMessageAt.gte = new Date(dateFrom);
      }
      if (dateTo) {
        memberWhere.lastMessageAt.lte = new Date(dateTo);
        legacyWhere.lastMessageAt.lte = new Date(dateTo);
      }
    }

    const roomSelect = {
      id: true,
      userId: true,
      proProfileId: true,
      matchRequestId: true,
      lastMessageAt: true,
      proProfile: {
        select: {
          userId: true,
          user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
          images: { where: { isPrimary: true }, take: 1, select: { imageUrl: true } },
          categories: { take: 1, select: { category: { select: { name: true } } } },
        },
      },
      user: { select: { id: true, name: true, profileImageUrl: true } },
      members: { where: { userId: { in: participantUserIds } }, select: { userId: true, unreadCount: true, isMuted: true } },
      messages: {
        where: { isDeleted: false },
        orderBy: { createdAt: 'desc' as const },
        take: 1,
        select: { id: true, senderId: true, type: true, content: true, createdAt: true },
      },
    };

    const loadRooms = (where: any) => Promise.all([
      this.prisma.chatRoom.findMany({
        where,
        select: roomSelect,
        orderBy: { lastMessageAt: { sort: 'desc', nulls: 'last' } },
        skip: (page - 1) * take,
        take,
      }),
      withTotal ? this.prisma.chatRoom.count({ where }) : Promise.resolve(0),
    ]);

    let [rooms, totalCount] = await loadRooms(memberWhere);
    if (rooms.length === 0 && !dateFrom && !dateTo) {
      [rooms, totalCount] = await loadRooms(legacyWhere);
    }

    // 목록 카드용: 방마다 '내가 보낸 마지막 메시지'와 '상대가 보낸 마지막 메시지'(시스템 메시지 제외),
    // 그리고 진행 단계 태그(견적서 상태 > 매칭 > 문의).
    const roomIds = rooms.map((r) => r.id);
    type SideRow = {
      roomId: string;
      myType: string | null; myContent: string | null; myAt: Date | null;
      otherType: string | null; otherContent: string | null; otherAt: Date | null;
    };
    const [sideRows, quoteRows] = roomIds.length
      ? await Promise.all([
          this.prisma.$queryRaw<SideRow[]>`
            SELECT r.id AS "roomId",
              mine.type AS "myType", mine.content AS "myContent", mine."createdAt" AS "myAt",
              oth.type AS "otherType", oth.content AS "otherContent", oth."createdAt" AS "otherAt"
            FROM unnest(${roomIds}::text[]) AS r(id)
            LEFT JOIN LATERAL (
              SELECT m.type::text AS type, m.content, m."createdAt" FROM messages m
              WHERE m."roomId" = r.id AND m."isDeleted" = false AND m.type <> 'system'
                AND m."senderId" = ANY(${participantUserIds}::text[])
              ORDER BY m."createdAt" DESC LIMIT 1
            ) mine ON true
            LEFT JOIN LATERAL (
              SELECT m.type::text AS type, m.content, m."createdAt" FROM messages m
              WHERE m."roomId" = r.id AND m."isDeleted" = false AND m.type <> 'system'
                AND NOT (m."senderId" = ANY(${participantUserIds}::text[]))
              ORDER BY m."createdAt" DESC LIMIT 1
            ) oth ON true`.catch(() => [] as SideRow[]),
          this.prisma.quotation
            .findMany({
              where: { chatRoomId: { in: roomIds } },
              select: { chatRoomId: true, status: true },
              orderBy: { createdAt: 'desc' },
            })
            .catch(() => [] as { chatRoomId: string | null; status: string }[]),
        ])
      : [[] as SideRow[], [] as { chatRoomId: string | null; status: string }[]];
    const sideByRoom = new Map(sideRows.map((r) => [r.roomId, r]));
    const QUOTE_TAIL: Record<string, string> = { refunded: '환불', cancelled: '견적취소', expired: '견적만료' };
    const stageOf = (roomId: string, matchRequestId: string | null) => {
      const qs = quoteRows.filter((q) => q.chatRoomId === roomId);
      if (qs.some((q) => q.status === 'paid')) return '예약확정';
      if (qs.some((q) => q.status === 'accepted')) return '견적수락';
      if (qs.some((q) => q.status === 'pending')) return '견적전송';
      if (qs.length) return QUOTE_TAIL[qs[0].status] ?? '견적';
      return matchRequestId ? '매칭' : '문의';
    };

    const data = rooms.map((room) => {
      const member = room.members.find((m) => m.userId === userId) ?? room.members[0];
      const lastMsg = room.messages[0];
      const isProUser = participantUserIds.includes(room.proProfile.userId);
      const proCategory = room.proProfile.categories?.[0]?.category?.name;
      const otherUser = isProUser
        ? { id: room.user.id, name: room.user.name, profileImageUrl: room.user.profileImageUrl, category: null as string | null }
        : {
            id: room.proProfile.user.id,
            name: room.proProfile.user.name,
            profileImageUrl: room.proProfile.user.profileImageUrl ?? room.proProfile.images[0]?.imageUrl,
            category: proCategory ?? null,
          };

      return {
        id: room.id,
        otherUser,
        lastMessage: lastMsg
          ? { id: lastMsg.id, senderId: lastMsg.senderId, type: lastMsg.type, content: lastMsg.content, createdAt: lastMsg.createdAt }
          : null,
        lastMessageAt: room.lastMessageAt,
        unreadCount: member?.unreadCount ?? 0,
        isMuted: room.members.some((m) => m.isMuted),
        proProfileId: room.proProfileId,
        iAmPro: isProUser,
        matchRequestId: room.matchRequestId,
        latestQuotationStatus: null,
        myLastMessage: sideByRoom.get(room.id)?.myAt
          ? {
              type: sideByRoom.get(room.id)!.myType,
              content: sideByRoom.get(room.id)!.myContent,
              createdAt: sideByRoom.get(room.id)!.myAt,
            }
          : null,
        otherLastMessage: sideByRoom.get(room.id)?.otherAt
          ? {
              type: sideByRoom.get(room.id)!.otherType,
              content: sideByRoom.get(room.id)!.otherContent,
              createdAt: sideByRoom.get(room.id)!.otherAt,
            }
          : null,
        stage: stageOf(room.id, room.matchRequestId),
      };
    });

    const total = withTotal ? totalCount : data.length;
    const result = { data, total, page, limit: take, hasMore: withTotal ? page * take < total : data.length === take };
    this.setRoomCached(cacheKey, result);
    if (data.length === 0 && !dateFrom && !dateTo) {
      this.maybeBackgroundRepair(userId);
    }
    return result;
  }

  async getRoomById(roomId: string, userId: string) {
    const participantUserIds = await this.getChatParticipantUserIds(userId);
    const room = await this.prisma.chatRoom.findFirst({
      where: {
        id: roomId,
        AND: [
          { OR: this.fastChatRoomParticipantWhere(participantUserIds) },
          this.fastChatRoomVisibleWhere(participantUserIds),
        ],
      },
      include: {
        proProfile: {
          include: {
            user: { select: { id: true, name: true, profileImageUrl: true, isActive: true } },
            images: { where: { isPrimary: true }, take: 1 },
          },
        },
        user: { select: { id: true, name: true, profileImageUrl: true } },
        members: { where: { userId: { in: participantUserIds } } },
        matchRequest: {
          select: {
            id: true,
            type: true,
            status: true,
            eventDate: true,
            eventTime: true,
            eventLocation: true,
            rawUserInput: true,
            category: { select: { id: true, name: true } },
            eventCategory: { select: { id: true, name: true } },
          },
        },
        quotations: { orderBy: { createdAt: 'desc' }, take: 1, select: { id: true, amount: true, title: true, status: true, createdAt: true } },
      },
    });

    if (!room) throw new NotFoundException('채팅방을 찾을 수 없습니다');

    const member = room.members[0];
    const isProUser = participantUserIds.includes(room.proProfile.userId);
    const otherUser = isProUser
      ? room.user
      : {
          id: room.proProfile.user.id,
          name: room.proProfile.user.name,
          profileImageUrl: room.proProfile.user.profileImageUrl ?? room.proProfile.images[0]?.imageUrl,
          isActive: room.proProfile.user.isActive,
        };

    // 사회자 쪽 — 고객이 폼에 적은 번호는 응답에서 빼고, 퀵매칭 지정 사회자면 customerPhone 으로 따로(260927 사장)
    const mr = room.matchRequest;
    const sharedPhone = mr && isProUser ? sharedCustomerPhone(mr.rawUserInput, room.proProfileId) : null;
    const matchRequest = mr && isProUser
      ? {
          ...mr,
          rawUserInput: rawForPro(mr.rawUserInput) as typeof mr.rawUserInput,
          ...(sharedPhone ? { customerPhone: sharedPhone, contactMethod: customerContactMethod(mr.rawUserInput) } : {}),
        }
      : mr;

    return {
      id: room.id,
      otherUser,
      unreadCount: member?.unreadCount ?? 0,
      isMuted: room.members.some((m) => m.isMuted),
      iAmPro: isProUser, // 이 채팅방에서 내가 프로(사회자) 측인지
      proProfileId: room.proProfileId,
      matchRequestId: room.matchRequestId,
      matchRequest,
      latestQuotation: room.quotations[0] ?? null,
    };
  }

  /** 답장 추천(당근식) — 이 방에서 내 역할(사회자/고객)과 최근 대화로 짧은 답장 3개 */
  async getReplySuggestions(roomId: string, userId: string, refresh = false) {
    const participantUserIds = await this.getChatParticipantUserIds(userId, { includeLegacy: true });
    const room = await this.prisma.chatRoom.findFirst({
      where: { id: roomId, members: { some: { userId: { in: participantUserIds } } } },
      select: { id: true, proProfile: { select: { userId: true } } },
    });
    if (!room) throw new NotFoundException('채팅방을 찾을 수 없습니다');
    const role: ReplyRole = participantUserIds.includes(room.proProfile.userId) ? 'pro' : 'customer';
    const rows = await this.prisma.message.findMany({
      where: { roomId, isDeleted: false },
      orderBy: { createdAt: 'desc' },
      take: 12,
      select: { id: true, senderId: true, type: true, content: true, metadata: true },
    });
    const MEDIA_LABEL: Record<string, string> = {
      image: '[사진]', video: '[동영상]', file: '[파일]', audio: '[음성]', voice: '[음성]', location: '[위치]',
    };
    const turns: ReplyTurn[] = [];
    for (const m of [...rows].reverse()) {
      let text = '';
      if (m.type === 'system') {
        // 견적 카드만 대화 흐름에 넣는다(받은 쪽이 '견적서 확인했어요' 같은 답을 고를 수 있게)
        const sys: any = (m.metadata as any)?.system;
        if (sys?.kind === 'quote') text = `[견적서 ${sys.amount ? `${Number(sys.amount).toLocaleString('ko-KR')}원 ` : ''}전송]`;
      } else if (m.type === 'text') {
        text = String(m.content || '').trim();
        if (/^https?:\/\/\S+\.(png|gif|webp|jpg)$/i.test(text)) text = '[이모티콘]';
      } else {
        text = MEDIA_LABEL[m.type] || '';
      }
      if (text) turns.push({ mine: participantUserIds.includes(m.senderId), text });
    }
    return this.replySuggest.suggest(`${roomId}:${rows[0]?.id || 'none'}:${role}`, role, turns, { refresh });
  }

  /** 사회자 거절 사유 추천(매칭 모듈에서 부른다) — AI 4개 + 규칙 프리셋 */
  suggestDeclineReasons(info: { date?: string | null; time?: string | null; location?: string | null; kind?: string | null; parts?: string | null }) {
    return this.replySuggest.suggestDecline(info);
  }

  /** 채팅방 알림 끄기/켜기 — 내 쪽(연결된 계정 포함) 멤버 행만 바꾼다 */
  async setRoomMuted(roomId: string, userId: string, muted: boolean) {
    const participantUserIds = await this.getChatParticipantUserIds(userId);
    const result = await this.prisma.chatRoomMember.updateMany({
      where: { roomId, userId: { in: participantUserIds } },
      data: { isMuted: muted },
    });
    if (result.count === 0) throw new NotFoundException('채팅방을 찾을 수 없습니다');
    for (const participantId of participantUserIds) this.invalidateRoomsCache(participantId);
    return { roomId, isMuted: muted };
  }

  async deleteRoom(roomId: string, userId: string) {
    const room = await this.prisma.chatRoom.findFirst({
      where: { id: roomId, members: { some: { userId } } },
      include: {
        proProfile: { select: { userId: true } },
      },
    });
    if (!room) throw new NotFoundException('채팅방을 찾을 수 없습니다');

    // Soft delete only for the requesting user
    if (room.userId === userId) {
      await this.prisma.chatRoom.update({
        where: { id: roomId },
        data: { userDeletedAt: new Date() },
      });
    } else {
      await this.prisma.chatRoom.update({
        where: { id: roomId },
        data: { proDeletedAt: new Date() },
      });
    }
    this.invalidateRoomsCache(room.userId);
    this.invalidateRoomsCache(room.proProfile.userId);
    this.roomParticipantCache.delete(roomId);
    for (const key of this.membershipCache.keys()) {
      if (key.startsWith(`${roomId}:`)) this.membershipCache.delete(key);
    }
  }

  // ─── Messages ────────────────────────────────────────────────────────────

  async getMessages(roomId: string, userId: string, query: MessageQueryDto) {
    await this.verifyMembership(roomId, userId);

    const { before, after, limit = 30, cursor } = query;
    const take = Math.min(Number(limit) || 30, 80);

    const where: any = {
      roomId,
      isDeleted: false,
    };

    if (after) {
      where.createdAt = { ...(where.createdAt || {}), gte: new Date(after) };
    }
    if (before) {
      where.createdAt = { ...(where.createdAt || {}), lte: new Date(before) };
    }
    if (cursor) {
      where.createdAt = { ...(where.createdAt || {}), lt: new Date(cursor) };
    }

    const messages = await this.prisma.message.findMany({
      where,
      include: {
        sender: { select: { id: true, name: true, profileImageUrl: true } },
        replyTo: {
          select: { id: true, content: true, senderId: true, type: true },
        },
        reactions: { select: { emoji: true, userId: true } },
      },
      orderBy: { createdAt: 'desc' },
      take,
    });

    // 방 목록에는 마지막 메시지가 있는데 상세 첫 로드가 비는 오래된 데이터 꼬임 방어.
    // lastMessageId가 살아있는 정상 메시지라면 최소한 그 메시지는 상세에도 보이게 한다.
    if (
      messages.length === 0 &&
      !before &&
      !after &&
      !cursor
    ) {
      const room = await this.prisma.chatRoom.findUnique({
        where: { id: roomId },
        select: { lastMessageId: true },
      });
      if (room?.lastMessageId) {
        const lastMessage = await this.prisma.message.findFirst({
          where: { id: room.lastMessageId, roomId, isDeleted: false },
          include: {
            sender: { select: { id: true, name: true, profileImageUrl: true } },
            replyTo: {
              select: { id: true, content: true, senderId: true, type: true },
            },
            reactions: { select: { emoji: true, userId: true } },
          },
        });
        if (lastMessage) messages.push(lastMessage);
      }
    }

    // 메시지별 reaction 로딩 — 현재 유저의 reaction 을 [0] 으로(웹/네이티브가 reactions[0].emoji 사용).
    // 기존엔 [] 하드코딩이라 채팅 재진입 시 공감이 사라졌음.
    const orderedMessages = messages.reverse();
    const data = orderedMessages.map((msg) => ({
      ...msg,
      reactions: (((msg as any).reactions as Array<{ emoji: string; userId: string }>) || [])
        .slice()
        .sort((a, b) => (b.userId === userId ? 1 : 0) - (a.userId === userId ? 1 : 0)),
      isRead: false,
    }));

    return {
      data,
      hasMore: messages.length === take,
      cursor: orderedMessages.length > 0 ? orderedMessages[0].createdAt.toISOString() : null,
    };
  }

  // ─── 대화 내용 검색(260926 사장 "채팅에 대화내용 검색 가능하게") ─────────────────
  // 글·링크 말풍선만(사진·스티커·시스템 카드 제외). 검색어는 50자까지, %·_·\ 는 글자 그대로 찾는다.
  private chatSearchQuery(raw: unknown) {
    return String(raw ?? '').replace(/\s+/g, ' ').trim().slice(0, 50);
  }

  private chatLikePattern(q: string) {
    return `%${q.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
  }

  /** 일치한 곳이 보이게 앞을 잘라 한 줄 미리보기로 */
  private chatSearchSnippet(content: string, q: string) {
    const flat = String(content || '').replace(/\s+/g, ' ').trim();
    const at = flat.toLowerCase().indexOf(q.toLowerCase());
    if (at <= 16) return flat.slice(0, 120);
    return `…${flat.slice(at - 12, at - 12 + 120)}`;
  }

  /** 채팅 목록 검색 — 내 방들의 대화에서 찾아, 방마다 가장 최근 일치 1개 + 일치 수 */
  async searchMessagesAcrossRooms(userId: string, rawQ: unknown) {
    const q = this.chatSearchQuery(rawQ);
    if (!q) return { q, data: [] };
    const participantUserIds = await this.getChatParticipantUserIds(userId);
    const rooms = await this.prisma.chatRoom.findMany({
      where: {
        AND: [
          { OR: this.fastChatRoomParticipantWhere(participantUserIds) },
          this.fastChatRoomVisibleWhere(participantUserIds),
        ],
      },
      select: { id: true },
      take: 2000,
    });
    const roomIds = rooms.map((r) => r.id);
    if (roomIds.length === 0) return { q, data: [] };
    const rows = await this.prisma.$queryRaw<
      Array<{ id: string; roomId: string; content: string | null; createdAt: Date; senderId: string; hits: bigint | number }>
    >`
      SELECT DISTINCT ON (m."roomId") m.id, m."roomId", m.content, m."createdAt", m."senderId",
             COUNT(*) OVER (PARTITION BY m."roomId") AS hits
      FROM messages m
      WHERE m."roomId" = ANY(${roomIds}::text[])
        AND m."isDeleted" = false
        AND m.type IN ('text', 'link')
        AND m.content ILIKE ${this.chatLikePattern(q)}
      ORDER BY m."roomId", m."createdAt" DESC
    `;
    const data = rows
      .map((r) => ({
        roomId: r.roomId,
        messageId: r.id,
        snippet: this.chatSearchSnippet(r.content || '', q),
        createdAt: r.createdAt,
        senderId: r.senderId,
        count: Number(r.hits) || 1,
      }))
      .sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime());
    return { q, data };
  }

  /** 방 안 검색 — 일치 메시지(최신순) id·시각·미리보기. 웹은 이걸로 위/아래 이동하며 옛 메시지는 이어 받아 온다 */
  async searchRoomMessages(roomId: string, userId: string, rawQ: unknown) {
    await this.verifyMembership(roomId, userId);
    const q = this.chatSearchQuery(rawQ);
    if (!q) return { q, total: 0, data: [] };
    const rows = await this.prisma.message.findMany({
      where: {
        roomId,
        isDeleted: false,
        type: { in: ['text', 'link'] },
        content: { contains: q, mode: 'insensitive' },
      },
      select: { id: true, content: true, createdAt: true, senderId: true },
      orderBy: { createdAt: 'desc' },
      take: 300,
    });
    return {
      q,
      total: rows.length,
      data: rows.map((r) => ({
        id: r.id,
        createdAt: r.createdAt,
        senderId: r.senderId,
        snippet: this.chatSearchSnippet(r.content || '', q),
      })),
    };
  }

  /**
   * 자동 승인 — 섭외 요청이 오면 사회자 대신 방을 열고 인사말까지 보낸다.
   * 사회자가 '자동 승인' 을 켠 경우에만 돈다. 실패해도 요청 전달 자체는 그대로 간다.
   */
  /**
   * 연 방의 id(못 열었으면 null) — 요청 하나에 몇 명이 열었는지 match.service 가 센다(261111 퀵매칭 3명).
   * force = 사회자 상세의 1:1 문의 — 자동 승인 스위치와 상관없이 연다(고객이 이 사회자를 직접 골랐다, 261112).
   */
  async autoAcceptDelivery(
    proUserId: string,
    customerUserId: string,
    matchRequestId: string,
    opts: { force?: boolean } = {},
  ): Promise<string | null> {
    const proProfile = await this.prisma.proProfile.findUnique({
      where: { userId: proUserId },
      select: { id: true, user: { select: { name: true } } },
    });
    if (!proProfile) return null;
    if (!opts.force && !(await this.autoReplyService.autoApproveEnabled(proProfile.id))) return null;

    // 요청이 이미 매칭/취소/만료로 닫혔으면(고객이 다른 사회자와 결제 등) 자동 인사를 보내지 않는다.
    const mr = await this.prisma.matchRequest.findUnique({
      where: { id: matchRequestId },
      select: { status: true },
    });
    if (mr && mr.status !== 'open') return null;
    // 고객이 이 사회자에게 보낸 요청만 취소했으면(사회자 옆 '요청 취소') 방·인사를 만들지 않는다
    const cancelled = await this.prisma.matchDelivery.findFirst({
      where: { matchRequestId, proProfileId: proProfile.id, status: 'cancelled' },
      select: { id: true },
    });
    if (cancelled) return null;

    const room = await this.createRoomAsPro(proUserId, { customerUserId, matchRequestId } as any);
    const roomId = (room as any)?.id;
    if (!roomId) return null;

    // 이미 이 사회자와 이야기하던 방이 다시 열린 것이면(같은 고객이 또 문의) 인사를 또 하지 않는다
    // (사회자가 직접 보낸 견적서 카드도 '이야기함' — 방 여는 안내(type system, metadata 없음)만 뺀다)
    const spokeRows = await this.prisma.message.findMany({
      where: { roomId, senderId: proUserId },
      select: { type: true, metadata: true },
      orderBy: { createdAt: 'desc' },
      take: 40,
    });
    const spoke = spokeRows.some((m) => isHumanProMessage(m as any));
    const greeting = spoke ? null : await this.autoReplyService.greetingFor(proProfile.id, proProfile.user?.name);
    if (greeting) {
      // 사람 속도로 치면 인사말 하나에 수십 초 — 기다리면 여러 사회자에게 차례로 도는 자동 승인 루프가 몇 분씩 밀린다.
      // 방은 여기서 순서대로 열고, 인사말은 그 방의 자동응답 줄에 세워 둔다(고객 첫 말과 섞이지 않게).
      this.enqueueRoomTask(roomId, async () => {
        await this.sendAsHuman(roomId, proUserId, greeting, { autoReply: true, autoReplyId: 'greeting' });
      });
    }

    // 사회자 대신 방을 열었으면 사회자에게 알린다(261201 사장 '자동응답되면 사회자한테 알람이 안 온다').
    //   예전엔 고객에게만 알림이 가고, 사회자는 모두에게 가는 '새로운 섭외 요청'(문의 목록으로 연결 — 열린 방은 목록에서 빠져 빈 화면)만 받았다.
    //   이 사회자는 match.service 가 '새로운 섭외 요청' 에서 빼므로 이 알림이 하나뿐인 알림이다.
    //   알림톡 = chat_started(A00081 '새로운 고객님께서 의뢰 메세지를 보냈습니다') — matchRequestId 로 묶여 요청마다 한 번.
    const customerName = (room as any)?.otherUser?.name || '고객';
    // 새 요청 알림(예전 '새로운 섭외 요청')을 대신하므로 채팅 알림만 꺼 둔 사회자에게도 가야 한다 — 그땐 시스템 알림으로 보낸다
    const settings = await this.prisma.notificationSettings
      .findUnique({ where: { userId: proUserId }, select: { chatPush: true, systemPush: true } })
      .catch(() => null);
    const startedType = settings?.chatPush === false && settings?.systemPush !== false ? 'system' : 'chat';
    this.notificationService.createNotification(
      proUserId,
      startedType as any,
      spoke ? '고객이 다시 문의했어요' : '새 고객과 채팅이 시작됐어요',
      spoke
        ? `${customerName}님이 새 섭외 요청을 보냈어요. 채팅방에서 확인하고 답장해 주세요.`
        : greeting
          ? `${customerName}님 문의로 채팅방이 열리고 인사말이 자동으로 나갔어요. 채팅방에서 직접 이어서 답장해 주세요.`
          : `${customerName}님 문의로 채팅방이 열렸어요. 채팅방에서 직접 답장해 주세요.`,
      {
        roomId,
        matchRequestId,
        url: `/chat/${roomId}`,
        matchAlimtalkEvent: 'chat_started',
        // 매칭 알림톡(SENS)이 꺼져 있을 때 옛 경로가 고르는 템플릿 — 같은 A00081
        bizTalkTemplate: 'PARTNER_MATCH_CONFIRM',
      },
    ).catch(() => {});
    return roomId;
  }

  /**
   * 한 문단을 치는 데 걸리는 시간 — 사람이 채팅으로 치는 속도(띄어쓰기 포함 초당 약 7자).
   * 짧은 말도 1.2초, 한 문단은 14초까지. 매번 같은 박자면 기계 같아서 ±12% 흔든다(260926 사장 '장문은 사람 타이핑 속도로').
   */
  private typingDelayFor(text: string) {
    const chars = Array.from(text || '').length;
    const base = Math.min(14_000, Math.max(1_200, chars * 140));
    return Math.round(base * (0.88 + Math.random() * 0.24));
  }

  /** '입력 중' 을 켜 두고 ms 동안 기다린다 — 채팅 목록 점 3개는 8초면 꺼지므로 4초마다 다시 알린다 */
  private async typeFor(roomId: string, proUserId: string, ms: number) {
    this.chatRealtimeService.emitTyping(roomId, proUserId, true);
    const beat = setInterval(() => this.chatRealtimeService.emitTyping(roomId, proUserId, true), 4_000);
    try {
      await new Promise((resolve) => setTimeout(resolve, ms));
    } finally {
      clearInterval(beat);
      this.chatRealtimeService.emitTyping(roomId, proUserId, false);
    }
  }

  /** 자동응답을 치는 사이 사회자가 직접 말했는지 — 그러면 남은 자동응답은 멈춘다 */
  private async proSpokeSince(roomId: string, proUserId: string, since: Date) {
    const rows = await this.prisma.message.findMany({
      where: { roomId, senderId: proUserId, createdAt: { gte: since } },
      select: { type: true, metadata: true },
      orderBy: { createdAt: 'desc' },
      take: 5,
    });
    // 사회자가 직접 보낸 견적서 카드(type system + metadata.system)도 '직접 말함' — 방 여는 안내·자동응답만 뺀다
    return rows.some((m) => isHumanProMessage(m as any));
  }

  // 방마다 자동응답을 한 줄로 세운다. 사람 속도로 치느라 한 번에 수십 초가 걸리는데, 그 사이 고객이 또 말하면
  // 두 답이 문단 단위로 뒤섞여 나간다. 앞 답을 마저 보낸 뒤 '마지막 말' 에만 답한다(중간 말은 대화 기록으로 AI 가 본다).
  private autoReplyTail = new Map<string, Promise<void>>();
  private autoReplyPending = new Map<string, { senderId: string; text: string }>();

  private enqueueRoomTask(roomId: string, task: () => Promise<void>) {
    const prev = this.autoReplyTail.get(roomId) || Promise.resolve();
    const next = prev
      .catch(() => undefined)
      .then(task)
      .catch((error) => console.warn(`자동응답 줄 실패 room=${roomId}: ${error}`));
    this.autoReplyTail.set(roomId, next);
    void next.finally(() => {
      if (this.autoReplyTail.get(roomId) === next) this.autoReplyTail.delete(roomId);
    });
  }

  /**
   * 자동응답 한 덩어리를 사람처럼 보낸다 — '입력 중' 을 띄우고, 잠깐 뜸을 들이고, 문단은 나눠서.
   * 버튼을 눌러 받는 안내문이 아니라 사회자가 직접 답하는 것처럼 보이는 게 목적이다.
   */
  private async sendAsHuman(
    roomId: string,
    proUserId: string,
    text: string,
    meta: Record<string, unknown>,
  ) {
    // 빈 줄로 나뉜 문단은 따로 보낸다(한 덩어리로 오면 붙여넣기처럼 보인다)
    // 문단은 4개까지 따로 — 넘치는 문단은 버리지 않고 4번째에 붙인다(예전 slice(0,4) 는 긴 답의 끝을 잘라 '중간에 끊김')
    const paragraphs = text
      .split(/\n{2,}/)
      .map((chunk) => chunk.trim())
      .filter(Boolean);
    const chunks = paragraphs.length > 4
      ? [...paragraphs.slice(0, 3), paragraphs.slice(3).join('\n\n')]
      : paragraphs;
    const memberIds = await this.getRoomMemberIds(roomId);
    const startedAt = new Date();

    // 사람 박자 — 먼저 읽고(1~2.2초, '입력 중' 없이), 문단마다 치는 시간, 문단 사이 숨 고르기(0.5~1.1초).
    // 긴 답이 1분씩 걸리면 고객이 떠나므로 전체 45초를 넘으면 비율대로 줄인다.
    const typing = chunks.map((chunk) => this.typingDelayFor(chunk));
    const gaps = chunks.map((_, i) => (i === 0 ? 1_000 + Math.random() * 1_200 : 500 + Math.random() * 600));
    const planned = typing.reduce((a, b) => a + b, 0) + gaps.reduce((a, b) => a + b, 0);
    const scale = planned > 45_000 ? 45_000 / planned : 1;

    for (const [index, chunk] of chunks.entries()) {
      await new Promise((resolve) => setTimeout(resolve, Math.round(gaps[index] * scale)));
      // 치기 전·보내기 직전마다 확인 — 그 사이 사회자가 직접 답하면 남은 자동응답은 멈춘다
      // (같은 이름·같은 사진이 서로 다른 말을 이어 하면 금액이 다를 때 그 자리에서 분쟁이 된다)
      if (await this.proSpokeSince(roomId, proUserId, startedAt)) break;
      await this.typeFor(roomId, proUserId, Math.max(1_000, Math.round(typing[index] * scale)));
      if (await this.proSpokeSince(roomId, proUserId, startedAt)) break;

      const sent = await this.sendMessage(roomId, proUserId, {
        type: 'text' as any,
        content: chunk,
        metadata: { ...meta, autoReplyPart: index },
      } as any);
      await this.chatRealtimeService.emitPersistedMessage(roomId, (sent as any).id, {
        notifyUserIds: memberIds,
        roomUpdatedUserIds: memberIds,
        unreadUserIds: memberIds.filter((id) => id !== proUserId),
        dashboardUserIds: memberIds,
      });
    }
    return memberIds;
  }

  /**
   * 고객이 보낸 말에 사회자 자동응답을 대신 내보낸다(백그라운드).
   *
   * 261201 부터는 고정 안내 한 줄(fixed-reply.ts)만, 방마다 한 번 — 사회자가 그 방에서 직접 말한 적이 있거나
   * 지금 방을 보고 있으면 보내지 않는다. 보냈으면 사회자에게 '고객이 답장을 기다려요' 푸시.
   */
  private maybeAutoRespondInBackground(roomId: string, senderId: string, content?: string | null) {
    const text = (content || '').trim();
    if (!text) return;
    const queued = this.autoReplyPending.has(roomId);
    this.autoReplyPending.set(roomId, { senderId, text });
    if (queued) return; // 이미 줄에 선 답이 있으면 그 답이 '마지막 말' 로 바꿔 처리한다
    this.enqueueRoomTask(roomId, async () => {
      const latest = this.autoReplyPending.get(roomId);
      this.autoReplyPending.delete(roomId);
      if (latest) await this.autoRespondOnce(roomId, latest.senderId, latest.text);
    });
  }

  private async autoRespondOnce(roomId: string, senderId: string, text: string) {
    {
      try {
        const room = await this.prisma.chatRoom.findUnique({
          where: { id: roomId },
          select: {
            id: true,
            userId: true,
            proProfileId: true,
            matchRequest: { select: { status: true, eventDate: true, eventTime: true, eventLocation: true, eventCategory: { select: { name: true } } } },
            proProfile: { select: { userId: true, user: { select: { profileImageUrl: true, name: true } } } },
            user: { select: { name: true } },
          },
        });
        if (!room || room.userId !== senderId) return;
        const proUserId = room.proProfile?.userId;
        if (!proUserId) return;

        // 이미 다른 사회자와 결제 매칭된 고객이면, 결제 상대가 아닌 이 사회자의 자동응답은 보내지 않는다.
        // (요청이 'matched' 로 닫혔는데 이 방 사회자에게 완료된 결제가 없으면 = 고객이 안 고른 사회자)
        if (room.matchRequest?.status === 'matched') {
          const paidThisPro = await this.prisma.payment.findFirst({
            where: {
              userId: room.userId,
              proProfileId: room.proProfileId,
              status: { in: ['completed', 'escrowed', 'settled'] },
            },
            select: { id: true },
          });
          if (!paidThisPro) return;
        }

        // 사회자가 지금 방을 보고 있으면 끼어들지 않는다.
        // AI 왕복 + 타이핑 연출로 최대 십수 초가 비는데, 그 사이 사회자가 직접 답하면
        // 같은 이름·같은 사진이 30초 안에 서로 다른 말을 하게 된다(금액이 다르면 그 자리에서 분쟁).
        const proMember = await this.prisma.chatRoomMember.findFirst({
          where: { roomId, userId: proUserId },
          select: { lastReadAt: true, isMuted: true },
        });
        if (proMember?.lastReadAt && proMember.lastReadAt.getTime() >= Date.now() - 60_000) return;

        // 채팅 자동응답 = 고정 안내 한 줄, 방마다 한 번(261201 사장 — AI 가 고르던 답이 말이 안 맞는 상담을 남겼다).
        //   예전 AI 라우터·학습 답·받아 두는 말·짧은 맞장구·견적서 자동 발송은 이 경로에서 뺐다(코드는 auto-reply 에 남아 있지만 안 부른다).
        // 사회자가 이 방에서 한 번이라도 직접 말했으면 끼어들지 않는다 — 대화 중간에 '날짜·시간·장소 남겨 달라' 가 나가면
        //   사회자가 '위 메시지는 자동전송이라 무시하세요' 하고 수습하던 일(261201 이승진 방)이 생긴다. 알림은 메시지 알림으로 그대로 간다.
        // Prisma 의 JSON NOT 필터는 metadata 에 autoReply 키가 아예 없을 때(웹 클라가 보내는 일반 메시지) NULL 이 되어
        //   조건에서 빠질 수 있어, JS 에서 직접 가른다. 방을 열 때 들어가는 안내(type system)는 사람 말이 아니라 뺀다.
        //   자동 행은 방마다 많아야 30여 개라 최근 40개 안에 사람 말이 있으면 반드시 걸린다.
        //   사회자가 직접 보낸 견적서 카드(type system + metadata.system)는 직접 말한 것으로 센다(견적서 밑에 '날짜·장소 알려 달라' 가 붙지 않게).
        const proSaid = await this.prisma.message.findMany({
          where: { roomId, senderId: proUserId },
          select: { type: true, metadata: true },
          orderBy: { createdAt: 'desc' },
          take: 40,
        });
        if (proSaid.some((m) => isHumanProMessage(m as any))) return;

        const fixedSent = await this.prisma.message.findFirst({
          where: { roomId, senderId: proUserId, metadata: { path: ['autoReplyId'], equals: FIXED_REPLY_KEY } },
          select: { id: true },
        });
        if (fixedSent) return;

        // 사회자가 '자동 안내 한 줄 보내기'(옛 'AI가 알아서 답하기', ai 행)를 직접 꺼 두었으면 보내지 않는다 — 행이 없으면 켜짐(261111 전원 켜기)
        const persona = await this.autoReplyService.getPersona(room.proProfileId);
        if (!persona.aiEnabled) return;

        // 고객이 날짜·시간·장소를 여러 말로 나눠 보내는 일이 흔해 몇 분 안에 보낸 말을 같이 본다(이미 적었으면 다시 묻지 않는 한 줄로)
        const recentCustomer = await this.prisma.message.findMany({
          where: { roomId, senderId, type: 'text' as any, isDeleted: false, createdAt: { gte: new Date(Date.now() - 5 * 60_000) } },
          select: { content: true },
          orderBy: { createdAt: 'desc' },
          take: 6,
        });
        const answer = fixedReplyFor(text, recentCustomer.map((m) => m.content || '').join('\n'));
        if (!answer) return;

        await this.sendAsHuman(roomId, proUserId, answer, {
          autoReply: true,
          autoReplyId: FIXED_REPLY_KEY,
          autoReplyWhy: 'fixed',
        });

        // 사람 속도로 치는 사이 사회자가 직접 말하면 sendAsHuman 이 멈춘다 — 실제로 나갔을 때만 사회자에게 '직접 답장해 달라' 고 알린다.
        // 알림톡은 고객 메시지 알림(customer_reply · A00051)이 맡으므로 여기선 푸시·알림함만(skipBizTalk — 옛 경로가 제목으로 템플릿을 짐작해 엉뚱한 알림톡을 보내지 않게).
        const delivered = await this.prisma.message.findFirst({
          where: { roomId, senderId: proUserId, metadata: { path: ['autoReplyId'], equals: FIXED_REPLY_KEY } },
          select: { id: true },
        });
        // 사회자가 이 방 알림을 꺼 뒀으면(isMuted) 푸시는 보내지 않는다 — 고객에게 가는 안내 한 줄은 그대로
        if (delivered && !proMember?.isMuted) {
          this.notificationService.createNotification(
            proUserId,
            'chat' as any,
            '고객이 답장을 기다려요',
            `${room.user?.name || '고객'}님께 자동 안내 한 줄을 보냈어요. 채팅방에서 직접 답장해 주세요.`,
            { roomId, url: `/chat/${roomId}`, skipBizTalk: true },
          ).catch(() => {});
        }
      } catch (error) {
        console.warn(`자동응답 실패 room=${roomId}: ${error}`);
      }
    }
  }

  /** 방이 열리자마자 사회자 인사말을 대신 내보낸다(백그라운드) */
  private sendGreetingInBackground(
    roomId: string,
    proProfileId: string,
    proUserId: string,
    proName?: string | null,
  ) {
    this.enqueueRoomTask(roomId, async () => {
      try {
        const greeting = await this.autoReplyService.greetingFor(proProfileId, proName);
        if (!greeting) return;
        await this.sendAsHuman(roomId, proUserId, greeting, { autoReply: true, autoReplyId: 'greeting' });
      } catch (error) {
        console.warn(`인사말 자동응답 실패 room=${roomId}: ${error}`);
      }
    });
  }

  /**
   * 고객이 추천 질문을 누르면 — 질문은 고객 이름으로, 답변은 사회자 이름으로 남긴다.
   * 답변에 autoReply 표시를 달아 화면에서 '자동응답 메시지' 로 구분한다.
   */
  /**
   * 보내기 전 검사(261208 사장 지시) — 고객·사회자 두 당사자가 보내는 글만 본다(운영자·시스템 글은 그대로).
   *  · 사회자가 거래 정지(pro_profiles.status = suspended)면 그 방은 양쪽 다 못 보낸다.
   *  · 글·링크에 전화번호·이메일·인스타 아이디·카톡/오픈채팅·DM 유도·직거래가 있으면 막고 chat_blocked_messages 에 남긴다.
   *    단 결제가 끝난 방은 연락처 종류만 통과(직거래·계좌는 계속 막음).
   *    막힌 글은 저장·실시간·푸시 어디로도 안 나간다. 보낸 사람은 code 를 보고 경고창을 띄운다(warnings = 지금까지 막힌 횟수).
   */
  private async guardOutbound(roomId: string, userId: string, type: string | undefined, content: string | null | undefined) {
    const room = await this.prisma.chatRoom.findUnique({
      where: { id: roomId },
      select: { userId: true, proProfileId: true, proProfile: { select: { userId: true, status: true } } },
    });
    if (!room) return;
    const proUserId = room.proProfile?.userId;
    if (userId !== room.userId && userId !== proUserId) return;
    if (room.proProfile?.status === 'suspended') {
      throw new BadRequestException({
        statusCode: 400,
        error: 'Bad Request',
        code: PRO_SUSPENDED_CODE,
        message: userId === proUserId
          ? '운영 정책 위반으로 거래가 정지되어 메시지를 보낼 수 없어요. 고객센터로 문의해 주세요.'
          : '이 사회자는 운영 정책 위반으로 거래가 정지되어 메시지를 보낼 수 없어요. 다른 사회자를 찾아 주세요.',
      });
    }
    if (type && type !== 'text' && type !== 'link') return;
    const found = checkOutboundContact(content);
    if (!found) return;
    // 결제가 끝난 방(완료·정산 보관·정산 끝)은 예식 준비 연락처(번호·이메일·SNS·메신저) 주고받기를 허용한다(261208 사장).
    //  직거래·계좌 유도는 결제 뒤에도 막는다(추가금을 밖에서 받는 우회). 환불·실패·입금 대기는 결제 전과 같다.
    if (CONTACT_KINDS_ALLOWED_AFTER_PAYMENT.has(found.kind)) {
      const paid = await this.prisma.payment.findFirst({
        where: { userId: room.userId, proProfileId: room.proProfileId, status: { in: ['completed', 'escrowed', 'settled'] } },
        select: { id: true },
      });
      if (paid) return;
    }
    let warnings = 1;
    try {
      await this.prisma.chatBlockedMessage.create({
        data: { roomId, senderId: userId, kind: found.kind, content: String(content ?? '').slice(0, 2000) },
      });
      warnings = await this.prisma.chatBlockedMessage.count({ where: { senderId: userId } });
    } catch (e) {
      console.warn('[chat-guard] 막힌 글 기록 실패', (e as Error)?.message);
    }
    console.log(`[chat-guard] 막음 user=${userId.slice(0, 8)} room=${roomId.slice(0, 8)} kind=${found.kind} n=${warnings}`);
    throw new BadRequestException({
      statusCode: 400,
      error: 'Bad Request',
      code: CONTACT_BLOCK_CODE,
      kind: found.kind,
      label: found.label,
      warnings,
      message: contactBlockMessage(found),
    });
  }

  async sendAutoReply(roomId: string, userId: string, itemId: string) {
    const room = await this.prisma.chatRoom.findUnique({
      where: { id: roomId },
      select: { id: true, userId: true, proProfileId: true, proProfile: { select: { userId: true } } },
    });
    if (!room) throw new NotFoundException('채팅방을 찾을 수 없습니다');
    if (room.userId !== userId) throw new ForbiddenException('고객만 사용할 수 있습니다');
    const proUserId = room.proProfile?.userId;
    if (!proUserId) throw new NotFoundException('사회자를 찾을 수 없습니다');

    const { question, answer } = await this.autoReplyService.answerOf(room.proProfileId, itemId);
    // 사회자가 써 둔 답에 연락처·외부 유도가 있으면 질문만 나가고 답이 막히지 않게 미리 멈춘다(261208)
    if (checkOutboundContact(answer)) throw new BadRequestException('이 질문의 답변은 지금 보낼 수 없어요. 채팅으로 직접 물어봐 주세요.');

    const asked = await this.sendMessage(roomId, userId, {
      type: 'text' as any,
      content: question,
    } as any);
    const replied = await this.sendMessage(roomId, proUserId, {
      type: 'text' as any,
      content: answer,
      metadata: { autoReply: true },
    } as any);

    const memberIds = await this.getRoomMemberIds(roomId);
    for (const [message, senderId] of [[asked, userId], [replied, proUserId]] as const) {
      await this.chatRealtimeService.emitPersistedMessage(roomId, (message as any).id, {
        notifyUserIds: memberIds,
        roomUpdatedUserIds: memberIds,
        unreadUserIds: memberIds.filter((id) => id !== senderId),
        dashboardUserIds: memberIds,
      });
    }
    return { asked, replied };
  }

  async sendMessage(roomId: string, userId: string, dto: SendMessageDto) {
    await this.verifyMembership(roomId, userId);
    // 점검용 테스트 계정이 고객 쪽으로 보내는 말은 막는다 — 보내면 사회자에게 푸시·알림톡·AI 자동응답이 돈다(사회자로 쓰는 점검 계정의 사회자 쪽 말은 그대로)
    if (isTestLeadUserId(userId)) {
      const room = await this.prisma.chatRoom.findUnique({ where: { id: roomId }, select: { userId: true } });
      if (room?.userId === userId) throw new BadRequestException('테스트 계정은 사회자에게 메시지를 보낼 수 없어요');
    }
    // 거래 정지 사회자 방 · 연락처/외부 유도 글은 여기서 멈춘다(저장도 전달도 안 함, 261208)
    await this.guardOutbound(roomId, userId, dto.type, dto.content);

    const metadata =
      dto.metadata && typeof dto.metadata === 'object' && !Array.isArray(dto.metadata)
        ? dto.type === 'location'
          ? sanitizeLocationMetadata(dto.metadata)
          : dto.metadata
        : undefined;
    const clientMessageId =
      typeof metadata?.clientMessageId === 'string' ? metadata.clientMessageId : undefined;

    if (clientMessageId) {
      const cached = this.getRecentClientMessage(`${roomId}:${userId}:${clientMessageId}`);
      if (cached) return cached;
    }

    // image 타입이고 content 가 base64 data URL 이면 서버에 저장 후 공개 URL 로 대체
    let finalContent = dto.content;
    if (dto.type === 'image' && dto.content && dto.content.startsWith('data:image/')) {
      try {
        const match = dto.content.match(/^data:(image\/[a-z]+);base64,(.+)$/i);
        if (match) {
          const mime = match[1];
          const buffer = Buffer.from(match[2], 'base64');
          const ext = mime.split('/')[1] || 'jpg';
          const fakeFile: any = {
            fieldname: 'file',
            originalname: `chat-${Date.now()}.${ext}`,
            encoding: '7bit',
            mimetype: mime,
            size: buffer.length,
            buffer,
            destination: '',
            filename: '',
            path: '',
            stream: null as any,
          };
          const processed = await this.imageService.processImage(fakeFile, {
            requireFace: false,
            maxWidth: 1600,
            maxHeight: 1600,
            quality: 85,
          });
          finalContent = processed.webpPath || processed.path;
        }
      } catch (e) {
        // processImage 실패(미지원 포맷 등) → 원본을 DB 에 저장해 /uploads/:id 로라도 서빙
        try {
          const m2 = dto.content.match(/^data:([^;]+);base64,(.+)$/i);
          if (m2) {
            const raw = Buffer.from(m2[2], 'base64');
            finalContent = await this.imageService.saveRawMedia(raw, m2[1]);
            this.queueVideoCompress(finalContent, m2[1], raw.length);
          } else throw e;
        } catch {
          // 거대한 base64 를 content 로 흘리면(렌더 안 됨/DB·실시간 부하) 차라리 전송 실패 →
          // 클라이언트가 버블을 '전송 실패·재시도'로 유지(사진 사라짐 대신).
          throw new BadRequestException('이미지 저장에 실패했습니다. 잠시 후 다시 시도해주세요.');
        }
      }
    }

    // video / file 타입 base64 data URL → 이미지 변환 없이 원본 저장 후 공개 URL 로 대체
    if (
      (dto.type === 'video' || dto.type === 'file') &&
      dto.content &&
      dto.content.startsWith('data:')
    ) {
      try {
        const match = dto.content.match(/^data:([^;]+);base64,(.+)$/i);
        if (match) {
          const mime = match[1];
          const buffer = Buffer.from(match[2], 'base64');
          const originalName = (dto as any)?.metadata?.fileName as string | undefined;
          finalContent = await this.imageService.saveRawMedia(buffer, mime, originalName);
          // iOS 네이티브는 영상을 base64 로 보내 이 경로를 탄다 — 멀티파트(uploadMedia)와 동일하게 압축
          this.queueVideoCompress(finalContent, mime, buffer.length);
        }
      } catch (e) {
        // 저장 실패 시 거대한 base64 를 그대로 DB/실시간에 흘리지 않도록 전송 자체를 실패시킴
        throw new BadRequestException('미디어 저장에 실패했습니다. 잠시 후 다시 시도해주세요.');
      }
    }

    // 음성(261012) — 웹은 먼저 업로드해 /uploads URL 을 content 로 보낸다. 혹시 base64 data URL 로 오면
    // (소켓 경로는 DTO 검증이 없다) 원문을 DB·실시간에 흘리지 않고 저장 후 URL 로 바꾼다.
    if (dto.type === 'voice' && dto.content && dto.content.startsWith('data:')) {
      try {
        const match = dto.content.match(/^data:([^;,]+)(?:;[^,]*)?;base64,(.+)$/i);
        if (!match) throw new Error('bad data url');
        const buffer = Buffer.from(match[2], 'base64');
        if (!buffer.length || buffer.length > VOICE_MAX_BYTES) throw new Error('size');
        finalContent = (await this.saveVoiceBuffer(buffer, match[1])).url;
      } catch {
        throw new BadRequestException('음성 저장에 실패했습니다. 잠시 후 다시 시도해주세요.');
      }
    }
    if (dto.type === 'voice' && !finalContent) {
      throw new BadRequestException('음성 파일이 없습니다. 다시 녹음해 주세요.');
    }

    // [임시 진단] 채팅 미디어 전송 디버깅 (추후 제거)
    console.log(`[sendMessage] user=${userId.slice(0,8)} room=${roomId.slice(0,8)} type=${dto.type} inLen=${(dto.content || '').length} out=${(finalContent || '').slice(0, 48)}`);
    const participantIdsPromise = this.getRoomParticipantUserIds(roomId);
    const message = await this.prisma.message.create({
      data: {
        roomId,
        senderId: userId,
        type: dto.type,
        content: finalContent,
        // 위치는 정리한 metadata(261012), 그 밖의 타입은 예전 그대로 받은 값
        metadata: (dto.type === 'location' ? metadata : dto.metadata) as any,
        replyToId: dto.replyToId,
        mediaExpiresAt: ['image', 'file'].includes(dto.type)
          ? new Date(Date.now() + 20 * 24 * 60 * 60 * 1000) // 20 days
          : null,
      },
      include: {
        sender: { select: { id: true, name: true, profileImageUrl: true } },
        replyTo: { select: { id: true, content: true, senderId: true, type: true } },
      },
    });

    const participantIds = await participantIdsPromise;
    const receiverIds = participantIds.filter((participantId) => participantId !== userId);

    Promise.all([
      this.prisma.chatRoom.update({
        where: { id: roomId },
        data: {
          lastMessageId: message.id,
          lastMessageAt: message.createdAt,
          userDeletedAt: null,
          proDeletedAt: null,
        },
      }),
      participantIds.length > 0
        ? this.prisma.chatRoomMember.createMany({
            data: participantIds.map((participantId) => ({ roomId, userId: participantId })),
            skipDuplicates: true,
          })
        : Promise.resolve(),
      receiverIds.length > 0
        ? this.prisma.chatRoomMember.updateMany({
            where: { roomId, userId: { in: receiverIds } },
            data: { unreadCount: { increment: 1 } },
          })
        : Promise.resolve(),
    ]).then(async () => {
      for (const participantId of participantIds) {
        this.invalidateRoomsCache(participantId);
      }
      // 알림 끈 방(받는 쪽 멤버 isMuted)은 새 메시지 알림(알림함·푸시)을 건너뛴다 — 안 읽음 수는 위에서 그대로 올랐다
      const mutedReceiverIds = new Set(
        receiverIds.length > 0
          ? (await this.prisma.chatRoomMember
              .findMany({ where: { roomId, userId: { in: receiverIds }, isMuted: true }, select: { userId: true } })
              .catch(() => [] as { userId: string }[])).map((m) => m.userId)
          : [],
      );
      const senderName = message.sender?.name || '상대방';
      // 미디어 등은 URL/base64 원문 대신 라벨로 (푸시 알림 미리보기)
      const previewByType: Record<string, string> = {
        image: '사진을 보냈습니다', video: '동영상을 보냈습니다', file: '파일을 보냈습니다',
        audio: '음성 메시지를 보냈습니다', voice: '음성 메시지를 보냈습니다', location: '위치를 공유했습니다',
      };
      // 장소 검색으로 보낸 위치는 장소명을 같이(261012) — 좌표만 온 옛 위치는 예전 문구 그대로
      const placeName = dto.type === 'location' && typeof metadata?.placeName === 'string'
        ? String(metadata.placeName).trim().slice(0, 40)
        : '';
      const preview = placeName ? `장소: ${placeName}` : previewByType[dto.type] || (finalContent || '').slice(0, 40);
      // 자동응답·자동 인사는 문단마다 행이 따로라 첫 문단만 알린다 — 퀵매칭 전원 자동 승인(261111)이면 고객 한 명에게 방이 수십 개 열린다
      const autoReplyTail = Number((dto.metadata as any)?.autoReplyPart ?? 0) > 0;
      for (const receiverId of receiverIds) {
        if (mutedReceiverIds.has(receiverId) || autoReplyTail) continue;
        this.notificationService.createNotification(
          receiverId,
          'chat' as any,
          `${senderName}님의 메시지`,
          preview || '새 메시지가 도착했습니다.',
          { roomId, messageId: message.id },
        ).catch(() => {});
      }
    }).catch(() => undefined);

    const payload = { ...message, reactions: [], isRead: false };
    Object.defineProperty(payload, '__participantIds', {
      value: participantIds,
      enumerable: false,
    });
    if (clientMessageId) {
      this.setRecentClientMessage(`${roomId}:${userId}:${clientMessageId}`, payload);
    }

    // 고객이 보낸 말이면 사회자 자동응답을 살펴본다(자동응답 자신은 제외 — 무한 루프 방지)
    if (dto.type === 'text' && !(dto.metadata as any)?.autoReply) {
      this.maybeAutoRespondInBackground(roomId, userId, finalContent);
    }

    return payload;
  }

  async uploadImage(roomId: string, userId: string, file: Express.Multer.File) {
    await this.verifyMembership(roomId, userId);
    if (!file) {
      throw new BadRequestException('이미지 파일이 필요합니다.');
    }
    // 지금 배포된 웹 번들은 녹음(voice.webm / voice.m4a)도 이 /images 로 올린다(chat.api uploadAudio).
    // 이미지 변환기(processImage)는 audio/* 를 400 '지원하지 않는 이미지 형식'으로 거절해 음성이 한 건도 안 갔다
    // (261012 사장 '채팅창 내에서 갤럭시 장소/음성 전달 실패'). 녹음이면 음성 저장으로 돌린다 — 이미지 경로는 그대로.
    if (looksLikeVoiceUpload(file)) {
      return this.storeVoiceUpload(file);
    }

    const processed = await this.imageService.processImage(file, {
      requireFace: false,
      maxWidth: 1600,
      maxHeight: 1600,
      quality: 85,
    });

    return {
      imageUrl: processed.webpPath || processed.path,
      originalUrl: processed.path,
      width: processed.width,
      height: processed.height,
      size: processed.size,
      mimeType: processed.mimeType,
    };
  }

  // 멀티파트 미디어 업로드 → 공개 /uploads URL 반환 (메시지는 클라가 별도로 content=URL 로 전송).
  // 이미지: processImage(webp 변환), 동영상/파일: saveRawMedia(원본 DB 저장). 모두 DB 영구저장.
  /** '/uploads/<id>' 에서 id 만 뽑아 영상 압축 큐에 넣는다(영상이 아니거나 작으면 무시됨) */
  private queueVideoCompress(url: string, mimeType: string, size: number) {
    if (!url?.startsWith('/uploads/')) return;
    this.videoCompress.enqueue(url.slice('/uploads/'.length), mimeType, size);
  }

  async uploadMedia(roomId: string, userId: string, file: Express.Multer.File, type?: string) {
    await this.verifyMembership(roomId, userId);
    if (!file || !file.buffer) {
      throw new BadRequestException('파일이 필요합니다.');
    }
    const mime = file.mimetype || '';
    // 음성 녹음(웹 uploadAudio 가 type=voice 로 Railway 직결 업로드, 261012) → m4a 통일 저장.
    // mime 만 보고 판정하지 않는다 — 파일 첨부(type=file)로 보낸 mp3 등은 원본 파일 그대로 둬야 한다.
    if (type === 'voice' || type === 'audio') {
      const saved = await this.storeVoiceUpload(file);
      return { url: saved.url, audioUrl: saved.url, mimeType: saved.mimeType };
    }
    const isImage = type === 'image' || mime.startsWith('image/');
    if (isImage) {
      try {
        const processed = await this.imageService.processImage(file, {
          requireFace: false,
          maxWidth: 1600,
          maxHeight: 1600,
          quality: 85,
        });
        return { url: processed.webpPath || processed.path };
      } catch {
        // 미지원 포맷 등 → 원본 그대로 저장
        const url = await this.imageService.saveRawMedia(file.buffer, mime || 'image/jpeg', file.originalname);
        return { url };
      }
    }
    const url = await this.imageService.saveRawMedia(file.buffer, mime || 'application/octet-stream', file.originalname);
    // 영상은 뒤에서 다시 인코딩해 용량을 줄인다(URL 은 그대로, 바이트만 교체).
    // 응답은 여기서 바로 나가므로 업로드 체감 속도에는 영향이 없다.
    this.queueVideoCompress(url, mime, file.buffer.length);
    return { url };
  }

  /**
   * 채팅 녹음 저장(261012) — AAC m4a 로 바꿔(아이폰·갤럭시 공통 재생) DB 에 저장, 변환 실패면 원본 그대로.
   * 방 멤버 확인은 호출부(uploadImage/uploadMedia)가 이미 했다.
   */
  private async storeVoiceUpload(file: Express.Multer.File) {
    if (!file?.buffer?.length) {
      throw new BadRequestException('녹음 파일이 비어 있어요. 다시 녹음해 주세요.');
    }
    if (file.buffer.length > VOICE_MAX_BYTES) {
      throw new BadRequestException('음성 메시지가 너무 길어요. 짧게 나눠서 보내 주세요.');
    }
    const saved = await this.saveVoiceBuffer(file.buffer, file.mimetype, file.originalname);
    // url = 새 웹, audioUrl·imageUrl = 지금 배포된 웹(res.data.audioUrl || res.data.imageUrl)
    return { url: saved.url, audioUrl: saved.url, imageUrl: saved.url, mimeType: saved.mimeType };
  }

  private async saveVoiceBuffer(buffer: Buffer, mime?: string, originalName?: string) {
    const m4a = await transcodeVoiceToM4a(buffer, mime, originalName);
    if (m4a) {
      const url = await this.imageService.saveRawMedia(m4a, 'audio/mp4', 'voice.m4a');
      return { url, mimeType: 'audio/mp4' };
    }
    const mimeType = normalizeVoiceMime(mime, originalName);
    const ext = mimeType === 'audio/mp4' ? 'm4a' : (mimeType.split('/')[1] || 'webm');
    const url = await this.imageService.saveRawMedia(buffer, mimeType, `voice.${ext}`);
    return { url, mimeType };
  }

  async getRoomMemberIds(roomId: string) {
    return this.getRoomParticipantUserIds(roomId);
  }

  async editMessage(messageId: string, userId: string, dto: EditMessageDto) {
    const message = await this.prisma.message.findUnique({ where: { id: messageId } });
    if (!message) throw new NotFoundException('메시지를 찾을 수 없습니다');
    if (message.senderId !== userId) throw new ForbiddenException('본인 메시지만 수정할 수 있습니다');
    if (message.type !== 'text') throw new BadRequestException('텍스트 메시지만 수정 가능합니다');
    // 보낸 뒤 고쳐서 연락처를 넣는 것도 막는다(261208)
    await this.guardOutbound(message.roomId, userId, 'text', dto.content);

    return this.prisma.message.update({
      where: { id: messageId },
      data: { content: dto.content, isEdited: true, editedAt: new Date() },
    });
  }

  async deleteMessage(messageId: string, userId: string) {
    const message = await this.prisma.message.findUnique({ where: { id: messageId } });
    if (!message) throw new NotFoundException('메시지를 찾을 수 없습니다');
    if (message.senderId !== userId) throw new ForbiddenException('본인 메시지만 삭제할 수 있습니다');

    const deleted = await this.prisma.message.update({
      where: { id: messageId },
      data: { isDeleted: true, deletedAt: new Date() },
    });

    await this.refreshRoomLastVisibleMessage(message.roomId);
    const members = await this.prisma.chatRoomMember.findMany({
      where: { roomId: message.roomId },
      select: { userId: true },
    });
    for (const member of members) {
      this.invalidateRoomsCache(member.userId);
    }

    return deleted;
  }

  async addReaction(messageId: string, userId: string, dto: ReactToMessageDto) {
    const message = await this.prisma.message.findUnique({ where: { id: messageId } });
    if (!message) throw new NotFoundException('메시지를 찾을 수 없습니다');

    // Toggle: remove if exists, add if not
    const existing = await this.prisma.messageReaction.findUnique({
      where: { messageId_userId_emoji: { messageId, userId, emoji: dto.emoji } },
    });

    if (existing) {
      await this.prisma.messageReaction.delete({ where: { id: existing.id } });
      return { action: 'removed', emoji: dto.emoji };
    }

    await this.prisma.messageReaction.create({
      data: { messageId, userId, emoji: dto.emoji },
    });
    return { action: 'added', emoji: dto.emoji };
  }

  async markAsRead(roomId: string, userId: string) {
    await this.verifyMembership(roomId, userId);

    await this.prisma.chatRoomMember.updateMany({
      where: { roomId, userId },
      data: { unreadCount: 0, lastReadAt: new Date() },
    });
    // 읽고 나서 목록으로 돌아가면 10초 목록 캐시가 옛 안 읽음 수를 돌려줘 '새 메시지 N' 이 되살아났다
    this.invalidateRoomsListCache(userId);

    Promise.resolve().then(async () => {
      const unreadMessages = await this.prisma.message.findMany({
        where: {
          roomId,
          senderId: { not: userId },
          reads: { none: { userId } },
        },
        select: { id: true },
        orderBy: { createdAt: 'desc' },
        take: 100,
      });
      if (unreadMessages.length === 0) return;
      await this.prisma.messageRead.createMany({
        data: unreadMessages.map((m) => ({ messageId: m.id, userId })),
        skipDuplicates: true,
      });
    }).catch(() => undefined);

    return { readCount: 0 };
  }

  // ─── Photo Gallery ───────────────────────────────────────────────────────

  async getPhotoGallery(roomId: string, userId: string, query: PhotoGalleryQueryDto) {
    await this.verifyMembership(roomId, userId);

    const { page = 1, limit = 30 } = query;

    const [photos, total] = await Promise.all([
      this.prisma.message.findMany({
        where: {
          roomId,
          type: 'image',
          isDeleted: false,
          OR: [
            { mediaExpiresAt: null },
            { mediaExpiresAt: { gt: new Date() } },
          ],
        },
        select: {
          id: true,
          content: true,
          metadata: true,
          createdAt: true,
          mediaExpiresAt: true,
          sender: { select: { id: true, name: true } },
        },
        orderBy: { createdAt: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.message.count({
        where: {
          roomId,
          type: 'image',
          isDeleted: false,
          OR: [
            { mediaExpiresAt: null },
            { mediaExpiresAt: { gt: new Date() } },
          ],
        },
      }),
    ]);

    return { data: photos, total, page, limit, hasMore: page * limit < total };
  }

  // ─── Frequent Messages ───────────────────────────────────────────────────

  async getFrequentMessages(userId: string) {
    return this.prisma.frequentMessage.findMany({
      where: { userId },
      orderBy: { displayOrder: 'asc' },
    });
  }

  async createFrequentMessage(userId: string, dto: CreateFrequentMessageDto) {
    return this.prisma.frequentMessage.create({
      data: { userId, content: dto.content, displayOrder: dto.displayOrder ?? 0 },
    });
  }

  async updateFrequentMessage(id: string, userId: string, dto: UpdateFrequentMessageDto) {
    const msg = await this.prisma.frequentMessage.findUnique({ where: { id } });
    if (!msg) throw new NotFoundException();
    if (msg.userId !== userId) throw new ForbiddenException();

    return this.prisma.frequentMessage.update({
      where: { id },
      data: { ...dto },
    });
  }

  async deleteFrequentMessage(id: string, userId: string) {
    const msg = await this.prisma.frequentMessage.findUnique({ where: { id } });
    if (!msg) throw new NotFoundException();
    if (msg.userId !== userId) throw new ForbiddenException();

    await this.prisma.frequentMessage.delete({ where: { id } });
  }

  // ─── Cron Jobs ───────────────────────────────────────────────────────────

  @Cron(CronExpression.EVERY_DAY_AT_3AM)
  async cleanupExpiredMedia() {
    // Delete expired media messages (20 days old)
    await this.prisma.message.updateMany({
      where: {
        type: { in: ['image', 'file'] },
        mediaExpiresAt: { lte: new Date() },
        isDeleted: false,
      },
      data: {
        isDeleted: true,
        deletedAt: new Date(),
        content: '만료된 미디어입니다',
      },
    });
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  private async verifyMembership(roomId: string, userId: string) {
    if (this.hasCachedMembership(roomId, userId)) {
      return { roomId, userId };
    }

    const member = await this.prisma.chatRoomMember.findUnique({
      where: { roomId_userId: { roomId, userId } },
      select: { roomId: true, userId: true },
    });
    if (member) {
      this.cacheMembership(roomId, userId);
      return member;
    }

    const participantUserIds = await this.getChatParticipantUserIds(userId);
    let room = await this.prisma.chatRoom.findFirst({
      where: {
        id: roomId,
        OR: this.fastChatRoomParticipantWhere(participantUserIds),
      },
      select: { id: true, userId: true, proProfile: { select: { userId: true } }, members: { select: { userId: true } } },
    });
    if (!room) {
      const legacyParticipantUserIds = await this.getChatParticipantUserIds(userId, { includeLegacy: true });
      room = await this.prisma.chatRoom.findFirst({
        where: {
          id: roomId,
          OR: this.chatRoomParticipantWhere(legacyParticipantUserIds),
        },
        select: { id: true, userId: true, proProfile: { select: { userId: true } }, members: { select: { userId: true } } },
      });
    }
    if (!room) throw new ForbiddenException('채팅방에 접근할 수 없습니다');

    await this.prisma.chatRoomMember.createMany({
      data: [{ roomId, userId }],
      skipDuplicates: true,
    });
    this.cacheRoomParticipants(roomId, [room.userId, room.proProfile?.userId, ...room.members.map((m) => m.userId), userId]);
    const repairedMember = await this.prisma.chatRoomMember.findUnique({
      where: { roomId_userId: { roomId, userId } },
      select: { roomId: true, userId: true },
    });
    if (!repairedMember) throw new ForbiddenException('채팅방에 접근할 수 없습니다');
    this.cacheMembership(roomId, userId);
    return repairedMember;
  }

  private groupReactions(reactions: { id: string; emoji: string; userId: string }[]) {
    const map = new Map<string, { emoji: string; count: number; userIds: string[] }>();
    for (const r of reactions) {
      const existing = map.get(r.emoji);
      if (existing) {
        existing.count++;
        existing.userIds.push(r.userId);
      } else {
        map.set(r.emoji, { emoji: r.emoji, count: 1, userIds: [r.userId] });
      }
    }
    return Array.from(map.values());
  }
}
