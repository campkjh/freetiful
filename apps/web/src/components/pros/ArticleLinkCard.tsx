'use client';

/**
 * 사회자 언론 기사 카드(261215 사장 '기사 링크 넣으면 카톡에 링크 썸네일 뜨는 것처럼') — 카톡 링크 카드 짜임 그대로(밝은 판):
 * 그림 2:1 · 제목 굵게 2줄 · 설명 회색 2줄 · 아래 파란 밑줄 주소(넣은 주소의 호스트). 누르면 그 기사로(새 창).
 * 카드 값은 서버가 저장할 때 읽어 둔 것(api src/pro/article-links.ts) — 이 부품은 그리기만 한다.
 * 쓰는 곳: 프로필 수정(기사 링크 칸 · ✕ 지우기) · 사회자 상세(언론 보도).
 */
import { useState, type CSSProperties } from 'react';

export type ArticleLink = {
  url: string;
  title: string;
  description: string | null;
  image: string | null;
  site: string | null;
  host: string;
};

/** 저장된 값(JSON) → 카드 목록 — 모양이 틀린 줄은 버린다 */
export function readArticleLinks(raw: unknown): ArticleLink[] {
  if (!Array.isArray(raw)) return [];
  return raw.filter((a): a is ArticleLink => !!a && typeof a === 'object' && typeof (a as ArticleLink).url === 'string' && /^https?:\/\//i.test((a as ArticleLink).url) && typeof (a as ArticleLink).title === 'string');
}

const clamp = (lines: number): CSSProperties => ({ display: '-webkit-box', WebkitLineClamp: lines, WebkitBoxOrient: 'vertical', overflow: 'hidden' });

export default function ArticleLinkCard({ link, onRemove, className = '' }: { link: ArticleLink; onRemove?: () => void; className?: string }) {
  const [broken, setBroken] = useState(false);
  const showImage = !!link.image && !broken;
  return (
    <div className={`relative ${className}`}>
      <a
        href={link.url}
        target="_blank"
        rel="noopener noreferrer"
        aria-label={`${link.title} — ${link.host} 기사 열기`}
        className="block overflow-hidden rounded-[16px] bg-white no-underline shadow-[0_0_0_1px_#E5E8EB] transition-transform active:scale-[0.985]"
        style={{ WebkitTapHighlightColor: 'transparent' }}
      >
        {showImage && (
          <span className="block bg-[#F2F4F6]" style={{ aspectRatio: '2 / 1' }}>
            <img
              src={link.image!}
              alt=""
              referrerPolicy="no-referrer"
              loading="lazy"
              decoding="async"
              draggable={false}
              onError={() => setBroken(true)}
              className="block h-full w-full object-cover"
            />
          </span>
        )}
        <span className="block px-3.5 pb-3 pt-2.5">
          <span className="text-[16px] font-bold leading-[22px] tracking-[-0.2px] text-[#191F28]" style={{ ...clamp(2), wordBreak: 'break-word' }}>{link.title}</span>
          {link.description && (
            <span className="mt-0.5 text-[14px] leading-[20px] text-[#6B7684]" style={{ ...clamp(2), wordBreak: 'break-word' }}>{link.description}</span>
          )}
          <span className="mt-1 block truncate text-[14px] leading-[20px] text-[#3182F6] underline underline-offset-2">{link.site && link.site !== link.host ? `${link.site} · ${link.host}` : link.host}</span>
        </span>
      </a>
      {onRemove && (
        <button
          type="button"
          onClick={onRemove}
          aria-label="기사 링크 삭제"
          className="absolute right-2 top-2 flex h-8 w-8 items-center justify-center rounded-full bg-black/55 text-white transition-transform active:scale-90"
        >
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" aria-hidden><path d="M6 6l12 12M18 6L6 18" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" /></svg>
        </button>
      )}
    </div>
  );
}
