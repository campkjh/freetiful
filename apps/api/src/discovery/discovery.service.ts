import { Injectable, OnModuleInit, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class DiscoveryService implements OnModuleInit {
  private readonly logger = new Logger(DiscoveryService.name);
  private readonly priceResetAuditAction = 'maintenance:force_reset_all_pro_service_prices_to_zero_20260503_v2';
  private lastPriceResetAt = 0;
  constructor(private prisma: PrismaService) {}

  async onModuleInit() {
    await this.resetExistingProServicePricesToZero();

    // 서버 시작 시 캐시 워밍업
    try {
      await Promise.all([
        this.getProList({ limit: 50, sort: 'reviews', withTotal: false }),
        this.getProList({ limit: 12, sort: 'rating', withTotal: false }),
      ]);
      this.logger.log('Pro list cache warmed up');
    } catch (e) {
      this.logger.warn('Cache warmup failed', e);
    }
  }

  private cache = new Map<string, { data: any; expires: number }>();
  private CACHE_TTL = 5 * 60_000; // 공개 탐색 데이터는 짧은 실시간성보다 빠른 재진입이 중요

  private async resetExistingProServicePricesToZero() {
    try {
      const now = Date.now();
      if (now - this.lastPriceResetAt < 30_000) return;
      this.lastPriceResetAt = now;

      const result = await this.prisma.proService.updateMany({
        where: {
          OR: [
            { basePrice: { not: 0 } },
            { basePrice: null },
          ],
        },
        data: { basePrice: 0 },
      });

      if (result.count === 0) return;

      this.invalidateCache();
      this.logger.log(`Reset ${result.count} pro service prices to zero`);
      this.prisma.adminAuditLog.create({
        data: {
          adminId: 'system',
          action: this.priceResetAuditAction,
          targetType: 'pro_services',
          afterState: { updatedCount: result.count },
        },
      }).catch(() => {});
    } catch (e: any) {
      this.logger.warn(`discovery price reset skipped: ${e?.message || e}`);
    }
  }

  private getCached<T>(key: string): T | null {
    const entry = this.cache.get(key);
    if (!entry || entry.expires < Date.now()) return null;
    return entry.data as T;
  }

  private setCached(key: string, data: any) {
    this.cache.set(key, { data, expires: Date.now() + this.CACHE_TTL });
    if (this.cache.size > 200) {
      const oldest = this.cache.keys().next().value;
      if (oldest !== undefined) this.cache.delete(oldest);
    }
  }

  /** 프로 상세/리스트 캐시 무효화 */
  invalidateCache(proProfileId?: string) {
    if (proProfileId) {
      this.cache.delete(`proDetail:${proProfileId}`);
    }
    // 리스트 캐시는 모두 삭제
    const keys = Array.from(this.cache.keys());
    keys.forEach((k) => {
      if (k.startsWith('{"fn":"getProList"')) this.cache.delete(k);
    });
  }

  /** 오늘의 추천 전문가 — 날짜 기반 매일 로테이션 */
  async getDailyRecommendation() {
    await this.resetExistingProServicePricesToZero();

    const pros = await this.prisma.proProfile.findMany({
      where: {
        status: 'approved',
        isProfileHidden: false,
        user: { isActive: true },
      },
      select: {
        id: true,
        userId: true,
        shortIntro: true,
        avgRating: true,
        reviewCount: true,
        careerYears: true,
        user: { select: { id: true, name: true, profileImageUrl: true } },
        images: { where: { isPrimary: true }, take: 1, select: { imageUrl: true } },
        services: { where: { isActive: true }, take: 1, select: { basePrice: true } },
      },
      orderBy: { avgRating: 'desc' },
    });

    if (pros.length === 0) return null;

    const dayIndex = Math.floor(Date.now() / 86400000) % pros.length;
    const selected = pros[dayIndex];

    return {
      id: selected.id,
      userId: selected.userId,
      name: selected.user.name,
      image: selected.images[0]?.imageUrl || selected.user.profileImageUrl,
      shortIntro: selected.shortIntro,
      avgRating: Number(selected.avgRating),
      reviewCount: selected.reviewCount,
      careerYears: selected.careerYears,
      basePrice: 0,
    };
  }

  /** 전문가 목록 (홈, 검색, 카테고리) */
  async getProList(params: {
    page?: number;
    limit?: number;
    search?: string;
    sort?: 'rating' | 'reviews' | 'price' | 'experience';
    gender?: string;
    minPrice?: number;
    maxPrice?: number;
    featured?: boolean;
    region?: string;
    withTotal?: boolean;
  }) {
    await this.resetExistingProServicePricesToZero();

    const page = Number(params.page) || 1;
    const limit = Math.min(Number(params.limit) || 20, 100);
    const { sort = 'rating', gender, minPrice, maxPrice, featured, region } = params;
    const search = params.search?.trim();
    const withTotal = params.withTotal !== false;

    const cacheKey = JSON.stringify({ fn: 'getProList', page, limit, search, sort, gender, minPrice, maxPrice, featured, region, withTotal });
    const cached = this.getCached<any>(cacheKey);
    if (cached) return cached;

    // 공개 목록 조건:
    // 1) 프로필 status = approved (승인된 사회자만 — 승인대기/거절/정지/초안 제외)
    // 2) isProfileHidden=false (직접 숨김 처리한 프로 제외)
    // 3) User.isActive (archived 제외)
    const where: any = {
      status: 'approved',
      isProfileHidden: false,
      user: { isActive: true },
    };
    if (search) {
      where.OR = [
        { user: { name: { contains: search, mode: 'insensitive' } } },
        { shortIntro: { contains: search, mode: 'insensitive' } },
        { mainExperience: { contains: search, mode: 'insensitive' } },
        { categories: { some: { category: { name: { contains: search, mode: 'insensitive' } } } } },
        { regions: { some: { region: { name: { contains: search, mode: 'insensitive' } } } } },
        { services: { some: { isActive: true, title: { contains: search, mode: 'insensitive' } } } },
        { services: { some: { isActive: true, description: { contains: search, mode: 'insensitive' } } } },
        { tags: { has: search } },
      ];
    }
    if (gender) where.gender = gender;
    if (featured) where.isFeatured = true;
    if (region && region !== '전국') {
      const aliases =
        region === '서울/경기' ? ['서울/경기', '서울', '경기', '인천', '수도권']
        : region === '충청' ? ['충청', '충북', '충남', '대전', '세종']
        : region === '경상' ? ['경상', '경북', '경남', '부산', '대구', '울산']
        : region === '전라' ? ['전라', '전북', '전남', '광주']
        : [region];
      where.AND = [
        ...(where.AND || []),
        {
          OR: [
            { isNationwide: true },
            { regions: { some: { region: { OR: [{ name: { in: aliases } }, { isNationwide: true }] } } } },
          ],
        },
      ];
    }
    if (minPrice || maxPrice) {
      where.services = {
        some: {
          isActive: true,
          ...(minPrice ? { basePrice: { gte: minPrice } } : {}),
          ...(maxPrice ? { basePrice: { lte: maxPrice } } : {}),
        },
      };
    }

    // 어드민 수동 랭킹(rankOrder, null=최하위)을 모든 정렬에서 최우선으로 반영 —
    // 고객 목록 기본 정렬이 'reviews' 라서 rankOrder 를 여기에도 얹어야 반영됨.
    // rankOrder 가 매겨진 사회자는 어드민 순서대로 상단 고정, 나머지는 선택한 정렬 기준.
    const rank = { rankOrder: { sort: 'asc' as const, nulls: 'last' as const } };
    const orderBy: any =
      sort === 'reviews' ? [rank, { reviewCount: 'desc' as const }, { avgRating: 'desc' as const }, { id: 'asc' as const }]
      : sort === 'experience' ? [rank, { careerYears: 'desc' as const }, { reviewCount: 'desc' as const }, { id: 'asc' as const }]
      : [rank, { avgRating: 'desc' as const }, { reviewCount: 'desc' as const }, { id: 'asc' as const }];

    const [data, totalCount] = await Promise.all([
      this.prisma.proProfile.findMany({
        where,
        select: {
          id: true,
          userId: true,
          shortIntro: true,
          mainExperience: true,
          avgRating: true,
          reviewCount: true,
          careerYears: true,
          isFeatured: true,
          showPartnersLogo: true,
          gender: true,
          youtubeUrl: true,
          isNationwide: true,
          tags: true,
          rankOrder: true,
          user: { select: { id: true, name: true, profileImageUrl: true } },
          // isPrimary=true 가 있으면 그것을, 없으면 displayOrder=0 을 [0] 번째로 배치
          images: {
            orderBy: [{ isPrimary: 'desc' }, { displayOrder: 'asc' }],
            take: 4,
            select: { imageUrl: true },
          },
          services: {
            where: { isActive: true },
            orderBy: { displayOrder: 'asc' },
            take: 1,
            select: { basePrice: true },
          },
          categories: { select: { category: { select: { name: true } } } },
          regions: { select: { region: { select: { name: true, isNationwide: true } } } },
          languages: { select: { languageCode: true } },
        },
        orderBy,
        skip: (page - 1) * limit,
        take: limit,
      }),
      withTotal ? this.prisma.proProfile.count({ where }) : Promise.resolve(0),
    ]);
    const total = withTotal ? totalCount : data.length;

    const result = {
      data: data.map((p) => ({
        id: p.id,
        userId: p.userId,
        name: p.user.name,
        // 전문가가 파트너 신청 시 올린 대표사진(primary) 우선, 없으면 User.profileImageUrl(카카오 기본) 폴백
        profileImageUrl: p.images[0]?.imageUrl || p.user.profileImageUrl,
        images: p.images.map((i) => i.imageUrl),
        shortIntro: p.shortIntro,
        mainExperience: p.mainExperience,
        avgRating: Number(p.avgRating),
        reviewCount: p.reviewCount,
        careerYears: p.careerYears,
        basePrice: 0,
        isFeatured: p.isFeatured,
        showPartnersLogo: p.showPartnersLogo,
        gender: p.gender,
        youtubeUrl: p.youtubeUrl,
        isNationwide: p.isNationwide,
        categories: p.categories.map((c) => c.category.name),
        regions: p.regions.map((r) => r.region.name),
        languages: p.languages.map((l) => l.languageCode),
        tags: p.tags || [],
        // 어드민 사회자 랭킹 — 홈 BEST 가 이 순서를 그대로 쓴다(261007, 클라이언트가 다시 정렬해도 잃지 않게). null = 안 매김
        rankOrder: p.rankOrder ?? null,
      })),
      total,
      page,
      limit,
      hasMore: withTotal ? page * limit < total : data.length === limit,
    };
    this.setCached(cacheKey, result);
    return result;
  }

  /** 전문가 상세 */
  async getProDetail(proProfileId: string, countView = true) {
    await this.resetExistingProServicePricesToZero();

    const detailCacheKey = `proDetail:${proProfileId}`;
    const detailCached = this.getCached<any>(detailCacheKey);
    if (detailCached) return detailCached;
    const pro = await this.prisma.proProfile.findUnique({
        where: { id: proProfileId },
        select: {
          id: true,
          userId: true,
          gender: true,
          careerYears: true,
          shortIntro: true,
          mainExperience: true,
          detailHtml: true,
          youtubeUrl: true,
          articleLinks: true,
          isFeatured: true,
          showPartnersLogo: true,
          avgRating: true,
          reviewCount: true,
          responseRate: true,
          tags: true,
          isNationwide: true,
          profileViews: true,
          // 로그인 없이 열리는 응답 — 이메일·전화는 싣지 않는다(관리자 화면은 /admin/pros/:id 를 쓴다)
          user: { select: { id: true, name: true, profileImageUrl: true } },
          // 대표(primary) 이미지가 images[0] 에 오도록 정렬
          images: {
            orderBy: [{ isPrimary: 'desc' }, { displayOrder: 'asc' }],
            take: 12,
            select: { id: true, imageUrl: true, displayOrder: true, isPrimary: true },
          },
          services: {
            where: { isActive: true },
            orderBy: { displayOrder: 'asc' },
            select: { id: true, title: true, description: true, basePrice: true, priceUnit: true, displayOrder: true, isActive: true },
          },
          categories: { select: { category: { select: { name: true } } } },
          regions: { select: { region: { select: { name: true } } } },
          languages: { select: { languageCode: true } },
          faqs: {
            orderBy: { displayOrder: 'asc' },
            select: { id: true, question: true, answer: true },
          },
          reviews: {
            where: { isVisible: true },
            select: {
              id: true,
              avgRating: true,
              ratingExperience: true,
              ratingSatisfaction: true,
              ratingComposition: true,
              ratingWit: true,
              ratingVoice: true,
              ratingAppearance: true,
              comment: true,
              isAnonymous: true,
              proReply: true,
              proRepliedAt: true,
              createdAt: true,
              images: {
                orderBy: { displayOrder: 'asc' },
                select: { id: true, imageUrl: true, displayOrder: true },
              },
              reviewer: { select: { id: true, name: true, profileImageUrl: true } },
            },
            orderBy: { createdAt: 'desc' },
            take: 10,
          },
        },
      });

    if (!pro) return null;

    if (countView) {
      this.prisma.proProfile.update({
        where: { id: proProfileId },
        data: { profileViews: { increment: 1 } },
      }).catch(() => {});
    }

    const detailResult = {
      ...pro,
      services: pro.services.map((service) => ({ ...service, basePrice: 0 })),
      avgRating: Number(pro.avgRating),
      categoryNames: pro.categories.map((c) => c.category.name),
      regionNames: pro.regions.map((r) => r.region.name),
      languageCodes: pro.languages.map((l) => l.languageCode),
      tagList: pro.tags || [],
    };
    this.setCached(detailCacheKey, detailResult);
    return detailResult;
  }
}
