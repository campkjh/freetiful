/**
 * 사회자 언론 기사 링크(261215 사장 '사회자 프로필 수정할 때 기사 링크 넣을 수 있게 · 링크 넣으면 카톡 링크 썸네일처럼') — 규칙 한 곳.
 *
 *  · 저장 = pro_profiles.articleLinks(JSON 배열) — 카드 값(그림·제목·설명·사이트)까지 같이 둔다 → 상세 화면이 열 때마다 남의 사이트를 읽지 않는다.
 *  · 카드 값은 **서버가** 그 주소를 읽어 채운다(사회자가 보낸 제목·그림을 믿지 않는다 — 'KBS 뉴스' 같은 가짜 제목 막기).
 *    이미 저장된 같은 주소는 다시 읽지 않고 그대로 쓴다. 읽기 실패 = 글만 있는 카드(제목 = 사이트 주소).
 *  · 읽기 = 사내 채팅 링크 카드와 같은 길(office-chat/lib/link-preview* — 주소 모양·실제 IP 확인으로 SSRF 막기 · 6초 · 머리만).
 *  · 최대 10개 · http(s)만 · 'naver.me/…' 처럼 앞이 없으면 https:// 를 붙인다.
 */
import { cleanPreviewUrl, LINK_PREVIEW_DESC_MAX, LINK_PREVIEW_TITLE_MAX } from '../office-chat/lib/link-preview';
import { fetchLinkPreview } from '../office-chat/lib/link-preview-server';

export const ARTICLE_LINK_MAX = 10;

export type ArticleLink = {
  /** 사회자가 넣은 주소(누르면 여기로) */
  url: string;
  title: string;
  description: string | null;
  /** https 그림 주소(없으면 글만 있는 카드) */
  image: string | null;
  site: string | null;
  /** 카드 아래 파란 글 — 넣은 주소의 호스트(www. 뺌) */
  host: string;
};

const str = (v: unknown, max: number): string | null => {
  if (typeof v !== 'string') return null;
  const s = v.trim().slice(0, max);
  return s || null;
};

/** 'naver.me/abc' → 'https://naver.me/abc' · 그 밖은 그대로 */
export function withScheme(raw: unknown): string {
  const s = typeof raw === 'string' ? raw.trim() : '';
  if (!s) return '';
  return /^[a-z][a-z0-9+.-]*:\/\//i.test(s) ? s : `https://${s.replace(/^\/+/, '')}`;
}

/** 넣은 주소 → 받을 수 있는 주소(아니면 null) */
export function cleanArticleUrl(raw: unknown): URL | null {
  return cleanPreviewUrl(withScheme(raw));
}

const hostOf = (u: URL) => u.hostname.replace(/^www\./i, '');

/** 글만 있는 카드(읽기 실패) */
export function plainArticleCard(u: URL): ArticleLink {
  return { url: u.href, title: hostOf(u), description: null, image: null, site: null, host: hostOf(u) };
}

/** 저장된 JSON → 카드 목록(모양이 틀린 줄은 버린다) */
export function readArticleLinks(raw: unknown): ArticleLink[] {
  if (!Array.isArray(raw)) return [];
  const out: ArticleLink[] = [];
  for (const r of raw) {
    if (!r || typeof r !== 'object') continue;
    const o = r as Record<string, unknown>;
    const u = cleanPreviewUrl(o.url);
    if (!u) continue;
    const image = str(o.image, 2000);
    out.push({
      url: u.href,
      title: str(o.title, LINK_PREVIEW_TITLE_MAX) || hostOf(u),
      description: str(o.description, LINK_PREVIEW_DESC_MAX),
      image: image && /^https:\/\//i.test(image) ? image : null,
      site: str(o.site, 80),
      host: str(o.host, 120) || hostOf(u),
    });
    if (out.length >= ARTICLE_LINK_MAX) break;
  }
  return out;
}

// ── 읽기(같은 주소 6시간 · 실패 30분 기억 · 같은 주소 동시에 한 번만) ─────────────
const HIT_MS = 6 * 3600_000;
const MISS_MS = 30 * 60_000;
const CACHE_MAX = 500;
const cache = new Map<string, { at: number; card: ArticleLink | null }>();
const inflight = new Map<string, Promise<ArticleLink | null>>();

/** 주소 → 카드(읽기 실패 = null). 던지지 않는다 */
export async function fetchArticleCard(u: URL): Promise<ArticleLink | null> {
  const key = u.href;
  const c = cache.get(key);
  if (c && Date.now() - c.at <= (c.card ? HIT_MS : MISS_MS)) return c.card;
  let job = inflight.get(key);
  if (!job) {
    job = fetchLinkPreview(key)
      .then((p) => (p ? readArticleLinks([{ ...p, url: key }])[0] ?? null : null))
      .catch(() => null)
      .finally(() => inflight.delete(key));
    inflight.set(key, job);
  }
  const card = await job;
  cache.delete(key);
  cache.set(key, { at: Date.now(), card });
  while (cache.size > CACHE_MAX) cache.delete(cache.keys().next().value as string);
  return card;
}

// ── 사람마다 분당 30번(미리보기 단추) ───────────────────────────────────────────
const PER_MIN = 30;
const rate = new Map<string, { at: number; n: number }>();
export function articlePreviewAllowed(who: string): boolean {
  const now = Date.now();
  const r = rate.get(who);
  if (!r || now - r.at > 60_000) {
    rate.set(who, { at: now, n: 1 });
    if (rate.size > 5000) rate.clear();
    return true;
  }
  r.n += 1;
  return r.n <= PER_MIN;
}

/**
 * 저장할 목록 만들기 — 넣은 주소 순서 그대로 · 겹치면 하나 · 이미 저장된 주소는 그 카드 그대로 · 새 주소만 읽는다.
 * 틀린 주소가 있으면 { error } (화면이 그 주소를 알려 준다).
 */
export async function resolveArticleLinks(raw: unknown, existing: ArticleLink[]): Promise<{ links: ArticleLink[] } | { error: string }> {
  if (!Array.isArray(raw)) return { error: '기사 링크 목록이 올바르지 않아요' };
  const urls: URL[] = [];
  const seen = new Set<string>();
  for (const r of raw) {
    if (typeof r === 'string' && !r.trim()) continue;
    const u = cleanArticleUrl(r);
    if (!u) return { error: `열 수 없는 기사 링크예요: ${String(r).slice(0, 60)}` };
    if (seen.has(u.href)) continue;
    seen.add(u.href);
    urls.push(u);
  }
  if (urls.length > ARTICLE_LINK_MAX) return { error: `기사 링크는 ${ARTICLE_LINK_MAX}개까지 넣을 수 있어요` };
  const known = new Map(existing.map((a) => [a.url, a]));
  const links = await Promise.all(
    urls.map(async (u) => known.get(u.href) ?? (await fetchArticleCard(u)) ?? plainArticleCard(u)),
  );
  return { links };
}
