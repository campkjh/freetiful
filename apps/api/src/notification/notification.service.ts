import { Injectable, Logger, NotFoundException, ForbiddenException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service';
import { PushService } from '../push/push.service';
import { BizTalkService } from '../biztalk/biztalk.service';
import { MatchAlimtalkService } from '../biztalk/match-alimtalk.service';
import { NotificationType } from '@prisma/client';
import axios from 'axios';

type PushSettingKey =
  | 'chatPush'
  | 'bookingPush'
  | 'paymentPush'
  | 'reviewPush'
  | 'systemPush'
  | 'marketingPush';

@Injectable()
export class NotificationService {
  private readonly logger = new Logger(NotificationService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
    private readonly pushService: PushService,
    private readonly bizTalkService: BizTalkService,
    private readonly matchAlimtalk: MatchAlimtalkService,
  ) {}

  private getOneSignalConfig() {
    const appId = this.config.get<string>('ONESIGNAL_APP_ID');
    const apiKey =
      this.config.get<string>('ONESIGNAL_REST_API_KEY') ||
      this.config.get<string>('ONESIGNAL_API_KEY') ||
      this.config.get<string>('ONESIGNAL_REST_KEY');
    return { appId, apiKey };
  }

  private settingKeyForType(type: NotificationType): PushSettingKey {
    const map: Record<string, PushSettingKey> = {
      chat: 'chatPush',
      booking: 'bookingPush',
      payment: 'paymentPush',
      review: 'reviewPush',
      system: 'systemPush',
      marketing: 'marketingPush',
    };
    return map[String(type)] || 'systemPush';
  }

  private async isPushAllowed(userId: string, type: NotificationType) {
    const settingKey = this.settingKeyForType(type);
    const settings = await this.prisma.notificationSettings.findUnique({ where: { userId } });
    if (!settings) return settingKey !== 'marketingPush';
    return settings[settingKey] !== false;
  }

  private withClickTarget(type: NotificationType, data?: Record<string, any>) {
    const next = { ...(data || {}) };
    const roomId = next.roomId || next.chatRoomId || next.room_id || next.chat_room_id;
    const explicitLink = next.url || next.link || next.deepLink || next.deeplink || next.launchURL || next.launchUrl;
    // roomId 는 클라이언트가 뱃지·알림 dedup 에 쓰므로 클릭 목적지와 무관하게 항상 정규화해 둔다.
    if (roomId) {
      const normalizedRoomId = String(roomId);
      next.roomId = normalizedRoomId;
      next.chatRoomId = normalizedRoomId;
    }
    // 호출부가 목적지를 명시했으면 그게 최우선 — roomId 가 같이 실려 있어도 덮어쓰지 않는다.
    // (sw.js 와 iOS clickTarget 도 url 을 먼저 보므로 이쪽이 전 구간 일관된 순서다)
    if (explicitLink) next.url = String(explicitLink);
    else if (roomId) next.url = `/chat/${String(roomId)}`;
    // 견적 알림인데 방·목적지가 없으면 채팅 목록(견적서는 채팅방에 있다) — 예전엔 없는 /quote/:id 로 보내 404 가 났다(260928)
    else if (next.quotationId) next.url = '/chat';
    else if (next.proProfileId) next.url = `/pros/${next.proProfileId}`;
    else if (next.matchRequestId || next.type === 'match_request') next.url = '/pro-dashboard/inquiries';
    else if (String(type) === 'chat') next.url = '/chat';
    else if (String(type) === 'booking') next.url = '/main';
    else if (String(type) === 'payment') next.url = '/my/payment-history';
    else if (String(type) === 'review') next.url = '/my/reviews';
    else next.url = '/notifications';
    next.link = next.url;
    next.deepLink = next.url;
    next.deeplink = next.url;
    next.launchURL = next.url;
    return next;
  }

  private oneSignalLaunchUrls(data?: Record<string, any>) {
    const raw = data?.url || data?.link || data?.deepLink || data?.deeplink || data?.launchURL;
    if (!raw || typeof raw !== 'string') return {};
    let path = raw.startsWith('/') ? raw : `/${raw}`;
    let webUrl = `https://freetiful.com${path}`;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      try {
        const parsed = new URL(raw);
        path = parsed.pathname + (parsed.search || '');
        webUrl = raw;
      } catch {
        return {};
      }
    }
    const appUrl = `freetiful://${path.replace(/^\/+/, '')}`;
    return { app_url: appUrl, web_url: webUrl };
  }

  /**
   * OneSignal 푸시 발송 — 2단계 폴백 패턴 (onelinesolution에서 이식)
   * 1차: external_id로 시도 (재설치·토큰갱신에 강함)
   * 2차: 1차 실패 시 DB의 subscription_id로 재시도
   */
  private async sendOneSignalPush(userId: string, title: string, body: string, data?: Record<string, any>): Promise<boolean> {
    const { appId, apiKey } = this.getOneSignalConfig();
    if (!appId || !apiKey) {
      this.logger.warn(`[OneSignal] skip — appId=${!!appId} apiKey=${!!apiKey}`);
      return false;
    }

    const payloadBase = {
      app_id: appId,
      target_channel: 'push',
      headings: { en: title, ko: title },
      contents: { en: body, ko: body },
      data: data || {},
      ...this.oneSignalLaunchUrls(data),
    };

    // 1차: external_id 경로
    try {
      const res = await axios.post(
        'https://onesignal.com/api/v1/notifications',
        { ...payloadBase, include_aliases: { external_id: [userId] } },
        { headers: { Authorization: `Key ${apiKey}`, 'Content-Type': 'application/json' }, timeout: 5000 },
      );
      const hasId = !!res.data?.id;
      const recipients = Number(res.data?.recipients || 0);
      this.logger.log(
        `[OneSignal] external_id=${userId} → id=${res.data?.id} recipients=${recipients} errors=${JSON.stringify(res.data?.errors ?? null)}`,
      );
      // id가 있고 "not subscribed"(실제 구독자 없음) 에러가 아니면 전송 성공으로 간주.
      // recipients 가 전파 지연으로 0 으로 보고돼도 alias 전송은 이미 됐으므로,
      // subscription_id 폴백을 또 태우면 같은 기기에 알림이 2번 간다(중복 원인). 폴백은 진짜 미연결일 때만.
      const notSubscribed =
        Array.isArray(res.data?.errors) &&
        (res.data.errors as unknown[]).some(
          (x) => typeof x === 'string' && x.includes('not subscribed'),
        );
      if (res.status >= 200 && res.status < 300 && hasId && !notSubscribed) return true;
    } catch (e: unknown) {
      const err = e as { response?: { status?: number; data?: unknown }; message?: string };
      this.logger.warn(
        `[OneSignal] external_id FAIL ${userId} status=${err.response?.status} data=${JSON.stringify(err.response?.data)} — trying subscription_id fallback`,
      );
    }

    // 2차: subscription_id 폴백
    const subscriptionIds = await this.pushService.getOneSignalSubscriptionIds([userId]);
    if (!subscriptionIds.length) {
      this.logger.warn(`[OneSignal] no subscription_id in DB for ${userId} — bridge never delivered playerId`);
      return false;
    }

    try {
      const res = await axios.post(
        'https://onesignal.com/api/v1/notifications',
        { ...payloadBase, include_subscription_ids: subscriptionIds },
        { headers: { Authorization: `Key ${apiKey}`, 'Content-Type': 'application/json' }, timeout: 5000 },
      );
      this.logger.log(
        `[OneSignal] subscription_id fallback ${userId} subs=${subscriptionIds.length} → id=${res.data?.id} recipients=${res.data?.recipients ?? 'n/a'}`,
      );
      return Number(res.data?.recipients || 0) > 0 || !!res.data?.id;
    } catch (e: unknown) {
      const err = e as { response?: { status?: number; data?: unknown }; message?: string };
      this.logger.error(
        `[OneSignal] subscription_id FAIL ${userId} status=${err.response?.status} data=${JSON.stringify(err.response?.data)}`,
      );
      return false;
    }
  }

  async getNotifications(userId: string, page: number = 1, limit: number = 20) {
    const skip = (page - 1) * limit;

    const [notifications, total] = await Promise.all([
      this.prisma.notification.findMany({
        where: { userId },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.notification.count({ where: { userId } }),
    ]);

    return {
      data: notifications,
      meta: {
        total,
        page,
        limit,
        totalPages: Math.ceil(total / limit),
      },
    };
  }

  async markAsRead(userId: string, notificationId: string) {
    const notification = await this.prisma.notification.findUnique({
      where: { id: notificationId },
    });

    if (!notification) {
      throw new NotFoundException('Notification not found');
    }

    if (notification.userId !== userId) {
      throw new ForbiddenException('Cannot access this notification');
    }

    return this.prisma.notification.update({
      where: { id: notificationId },
      data: { isRead: true, readAt: new Date() },
    });
  }

  async markAllAsRead(userId: string) {
    const result = await this.prisma.notification.updateMany({
      where: { userId, isRead: false },
      data: { isRead: true, readAt: new Date() },
    });

    return { updatedCount: result.count };
  }

  async getUnreadCount(userId: string) {
    const count = await this.prisma.notification.count({
      where: { userId, isRead: false },
    });

    return { count };
  }

  async deleteNotification(userId: string, notificationId: string) {
    const result = await this.prisma.notification.deleteMany({
      where: { id: notificationId, userId },
    });
    if (result.count === 0) {
      throw new NotFoundException('Notification not found');
    }
    return { ok: true, deletedCount: result.count };
  }

  async deleteAll(userId: string) {
    const result = await this.prisma.notification.deleteMany({
      where: { userId },
    });
    return { deletedCount: result.count };
  }

  async createNotification(
    userId: string,
    type: NotificationType,
    title: string,
    body: string,
    data?: Record<string, any>,
  ) {
    this.logger.log(`[createNotification] userId=${userId} type=${type} title="${title}"`);
    const pushData = this.withClickTarget(type, data);
    const notification = await this.prisma.notification.create({
      data: {
        userId,
        type,
        title,
        body,
        data: pushData,
      },
    });

    void this.dispatchPush(userId, type, title, body, pushData, notification.id);
    void this.dispatchBizTalk(userId, type, title, body, pushData, notification.id);
    return notification;
  }

  async queueMatchReceipt(userId: string, matchRequestId: string) {
    await this.matchAlimtalk.enqueue('request_received', userId, matchRequestId).catch(() => {
      this.logger.warn('Match Alimtalk receipt could not be queued');
    });
  }

  private async dispatchPush(
    userId: string,
    type: NotificationType,
    title: string,
    body: string,
    data: Record<string, any>,
    notificationId: string,
  ) {
    try {
      if (!(await this.isPushAllowed(userId, type))) return;
      const settingKey = this.settingKeyForType(type);
      const pushData = { ...data, notificationId };
      const oneSignalSent = await this.sendOneSignalPush(userId, title, body, pushData);
      const webResult = oneSignalSent
        ? { sent: 0, targets: 0 }
        : await this.pushService.sendWebPush({
          userIds: [userId],
          title,
          body,
          settingKey: settingKey as any,
          event: String(type),
          data: pushData,
        }).catch(() => ({ sent: 0, targets: 0 }));
      if (oneSignalSent || webResult.sent > 0) {
        await this.prisma.notification.update({
          where: { id: notificationId },
          data: { sentPush: true },
        }).catch(() => undefined);
      }
    } catch (e) {
      this.logger.warn(`[dispatchPush] failed notification=${notificationId} ${String(e).slice(0, 200)}`);
    }
  }

  private async dispatchBizTalk(
    userId: string,
    type: NotificationType,
    title: string,
    body: string,
    data: Record<string, any>,
    notificationId: string,
  ) {
    try {
      if (!(await this.isPushAllowed(userId, type))) return;
      // 푸시만 — 알림톡은 다른 알림이 이미 맡았다(예: 자동 안내를 보냈다는 알림은 고객 메시지 알림의 customer_reply 가 알림톡).
      //   옛 경로(sendForNotification)는 제목·본문 글자로 템플릿을 짐작해 엉뚱한 알림톡을 보내므로 여기서 끊는다.
      if (data.skipBizTalk) return;
      if (this.matchAlimtalk.enabled) {
        // 사회자 대신 방이 열렸다(자동 승인·1:1 문의) — A00081 '새로운 고객님께서 의뢰 메세지를 보냈습니다'(261201)
        if (data.matchAlimtalkEvent === 'chat_started' && typeof data.matchRequestId === 'string') {
          await this.matchAlimtalk.enqueue('chat_started', userId, data.matchRequestId);
          return;
        }
        if (data.matchAlimtalkEvent === 'new_quote_request' && typeof data.matchRequestId === 'string') {
          await this.matchAlimtalk.enqueue('new_quote_request', userId, data.matchRequestId);
          return;
        }
        if (type === 'chat' && typeof data.roomId === 'string' && typeof data.messageId === 'string') {
          await this.matchAlimtalk.enqueueChat(userId, data.roomId, data.messageId);
          return;
        }
        if (type === 'chat' && data.matchAlimtalkEvent === 'room_opened') return;
      }
      const result = await this.bizTalkService.sendForNotification({ userId, type, title, body, data });
      if (result.sent) {
        this.logger.log(`[BizTalk] notification=${notificationId} delivered`);
      }
    } catch (e) {
      this.logger.warn(`[dispatchBizTalk] failed notification=${notificationId} ${String(e).slice(0, 200)}`);
    }
  }
}
