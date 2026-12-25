'use client';

import { useEffect, useMemo, useRef, useState } from 'react';
import { RollingNumber } from './AdminNumber';

/* 전환 퍼널 그림 카드 — 홈 방문 → 퀵매칭 → 견적 요청 → 사회자 대화 → 견적 받음 → 결제 완료(261005 사장).
 *  공지 뉴스룸 카드 어법: 4:3 · 그림 가득 · 아래 그라데이션 블러 + 그림 자기 색 막. 번호 · 고르기 없음.
 *  글자 · 비율은 그 그림의 키 컬러(같은 날 사장 '퍼센트랑 텍스트를 이미지의 키컬러로').
 *  카드는 보일 때 올라오고, 숫자는 카드가 거의 다 보일 때 0 에서 굴러온다. */
export type FunnelStep = { key: string; label: string; unit: string; basis: 'session' | 'user'; value: number; sub: string };
export type FunnelData = { days: number; from: string; steps: FunnelStep[]; paidOutsideFunnel: number; trackingSince: { home: string | null; quickMatch: string | null } };

const NAME: Record<string, string> = { home: '홈 방문', quickMatch: '퀵매칭', request: '견적 요청', talk: '사회자 대화', quote: '견적 받음', paid: '결제 완료' };
/** 그림(960×640) + 막 색 = 그림 아래쪽 평균 색 · key = 비율 · sub = 이름 · ink = 숫자 */
const ART: Record<string, { src: string; tint: string; key: string; sub: string; ink: string }> = {
  home: { src: '/admin/funnel/01-home.webp', tint: '230, 222, 250', key: '#6530CF', sub: '#503E74', ink: '#2A1C45' },
  quickMatch: { src: '/admin/funnel/02-quick-match.webp', tint: '234, 240, 224', key: '#587B24', sub: '#44532D', ink: '#35451C' },
  request: { src: '/admin/funnel/03-request.webp', tint: '223, 236, 251', key: '#2E70C2', sub: '#374D67', ink: '#1C2E45' },
  talk: { src: '/admin/funnel/04-talk.webp', tint: '246, 231, 235', key: '#CF3068', sub: '#713D4F', ink: '#451C2A' },
  quote: { src: '/admin/funnel/05-quote.webp', tint: '222, 236, 230', key: '#257E5C', sub: '#2D5344', ink: '#1C4535' },
  paid: { src: '/admin/funnel/06-paid.webp', tint: '215, 221, 247', key: '#304DCF', sub: '#39426A', ink: '#1C2445' },
};
const rateText = (r: number) => (r > 100 ? `×${(r / 100).toFixed(1)}` : `${r.toFixed(r < 10 ? 1 : 0)}%`);
const FULL = 0.8;

export function FunnelCards({ data }: { data: FunnelData }) {
  const { steps } = data;
  // 방문 기록은 261005 부터 — 기간 시작보다 늦게 시작했으면 방문 → 견적 요청 비율은 뜻이 없다
  const since = data.trackingSince?.home || data.trackingSince?.quickMatch || null;
  const partial = !since || new Date(since) > new Date(data.from);
  const still = useMemo(() => typeof window !== 'undefined' && !!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches, []);
  const grid = useRef<HTMLDivElement>(null);
  const [delay, setDelay] = useState<(number | null)[]>(() => steps.map(() => (still ? 0 : null)));
  const [full, setFull] = useState<boolean[]>(() => steps.map(() => still));
  useEffect(() => {
    const el = grid.current;
    if (still || !el) return;
    if (typeof IntersectionObserver === 'undefined') { setDelay(steps.map(() => 0)); setFull(steps.map(() => true)); return; }
    const io = new IntersectionObserver((entries) => {
      const seen = entries.filter((e) => e.isIntersecting).map((e) => ({ i: Number((e.target as HTMLElement).dataset.i), all: e.intersectionRatio >= FULL - 0.01 })).sort((a, b) => a.i - b.i);
      if (!seen.length) return;
      setDelay((prev) => { let k = 0; const next = prev.slice(); seen.forEach(({ i }) => { if (next[i] == null) next[i] = 0.04 + 0.06 * k++; }); return k ? next : prev; });
      setFull((prev) => (seen.every(({ i, all }) => !all || prev[i]) ? prev : prev.map((v, i) => v || seen.some((s) => s.i === i && s.all))));
    }, { root: el.closest('.ad3-view'), threshold: [0, FULL] });
    Array.from(el.children).forEach((c) => io.observe(c));
    return () => io.disconnect();
  }, [still, steps]);
  return (
    <div ref={grid} className="ad3-fc-grid">
      {steps.map((s, i) => {
        const art = ART[s.key];
        const p = i > 0 ? steps[i - 1] : null;
        const gap = !!p && p.basis === 'session' && s.basis === 'user' && partial;
        const r = p && p.value > 0 && !gap ? (s.value / p.value) * 100 : null;
        const rate = !p ? null : gap || (!p.value && p.basis === 'session') ? '기록 중' : r == null ? null : rateText(r);
        const name = NAME[s.key] || s.label;
        const tint = art?.tint || '232, 243, 255';
        return (
          <div
            key={s.key}
            className="ad3-fc"
            data-i={i}
            data-shown={delay[i] != null ? '' : undefined}
            style={{ animationDelay: delay[i] != null ? `${delay[i]}s` : undefined, ['--k' as string]: art?.key, ['--s' as string]: art?.sub, ['--i' as string]: art?.ink }}
            role="group"
            aria-label={`${name} ${s.value.toLocaleString('ko-KR')}${s.unit}${rate && r != null ? `, 앞 단계의 ${rate}` : ''}`}
          >
            <span className="in" style={{ backgroundColor: `rgb(${tint})` }}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              {art && <img src={art.src} alt="" draggable={false} decoding="async" />}
              <span className="blur" aria-hidden="true" />
              <span className="veil" aria-hidden="true" style={{ background: `linear-gradient(to bottom, rgba(${tint}, 0) 0%, rgba(${tint}, .5) 48%, rgba(${tint}, .72) 100%)` }} />
              <span className="txt" aria-hidden="true">
                <span className="m"><span className="nm">{name}</span>{rate && <span className="rt" title={r != null && p ? `앞 단계(${NAME[p.key] || p.label})의 ${rate}` : '방문 기록이 이 기간 중간부터 시작됐어요'}>{rate}</span>}</span>
                <span className="v" style={full[i] ? undefined : { visibility: 'hidden' }}>{full[i] ? <RollingNumber value={s.value} /> : <span className="adm-roll">{s.value.toLocaleString('ko-KR')}</span>}<small>{s.unit}</small></span>
              </span>
            </span>
          </div>
        );
      })}
    </div>
  );
}
export const FunnelSkeleton = () => <div className="ad3-fc-grid">{[0, 1, 2, 3, 4, 5].map((i) => <div key={i} className="ad3-fc" data-shown=""><span className="in ad3-sk" style={{ borderRadius: 'inherit' }} /></div>)}</div>;
