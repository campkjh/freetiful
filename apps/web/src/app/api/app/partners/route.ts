// iOS 앱(네이티브)이 쓰는 웨딩파트너 목록 — 웹 홈 · /businesses 와 똑같이 다듬은 값(lib/business/partner-list)을 준다.
//  · ?view=home                    → { sections: [{ category, items: [카드 8장] }] }
//  · ?category=웨딩홀&page=1&limit=24 → { items: [카드], total, page }
// 원본 응답을 앱에서 다시 다듬지 않는 까닭: 거르기 · 우리가 고른 사진 · 태그 규칙이 웹 코드에 있어 두 벌이 되면 어긋난다.
import { NextResponse } from 'next/server';
import { WEDDING_PARTNER_CATEGORY_TABS } from '@/lib/business-categories';
import { getBusinessPartnerSections, mapHomePartners, prepareBusinessItems, type RankItem } from '@/lib/business/partner-list';
import { sortPopularPartnersFirst } from '@/lib/business-popularity';

export const runtime = 'nodejs';
const FRESH = 120;

function apiBase() {
  return (process.env.NEXT_PUBLIC_API_URL || '').replace(/\/+$/, '').replace(/\/api\/v1$/, '').replace(/\/api$/, '');
}

async function rows(params: Record<string, string>): Promise<{ list: any[]; total: number }> {
  const res = await fetch(`${apiBase()}/api/v1/business?${new URLSearchParams(params)}`, { next: { revalidate: FRESH } });
  if (!res.ok) throw new Error(String(res.status));
  const data = await res.json();
  const list = Array.isArray(data) ? data : Array.isArray(data?.items) ? data.items : [];
  return { list, total: Number(data?.total) || list.length };
}

const card = (item: RankItem) => ({
  id: item.id,
  name: item.title,
  categories: item.category ? [item.category] : [],
  location: item.region,
  images: item.images?.length ? item.images : [item.image],
  photoCount: item.photoCount ?? 1,
  tags: item.tags,
  discountPercent: item.discountPercent ?? 0,
  isPopular: Boolean(item.isPopular),
  rank: item.rank,
});

const reply = (body: unknown) => NextResponse.json(body, { headers: { 'Cache-Control': `public, s-maxage=${FRESH}, stale-while-revalidate=3600` } });

export async function GET(req: Request) {
  const q = new URL(req.url).searchParams;
  try {
    if (q.get('view') === 'home') {
      const { list } = await rows({ limit: '100' });
      const sections = getBusinessPartnerSections(sortPopularPartnersFirst(mapHomePartners(list))).map((s) => ({
        category: s.category,
        items: s.businesses.slice(0, 8).map((b) => ({
          id: b.id, name: b.name, categories: b.categories, location: b.location, images: b.images.slice(0, 4), photoCount: b.images.length,
          tags: b.tags, discountPercent: b.discountPercent, isPopular: b.isPopular,
        })),
      }));
      return reply({ sections });
    }

    const wanted = q.get('category') || '전체';
    const category = WEDDING_PARTNER_CATEGORY_TABS.includes(wanted) ? wanted : '전체';
    const page = Math.max(1, Number(q.get('page')) || 1);
    const limit = Math.min(60, Math.max(1, Number(q.get('limit')) || 24));
    const scope: Record<string, string> = category === '전체' ? {} : { category };
    const { list, total } = await rows({ page: String(page), limit: String(limit), ...scope });
    const prepared = prepareBusinessItems(list, category, (page - 1) * limit);
    // 서버가 분류로 못 거른 경우(옛 분류 값) — 웹 목록과 같이 넓게 받아 여기서 거른다
    if (!prepared.backendScoped && page === 1) {
      const wide = await rows({ page: '1', limit: '100' });
      const items = prepareBusinessItems(wide.list, category).items;
      return reply({ items: items.map(card), total: items.length, page: 1 });
    }
    return reply({ items: prepared.items.map(card), total: prepared.backendScoped ? total : prepared.items.length, page });
  } catch {
    return NextResponse.json({ message: '업체 목록을 불러오지 못했어요' }, { status: 502 });
  }
}
