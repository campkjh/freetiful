'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import Link from 'next/link';
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion';
import AiIcon from '@/components/icons/AiIcon';
import StyleIntroCard from '@/components/pros/StyleIntroCard';
import { useAuthStore } from '@/lib/store/auth.store';
import { num } from './ad3/bits';
import { IcX } from './ad3/icons';
import { AdminAiAnnouncement } from './AdminAiAnnouncement';
import { AdminAiOrb } from './AdminAiOrb';
import { adminFetch } from './adminFetch';

/* 푸리링(프리티풀 AI) — 오른쪽 아래 구슬을 누르면 오늘 하루 요약이 뜬다. 창 둘레로 시리처럼 여러 빛이 흐르고, 정리하는 동안은 빨라진다.
   2시간마다 서버가 새로 정리한다(응답의 expiresAt). */

type Metrics = { revenue: number; payments: number; requests: number; connected: number; visits: number; signups: number; inquiries: number; unresponded: number };
interface Briefing {
  date: string; generatedAt: string; expiresAt: string; source: 'ai' | 'rule'; summary: string; insights: string[];
  today: Metrics; previous: Metrics; pendingInquiries: number; pendingPros: number;
}
const METRICS: [keyof Metrics, string, string][] = [['revenue', '완료 매출', '원'], ['payments', '완료 결제', '건'], ['requests', '견적 의뢰', '건'], ['connected', '사회자 연결', '건'], ['visits', '방문 세션', '회'], ['signups', '신규 가입', '명']];
const clock = (value: string) => new Date(value).toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit', hour12: false, timeZone: 'Asia/Seoul' });
const dayText = (ymd: string) => `${Number(ymd.slice(5, 7))}월 ${Number(ymd.slice(8, 10))}일`;

export function AdminDailyBriefing({ hidden = false }: { hidden?: boolean }) {
  const scope = useAuthStore((state) => state.user?.id || 'anonymous');
  const [open, setOpen] = useState(false);
  const [data, setData] = useState<Briefing | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(false);
  const trigger = useRef<HTMLButtonElement>(null);
  const panel = useRef<HTMLDivElement>(null);
  const request = useRef(0);
  const inflight = useRef(false);
  const reduced = useReducedMotion();

  const load = useCallback(async () => {
    if (inflight.current) return;
    inflight.current = true;
    const revision = ++request.current;
    setLoading(true);
    setError(false);
    try {
      const report = await adminFetch('GET', '/api/v1/admin/daily-briefing', undefined, { cache: false });
      if (!report?.today || !report.summary || !Array.isArray(report.insights) || !Number.isFinite(Date.parse(report.expiresAt))) throw new Error('요약 모양이 달라요');
      if (request.current === revision) setData(report);
    } catch { if (request.current === revision) setError(true); } finally { if (request.current === revision) { setLoading(false); inflight.current = false; } }
  }, []);

  useEffect(() => () => { request.current += 1; }, []);
  useEffect(() => { if (hidden) setOpen(false); }, [hidden]);
  useEffect(() => {
    if (!open) return;
    const old = () => !data || Date.parse(data.expiresAt) <= Date.now();
    if (old()) void load();
    const timer = data ? setTimeout(() => void load(), Math.max(30_000, Date.parse(data.expiresAt) - Date.now() + 2_000)) : undefined;
    const onVisible = () => { if (!document.hidden && old()) void load(); };
    document.addEventListener('visibilitychange', onVisible);
    return () => { clearTimeout(timer); document.removeEventListener('visibilitychange', onVisible); };
  }, [open, data, load]);

  // 목록을 내리면 구슬이 비켜나고(오른쪽 단추를 가리지 않게), 올리거나 끝에 닿으면 돌아온다
  const [away, setAway] = useState(false);
  useEffect(() => {
    if (hidden) return;
    let last: HTMLElement | null = null;
    let at = 0;
    const onScroll = (e: Event) => {
      const el = e.target;
      if (!(el instanceof HTMLElement) || !el.classList.contains('ad3-view')) return;
      const y = el.scrollTop;
      if (el !== last) { last = el; at = 0; }
      if (Math.abs(y - at) < 6) return;
      setAway(y > at && y > 24 && y + el.clientHeight < el.scrollHeight - 60);
      at = y;
    };
    document.addEventListener('scroll', onScroll, { capture: true, passive: true });
    return () => document.removeEventListener('scroll', onScroll, { capture: true });
  }, [hidden]);

  const close = useCallback((back = false) => { setOpen(false); if (back) trigger.current?.focus({ preventScroll: true }); }, []);
  useEffect(() => {
    if (!open) return;
    panel.current?.focus({ preventScroll: true });
    const escape = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.preventDefault(); close(true); } };
    const outside = (e: PointerEvent) => {
      const t = e.target as Node;
      if (!panel.current?.contains(t) && !trigger.current?.contains(t)) close();
    };
    document.addEventListener('keydown', escape);
    document.addEventListener('pointerdown', outside);
    return () => { document.removeEventListener('keydown', escape); document.removeEventListener('pointerdown', outside); };
  }, [open, close]);

  if (hidden || typeof document === 'undefined') return null;
  return createPortal(
    <div className="ad3 ad3-ai" data-away={(away && !open) || undefined}>
      <AdminAiAnnouncement key={scope} scope={scope} used={open} onOpen={() => setOpen(true)} trigger={trigger} />
      <AnimatePresence>
        {open && (
          <motion.div
            ref={panel} id="admin-daily-briefing" role="dialog" aria-modal={false} aria-labelledby="admin-briefing-title" aria-busy={loading} tabIndex={-1} className="ad3-ai-panel" data-busy={loading || undefined}
            initial={{ opacity: 0, y: 20, scale: 0.94 }} animate={{ opacity: 1, y: 0, scale: 1 }} exit={{ opacity: 0, y: 12, scale: 0.97 }} transition={{ duration: reduced ? 0 : 0.4, ease: [0.22, 1, 0.36, 1] }}
          >
            <span className="glow soft" aria-hidden="true" /><span className="glow" aria-hidden="true" />
            <header>
              <div className="who"><AiIcon size={36} spin={loading} /><div><h2 id="admin-briefing-title">푸리링</h2><p>{data ? `${dayText(data.date)} ${clock(data.generatedAt)}까지 정리했어요` : '오늘의 운영 숫자를 살펴볼게요'}</p></div></div>
              <button type="button" className="ad3-ib" aria-label="오늘 요약 닫기" onClick={() => close(true)}><IcX size={18} /></button>
            </header>
            <div className="scroll" data-lenis-prevent>
              <StyleIntroCard className="ad3-ai-sum" compact title={data?.source === 'rule' ? '숫자로 정리한 오늘' : '푸리링이 정리한 오늘의 흐름'} waitText="매출과 의뢰 흐름을 살펴보고 있어요" loading={loading && !data} summary={data ? { summary: data.summary, keywords: [], source: data.source, reviewCount: 0 } : null} />
              {error && <div role="status" className="err"><p>{data ? '새 요약을 받지 못해서 앞의 요약을 보여 드려요' : '요약을 불러오지 못했어요'}</p><button type="button" className="ad3-hb sm" onClick={() => void load()} disabled={loading}>다시 받기</button></div>}
              {data && (
                <div key={data.generatedAt} className="more">
                  <dl>{METRICS.map(([key, label, unit], i) => <div key={key} style={{ animationDelay: `${0.25 + i * 0.045}s` }}><dt>{label}</dt><dd>{num(data.today[key])}<small>{unit}</small></dd></div>)}</dl>
                  {data.insights.length > 0 && <><h3>확인할 흐름</h3><ul>{data.insights.map((line, i) => <li key={i} style={{ animationDelay: `${0.5 + i * 0.08}s` }}>{line}</li>)}</ul></>}
                  <nav aria-label="바로 확인하기"><Link className="ad3-hb sm" href="/admin/chat-connections" onClick={() => close()}>응답 대기 {num(data.today.unresponded)}건</Link><Link className="ad3-hb sm" href="/admin/pros?status=pending" onClick={() => close()}>승인 대기 {num(data.pendingPros)}명</Link></nav>
                </div>
              )}
            </div>
            <footer>AI가 쓴 요약이에요 · 2시간마다 새로 정리해요{data && ` · 다음 ${clock(data.expiresAt)}`}</footer>
          </motion.div>
        )}
      </AnimatePresence>
      <button ref={trigger} type="button" className="ad3-ai-launch" aria-label="푸리링 · 오늘 하루 요약" aria-haspopup="dialog" aria-expanded={open} aria-controls={open ? 'admin-daily-briefing' : undefined} onClick={() => setOpen((v) => !v)}>
        <AdminAiOrb busy={loading} /><span className="label">푸리링에게 오늘 요약 듣기</span>
      </button>
    </div>,
    document.body,
  );
}
