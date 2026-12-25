// 웨딩 파트너(업체) 목록 다듬기 — 홈 · 웨딩파트너 목록 · iOS 앱(/api/app/partners)이 같은 규칙을 쓴다.
// 서버 응답을 그대로 쓰지 않는 까닭: 엉뚱한 업체 거르기(business-quality), 우리가 고른 사진 먼저(wedding-partner-images), 태그 채우기(business-tags).
import { WEDDING_PARTNER_CATEGORY_TABS } from '@/lib/business-categories';
import { getBusinessDisplayTags, isPopularBusinessPartner, sortPopularPartnersFirst } from '@/lib/business-popularity';
import {
  getRelevantBusinessCategories,
  isBusinessRelevantToAnyCategory,
  isBusinessRelevantToCategory,
  sanitizeBusinessImageUrls,
} from '@/lib/business-quality';
import { deriveBusinessTagSuggestions, extractBusinessTagsFromHtml, normalizeBusinessTags } from '@/lib/business-tags';
import { getWeddingPartnerImageSet, getWeddingPartnerSectionCategories, mergeWeddingPartnerImages } from '@/lib/wedding-partner-images';

// ─── 홈 웨딩파트너 섹션 ─────────────────────────────────────
export interface BusinessPartner {
  id: string;
  category: string;
  categories: string[];
  name: string;
  location: string;
  images: string[];
  tags: string[];
  isPopular: boolean;
  originalPrice: number;
  discountPercent: number;
}

/** 업체 응답 → 홈 카드 값(관련 없는 업체 · 사진 없는 업체는 뺀다) */
export function mapHomePartners(items: any[]): BusinessPartner[] {
  return items.filter((b: any) => isBusinessRelevantToAnyCategory(b)).map((b: any, i: number) => {
    const categories = getRelevantBusinessCategories(b);
    const visibleCategories = categories;
    const isPopular = isPopularBusinessPartner(b, categories);
    const businessName = b.businessName || b.name || b.title || '웨딩 파트너';
    const partnerImageSet = getWeddingPartnerImageSet(businessName, b.name, b.title);
    const apiImages = Array.isArray(b.images)
      ? b.images.map((image: any) => image?.imageUrl).filter(Boolean)
      : [];
    const mergedImages = sanitizeBusinessImageUrls(mergeWeddingPartnerImages(
      partnerImageSet?.images,
      [b.image, b.imageUrl],
      apiImages,
    ));
    const displayCategories = Array.from(new Set([
      ...(visibleCategories.length > 0 ? visibleCategories : categories),
      ...getWeddingPartnerSectionCategories(partnerImageSet),
    ]));
    const businessCategories = Array.from(
      new Set(displayCategories.filter((name): name is string => Boolean(name))),
    );
    const address = b.address || '';
    const markerTags = extractBusinessTagsFromHtml(b.descriptionHtml);
    const sourceTags = Array.isArray(b.tags) && b.tags.length > 0
      ? b.tags
      : markerTags.length > 0
        ? markerTags
        : deriveBusinessTagSuggestions({
          businessName,
          businessType: b.businessType,
          address,
          categoryNames: businessCategories,
        });
    return {
      id: b.id || String(i),
      category: businessCategories[0] || b.businessType || '웨딩홀',
      categories: businessCategories.length > 0 ? businessCategories : [b.businessType || '웨딩홀'],
      name: businessName,
      location: address.split(' ')[0] || b.region || '전국',
      images: mergedImages,
      tags: getBusinessDisplayTags(businessCategories, b.businessType, isPopular, 3, sourceTags),
      isPopular,
      originalPrice: b.originalPrice ?? 0,
      discountPercent: b.discountPercent ?? 0,
    };
  }).filter((b: BusinessPartner) => b.name.trim().length > 0 && b.images.length > 0);
}

const WEDDING_PARTNER_SECTION_ORDER = WEDDING_PARTNER_CATEGORY_TABS.filter((category) => category !== '전체');

/** 분류별 섹션(업체가 있는 분류만) */
export function getBusinessPartnerSections(businesses: BusinessPartner[]) {
  const grouped = new Map<string, BusinessPartner[]>();

  businesses.forEach((business) => {
    const categories = business.categories.length > 0 ? business.categories : [business.category];
    categories
      .filter((category) => category && category !== '전체' && category !== '인기')
      .forEach((category) => {
        const items = grouped.get(category) || [];
        items.push(business);
        grouped.set(category, items);
      });
  });

  const orderedCategories = [
    ...WEDDING_PARTNER_SECTION_ORDER,
    ...Array.from(grouped.keys()).filter((category) => !WEDDING_PARTNER_SECTION_ORDER.includes(category)),
  ];

  // 스냅·헤어는 뒤쪽 업체가 먼저 보이도록 순서를 뒤집는다(요청)
  const REVERSED_SECTIONS = ['스냅', '헤어'];

  return orderedCategories
    .map((category) => {
      // 사진이 없는 업체는 카드가 통째로 렌더되지 않아 줄에 빈칸만 남는다 → 아예 뺀다
      const withImage = (grouped.get(category) || []).filter((b) => Boolean(b.images?.[0]));
      const sorted = sortPopularPartnersFirst(withImage);
      return {
        category,
        businesses: REVERSED_SECTIONS.includes(category) ? [...sorted].reverse() : sorted,
      };
    })
    .filter((section) => section.businesses.length > 0);
}

// ─── 웨딩파트너 목록(/businesses) ───────────────────────────
export interface RankItem {
  id: string;
  rank: number;
  category: string;
  title: string;
  region: string;
  clinic: string;
  rating: number;
  reviewCount: number;
  originalPrice?: number;
  discountPercent?: number;
  finalPrice: number;
  hasAppPay: boolean;
  hasAppBooking: boolean;
  image: string;
  imageFallback: string;
  /** 웨딩숲 카드 사진 모음(앞 4장) — 옛 캐시엔 없을 수 있다 */
  images?: string[];
  /** 사진 총 장수 */
  photoCount?: number;
  tags: string[];
  verifiedBadge?: string;
  isPopular?: boolean;
}

function rerankBusinessItems(items: RankItem[], rankOffset = 0) {
  return sortPopularPartnersFirst(items).map((item, index) => ({
    ...item,
    rank: rankOffset + index + 1,
  }));
}

function mapBusinessToRankItem(b: any, index: number, rankOffset = 0): RankItem {
  const categories = getRelevantBusinessCategories(b);
  const businessName = b.title || b.name || b.businessName || '';
  const partnerImageSet = getWeddingPartnerImageSet(businessName, b.businessName, b.name, b.title);
  const apiImages = Array.isArray(b.images)
    ? b.images.map((image: any) => image?.imageUrl).filter(Boolean)
    : [];
  const displayCategories = Array.from(new Set([
    ...categories,
    ...getWeddingPartnerSectionCategories(partnerImageSet),
  ]));
  const displayCategory = displayCategories[0] || b.businessType || '전체';
  const mergedImages = sanitizeBusinessImageUrls(mergeWeddingPartnerImages(
    partnerImageSet?.images,
    [b.image, b.imageUrl],
    apiImages,
  ));
  const address = b.address || '';
  const markerTags = extractBusinessTagsFromHtml(b.descriptionHtml);
  const isPopular = isPopularBusinessPartner(b, categories);
  const tags = normalizeBusinessTags(
    Array.isArray(b.tags) && b.tags.length > 0
      ? b.tags
      : markerTags.length > 0
        ? markerTags
        : deriveBusinessTagSuggestions({
          businessName,
          businessType: b.businessType,
          address,
          categoryNames: displayCategories,
        }),
    5,
  );
  const region = address.split(' ')[0] || displayCategory || '';

  return {
    id: b.id || String(rankOffset + index),
    rank: b.rank || rankOffset + index + 1,
    category: displayCategory,
    title: businessName,
    region: b.region || region,
    clinic: b.clinic || displayCategories.join(' · ') || region || b.businessType || '',
    rating: b.rating ?? 0,
    reviewCount: b.reviewCount ?? 0,
    originalPrice: b.originalPrice,
    discountPercent: b.discountPercent,
    finalPrice: b.finalPrice ?? b.price ?? 0,
    hasAppPay: b.hasAppPay ?? false,
    hasAppBooking: b.hasAppBooking ?? false,
    image: mergedImages[0] || '',
    imageFallback: '',
    images: mergedImages.slice(0, 4),
    photoCount: mergedImages.length,
    tags,
    verifiedBadge: b.verifiedBadge,
    isPopular,
  };
}

function mapBusinesses(items: any[], rankOffset = 0) {
  return rerankBusinessItems(
    items
      .map((business, index) => mapBusinessToRankItem(business, index, rankOffset))
      .filter((item) => Boolean(item.image)),
    rankOffset,
  );
}

function matchesBusinessCategory(item: RankItem, category: string) {
  if (category === '전체') return true;
  return item.category === category || item.clinic.includes(category) || item.tags.some((tag) => tag.includes(category));
}

export function prepareBusinessItems(rawItems: any[], category: string, rankOffset = 0) {
  const filtered = rawItems.filter((item) => {
    if (!isBusinessRelevantToAnyCategory(item)) return false;
    if (category === '전체') return true;
    return isBusinessRelevantToCategory(item, category);
  });
  const mapped = mapBusinesses(filtered, rankOffset);
  if (category === '전체') return { items: mapped, backendScoped: true };

  const scopedItems = mapped.filter((item) => matchesBusinessCategory(item, category));
  return {
    items: scopedItems.length === mapped.length ? mapped : scopedItems,
    backendScoped: mapped.length === 0 || scopedItems.length === mapped.length,
  };
}
