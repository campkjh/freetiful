'use client';

/* ─────────────────────────────────────────────────────────────
 * 사회자 앱 화면 미리보기 — 목록 카드는 앱이 쓰는 부품(ProFeedCard)을 그대로, 상세는 앱 모바일 상세의 위에서부터 그대로 옮겼다.
 *  원본: app/(main)/pros/[id]/page.tsx(모바일 부분). 앱 상세 모양이 바뀌면 여기도 같이 고친다.
 * ──────────────────────────────────────────────────────────── */
import { useMemo } from 'react';
import ProFeedCard from '@/components/pros/ProFeedCard';
import { IcBack, IcImage, IcStar } from './ad3/icons';

export interface ProLook {
  name: string; category: string; intro: string; careerYears: number; career: string; tags: string[]; regions: string[]; languages: string[]; gender: string;
  /** 대표 사진이 맨 앞 */
  photos: string[];
  videos: string[]; prime: boolean; html: string; rating: number; reviews: number;
}

/** 유튜브 주소 → 영상 번호 */
export function youtubeId(url: string): string | null {
  return url.match(/(?:youtu\.be\/|[?&]v=|embed\/|shorts\/|live\/)([a-zA-Z0-9_-]{11})/)?.[1] || null;
}

const OK_ATTR = new Set(['href', 'src', 'alt', 'width', 'height', 'style', 'class', 'colspan', 'rowspan', 'target', 'rel', 'start']);
/** 본문은 사회자가 쓴 HTML 이라 그대로 넣지 않는다 — 스크립트 · 끼워 넣은 창 · 이벤트 속성 · 이상한 주소를 뺀다 */
export function cleanHtml(html: string): string {
  if (!html.trim() || typeof DOMParser === 'undefined') return '';
  const doc = new DOMParser().parseFromString(html, 'text/html');
  doc.querySelectorAll('script, style, iframe, object, embed, link, meta, base, form, input, button, textarea, select, svg, math, template, noscript, video, audio').forEach((n) => n.remove());
  doc.body.querySelectorAll('*').forEach((n) => {
    for (const { name, value } of Array.from(n.attributes)) {
      const key = name.toLowerCase();
      let bad = !OK_ATTR.has(key);
      if (key === 'href' || key === 'src') {
        try { const p = new URL(value, window.location.origin).protocol; bad = !(['http:', 'https:'].includes(p) || (key === 'href' && ['mailto:', 'tel:'].includes(p)) || (key === 'src' && /^data:image\/(png|jpe?g|webp|gif);/i.test(value))); } catch { bad = true; }
      }
      if (key === 'style' && /url\(|expression|position|behavior|javascript:/i.test(value)) bad = true;
      if (bad) n.removeAttribute(name);
    }
  });
  return doc.body.innerHTML;
}

const Head = ({ icon, title, small }: { icon: string; title: string; small?: boolean }) => (
  <div className={`flex items-center gap-1.5 ${small ? 'mb-1.5' : 'mb-4'}`}>
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src={`/icons/pro-detail/${icon}.svg`} alt="" width={24} height={24} />
    <h2 className={`font-bold leading-tight text-[#191F28] ${small ? 'text-[15px]' : 'text-[19px]'}`}>{title}</h2>
  </div>
);

export function ProListLook({ p }: { p: ProLook }) {
  const nation = p.regions.some((r) => r.startsWith('전국'));
  return (
    <>
      <div className="ad3-appbar"><b className="big">사회자</b></div>
      <ProFeedCard
        index={0}
        pro={{ id: 'my-pro', name: p.name || '이름 없음', categories: [p.category], regions: p.regions, languages: p.languages, isNationwide: nation, rating: p.rating, reviews: p.reviews, rank: 0, image: p.photos[0] || '', intro: p.intro, price: 0, experience: p.careerYears || 1, tags: p.tags, gender: p.gender, images: p.photos.slice(0, 4), youtubeUrl: p.videos.join('\n') }}
      />
      <div className="ad3-apppad">{[0, 1].map((i) => <div key={i} className="ad3-ghostpost" aria-hidden="true"><i className="c" /><span><i style={{ width: '38%' }} /><i style={{ width: '56%' }} /><i style={{ width: '90%', marginTop: 14 }} /><i style={{ width: '64%' }} /></span></div>)}</div>
    </>
  );
}

export function ProDetailLook({ p }: { p: ProLook }) {
  const html = useMemo(() => cleanHtml(p.html), [p.html]);
  const career = p.career.split(/\n|\//).map((l) => l.trim()).filter(Boolean).slice(0, 6);
  const tags = p.tags.length ? p.tags : [p.category, ...p.regions].filter(Boolean);
  return (
    <div className="ad3-prolook">
      <div className="ad3-appbar"><IcBack size={24} /></div>
      <div data-part="photos">
        {p.photos.length ? (
          <div className="flex gap-3 overflow-hidden px-[18px]">
            {p.photos.slice(0, 3).map((src, i) => (
              <div key={src} className="ad3-morph relative shrink-0 overflow-hidden rounded-[44px] bg-[#F2F4F6]" style={{ width: 262, aspectRatio: '70 / 106' }}>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={src} alt="" className="h-full w-full object-cover" style={{ transform: i ? 'scale(1.02)' : undefined }} />
              </div>
            ))}
          </div>
        ) : <div className="mx-[18px] grid place-items-center rounded-[44px] bg-[#F7F8FA] text-[#B0B8C1]" style={{ height: 300 }}><span className="flex flex-col items-center gap-2 text-[14px]"><IcImage size={28} />사진을 넣어 주세요</span></div>}
        {p.photos.length > 1 && <div className="mt-3 flex justify-center gap-1.5" aria-hidden="true">{p.photos.slice(0, 12).map((src, i) => <i key={src} className="rounded-full" style={{ width: 6, height: 6, background: i ? '#D5DAE0' : '#191F28' }} />)}</div>}
      </div>

      <div className="px-5 py-6">
        <div data-part="name" className="mb-1.5 flex items-center justify-between">
          <p className="text-[18px] font-bold text-[#191F28]">{p.category || '사회자'} {p.name || '이름 없음'}</p>
          {p.prime && (
            <span className="ad3-morph flex items-center gap-1 rounded-full bg-[#F2F4F6] px-2.5 py-1 text-[11px] font-bold text-[#4E5968]">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/images/verified-pro.svg" alt="" width={14} height={14} />인증 사회자
            </span>
          )}
        </div>
        <div data-part="tags" className="mb-1 mt-2 flex flex-wrap gap-1.5">{tags.slice(0, 5).map((t) => <span key={t} className="ad3-morph rounded-full bg-[#F2F4F6] px-2.5 py-1 text-[13px] font-semibold text-[#4E5968]">{t}</span>)}</div>
        <div className="mb-1 mt-2 flex items-center gap-2">
          <span className="flex text-[#FFC933]">{[1, 2, 3, 4, 5].map((n) => <IcStar key={n} size={16} on={p.rating >= n - 0.5} />)}</span>
          <span className="text-[18px] font-bold text-[#191F28]">{p.rating.toFixed(1)}</span><span className="text-[13px] text-[#8B95A1]">({p.reviews})</span>
        </div>
        {career.length > 0 && (
          <div data-part="career" className="mt-4 pt-4">
            <Head small icon="trophy" title="주요 경력" />
            <ul className="divide-y divide-[#F2F4F6]">{career.map((l, i) => <li key={`${i}${l}`} className="py-2.5 text-[14px] font-semibold leading-[1.6] text-[#333D4B]">{l}</li>)}</ul>
          </div>
        )}
      </div>

      <div className="px-4 pb-2 pt-1"><div className="flex gap-1 rounded-2xl bg-[#F2F3F5] p-1">{['서비스 설명', '사회자 정보', '리뷰'].map((t, i) => <span key={t} className={`flex-1 rounded-[13px] py-2 text-center text-[13px] ${i ? 'font-semibold text-[#A4ABBA]' : 'bg-white font-bold text-[#2B313D] shadow-sm'}`}>{t}</span>)}</div></div>

      {(html || p.videos.length > 0 || p.prime) && (
        <div className="px-5 py-6">
          <Head icon="document" title="서비스 설명" />
          <div data-part="videos">
            {p.videos.length > 0 && (
              <div className={`mb-5 flex gap-3 overflow-hidden ${p.videos.length > 1 ? '-mr-5' : ''}`}>
                {p.videos.slice(0, 2).map((v) => {
                  const id = youtubeId(v);
                  return (
                    <div key={v} className="ad3-morph relative shrink-0 overflow-hidden rounded-[20px] bg-black" style={{ width: p.videos.length > 1 ? '86%' : '100%', aspectRatio: '16 / 9' }}>
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      {id ? <img src={`https://i.ytimg.com/vi/${id}/hqdefault.jpg`} alt="" className="h-full w-full object-cover" /> : <video src={`${v}#t=0.1`} muted playsInline preload="metadata" className="h-full w-full object-cover" />}
                      <span className="absolute left-1/2 top-1/2 grid h-12 w-12 -translate-x-1/2 -translate-y-1/2 place-items-center rounded-full bg-black/55"><svg width="20" height="20" viewBox="0 0 24 24" fill="#fff" aria-hidden="true"><path d="M8 5.5v13l11-6.5z" /></svg></span>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
          {p.prime && (
            <div className="ad3-morph mb-6 rounded-2xl border border-[#EEF0F4] bg-[#F7F8FA] p-4">
              <Head small icon="certification" title="프리티풀 엄선 상위 2% 사회자가 제공해요" />
              <ul className="mt-2 space-y-1.5 text-[13px] text-[#4E5968]">{['포트폴리오와 고객 후기로 검증된 퀄리티', '경력·이력 인증 심사를 통과한 서비스', '다양한 고객의 요청에 맞춘 전문성'].map((t) => <li key={t}>{t}</li>)}</ul>
            </div>
          )}
          <div data-part="body">{html ? <div className="ad3-doc app" dangerouslySetInnerHTML={{ __html: html }} /> : null}</div>
        </div>
      )}

      <div className="px-5 pb-8 pt-2">
        <Head icon="mic" title="사회자 정보" />
        <div className="divide-y divide-[#F2F4F6]">
          {[['clock', '연락 가능 시간'], ['chat', '평균 응답 시간'], ['certification', '파트너 인증']].map(([icon, label]) => (
            <div key={label} className="flex items-center gap-3 py-3">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={`/icons/pro-detail/${icon}.svg`} alt="" width={24} height={24} /><span className="text-[13px] text-[#8B95A1]">{label}</span>
              {icon === 'certification' && <span className="ml-auto text-[14px] font-bold text-[#191F28]">{p.prime ? '인증 완료' : '심사 완료'}</span>}
            </div>
          ))}
        </div>
      </div>
      <div className="ad3-prolook-bar"><span>이 사회자에게 문의하기</span></div>
    </div>
  );
}
