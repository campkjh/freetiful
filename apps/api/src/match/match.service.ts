import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  UnauthorizedException,
  Logger,
} from '@nestjs/common';
import { randomAnimalAvatar } from '../common/default-avatar';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { v4 as uuid } from 'uuid';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationService } from '../notification/notification.service';
import { ChatRealtimeService } from '../chat/chat-realtime.service';
import { ChatService } from '../chat/chat.service';
import {
  MATCH_EXCLUDED_PRO_IDS,
  QUICK_MATCH_SOURCE,
  customerContactMethod,
  rawForPro,
  sharedCustomerPhone,
} from './quick-match.config';
import { QuickMatchRosterService, type QuickMatchFeatured } from './quick-match-roster.service';
import { isTestLeadUserId } from './test-lead';
import { attributeLandingLead, leadLandingPage } from '../landing/landing-attribution';
import { newRefreshToken } from '../auth/session-token';
import { inferVia, type LoginVia } from '../common/admin-access';

const REFRESH_TOKEN_TTL_MS = 7 * 24 * 60 * 60 * 1000;

const CATEGORY_ALIASES: Record<string, string[]> = {
  mc: ['사회자', 'MC', '전문 사회자', '전문사회자', '결혼식 사회자', '결혼식사회자'],
  weddingmc: ['사회자', 'MC', '전문 사회자', '전문사회자', '결혼식 사회자', '결혼식사회자'],
  weddinghost: ['사회자', 'MC', '전문 사회자', '전문사회자', '결혼식 사회자', '결혼식사회자'],
  사회자: ['사회자', 'MC', '전문 사회자', '전문사회자', '결혼식 사회자', '결혼식사회자'],
  전문사회자: ['사회자', 'MC', '전문 사회자', '전문사회자', '결혼식 사회자', '결혼식사회자'],
  결혼식사회자: ['사회자', 'MC', '전문 사회자', '전문사회자', '결혼식 사회자', '결혼식사회자'],
  singer: ['가수', '축가'],
  가수: ['가수', '축가'],
  축가: ['가수', '축가'],
  host: ['쇼호스트', '쇼 호스트'],
  showhost: ['쇼호스트', '쇼 호스트'],
  쇼호스트: ['쇼호스트', '쇼 호스트'],
};

const EVENT_ALIASES: Record<string, string[]> = {
  wedding: ['결혼식', '웨딩', '본식'],
  결혼식: ['결혼식', '웨딩', '본식'],
  birthday: ['생신잔치 (환갑/칠순)', '생신잔치', '환갑', '칠순'],
  생신잔치: ['생신잔치 (환갑/칠순)', '생신잔치', '환갑', '칠순'],
  dol: ['돌잔치', '돌'],
  돌잔치: ['돌잔치', '돌'],
  corporate: ['기업행사', '공식행사', '컨퍼런스', '워크숍', '송년회', '체육대회', '레크리에이션', '팀빌딩', '기업PT', '라이브커머스'],
  기업행사: ['기업행사', '공식행사', '컨퍼런스', '워크숍', '송년회', '체육대회', '레크리에이션', '팀빌딩', '기업PT', '라이브커머스'],
  class: ['강의/클래스', '강의', '클래스'],
  강의클래스: ['강의/클래스', '강의', '클래스'],
};

function normalizeLookupKey(value?: string | null) {
  return String(value || '')
    .trim()
    .toLowerCase()
    .replace(/[\s._·・/-]+/g, '');
}

function uniqueStrings(values: Array<string | null | undefined>) {
  return Array.from(new Set(values.map((v) => String(v || '').trim()).filter(Boolean)));
}


/** 사회자 새요청 목록이 rawUserInput 에서 읽는 키(웹 pro-dashboard/inquiries·pro-requests-prefetch, iOS NativeHomeData) */
const PRO_LIST_RAW_KEYS = ['categoryName', 'eventType', 'date', 'timeStart', 'location', 'eventPart', 'note'] as const;

/** 요청 하나에 자동 승인으로 방을 여는 사회자 수(261112 사장 '3명 정도') */
const AUTO_OPEN_PER_REQUEST = 3;

@Injectable()
export class MatchService {
  private readonly logger = new Logger(MatchService.name);

  constructor(
    private prisma: PrismaService,
    private notificationService: NotificationService,
    private chatRealtimeService: ChatRealtimeService,
    private chatService: ChatService,
    private jwt: JwtService,
    private config: ConfigService,
    private quickRoster: QuickMatchRosterService,
  ) {}

  /**
   * 사회자에게 내보내지 않는 "테스트 의뢰" 판정.
   *
   * 판정되면 MatchDelivery 를 만들지 않는다 → 알림도, 사회자 문의목록 노출도 함께 사라진다
   * (문의목록이 MatchDelivery 기준이라 뿌리에서 한 번만 막으면 된다).
   * 의뢰 레코드 자체는 그대로 남으므로 어드민에서는 보이고, 고객 화면도 평소처럼 매칭 UI 가 돈다.
   */
  // 점검용 계정 명단 = ./test-lead.ts (웹 lib/test-lead.ts 와 같게 유지)
  private isTestLead(userId: string, requesterName?: string | null, rawUserInput?: any): boolean {
    if (isTestLeadUserId(userId)) return true;
    const candidates = [rawUserInput?.name, requesterName];
    return candidates.some((v) => {
      // 공백을 지우고 정확히 '테스트' 일 때만. '테스트일'·'김테스트' 같은 실제 이름 오탐을 막는다.
      const s = String(v ?? '').replace(/\s/g, '');
      return s === '테스트' || s.toLowerCase() === 'test';
    });
  }

  /** 사용자가 매칭 요청 생성 */
  async createMatchRequest(
    userId: string,
    data: {
      categoryId: string;
      eventCategoryId?: string;
      eventDate?: string;
      eventTime?: string;
      eventLocation?: string;
      budgetMin?: number;
      budgetMax?: number;
      type: 'multi' | 'single';
      styleOptionIds?: string[];
      personalityOptionIds?: string[];
      selectedProProfileIds?: string[];
      rawUserInput?: any;
    },
  ) {
    if (!data.categoryId) {
      throw new BadRequestException('카테고리를 선택해주세요.');
    }

    const category = await this.resolveCategory(data.categoryId, data.rawUserInput);
    const eventCategory = await this.resolveEventCategory(
      category.id,
      data.eventCategoryId,
      data.rawUserInput,
    );
    const [styleOptionIds, personalityOptionIds, requester] = await Promise.all([
      this.resolveStyleOptionIds(category.id, data.styleOptionIds),
      this.resolvePersonalityOptionIds(data.personalityOptionIds),
      // 알림 문구용 고객명 + 테스트 판정 + 연락처 보강에 함께 쓴다
      this.prisma.user.findUnique({ where: { id: userId }, select: { name: true, phone: true } }),
    ]);
    const customerName = requester?.name?.trim() || '고객';
    const testLead = this.isTestLead(userId, requester?.name, data.rawUserInput);
    // 퀵매칭 — 고른 사회자 중 지정 사회자에게만 고객 번호를 보인다(260927 사장). 서버가 명단으로 정하고, 폼이 보낸 값은 버린다.
    // 명단 = 어드민 '퀵매칭' 스위치(DB, 261005) — 표가 없으면 config 옛 명단.
    // 폼 값으로는 좁히기만 한다: 리롤 묶음(quickBatch 'reroll' = 화면이 '번호 안 감·채팅으로'라 안내한 신청)이면 아무에게도 번호를 주지 않는다
    //   — 명단이 어드민에서 바뀌므로, 고객이 목록을 받은 뒤 새로 켠 사회자를 리롤 목록에서 고르면 번호가 가던 틈을 막는다.
    // DB 일시 오류로 대신 쓴 명단(degraded)이면 번호 공개는 닫는다(첫 화면 후보는 그대로 돈다).
    const quickMatch = data.rawUserInput?.source === QUICK_MATCH_SOURCE;
    const rerollBatch = quickMatch && data.rawUserInput?.quickBatch === 'reroll';
    const roster = quickMatch && !rerollBatch ? await this.quickRoster.roster() : null;
    const featuredIds = roster && !roster.degraded ? roster.ids : null;
    // 테스트 의뢰는 아무에게도 번호를 열지 않는다 — 이 의뢰 id 로 사회자와 방이 하나라도 생기면 방에서 번호가 보이던 틈(sharedCustomerPhone)
    const phoneSharedProProfileIds = featuredIds && !testLead
      ? Array.from(new Set(data.selectedProProfileIds || [])).filter((id) => featuredIds.has(id))
      : [];

    // 폼에 적은 연락처를 계정에도 남긴다.
    // 로그인 상태로 랜딩 폼을 내면 이 경로(createMatchRequest)를 타는데, 예전엔 번호를 버려서
    // 소셜 가입 고객은 계정에 연락처가 영영 비어 있었다(어드민에서 연락 불가, 비회원 로그인도 불가).
    let savePhone: Promise<unknown> | undefined;
    if (!testLead && !requester?.phone) {
      const typed = String(data.rawUserInput?.phone ?? '').replace(/[^0-9]/g, '');
      if (typed.length >= 10 && typed.length <= 11) {
        // phone 은 unique — 이미 다른 계정이 쓰고 있으면 조용히 넘어간다
        savePhone = this.prisma.user
          .update({ where: { id: userId }, data: { phone: typed } })
          .catch(() => {});
      }
    }

    const matchRequest = await this.prisma.matchRequest.create({
      data: {
        userId,
        type: data.type,
        categoryId: category.id,
        eventCategoryId: eventCategory?.id,
        // '협의'/'추후 협의' 같은 비정형 입력 방어 — Invalid Date 로 생성 자체가 500 나던 버그.
        // 원문은 rawUserInput 에 보존되므로 파싱 불가 값은 미정(undefined)으로 저장.
        eventDate: (() => {
          if (!data.eventDate) return undefined;
          const d = new Date(data.eventDate);
          return Number.isNaN(d.getTime()) ? undefined : d;
        })(),
        eventTime: (() => {
          if (!data.eventTime) return undefined;
          const t = new Date(`1970-01-01T${data.eventTime}`);
          return Number.isNaN(t.getTime()) ? undefined : t;
        })(),
        eventLocation: data.eventLocation,
        budgetMin: data.budgetMin,
        budgetMax: data.budgetMax,
        rawUserInput: this.buildRawUserInput(data.rawUserInput, {
          originalCategoryId: data.categoryId,
          originalEventCategoryId: data.eventCategoryId,
          resolvedCategoryId: category.id,
          resolvedCategoryName: category.name,
          resolvedEventCategoryId: eventCategory?.id,
          resolvedEventCategoryName: eventCategory?.name,
          // 어드민에서 "왜 사회자에게 안 갔는지" 알 수 있게 남긴다
          ...(testLead ? { suppressedAsTestLead: true } : {}),
          phoneSharedProProfileIds,
          // 퀵매칭은 사회자 전원에게 가므로(261111) 고객이 고른 사람을 따로 남긴다 — 사회자 새요청 '개인요청/모두에게' 표시 근거
          ...(quickMatch ? { quickPickedProProfileIds: Array.from(new Set(data.selectedProProfileIds || [])).filter(Boolean) } : {}),
        }),
        styles: styleOptionIds.length
          ? {
              create: styleOptionIds.map((styleOptionId) => ({
                styleOptionId,
              })),
            }
          : undefined,
        personalities: personalityOptionIds.length
          ? {
              create: personalityOptionIds.map(
                (personalityOptionId) => ({ personalityOptionId }),
              ),
            }
          : undefined,
      },
      include: {
        category: true,
        eventCategory: true,
        styles: { include: { styleOption: true } },
        personalities: { include: { personalityOption: true } },
      },
    });

    // 사회자 상세에서 한 사람에게 보낸 1:1 문의 — 기다리지 않고 그 자리에서 방을 열고 사회자 인사를 보낸다.
    //   응답에 roomId 를 실어 화면이 바로 채팅방으로 간다(261112 사장 '1:1문의 하면 채팅방으로 바로 이동, 사회자가 바로 채팅').
    //   사회자가 자동 승인을 꺼 뒀어도 연다 — 고객이 이 사회자를 직접 골라 말을 건 것이라서.
    const directIds = Array.from(new Set(data.selectedProProfileIds || [])).filter(Boolean);
    const directInquiry = !testLead && !quickMatch && data.type === 'single' && directIds.length === 1;
    let roomId: string | null = null;

    // 테스트 의뢰는 사회자에게 내보내지 않는다 — MatchDelivery 를 안 만들면
    // 알림(새로운 섭외 요청)도, 사회자 문의목록 노출도 함께 막힌다.
    if (testLead) {
      this.logger.log(
        `[match] 테스트 의뢰 — 사회자 발송 생략 (matchRequestId=${matchRequest.id}, userId=${userId})`,
      );
    } else {
      // 선택한 전문가가 있으면 해당 전문가에게만, 없으면 카테고리 일치 전문가에게 fan-out.
      // 퀵매칭은 고른 사람만이 아니라 사회자 전원에게(261111 사장 '모든 사회자가 매칭되게, 모두에게 알림') — 고른 사람이 자동 승인 앞줄.
      // 전달 레코드가 만들어진 뒤 성공 응답을 보내야 전문가 홈/새요청에 즉시 보인다.
      // 1:1 문의 대상 — 방을 바로 열면 autoAcceptDelivery 가 '새 고객과 채팅이 시작됐어요' 를 보내므로 '새로운 섭외 요청' 은 빼고,
      //   방을 못 열었을 때만 아래에서 '새로운 섭외 요청' 을 따로 보낸다(알림이 0개가 되지 않게).
      const directTarget = directInquiry
        ? await this.prisma.proProfile.findUnique({ where: { id: directIds[0] }, select: { userId: true } })
        : null;
      const directUserId = directTarget?.userId && directTarget.userId !== userId ? directTarget.userId : null;
      await this.fanoutMatchRequestToPros(
        matchRequest.id,
        category.id,
        category.name,
        quickMatch ? undefined : data.selectedProProfileIds,
        customerName,
        userId,
        // 매칭 제외 사회자 — 다수견적·퀵매칭에선 빼고, 프로필에서 직접 고른 1:1 문의만 그대로 보낸다
        {
          excludeBlocked: quickMatch || !(data.selectedProProfileIds || []).length,
          firstProProfileIds: quickMatch ? data.selectedProProfileIds : undefined,
          skipAutoOpen: directInquiry,
          skipNotifyUserIds: directUserId ? [directUserId] : undefined,
        },
      );
      if (directUserId) {
        roomId = await this.chatService
          .autoAcceptDelivery(directUserId, userId, matchRequest.id, { force: true })
          .catch((error) => {
            this.logger.warn(`[match] 1:1 문의 방 열기 실패 (matchRequestId=${matchRequest.id}): ${error?.message || error}`);
            return null;
          });
        if (!roomId) {
          const delivered = await this.prisma.matchDelivery
            .findFirst({ where: { matchRequestId: matchRequest.id, proProfileId: directIds[0] }, select: { id: true } })
            .catch(() => null);
          if (delivered) this.notifyNewRequest(directUserId, matchRequest.id, customerName);
        }
      }
    }

    if (!testLead) {
      void Promise.resolve(savePhone).then(() => this.notificationService.queueMatchReceipt(userId, matchRequest.id));
      await attributeLandingLead(this.prisma, {
        page: leadLandingPage(data.rawUserInput?.source),
        sessionKey: data.rawUserInput?.landingSessionKey,
        userId, matchRequestId: matchRequest.id,
      }).catch((error) => this.logger.warn(`Landing attribution failed: ${error?.message}`));
    }

    this.chatRealtimeService.emitMatchUpdated([userId], {
      kind: 'match-request-created',
      matchRequestId: matchRequest.id,
    });

    return { ...matchRequest, roomId };
  }

  private async resolveCategory(categoryInput: string, rawUserInput?: any) {
    const uuidLike = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(categoryInput || '');
    const direct = !uuidLike ? null : await this.prisma.category.findUnique({
      where: { id: categoryInput },
    });
    if (direct) return direct;

    const candidates = this.categoryNameCandidates(categoryInput, rawUserInput);
    if (candidates.length > 0) {
      const byName = await this.prisma.category.findFirst({
        where: {
          type: 'pro',
          isActive: true,
          OR: [
            { name: { in: candidates } },
            { nameEn: { in: candidates } },
            ...candidates.map((name) => ({ name: { contains: name } })),
          ],
        },
        orderBy: [{ displayOrder: 'asc' }, { name: 'asc' }],
      });
      if (byName) return byName;
    }

    const socialHostFallback = await this.prisma.category.findFirst({
      where: {
        type: 'pro',
        isActive: true,
        OR: [
          { name: { contains: '사회자' } },
          { nameEn: { contains: 'MC' } },
          { proCategories: { some: { proProfile: { status: 'approved' } } } },
        ],
      },
      orderBy: [{ displayOrder: 'asc' }, { name: 'asc' }],
    });
    if (socialHostFallback) return socialHostFallback;

    throw new NotFoundException('카테고리를 찾을 수 없습니다.');
  }

  private categoryNameCandidates(categoryInput: string, rawUserInput?: any) {
    const rawCandidates = uniqueStrings([
      categoryInput,
      rawUserInput?.categoryName,
      rawUserInput?.category,
      rawUserInput?.serviceCategory,
    ]);
    const aliases = rawCandidates.flatMap((value) => {
      const key = normalizeLookupKey(value);
      return CATEGORY_ALIASES[key] || [];
    });
    return uniqueStrings([...rawCandidates, ...aliases]);
  }

  private async resolveEventCategory(
    categoryId: string,
    eventCategoryInput?: string,
    rawUserInput?: any,
  ) {
    if (eventCategoryInput) {
      const direct = await this.prisma.eventCategory.findUnique({
        where: { id: eventCategoryInput },
      });
      if (direct?.categoryId === categoryId) return direct;
    }

    const candidates = this.eventNameCandidates(eventCategoryInput, rawUserInput);
    if (candidates.length === 0) return undefined;

    return this.prisma.eventCategory.findFirst({
      where: {
        categoryId,
        isActive: true,
        OR: [
          { name: { in: candidates } },
          ...candidates.map((name) => ({ name: { contains: name } })),
          ...candidates.map((name) => ({ name: { startsWith: name } })),
        ],
      },
      orderBy: [{ displayOrder: 'asc' }, { name: 'asc' }],
    });
  }

  private eventNameCandidates(eventCategoryInput?: string, rawUserInput?: any) {
    const rawCandidates = uniqueStrings([
      eventCategoryInput,
      rawUserInput?.eventName,
      rawUserInput?.eventType,
    ]);
    const aliases = rawCandidates.flatMap((value) => {
      const key = normalizeLookupKey(value);
      return EVENT_ALIASES[key] || [];
    });
    return uniqueStrings([...rawCandidates, ...aliases]);
  }

  private async resolveStyleOptionIds(categoryId: string, inputs?: string[]) {
    const candidates = uniqueStrings(inputs || []);
    if (candidates.length === 0) return [];

    const options = await this.prisma.styleOption.findMany({
      where: {
        categoryId,
        isActive: true,
        OR: [
          { id: { in: candidates } },
          { name: { in: candidates } },
          ...candidates.map((name) => ({ name: { contains: name } })),
        ],
      },
      select: { id: true },
    });
    return uniqueStrings(options.map((o) => o.id));
  }

  private async resolvePersonalityOptionIds(inputs?: string[]) {
    const candidates = uniqueStrings(inputs || []);
    if (candidates.length === 0) return [];

    const options = await this.prisma.personalityOption.findMany({
      where: {
        isActive: true,
        OR: [
          { id: { in: candidates } },
          { name: { in: candidates } },
          ...candidates.map((name) => ({ name: { contains: name } })),
        ],
      },
      select: { id: true },
    });
    return uniqueStrings(options.map((o) => o.id));
  }

  private buildRawUserInput(rawUserInput: any, resolved: Record<string, any>) {
    const base =
      rawUserInput && typeof rawUserInput === 'object' && !Array.isArray(rawUserInput)
        ? rawUserInput
        : rawUserInput
          ? { value: rawUserInput }
          : {};
    // 서버만 적는 칸 — 폼이 보낸 값은 버린다(웹 완료 화면·어드민 퍼널이 '사회자에게 안 갔다'의 진실로 읽는다)
    const { suppressedAsTestLead: _clientValue, ...clean } = base as Record<string, any>;
    return { ...clean, ...resolved };
  }

  /** 모두에게 가는 '새로운 섭외 요청' 알림(푸시 + 알림톡 A0003) — 방이 안 열린 사회자에게만 */
  private notifyNewRequest(proUserId: string, matchRequestId: string, customerName?: string) {
    this.notificationService
      .createNotification(
        proUserId,
        'system' as any,
        '새로운 섭외 요청',
        `${customerName || '고객'}님에게 새로운 섭외 요청이 도착했습니다.`,
        // bizTalkTemplate 은 알림톡 템플릿을 '명시'로 지정한다.
        // 제목 문자열로 추론하던 시절엔 '새로운 섭외 요청' 이 '새 매칭 요청' 규칙에 안 걸려
        // 알림톡이 조용히 한 건도 안 나갔다(A00081 사문화). 문구를 바꿔도 안 깨지도록 마커 사용.
        { type: 'match_request', matchRequestId, bizTalkTemplate: 'PARTNER_MATCH_CONFIRM', matchAlimtalkEvent: 'new_quote_request' },
      )
      .catch(() => {});
  }

  /** 새 매칭 요청을 카테고리 일치하는 approved 사회자에게 분배 + 알림 */
  private async fanoutMatchRequestToPros(
    matchRequestId: string,
    categoryId: string,
    categoryName: string,
    selectedProProfileIds?: string[],
    customerName?: string,
    customerUserId?: string,
    opts: { excludeBlocked?: boolean; firstProProfileIds?: string[]; skipAutoOpen?: boolean; skipNotifyUserIds?: string[] } = {},
  ) {
    let deliveryTargets: Array<{ proProfileId: string; userId: string }> = [];

    const uniqueSelectedIds = Array.from(new Set(selectedProProfileIds || [])).filter(Boolean);

    if (uniqueSelectedIds.length > 0) {
      const selectedPros = await this.prisma.proProfile.findMany({
        where: {
          id: { in: uniqueSelectedIds },
          status: 'approved',
          isProfileHidden: false,
          user: { isActive: true },
        },
        select: { id: true, userId: true },
      });
      deliveryTargets = selectedPros.map((proProfile) => ({
        proProfileId: proProfile.id,
        userId: proProfile.userId,
      }));
    } else {
      // 다수견적: 카테고리와 무관하게 승인·활동·노출 중인 "모든 사회자"에게 발송.
      // (이전엔 정확히 일치하는 ProCategory 연결이 있는 사회자에게만 가서, 카테고리
      //  연결 누락/심사상태 등으로 일부 사회자에게 안 가는 문제가 있었음)
      const allPros = await this.prisma.proProfile.findMany({
        where: {
          status: 'approved',
          isProfileHidden: false,
          user: { isActive: true },
        },
        select: { id: true, userId: true },
      });
      deliveryTargets = allPros.map((proProfile) => ({
        proProfileId: proProfile.id,
        userId: proProfile.userId,
      }));
    }

    if (deliveryTargets.length === 0 && uniqueSelectedIds.length === 0) {
      const fallbackPros = await this.prisma.proProfile.findMany({
        where: {
          status: 'approved',
          isProfileHidden: false,
          user: { isActive: true },
        },
        select: { id: true, userId: true },
      });
      deliveryTargets = fallbackPros.map((proProfile) => ({
        proProfileId: proProfile.id,
        userId: proProfile.userId,
      }));
    }

    // 1) MatchDelivery 일괄 생성 — N개의 RTT 를 1번으로 압축
    const validTargets = deliveryTargets.filter(
      (pc) => !!pc.userId && !(opts.excludeBlocked && MATCH_EXCLUDED_PRO_IDS.has(pc.proProfileId)),
    );
    if (validTargets.length === 0) return;

    await this.prisma.matchDelivery.createMany({
      data: validTargets.map((pc) => ({
        matchRequestId,
        proProfileId: pc.proProfileId,
      })),
      skipDuplicates: true,
    });

    // 2) 자동 승인 → 3) 나머지 사회자 알림. 응답 이후(setImmediate)에 시작해 DB 풀/이벤트루프 경쟁도 차단(fire-and-forget).
    //
    // 자동 승인을 켠 사회자는 기다리지 않고 바로 방을 열고 인사말을 보낸다.
    // 요청 하나에 AUTO_OPEN_PER_REQUEST(3)명만 — 261112 사장 '퀵매칭하면 랜덤으로 3명 정도가 AI 답장, 추천·선택한 사회자 위주'.
    //   (전원에게 열면 고객 한 명에게 방이 수십 개 열린다.) 나머지 사회자는 알림만 받고 직접 수락하면 방이 열린다.
    //   뽑는 차례 = 고객이 고른 사회자 → 퀵매칭 추천(지정) 사회자 → 나머지, 묶음 안에선 무작위. 한 번에 몰리지 않게 하나씩 순서대로.
    // 방을 연 사회자는 autoAcceptDelivery 가 '새 고객과 채팅이 시작됐어요'(채팅방으로 연결 + 알림톡 A00081)를 따로 보내므로
    //   '새로운 섭외 요청'(문의 목록으로 연결 — 열린 방은 목록에서 빠져 빈 화면이었다)에서 뺀다(261201 사장 '사회자한테 알람이 안 온다').
    //   그래서 방 열기를 먼저 끝내고 알림을 보낸다. 방 열기가 어디서 실패해도 알림은 finally 에서 반드시 나간다.
    setImmediate(() => {
      void (async () => {
        const openedUserIds = new Set<string>();
        try {
          if (customerUserId && !opts.skipAutoOpen) {
            const picked = new Set(opts.firstProProfileIds || []);
            const featured = await this.quickRoster.roster().then((r) => r.ids).catch(() => new Set<string>());
            const tier = (id: string) => (picked.has(id) ? 0 : featured.has(id) ? 1 : 2);
            const queue = validTargets
              .map((target) => ({ target, key: tier(target.proProfileId) + Math.random() }))
              .sort((a, b) => a.key - b.key)
              .map((row) => row.target);
            for (const target of queue) {
              if (openedUserIds.size >= AUTO_OPEN_PER_REQUEST) break;
              // 고객이 루프 도중에 어느 사회자와 결제/매칭되면(요청이 'open' 이 아니게 되면),
              // 남은 사회자에게는 자동 인사(=고객에게 가는 알림)를 더 이상 보내지 않는다.
              const cur = await this.prisma.matchRequest.findUnique({
                where: { id: matchRequestId },
                select: { status: true },
              });
              if (cur?.status !== 'open') break;
              try {
                if (await this.chatService.autoAcceptDelivery(target.userId, customerUserId, matchRequestId)) {
                  openedUserIds.add(target.userId);
                }
              } catch {
                // 한 명이 실패해도 나머지는 계속
              }
            }
          }
        } catch (error: any) {
          this.logger.warn(`[match] 자동 승인 루프 중단 (matchRequestId=${matchRequestId}): ${error?.message || error}`);
        } finally {
          const skip = new Set(opts.skipNotifyUserIds || []);
          for (const pc of validTargets) {
            if (openedUserIds.has(pc.userId) || skip.has(pc.userId)) continue;
            this.notifyNewRequest(pc.userId, matchRequestId, customerName);
          }
        }
      })();
    });

    this.chatRealtimeService.emitMatchUpdated(
      validTargets.map((target) => target.userId),
      {
        kind: 'match-request-delivered',
        matchRequestId,
      },
    );
    this.chatRealtimeService.emitDashboardUpdated(
      validTargets.map((target) => target.userId),
      {
        kind: 'match-request-delivered',
        matchRequestId,
      },
    );
  }

  private quickPoolOrderCache: { at: number; order: string[] } | null = null;

  /**
   * 퀵매칭 후보 순서(260927 사장) — 첫 화면은 지정 사회자, 리롤하면 나머지를 '최근에 견적을 보낸 순'으로.
   * featured = 지정 사회자(어드민 '퀵매칭' 스위치, 60초 기억 · 바꾸면 바로 반영) — 성별은 명단의 묶음 기준.
   * order = 승인·노출·활동 중인 사회자 전부(매칭 제외 명단 뺌), 마지막 견적 시각 최신순 → 견적 없으면 리뷰 많은 순. 5분 기억.
   * 성별·권역 거르기는 화면(사회자 목록 데이터)이 한다.
   */
  async getQuickMatchPool(): Promise<{ featured: QuickMatchFeatured; excluded: string[]; order: string[] }> {
    const [roster, order] = await Promise.all([this.quickRoster.roster(), this.getQuickMatchOrder()]);
    return {
      featured: { male: [...roster.featured.male], female: [...roster.featured.female] },
      excluded: [...MATCH_EXCLUDED_PRO_IDS],
      order,
    };
  }

  private async getQuickMatchOrder(): Promise<string[]> {
    if (this.quickPoolOrderCache && Date.now() - this.quickPoolOrderCache.at < 5 * 60 * 1000) return this.quickPoolOrderCache.order;
    const rows = await this.prisma.$queryRaw<{ id: string }[]>`
      SELECT p.id
      FROM pro_profiles p
      JOIN users u ON u.id = p."userId"
      LEFT JOIN (SELECT "proProfileId", max("createdAt") AS last FROM quotations GROUP BY 1) lq ON lq."proProfileId" = p.id
      WHERE p.status = 'approved' AND p."isProfileHidden" = false AND u."isActive" = true
      ORDER BY lq.last DESC NULLS LAST, p."reviewCount" DESC, p."createdAt" ASC
    `;
    const order = rows.map((r) => r.id).filter((id) => !MATCH_EXCLUDED_PRO_IDS.has(id));
    this.quickPoolOrderCache = { at: Date.now(), order };
    return order;
  }

  /** 사용자의 매칭 요청 목록 */
  async getMatchRequests(userId: string, skip = 0, take = 8) {
    return this.prisma.matchRequest.findMany({
      where: { userId },
      include: {
        category: true,
        eventCategory: true,
        styles: { include: { styleOption: true } },
        personalities: { include: { personalityOption: true } },
        deliveries: {
          include: {
            proProfile: {
              include: {
                user: {
                  select: { id: true, name: true, profileImageUrl: true },
                },
                images: { where: { isPrimary: true }, take: 1 },
              },
            },
          },
        },
        chatRooms: {
          include: {
            proProfile: {
              include: {
                user: {
                  select: { id: true, name: true, profileImageUrl: true },
                },
                images: { where: { isPrimary: true }, take: 1 },
              },
            },
            quotations: {
              orderBy: { createdAt: 'desc' },
              take: 1,
              include: { payment: true },
            },
          },
          orderBy: { createdAt: 'desc' },
        },
      },
      orderBy: { createdAt: 'desc' },
      skip: Math.max(0, Number(skip) || 0),
      take: Math.min(Math.max(1, Number(take) || 8), 50),
    });
  }

  /**
   * 고객이 보낸 매칭 요청 취소(260926 사장 '요청 취소 버튼').
   * 아직 답하지 않은(pending/viewed/archived) 사회자 전달분을 'cancelled' 로 거둬 사회자 새요청 목록에서 빼고,
   * 요청을 'cancelled' 로 닫는다(자동 수락 루프·자동 인사는 status !== 'open' 이면 멈춘다).
   * 이미 수락(replied)해 대화 중인 방과 결제는 건드리지 않는다. 결제로 'matched' 가 된 요청은 취소 불가.
   */
  async cancelMatchRequest(userId: string, requestId: string) {
    const request = await this.prisma.matchRequest.findUnique({
      where: { id: requestId },
      select: { id: true, userId: true, status: true },
    });
    if (!request || request.userId !== userId) throw new NotFoundException('요청을 찾을 수 없습니다');
    if (request.status === 'matched') throw new BadRequestException('결제까지 끝난 요청은 취소할 수 없어요');

    const open = await this.prisma.matchDelivery.findMany({
      where: { matchRequestId: requestId, status: { in: ['pending', 'viewed', 'archived'] } },
      select: { id: true, proProfile: { select: { userId: true } } },
    });
    await this.prisma.$transaction([
      this.prisma.matchDelivery.updateMany({
        where: { matchRequestId: requestId, status: { in: ['pending', 'viewed', 'archived'] } },
        data: { status: 'cancelled' },
      }),
      this.prisma.matchRequest.updateMany({
        where: { id: requestId, status: 'open' },
        data: { status: 'cancelled' },
      }),
    ]);

    const notifyIds = [userId, ...open.map((d) => d.proProfile?.userId)];
    this.chatRealtimeService.emitMatchUpdated(notifyIds, { kind: 'match-request-cancelled', matchRequestId: requestId });
    this.chatRealtimeService.emitDashboardUpdated(notifyIds, { kind: 'match-request-cancelled', matchRequestId: requestId });
    return { ok: true, cancelledDeliveries: open.length };
  }

  /**
   * 고객이 사회자 한 명에게 보낸 요청만 취소(260926 사장 '요청 취소 버튼은 사회자 옆에').
   * 아직 답하지 않은(pending/viewed/archived) 전달분만 'cancelled' 로 거둔다 — 사회자 새요청 목록·미확인 리마인더에서 빠진다.
   * 수락·거절한 건은 취소할 수 없고, 결제로 matched 된 요청도 불가. 이 요청의 전달분이 전부 취소되면 요청도 닫는다.
   */
  async cancelMatchDelivery(userId: string, deliveryId: string) {
    const delivery = await this.prisma.matchDelivery.findUnique({
      where: { id: deliveryId },
      select: {
        id: true,
        status: true,
        matchRequestId: true,
        matchRequest: { select: { userId: true, status: true } },
        proProfile: { select: { userId: true } },
      },
    });
    if (!delivery || delivery.matchRequest?.userId !== userId) throw new NotFoundException('요청을 찾을 수 없습니다');
    if (delivery.matchRequest.status === 'matched') throw new BadRequestException('결제까지 끝난 요청은 취소할 수 없어요');
    if (delivery.status === 'cancelled') return { ok: true };
    if (!['pending', 'viewed', 'archived'].includes(delivery.status)) {
      throw new BadRequestException('사회자가 이미 답한 요청은 취소할 수 없어요');
    }

    await this.prisma.matchDelivery.updateMany({
      where: { id: deliveryId, status: { in: ['pending', 'viewed', 'archived'] } },
      data: { status: 'cancelled' },
    });
    const alive = await this.prisma.matchDelivery.count({
      where: { matchRequestId: delivery.matchRequestId, status: { not: 'cancelled' } },
    });
    if (alive === 0) {
      await this.prisma.matchRequest.updateMany({
        where: { id: delivery.matchRequestId, status: 'open' },
        data: { status: 'cancelled' },
      });
    }

    const notifyIds = [userId, delivery.proProfile?.userId];
    const payload = { kind: 'match-delivery-cancelled', matchDeliveryId: deliveryId, matchRequestId: delivery.matchRequestId };
    this.chatRealtimeService.emitMatchUpdated(notifyIds, payload);
    this.chatRealtimeService.emitDashboardUpdated(notifyIds, payload);
    return { ok: true };
  }

  /** 사회자 거절 사유 추천 — 본인에게 온 요청만. 요청의 날짜·시간·장소·종류·부만 넘긴다(고객 메모·연락처는 안 넘김) */
  async declineSuggestions(userId: string, deliveryId: string) {
    const d = await this.prisma.matchDelivery.findUnique({
      where: { id: deliveryId },
      select: {
        proProfile: { select: { userId: true } },
        matchRequest: {
          select: {
            eventDate: true,
            eventTime: true,
            eventLocation: true,
            rawUserInput: true,
            eventCategory: { select: { name: true } },
          },
        },
      },
    });
    if (!d || d.proProfile?.userId !== userId) throw new NotFoundException('요청을 찾을 수 없습니다');
    const mr = d.matchRequest;
    const raw = (mr?.rawUserInput && typeof mr.rawUserInput === 'object' && !Array.isArray(mr.rawUserInput) ? mr.rawUserInput : {}) as Record<string, unknown>;
    const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
    const day = mr?.eventDate ? new Date(mr.eventDate) : null;
    const date = day && !Number.isNaN(day.getTime())
      ? `${day.getUTCMonth() + 1}월 ${day.getUTCDate()}일(${weekdays[day.getUTCDay()]})`
      : null;
    const rawTime = typeof raw.timeStart === 'string' ? raw.timeStart : '';
    const time = /^\d{1,2}:\d{2}$/.test(rawTime)
      ? rawTime
      : mr?.eventTime ? new Date(mr.eventTime).toISOString().slice(11, 16) : null;
    const kind = mr?.eventCategory?.name || (typeof raw.eventType === 'string' ? raw.eventType : '');
    const parts = [raw.eventPart, raw.part].filter((v) => typeof v === 'string' && v.trim()).join(', ');
    return this.chatService.suggestDeclineReasons({
      date,
      time,
      location: mr?.eventLocation || (typeof raw.location === 'string' ? raw.location : null),
      kind: /사회자/.test(kind) ? null : kind || null,
      parts: parts || null,
    });
  }

  /** 전문가에게 전달된 매칭 요청 목록 */
  // userId 로 직접 조인 — 컨트롤러의 proProfile 선조회(DB 왕복 1회) 제거용
  async getMatchRequestsForProUser(userId: string, limit = 50, skip = 0) {
    // 사회자 본인이 새요청 목록을 연 것 — 거기 뜬 요청은 '봤다'로 남긴다(markSeen)
    return this.getMatchRequestsForProWhere({ proProfile: { userId } }, limit, skip, { markSeen: true });
  }

  async getMatchRequestsForPro(proProfileId: string, limit = 50, skip = 0) {
    return this.getMatchRequestsForProWhere({ proProfileId }, limit, skip);
  }

  private async getMatchRequestsForProWhere(proWhere: any, limit = 50, skip = 0, opts: { markSeen?: boolean } = {}) {
    const safeLimit = Math.min(Math.max(Number(limit) || 50, 1), 100);
    // 새 요청 섹션은 pending/viewed, 보관 탭은 archived 만 사용한다.
    // 거절/응답 이력은 DB 단계에서 제외해 전체 매칭 히스토리를 끌어오는 비용을 없앤다.
    const deliveries = await this.prisma.matchDelivery.findMany({
      where: { ...proWhere, status: { in: ['pending', 'viewed', 'archived'] } },
      select: {
        id: true,
        matchRequestId: true,
        proProfileId: true,
        status: true,
        deliveredAt: true,
        viewedAt: true,
        repliedAt: true,
        matchRequest: {
          select: {
            id: true,
            userId: true,
            type: true,
            eventDate: true,
            eventTime: true,
            eventLocation: true,
            rawUserInput: true,
            createdAt: true,
            category: { select: { id: true, name: true } },
            eventCategory: { select: { id: true, name: true } },
            user: {
              select: { id: true, name: true, profileImageUrl: true },
            },
          },
        },
      },
      orderBy: { deliveredAt: 'desc' },
      take: safeLimit,
      skip: Math.max(0, Number(skip) || 0),
    });

    // 요청을 본 시각(260926 사장 — 고객 매칭 화면 '요청을 본 사회자가 N명 있어요'의 근거). 사회자 본인이 새요청 목록을 열었을 때
    // 거기 뜬 요청의 viewedAt 을 처음 한 번만 남긴다. status 는 그대로(새 요청 배지·자동 승인 조건을 건드리지 않게). 실패해도 목록은 그대로.
    if (opts.markSeen) {
      const unseen = deliveries.filter((d) => !d.viewedAt).map((d) => d.id);
      if (unseen.length > 0) {
        this.prisma.matchDelivery
          .updateMany({ where: { id: { in: unseen }, viewedAt: null }, data: { viewedAt: new Date() } })
          .catch((error) => this.logger.warn(`요청 확인 시각 기록 실패: ${String((error as any)?.message || error).slice(0, 120)}`));
      }
    }

    // rawUserInput 은 랜딩 입력 전부(유입 경로·UTM·연락 방식 등)라 100건이면 응답의 40%를 차지했다(260926 실측 128KB 중 53KB).
    // 목록(웹 새요청·iOS 네이티브 새요청)이 실제로 읽는 키만 남겨 응답을 줄인다 — 상세는 채팅방에서 따로 받는다.
    // 'AI 답변중' 태그(260926 사장) — 이 고객과의 방에서 사회자 쪽 마지막 말이 자동응답이면(사회자가 아직 직접 안 받음)
    const aiReplying = await this.aiReplyingKeys(
      deliveries.map((d) => ({ proProfileId: d.proProfileId, customerId: d.matchRequest?.userId })),
    );
    return deliveries.map((d) => {
      const flag = aiReplying.has(`${d.proProfileId}:${d.matchRequest?.userId}`);
      const raw = d.matchRequest?.rawUserInput;
      if (!d.matchRequest || !raw || typeof raw !== 'object' || Array.isArray(raw)) return { ...d, aiReplying: flag };
      const src = raw as Record<string, unknown>;
      const slim: Record<string, unknown> = {};
      for (const k of PRO_LIST_RAW_KEYS) if (src[k] !== undefined && src[k] !== null && src[k] !== '') slim[k] = src[k];
      // 퀵매칭 지정 사회자에게 간 요청만 고객 번호·연락 방식(260927 사장)
      const customerPhone = sharedCustomerPhone(raw, d.proProfileId);
      const phone = customerPhone ? { customerPhone, contactMethod: customerContactMethod(raw) } : {};
      // 퀵매칭(전원 발송, 261111)에서 고객이 안 고른 사회자에겐 '모두에게' 요청으로 보인다
      const picked = (raw as Record<string, unknown>).quickPickedProProfileIds;
      const type = Array.isArray(picked) && !picked.includes(d.proProfileId) ? 'multi' : d.matchRequest.type;
      return { ...d, aiReplying: flag, ...phone, matchRequest: { ...d.matchRequest, type, rawUserInput: slim } };
    });
  }

  /**
   * 고객과의 방에서 사회자 쪽 마지막 말이 자동응답(metadata.autoReply)인 쌍 — 키 `${proProfileId}:${customerUserId}`.
   * 방마다 마지막 한 줄만 LATERAL 로 읽는다(Prisma distinct 는 전부 가져와 메모리에서 걸러 대화 많은 사회자에게 무겁다).
   * 실패해도 목록은 그대로(태그만 안 붙는다).
   */
  private async aiReplyingKeys(pairs: { proProfileId: string; customerId?: string | null }[]): Promise<Set<string>> {
    const out = new Set<string>();
    const proIds = [...new Set(pairs.map((p) => p.proProfileId))];
    const customerIds = [...new Set(pairs.map((p) => p.customerId).filter((v): v is string => !!v))];
    if (!proIds.length || !customerIds.length) return out;
    try {
      const rows = await this.prisma.$queryRaw<{ proProfileId: string; userId: string; autoReply: boolean | null }[]>`
        SELECT r."proProfileId", r."userId", (last.metadata->>'autoReply')::boolean AS "autoReply"
        FROM chat_rooms r
        JOIN pro_profiles p ON p.id = r."proProfileId"
        JOIN LATERAL (
          SELECT m.metadata FROM messages m
          WHERE m."roomId" = r.id AND m."senderId" = p."userId" AND m."isDeleted" = false
          ORDER BY m."createdAt" DESC
          LIMIT 1
        ) last ON true
        WHERE r."proProfileId" = ANY(${proIds}::text[]) AND r."userId" = ANY(${customerIds}::text[])
      `;
      for (const row of rows) if (row.autoReply === true) out.add(`${row.proProfileId}:${row.userId}`);
    } catch (error) {
      this.logger.warn(`AI 답변중 조회 실패: ${String((error as any)?.message || error).slice(0, 120)}`);
    }
    return out;
  }

  /** 전문가가 매칭 요청에 응답 (수락/거절) */
  async respondToMatch(
    proProfileId: string,
    matchDeliveryId: string,
    action: 'accept' | 'reject' | 'archive',
    message?: string,
  ) {
    const delivery = await this.prisma.matchDelivery.findUnique({
      where: { id: matchDeliveryId },
      include: {
        matchRequest: {
          include: { user: { select: { id: true, name: true } } },
        },
        proProfile: {
          include: { user: { select: { id: true, name: true } } },
        },
      },
    });

    if (!delivery) {
      throw new NotFoundException('매칭 전달 정보를 찾을 수 없습니다.');
    }

    if (delivery.proProfileId !== proProfileId) {
      throw new ForbiddenException('본인에게 전달된 매칭만 응답할 수 있습니다.');
    }

    if (delivery.status !== 'pending' && delivery.status !== 'viewed') {
      throw new BadRequestException('이미 응답한 매칭입니다.');
    }

    const proName = delivery.proProfile?.user?.name || '사회자';
    const proDisplayName =
      proName === '사회자' ? '해당 사회자' : proName.includes('사회자') ? proName : `${proName} 사회자`;
    const customerId = delivery.matchRequest?.user?.id;

    if (action === 'archive') {
      const archived = await this.prisma.matchDelivery.update({
        where: { id: matchDeliveryId },
        data: { status: 'archived' },
        include: {
          matchRequest: { include: { category: true, eventCategory: true } },
        },
      });
      this.chatRealtimeService.emitMatchUpdated([customerId, delivery.proProfile?.user?.id], {
        kind: 'match-request-archived',
        matchDeliveryId,
        matchRequestId: delivery.matchRequestId,
      });
      this.chatRealtimeService.emitDashboardUpdated([customerId, delivery.proProfile?.user?.id], {
        kind: 'match-request-archived',
        matchDeliveryId,
        matchRequestId: delivery.matchRequestId,
      });
      return archived;
    }

    if (action === 'accept') {
      const result = await this.prisma.matchDelivery.update({
        where: { id: matchDeliveryId },
        data: { status: 'replied', repliedAt: new Date() },
        include: {
          matchRequest: {
            include: {
              category: true,
              eventCategory: true,
              user: { select: { id: true, name: true, profileImageUrl: true } },
            },
          },
        },
      });

      // 수락 알림 → 고객에게
      if (customerId) {
        this.notificationService.createNotification(
          customerId,
          'system' as any,
          '매칭 요청이 수락되었습니다! 🎉',
          `${proName} 사회자가 매칭 요청을 수락했습니다. 채팅으로 연락해보세요.`,
          { matchDeliveryId, proProfileId },
        ).catch(() => {});
      }

      this.chatRealtimeService.emitMatchUpdated([customerId, delivery.proProfile?.user?.id], {
        kind: 'match-request-accepted',
        matchDeliveryId,
        matchRequestId: delivery.matchRequestId,
      });
      this.chatRealtimeService.emitDashboardUpdated([customerId, delivery.proProfile?.user?.id], {
        kind: 'match-request-accepted',
        matchDeliveryId,
        matchRequestId: delivery.matchRequestId,
      });

      // 사회자에게 돌려주는 응답 — 고객이 폼에 적은 번호는 뺀다(번호 공유 대상이면 customerPhone 으로)
      return this.withProSafeRequest(result, proProfileId);
    } else {
      const result = await this.prisma.matchDelivery.update({
        where: { id: matchDeliveryId },
        data: { status: 'declined', declineReason: message?.trim() || null },
        include: {
          matchRequest: { include: { category: true, eventCategory: true } },
        },
      });

      // 거절 알림 → 고객에게. 단, '모두에게'(multi) 요청은 여러 사회자에게 뿌려진 것이라
      // 한 명이 거절해도 고객에게 푸시하지 않는다. '1:1문의'(single) 거절일 때만 기존처럼 알림.
      // 퀵매칭은 전원에게 가므로(261111) 고객이 고른 사회자의 거절만 알린다
      const picked = (delivery.matchRequest?.rawUserInput as Record<string, unknown> | null)?.quickPickedProProfileIds;
      const pickedThisPro = !Array.isArray(picked) || picked.includes(delivery.proProfileId);
      if (customerId && delivery.matchRequest?.type === 'single' && pickedThisPro) {
        this.notificationService.createNotification(
          customerId,
          'system' as any,
          '다른 전문가를 추천드릴게요',
          message?.trim()
            ? `${proDisplayName}: "${message.trim()}"`
            : `${proDisplayName}의 일정 또는 조건이 맞지 않아요. 프리티풀에서 다른 전문가를 바로 확인해보세요.`,
          { matchDeliveryId, proProfileId },
        ).catch(() => {});
      }

      this.chatRealtimeService.emitMatchUpdated([customerId, delivery.proProfile?.user?.id], {
        kind: 'match-request-declined',
        matchDeliveryId,
        matchRequestId: delivery.matchRequestId,
      });
      this.chatRealtimeService.emitDashboardUpdated([customerId, delivery.proProfile?.user?.id], {
        kind: 'match-request-declined',
        matchDeliveryId,
        matchRequestId: delivery.matchRequestId,
      });

      return this.withProSafeRequest(result, proProfileId);
    }
  }

  /** 사회자 쪽 응답의 matchRequest — rawUserInput 에서 고객 번호를 빼고, 번호 공유 대상이면 customerPhone 을 붙인다 */
  private withProSafeRequest<T extends { matchRequest?: any }>(result: T, proProfileId: string): T {
    const mr = result?.matchRequest;
    if (!mr) return result;
    const customerPhone = sharedCustomerPhone(mr.rawUserInput, proProfileId);
    return {
      ...result,
      matchRequest: {
        ...mr,
        rawUserInput: rawForPro(mr.rawUserInput),
        ...(customerPhone ? { customerPhone, contactMethod: customerContactMethod(mr.rawUserInput) } : {}),
      },
    };
  }

  /**
   * 랜딩 페이지 익명 제출 — 전화번호로 User 찾기/만들기 + 다수견적 생성.
   * Bearer 토큰이 있으면 그 user 재사용 (소셜 로그인된 케이스).
   *
   * 토큰은 '이 계정의 주인'임이 확인된 경우에만 준다(261207 보안):
   *  - 헤더로 로그인한 본인, 또는 이 요청에서 새로 만든 비회원 계정.
   *  - 번호로 찾은 기존 계정(비회원·소셜·사회자 가리지 않음)은 신청만 그 계정에 붙이고 토큰·계정 정보는 돌려주지 않는다
   *    → { existingAccount: true, matchRequest: { id, rawUserInput(테스트 표시만) } }. 화면은 '로그인하면 견적을 볼 수 있어요'.
   *    예전엔 남의 번호만 적으면 그 계정 토큰이 나와(견적·채팅·결제) 그대로 들어가졌고,
   *    그 토큰은 '기기에 있는 비회원 토큰'을 증거로 삼는 계정 합치기(account-merge)도 뚫었다.
   *  - 번호로 찾은 계정은 고치지도 않는다(예전 '이름 비어 있으면 채우기') — 남이 이름을 정해 두고 비회원 로그인(번호+이름)으로 들어가는 길이었다.
   */
  async createQuickRequest(
    authorizationHeader: string | undefined,
    body: {
      name?: string;
      phone: string;
      categoryId: string;
      eventCategoryId?: string;
      eventDate?: string;
      eventTime?: string;
      eventLocation?: string;
      type?: 'multi' | 'single';
      selectedProProfileIds?: string[];
      rawUserInput?: any;
    },
  ) {
    const phone = (body.phone || '').replace(/[^0-9]/g, '');
    if (phone.length < 9 || phone.length > 13) {
      throw new BadRequestException('유효한 전화번호를 입력해주세요.');
    }
    if (!body.categoryId) {
      throw new BadRequestException('카테고리를 선택해주세요.');
    }

    let userId = await this.resolveUserIdFromAuthHeader(authorizationHeader);
    let resolvedUser: any = null;   // 마지막 중복 findUnique 제거용
    // 번호로 찾은 기존 계정 — 주인 확인이 안 됐으니 토큰·계정 정보를 돌려주지 않는다
    let existingAccount = false;

    if (userId) {
      // 로그인 상태 — 전화번호가 비어있으면 채워주기만 함
      // (점검용 테스트 계정은 안 채운다 — 점검하며 적은 번호가 계정에 붙으면 그 번호의 실제 고객 비회원 신청이 이 계정으로 묶인다)
      const existing = await this.prisma.user.findUnique({ where: { id: userId } });
      resolvedUser = existing;
      if (existing && !existing.phone && !isTestLeadUserId(userId)) {
        this.prisma.user
          .update({ where: { id: userId }, data: { phone } })
          .then((u) => { resolvedUser = u; })
          .catch(() => {});
      }
    } else {
      // 퀵매칭은 이름을 묻지 않는다(번호만) — 이름 필수라 비로그인 신청이 전부 '이름을 입력해주세요'로 막혀 있었다(260927).
      const quickMatch = body.rawUserInput?.source === QUICK_MATCH_SOURCE;
      const name = (body.name || '').trim() || (quickMatch ? `고객${phone.slice(-4)}` : '');
      if (!name) {
        throw new BadRequestException('이름을 입력해주세요.');
      }
      // 번호로 찾은 계정 — 신청은 그 계정에 붙여 고객 문의를 잃지 않되(사회자 발송·접수 알림톡은 그대로) 토큰은 안 준다.
      const byPhone = await this.prisma.user.findUnique({
        where: { phone },
        select: { id: true, mergedToUserId: true },
      });
      if (byPhone) {
        userId = byPhone.mergedToUserId || byPhone.id;
        existingAccount = true;
      } else {
        try {
          const created = await this.prisma.user.create({
            data: {
              role: 'general',
              name,
              phone,
              profileImageUrl: randomAnimalAvatar(),
              referralCode: `FT${uuid().replace(/-/g, '').slice(0, 8).toUpperCase()}`,
            },
          });
          userId = created.id;
          resolvedUser = created;
        } catch (e: any) {
          // 같은 번호로 거의 동시에 두 번 낸 경우 — 먼저 만든 쪽이 있으면 기존 계정과 똑같이(토큰 없이) 받는다
          if (e?.code !== 'P2002') throw e;
          const raced = await this.prisma.user.findUnique({
            where: { phone },
            select: { id: true, mergedToUserId: true },
          });
          if (!raced) throw e;
          userId = raced.mergedToUserId || raced.id;
          existingAccount = true;
        }
      }
    }

    if (existingAccount) {
      const matchRequest = await this.createMatchRequest(userId, {
        categoryId: body.categoryId,
        eventCategoryId: body.eventCategoryId,
        eventDate: body.eventDate,
        eventTime: body.eventTime,
        eventLocation: body.eventLocation,
        type: body.type || (body.selectedProProfileIds?.length ? 'single' : 'multi'),
        selectedProProfileIds: body.selectedProProfileIds,
        rawUserInput: body.rawUserInput,
      });
      const suppressed = (matchRequest.rawUserInput as Record<string, unknown> | null)?.suppressedAsTestLead === true;
      // 그 계정의 id·이름·번호·채팅방(roomId) 등은 싣지 않는다 — 화면이 쓰는 건 신청 id 와 테스트 표시뿐
      return {
        existingAccount: true as const,
        matchRequest: {
          id: matchRequest.id,
          rawUserInput: suppressed ? { suppressedAsTestLead: true } : {},
        },
      };
    }

    // 매칭 생성과 토큰 발급은 독립 — 병렬 실행으로 응답 단축
    const [matchRequest, tokens] = await Promise.all([
      this.createMatchRequest(userId, {
        categoryId: body.categoryId,
        eventCategoryId: body.eventCategoryId,
        eventDate: body.eventDate,
        eventTime: body.eventTime,
        eventLocation: body.eventLocation,
        type: body.type || (body.selectedProProfileIds?.length ? 'single' : 'multi'),
        selectedProProfileIds: body.selectedProProfileIds,
        rawUserInput: body.rawUserInput,
      }),
      this.issueTokensForUser(userId, await this.viaOf(userId, authorizationHeader)),
    ]);
    const user = resolvedUser ?? (await this.prisma.user.findUnique({ where: { id: userId } }));

    // 여기까지 오면 헤더로 로그인한 본인이거나 이 요청에서 새로 만든 계정이다
    return {
      existingAccount: false as const,
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
      expiresIn: tokens.expiresIn,
      user,
      matchRequest,
    };
  }

  /**
   * quick-request 의 로그인 판정 — 헤더가 없을 때만 비로그인(null, 번호 경로)이다.
   * 토큰을 보냈는데 만료·서명 오류·없는/막힌 계정이면 401 을 던진다(261008).
   *   예전엔 조용히 비로그인으로 떨어져, 로그인한 고객의 신청이 번호로 찾은 다른 계정·새 '고객XXXX' 계정에 붙었고,
   *   번호가 없는 점검용 테스트 계정은 테스트 판정을 잃고 실제 사회자에게 그대로 나갔다.
   *   401 이면 웹 인터셉터가 토큰을 새로 받아 다시 보낸다(/match/request 의 JwtAuthGuard 와 같은 흐름).
   * 머지된(별칭) 계정 토큰은 AuthService.validateUserUncached 처럼 본 계정으로 이어 준다.
   */
  private async resolveUserIdFromAuthHeader(header: string | undefined): Promise<string | null> {
    if (!header) return null;
    const m = header.match(/^Bearer\s+(.+)$/i);
    if (!m) return null;
    const expired = () => new UnauthorizedException('로그인이 만료됐어요. 다시 로그인해 주세요.');
    let sub: string | undefined;
    try {
      sub = (this.jwt.verify(m[1]) as { sub?: string })?.sub;
    } catch {
      throw expired();
    }
    if (!sub) throw expired();
    const user = await this.prisma.user.findUnique({
      where: { id: sub },
      select: { id: true, isActive: true, isBanned: true, mergedToUserId: true },
    });
    if (user && user.isActive && !user.isBanned) return user.mergedToUserId || user.id; // 예전과 같이 — 살아 있는 계정도 머지 대상이 있으면 그쪽
    if (user?.mergedToUserId) {
      const target = await this.prisma.user.findUnique({
        where: { id: user.mergedToUserId },
        select: { id: true, isActive: true, isBanned: true },
      });
      if (target && target.isActive && !target.isBanned) return target.id;
    }
    throw expired();
  }

  /** 로그인한 채 신청했으면 그 로그인 방법을 잇고(토큰은 위에서 이미 확인했다), 아니면 landing — 어드민은 소셜 로그인으로만 열린다 */
  private async viaOf(userId: string, header: string | undefined): Promise<LoginVia> {
    const token = header?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return 'landing';
    const via = (this.jwt.decode(token) as { via?: LoginVia } | null)?.via;
    if (via) return via;
    return inferVia((await this.prisma.authProviderRecord.findMany({ where: { userId }, select: { provider: true } })).map((a) => a.provider));
  }

  private async issueTokensForUser(userId: string, via: LoginVia) {
    const accessToken = this.jwt.sign(
      { sub: userId, via },
      { expiresIn: this.config.get('JWT_EXPIRES_IN', '7d') },
    );
    const { id, refreshToken, refreshTokenHash } = await newRefreshToken();
    await this.prisma.session.create({
      data: {
        id,
        userId,
        refreshTokenHash,
        deviceInfo: { platform: 'web', source: 'landing_wedding_mc', userAgent: null, via },
        expiresAt: new Date(Date.now() + REFRESH_TOKEN_TTL_MS),
      },
    });
    return { accessToken, refreshToken, expiresIn: 900 };
  }
}
