'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import Link from 'next/link';
import { popItemDelay } from '@/lib/pop-menu';
import { adminFetch } from './adminFetch';
import { jumpHere } from './ad3/hooks';

/* ════════════════════════════════════════════════════════════════
 * 운영 이슈 서랍 — 프리티풀 홈 알림창(NotificationDrawer + NotificationsView) 그대로(261004 사장 '홈 알림창 UI 랑 완전 동일하게').
 *  · 오른쪽 420 서랍 · 딤 25% · 300ms 미끄럼. 위 바 = ‹ 닫기 … 새로고침(홈의 톱니 자리, 라인 아이콘).
 *  · 큰 제목 '운영 이슈 ⌄' → 종류 거르기(전체·결제·정산·사회자 승인) + 모두 확인. 메뉴는 공통 .pop-menu(작게→정비율, 촤라락).
 *  · 새 이슈 = 연한 파랑 바탕(이 서랍을 마지막으로 닫은 뒤 생긴 것), 그 아래 '지난 이슈'. 한 줄 = 둥근 아이콘 칸 · 제목 · 본문 · 시간.
 *  · 등장: 제목 아래→위, 줄은 오른쪽→왼쪽 차례로. 닫으면 지금 보이던 이슈는 '지난 이슈'로.
 *  · 줄을 누르면 그 화면이 그 건의 상세 판을 연 채로 열린다(?open=).
 *  열려 있지 않아도 15초마다 받아 와서 새 이슈 수를 종에 알린다(onUnseen) — 창이 가려져 있으면 쉬고, 다시 보이면 바로 받는다.
 * ════════════════════════════════════════════════════════════════ */

type Kind = 'payment' | 'payment-pending' | 'payment-failed' | 'settlement' | 'pro';
type Issue = { id: string; kind: Kind; title: string; body: string; href: string; at?: string };
type Row = {
  id: string; createdAt?: string; amount?: number | string; netAmount?: number | string; userName?: string | null; proName?: string | null; name?: string | null;
  proProfile?: { user?: { name?: string | null } | null } | null;
};

const POLL_MS = 15_000;
const SHOW = 12;
const SEEN_KEY = 'admin_issue_seen_v1';
const UNREAD_BG = '#F2F6FC';
const money = (v: unknown) => `${Number(v || 0).toLocaleString('ko-KR')}원`;

// icon = 토스 컬러 아이콘(public/icons/toss) — 홈 알림처럼 종류마다 색이 달라 한눈에 갈린다
const SOURCES: { kind: Kind; icon: string; url: string; make: (r: Row) => { title: string; body: string; href: string } | null }[] = [
  {
    kind: 'payment', icon: 'coin', url: '/api/v1/admin/payments?page=1&limit=5&status=completed',
    // 0원 결제는 실제 결제가 아니라 '관리자 리뷰 등록' 더미라 뺀다
    make: (r) => (Number(r.amount) > 0 ? { title: `${money(r.amount)} 결제 완료`, body: `${r.userName || '고객'} → ${r.proName || '사회자'}`, href: `/admin/payments?open=${r.id}` } : null),
  },
  {
    kind: 'payment-pending', icon: 'clock', url: '/api/v1/admin/payments?page=1&limit=3&status=pending',
    make: (r) => ({ title: `${money(r.amount)} 결제 대기`, body: `${r.userName || '고객'} 고객의 결제가 아직 안 끝났어요`, href: `/admin/payments?status=pending&open=${r.id}` }),
  },
  {
    kind: 'payment-failed', icon: 'siren', url: '/api/v1/admin/payments?page=1&limit=3&status=failed',
    make: (r) => ({ title: `${money(r.amount)} 결제 실패`, body: `${r.userName || '고객'} 고객이 결제하지 못했어요`, href: `/admin/payments?status=failed&open=${r.id}` }),
  },
  {
    kind: 'settlement', icon: 'ledger', url: '/api/v1/admin/settlements?page=1&limit=5&status=pending',
    make: (r) => ({ title: `${money(r.netAmount)} 정산 대기`, body: `${r.proProfile?.user?.name || '사회자'} 사회자에게 보낼 금액이에요`, href: `/admin/settlements?open=${r.id}` }),
  },
  {
    kind: 'pro', icon: 'user', url: '/api/v1/admin/pros?page=1&limit=5&status=pending',
    make: (r) => ({ title: `${r.name || '사회자'} 승인 대기`, body: '신청 내용을 확인해 주세요', href: `/admin/pros?status=pending&open=${r.id}` }),
  },
];
const ICON = Object.fromEntries(SOURCES.map((s) => [s.kind, s.icon])) as Record<Kind, string>;

const FILTERS: { k: string; label: string; title: string; icon: string; kinds: Kind[] | null }[] = [
  { k: 'all', label: '전체', title: '운영 이슈', icon: 'list', kinds: null },
  { k: 'pay', label: '결제', title: '결제 이슈', icon: 'coin', kinds: ['payment', 'payment-pending', 'payment-failed'] },
  { k: 'settle', label: '정산', title: '정산 대기', icon: 'ledger', kinds: ['settlement'] },
  { k: 'pro', label: '사회자 승인', title: '승인 대기', icon: 'user', kinds: ['pro'] },
];

/** 홈 알림과 같은 시간 — 방금 전 · N분 전 · N시간 전 · M월 D일(올해가 아니면 YY년 M월 D일) */
function relTime(iso?: string): string {
  const t = iso ? new Date(iso).getTime() : NaN;
  if (!Number.isFinite(t)) return '';
  const min = Math.floor((Date.now() - t) / 60000);
  if (min < 1) return '방금 전';
  if (min < 60) return `${min}분 전`;
  if (min < 1440) return `${Math.floor(min / 60)}시간 전`;
  const ymd = (d: Date) => d.toLocaleDateString('en-CA', { timeZone: 'Asia/Seoul' }).split('-').map(Number);
  const [y, m, d] = ymd(new Date(t));
  return y === ymd(new Date())[0] ? `${m}월 ${d}일` : `${String(y).slice(-2)}년 ${m}월 ${d}일`;
}

const stamp = (it: Issue) => (it.at ? new Date(it.at).getTime() || 0 : 0);

function readSeen(): Set<string> {
  try {
    const arr = JSON.parse(localStorage.getItem(SEEN_KEY) || '[]');
    return new Set(Array.isArray(arr) ? arr : []);
  } catch { return new Set(); }
}
function writeSeen(set: Set<string>) {
  try { localStorage.setItem(SEEN_KEY, JSON.stringify(Array.from(set).slice(-400))); } catch { /* 저장이 막힌 브라우저 */ }
}

export function AdminIssuePanel({ open, onClose, onUnseen }: { open: boolean; onClose: () => void; onUnseen?: (n: number) => void }) {
  const [issues, setIssues] = useState<Issue[]>([]);
  const [busy, setBusy] = useState(true);
  const [failed, setFailed] = useState(false);
  const [at, setAt] = useState<Date | null>(null);
  const issuesRef = useRef<Issue[]>([]);
  const seq = useRef(0);

  const load = useCallback(async (silent = false) => {
    const my = ++seq.current;
    if (!silent) setBusy(true);
    const res = await Promise.allSettled(SOURCES.map((s) => adminFetch('GET', s.url, undefined, { cache: false })));
    if (my !== seq.current) return;
    setBusy(false);
    const got = new Set<Kind>();
    const next: Issue[] = [];
    res.forEach((r, i) => {
      if (r.status !== 'fulfilled') return;
      const { kind, make } = SOURCES[i];
      got.add(kind);
      for (const row of (Array.isArray(r.value?.data) ? r.value.data : []) as Row[]) {
        const it = make(row);
        if (it) next.push({ id: `${kind}-${row.id}`, kind, at: row.createdAt, ...it });
      }
    });
    setFailed(got.size === 0);
    if (!got.size) return;
    // 이번에 못 받은 종류는 앞에 받아 둔 것을 그대로 둔다
    const list = [...next, ...issuesRef.current.filter((it) => !got.has(it.kind))].sort((a, b) => stamp(b) - stamp(a)).slice(0, SHOW);
    issuesRef.current = list;
    setIssues(list);
    setAt(new Date());
  }, []);

  useEffect(() => {
    void load();
    const timer = window.setInterval(() => { if (!document.hidden) void load(true); }, POLL_MS);
    const onVisible = () => { if (!document.hidden) void load(true); };
    document.addEventListener('visibilitychange', onVisible);
    return () => { window.clearInterval(timer); document.removeEventListener('visibilitychange', onVisible); };
  }, [load]);

  // 본 이슈 — 서랍을 닫을 때 그때 보이던 것을 '지난 이슈'로
  const [seen, setSeen] = useState<Set<string>>(() => new Set());
  useEffect(() => { setSeen(readSeen()); }, []);
  const markAllSeen = useCallback(() => {
    setSeen((prev) => {
      const next = new Set(prev);
      issuesRef.current.forEach((it) => next.add(it.id));
      writeSeen(next);
      return next;
    });
  }, []);
  const wasOpen = useRef(false);
  useEffect(() => {
    if (wasOpen.current && !open) markAllSeen();
    wasOpen.current = open;
  }, [open, markAllSeen]);
  const unseen = issues.filter((it) => !seen.has(it.id)).length;
  useEffect(() => { onUnseen?.(unseen); }, [unseen, onUnseen]);

  // 서랍 — 열 때마다 새로 그려 등장 애니가 다시 돌고, 닫힐 땐 밀려 나가는 동안(300ms) 내용을 둔다(홈 알림 서랍과 같게)
  const scroller = useRef<HTMLDivElement>(null);
  const [mounted, setMounted] = useState(open);
  const [filter, setFilter] = useState('all');
  const [menu, setMenu] = useState(false);
  const [scrolled, setScrolled] = useState(false);
  useEffect(() => {
    if (open) {
      setMounted(true);
      scroller.current?.scrollTo({ top: 0 });
      return;
    }
    setMenu(false);
    const t = window.setTimeout(() => setMounted(false), 320);
    return () => window.clearTimeout(t);
  }, [open]);
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, onClose]);

  const current = FILTERS.find((f) => f.k === filter) || FILTERS[0];
  const { fresh, past } = useMemo(() => {
    const visible = issues.filter((it) => !current.kinds || current.kinds.includes(it.kind));
    return { fresh: visible.filter((it) => !seen.has(it.id)), past: visible.filter((it) => seen.has(it.id)) };
  }, [issues, current, seen]);

  const [body, setBody] = useState<HTMLElement | null>(null);
  useEffect(() => { setBody(document.body); }, []);

  let order = 0;
  const delay = () => ({ animationDelay: `${0.3 + Math.min(order++, 12) * 0.06}s` });
  const line = (it: Issue, isNew: boolean) => (
    <Link
      key={it.id}
      href={it.href}
      draggable={false}
      onClick={(e) => {
        onClose();
        if (!e.metaKey && !e.ctrlKey && !e.shiftKey && jumpHere(it.href)) e.preventDefault();
      }}
      className="ad3-iss-row flex gap-3 px-5 py-3.5 transition-colors hover:brightness-[0.985] active:bg-black/[0.03]"
      style={{ ...delay(), backgroundColor: isNew ? UNREAD_BG : '#FFFFFF' }}
    >
      <span className={`mt-[2px] flex h-10 w-10 shrink-0 items-center justify-center rounded-[12px] ${isNew ? 'bg-white' : 'bg-[#F2F4F6]'}`}>
        {/* eslint-disable-next-line @next/next/no-img-element -- public 정적 SVG, 컬러 그대로 */}
        <img src={`/icons/toss/${ICON[it.kind]}.svg`} alt="" draggable={false} className="h-6 w-6" />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block text-[17px] font-semibold leading-[1.45] text-[#333D4B]">{it.title}</span>
        <span className={`mt-0.5 line-clamp-3 whitespace-pre-line text-[16px] leading-[1.5] ${isNew ? 'text-[#4E5968]' : 'text-[#6B7684]'}`}>{it.body}</span>
      </span>
      <span className="shrink-0 pt-[3px] text-[13px] leading-none text-[#B0B8C1]">{relTime(it.at)}</span>
    </Link>
  );
  const pick = (icon: string, label: string, i: number, on: boolean, run: () => void) => (
    <button key={label} type="button" role="menuitem" aria-current={on || undefined} onClick={run} style={popItemDelay(i)} className="pop-menu-item flex w-full items-center gap-3.5 py-[9px] pl-5 pr-7 text-left transition-colors active:bg-[#F2F4F6] lg:hover:bg-[#F9FAFB]">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={`/icons/toss/${icon}.svg`} alt="" className="h-6 w-6 shrink-0" />
      <span className={`text-[17px] leading-[24px] ${on ? 'font-semibold text-[#191F28]' : 'text-[#333D4B]'}`}>{label}</span>
    </button>
  );

  if (!body) return null;
  return createPortal(
    <>
      {/* 딤 — 화면이 비쳐 보일 정도로만 */}
      <div onClick={onClose} aria-hidden="true" className={`fixed inset-0 z-[60] bg-black/25 transition-opacity duration-300 ${open ? 'opacity-100' : 'pointer-events-none opacity-0'}`} />
      <aside
        role="dialog"
        aria-modal="true"
        aria-label="운영 이슈"
        aria-hidden={!open}
        className={`fixed right-0 top-0 z-[61] flex h-full w-[420px] max-w-[92vw] flex-col bg-white shadow-[-12px_0_40px_rgba(15,23,42,0.12)] ease-out ${
          open
            ? 'visible translate-x-0 [transition:transform_300ms_cubic-bezier(0,0,0.2,1),visibility_0s]'
            : 'invisible translate-x-full [transition:transform_300ms_cubic-bezier(0,0,0.2,1),visibility_0s_linear_300ms]'
        }`}
      >
        <div ref={scroller} onScroll={(e) => setScrolled(e.currentTarget.scrollTop > 4)} className="min-h-0 flex-1 overflow-y-auto overscroll-contain">
          {mounted && (
            <div className="min-h-full bg-white pb-10" style={{ letterSpacing: '-0.02em' }}>
              {/* 위 바 — ‹ 닫기 … 새로고침 */}
              <header className="sticky top-0 z-30 bg-white" style={{ paddingTop: 'var(--ft-sat, 0px)' }}>
                <div className="flex h-[52px] items-center justify-between px-2">
                  <button type="button" onClick={onClose} aria-label="운영 이슈 닫기" className="flex h-11 w-11 items-center justify-center rounded-full transition-colors hover:bg-[#F7F8FA] active:bg-[#F2F4F6]">
                    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M15 5l-7 7 7 7" stroke="#191F28" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" /></svg>
                  </button>
                  <button
                    type="button"
                    onClick={() => void load()}
                    disabled={busy}
                    aria-label="이슈 다시 받기"
                    title={at ? `${at.toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' })}에 받았어요 · 15초마다 저절로 받아요` : '다시 받기'}
                    className="flex h-11 w-11 items-center justify-center rounded-full transition-colors hover:bg-[#F7F8FA] active:bg-[#F2F4F6]"
                  >
                    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#191F28" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" className={busy ? 'ad3-iss-spin' : undefined}><path d="M19.5 12a7.5 7.5 0 1 1-2.2-5.3" /><path d="M19.6 4.2v3.6h-3.6" /></svg>
                  </button>
                </div>
                <div aria-hidden="true" className={`pointer-events-none absolute inset-x-0 top-full h-6 bg-gradient-to-b from-white to-white/0 transition-opacity duration-300 ${scrolled ? 'opacity-100' : 'opacity-0'}`} />
              </header>

              {/* 큰 제목 '운영 이슈 ⌄' — 종류 거르기 · 모두 확인 */}
              <div className="relative px-5 pb-3 pt-1">
                <h2 className="ad3-iss-up">
                  <button type="button" onClick={() => setMenu((v) => !v)} aria-expanded={menu} aria-haspopup="menu" className="flex items-center gap-1.5 rounded-[10px] text-[26px] font-bold tracking-[-0.02em] text-[#191F28] active:opacity-70">
                    {current.title}
                    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" aria-hidden="true" className="mt-[3px] transition-transform duration-200" style={{ transform: menu ? 'rotate(180deg)' : 'none' }}><path d="M6 9l6 6 6-6" stroke="#8B95A1" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" /></svg>
                  </button>
                </h2>
                {menu && (
                  <>
                    <div className="fixed inset-0 z-40" onClick={() => setMenu(false)} />
                    <div className="pop-menu absolute left-2 top-full z-50 w-max min-w-[184px] overflow-hidden py-2" style={{ transformOrigin: '32px 0', borderRadius: 24 }} role="menu">
                      {FILTERS.map((f, i) => pick(f.icon, f.label, i, filter === f.k, () => { setFilter(f.k); setMenu(false); }))}
                      <div className="pop-menu-item mx-5 my-1.5 h-px bg-[#F2F4F6]" style={popItemDelay(FILTERS.length)} />
                      {pick('check-circle', '모두 확인', FILTERS.length + 1, false, () => { setMenu(false); markAllSeen(); })}
                    </div>
                  </>
                )}
              </div>

              {!issues.length && failed ? (
                <div className="ad3-iss-up px-5 pt-6">
                  <p className="text-[16px] text-[#4E5968]">이슈를 불러오지 못했어요</p>
                  <button type="button" onClick={() => void load()} disabled={busy} className="mt-3 h-10 rounded-[12px] bg-[#E8F3FF] px-4 text-[15px] font-semibold text-[#2272EB]">다시 받기</button>
                </div>
              ) : !issues.length && busy ? (
                <div className="px-5 pt-2" aria-hidden="true">{[0, 1, 2, 3].map((i) => <div key={i} className="ad3-iss-sk" style={{ animationDelay: `${i * 0.09}s` }} />)}</div>
              ) : !fresh.length && !past.length ? (
                <div className="ad3-iss-up flex flex-col items-center px-5 pt-24 text-center" style={{ animationDelay: '.18s' }}>
                  <span className="flex h-16 w-16 items-center justify-center rounded-[20px] bg-[#F2F4F6]">
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src="/icons/toss/alarm.svg" alt="" className="h-9 w-9" />
                  </span>
                  <p className="mt-4 text-[17px] font-semibold text-[#333D4B]">{filter === 'all' ? '확인할 이슈가 없어요' : `${current.label} 이슈가 없어요`}</p>
                  <p className="mt-1.5 text-[14px] text-[#8B95A1]">결제 · 정산 대기 · 승인 대기가 생기면 여기에서 알려 드릴게요</p>
                </div>
              ) : (
                <>
                  {fresh.length > 0 && <div className="pt-1">{fresh.map((it) => line(it, true))}</div>}
                  {past.length > 0 && (
                    <>
                      <h3 className={`ad3-iss-row px-5 pb-1 text-[17px] font-bold text-[#191F28] ${fresh.length ? 'pt-8' : 'pt-3'}`} style={delay()}>지난 이슈</h3>
                      <div>{past.map((it) => line(it, false))}</div>
                    </>
                  )}
                </>
              )}
            </div>
          )}
        </div>
      </aside>
    </>,
    body,
  );
}
