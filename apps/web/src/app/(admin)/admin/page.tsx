'use client';

import Link from 'next/link';
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react';
import { useAuthStore } from '@/lib/store/auth.store';
import { adminFetch } from './_components/adminFetch';
import { AdminMoneyCalendar, type MoneySummary } from './_components/AdminMoneyCalendar';
import { AdminRevenueTooltip, type RevenueTooltipTarget } from './_components/AdminRevenueTooltip';
import { kstToday } from './_components/adminEvent';
import { FunnelCards, FunnelSkeleton, type FunnelData } from './_components/homeFunnel';
import { Bars, TopRows, TopRowsSkeleton, type Bar, type TopRow } from './_components/ad3/bars';
import { Empty, Help, num, Sk, Stats, Tag, won, type StatItem } from './_components/ad3/bits';
import { Ctl, CtlChecks, CtlRows, CtlSeg } from './_components/ad3/controls';
import { useAdOne } from './_components/ad3/hooks';
import { IcChev } from './_components/ad3/icons';
import { Split } from './_components/ad3/split';

/* ─────────────────────────────────────────────────────────────
 * 어드민 홈 — 숫자 줄 · 날마다 수입 → 할 일 | 최근 14일 → 전환 퍼널 → 사회자 TOP | 새로운 퀵매칭
 *  왼쪽에서 볼 것과 기준을 고르면 오른쪽이 바로 바뀌고, 고른 것은 이 브라우저에 남는다.
 *  수입 = 결제 완료(지출은 뺐다 · 261005 사장). 결제 조회 위 달력과 같은 부품을 쓴다.
 * ──────────────────────────────────────────────────────────── */

type Metric = 'revenue' | 'users' | 'matchRequests' | 'payments';
interface DailyPoint { dateKey: string; date: string; users: number; matchRequests: number; payments: number; revenue: number }
interface TopItem { id: string; name: string; value: number; count?: number }
interface HomeStats {
  newUsersToday?: number; newUsers7d?: number; pendingPros: number; revenue?: { today?: number; last7d?: number; last30d?: number };
  matchRequests?: { open?: number }; payments?: { pending?: number; failed?: number }; settlements?: { pending?: number; pendingAmount?: number };
  dailySeries?: DailyPoint[]; topLists?: { viewedPros?: TopItem[]; revenuePros?: TopItem[] }; degraded?: boolean;
}
type Reply = { name: string; medianSec: number | null; repliedCount: number; totalRooms: number };
interface QuickMatch {
  id: string; createdAt: string; test: boolean; customer: { name: string }; event: { date: string | null; time: string | null; region: string | null; venue: string | null; location: string | null; part: string | null };
  contactMethod: string | null; pros: { sent: number; replied: number }; quotes: number; paid: boolean;
}

const BLOCKS = [{ value: 'cal', label: '날마다 수입' }, { value: 'todo', label: '할 일' }, { value: 'trend', label: '최근 14일' }, { value: 'funnel', label: '전환 퍼널' }, { value: 'top', label: '사회자 순위' }, { value: 'quick', label: '새로운 퀵매칭' }];
const METRICS: { value: Metric; label: string; unit: string }[] = [{ value: 'revenue', label: '매출', unit: '원' }, { value: 'users', label: '가입', unit: '명' }, { value: 'matchRequests', label: '견적 요청', unit: '건' }, { value: 'payments', label: '결제', unit: '건' }];
const RANK = [{ value: 'revenue', label: '매출' }, { value: 'viewed', label: '조회' }, { value: 'reply', label: '응답' }];
const PREF = 'ft-admin-home-v1';
const FIRST = { show: BLOCKS.map((b) => b.value), metric: 'revenue' as Metric, days: 30, top: 'revenue' };
const n0 = (v: unknown) => { const x = Number(v || 0); return Number.isFinite(x) ? x : 0; };
const WEEK = ['일', '월', '화', '수', '목', '금', '토'];

/** 고른 보기를 이 브라우저에 남긴다 */
function usePref() {
  const [pref, setPref] = useState(FIRST);
  useEffect(() => { try { const s = JSON.parse(localStorage.getItem(PREF) || 'null'); if (s && Array.isArray(s.show)) setPref({ ...FIRST, ...s }); } catch { /* 처음 값 그대로 */ } }, []);
  const set = useCallback((p: Partial<typeof FIRST>) => setPref((v) => { const next = { ...v, ...p }; try { localStorage.setItem(PREF, JSON.stringify(next)); } catch { /* 이번에만 */ } return next; }), []);
  return [pref, set] as const;
}

/** 통계 서버가 안 되면 목록으로 대신 센다 — 결제 · 정산 · 승인 대기만(나머지는 모름) */
async function backupStats(): Promise<HomeStats> {
  const list = (path: string) => adminFetch('GET', path, undefined, { cache: false }).catch(() => ({ data: [], total: 0 }));
  const [pending, pays, sets] = await Promise.all([list('/api/v1/admin/pros?status=pending&limit=1'), list('/api/v1/admin/payments?limit=1000'), list('/api/v1/admin/settlements?limit=1000')]);
  const rows: { status: string; amount: number; createdAt: string }[] = pays.data || [];
  const wait: { netAmount: number }[] = (sets.data || []).filter((s: { status: string }) => s.status === 'pending');
  const day = (iso: string) => new Date(new Date(iso).getTime() + 9 * 3600000).toISOString().slice(0, 10);
  const from = (back: number) => new Date(Date.now() + 9 * 3600000 - back * 86400000).toISOString().slice(0, 10);
  const sum = (back: number) => rows.filter((p) => p.status === 'completed' && day(p.createdAt) >= from(back)).reduce((a, p) => a + n0(p.amount), 0);
  const count = (s: string) => rows.filter((p) => p.status === s).length;
  return { pendingPros: n0(pending.total), revenue: { today: sum(0), last7d: sum(6), last30d: sum(29) }, payments: { pending: count('pending'), failed: count('failed') }, settlements: { pending: wait.length, pendingAmount: wait.reduce((a, s) => a + n0(s.netAmount), 0) }, degraded: true };
}

/** 이번 달(색) · 지난달(회색) 누적 수입 선 */
function Spark({ last, cur, up }: { last: number[]; cur: number[]; up: boolean }) {
  const W = 150;
  const H = 66;
  const n = Math.max(last.length, cur.length, 2);
  const max = Math.max(...last, ...cur, 1);
  const at = (v: number, i: number) => `${(4 + (i / (n - 1)) * (W - 8)).toFixed(1)},${(H - 6 - (v / max) * (H - 16)).toFixed(1)}`;
  const color = up ? '#3182F6' : '#E5484D';
  const [ex, ey] = cur.length ? at(cur[cur.length - 1], cur.length - 1).split(',') : ['0', '0'];
  return (
    <svg viewBox={`0 0 ${W} ${H}`} className="ad3-spark" aria-hidden="true">
      {last.length > 1 && <polyline points={last.map(at).join(' ')} fill="none" stroke="#DADAE1" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" />}
      {cur.length > 1 && <polyline className="ln" points={cur.map(at).join(' ')} fill="none" stroke={color} strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" pathLength={1} />}
      {cur.length > 0 && <><circle className="halo" cx={ex} cy={ey} r="12" fill={color} opacity=".18" /><circle cx={ex} cy={ey} r="5" fill={color} /></>}
    </svg>
  );
}

function Money({ data }: { data: MoneySummary }) {
  const run = (m: string) => { let c = 0; return data.daily.filter((d) => d.date.startsWith(m)).map((d) => (c += d.income)); };
  const cur = run(data.thisMonth);
  const last = run(data.lastMonth);
  // 이번 달 오늘까지 − 지난달 같은 날까지
  const same = Math.min(Number(data.today.slice(8, 10)), last.length) - 1;
  const diff = (cur[cur.length - 1] || 0) - (same >= 0 ? last[same] : 0);
  const man = Math.round(Math.abs(diff) / 10000);
  const up = diff >= 0;
  return (
    <section className="ad3-block" aria-label="이번 달 수입">
      <div className="ad3-earn">
        <div>
          <p className="say">{man === 0 ? '지난달과 비슷하게 버는 중' : <>지난달보다 <b className={up ? 'ad3-blue' : 'ad3-red'}>{num(man)}만원</b> {up ? '더' : '덜'} 버는 중</>}</p>
          <Link href="/admin/payments">결제 · 정산 내역 보기<IcChev size={15} /></Link>
        </div>
        <Spark last={last} cur={cur} up={up} />
      </div>
      <AdminMoneyCalendar data={data} />
    </section>
  );
}

/** 최근 14일 막대 — 매출이면 막대를 올렸을 때 그날 결제한 사회자가 풍선으로 */
function Trend({ points, metric }: { points: DailyPoint[]; metric: Metric }) {
  const m = METRICS.find((x) => x.value === metric) || METRICS[0];
  const money = metric === 'revenue';
  const bars: Bar[] = points.map((p, i) => ({ key: p.dateKey, label: i && !p.dateKey.endsWith('-01') ? String(Number(p.dateKey.slice(8))) : `${Number(p.dateKey.slice(5, 7))}.${Number(p.dateKey.slice(8))}`, tip: `${p.date} ${m.label}`, v: n0(p[metric]) }));
  const [hover, setHover] = useState<number | null>(null);
  const [tip, setTip] = useState<RevenueTooltipTarget | null>(null);
  const id = useId();
  const anchor = useRef<HTMLButtonElement | null>(null);
  const skip = useRef(false);
  const timer = useRef<number | null>(null);
  const hold = useCallback(() => { if (timer.current) window.clearTimeout(timer.current); timer.current = null; }, []);
  const close = useCallback((focusBack = false) => {
    hold();
    setTip(null);
    setHover(null);
    if (focusBack && anchor.current && document.activeElement !== anchor.current) { skip.current = true; anchor.current.focus({ preventScroll: true }); }
  }, [hold]);
  const later = useCallback(() => { hold(); timer.current = window.setTimeout(() => close(), 160); }, [hold, close]);
  useEffect(() => hold, [hold]);
  const show = (i: number, el: HTMLButtonElement) => {
    if (skip.current) { skip.current = false; return; }
    hold();
    setHover(i);
    anchor.current = el;
    setTip(money ? { dateKey: bars[i].key, amount: bars[i].v, anchor: el } : null);
  };
  const active = hover ?? bars.length - 1;
  const total = bars.reduce((a, b) => a + b.v, 0);
  return (
    <section className="ad3-block">
      <h2 className="ad3-block-t">최근 14일 {m.label}<span className="n">합계 {num(total)}{m.unit}</span>{bars[active] && <span className="r ad3-c1">{points[active].date} <b className="ad3-blue">{num(bars[active].v)}{m.unit}</b></span>}</h2>
      <Bars
        key={metric}
        bars={bars}
        active={active}
        onActive={show}
        onLeave={later}
        short={(v) => (money && v >= 10000 ? `${num(Math.round(v / 10000))}만` : num(v))}
        btn={(i) => ({
          'aria-haspopup': money ? 'dialog' : undefined,
          'aria-expanded': money ? tip?.dateKey === bars[i].key : undefined,
          onBlur: later,
          onKeyDown: (e) => { if (money && e.key === 'ArrowDown') { e.preventDefault(); show(i, e.currentTarget); requestAnimationFrame(() => document.getElementById(id)?.focus()); } },
        })}
      />
      <AdminRevenueTooltip id={id} from={bars[0]?.key} to={bars[bars.length - 1]?.key} target={tip} onClose={close} onKeepOpen={hold} onScheduleClose={later} />
    </section>
  );
}

const secText = (sec: number | null | undefined) => {
  if (sec == null || !Number.isFinite(sec)) return null;
  if (sec < 60) return `${Math.max(1, Math.round(sec))}초`;
  const m = Math.round(sec / 60);
  return m < 60 ? `${m}분` : m % 60 ? `${Math.floor(m / 60)}시간 ${m % 60}분` : `${m / 60}시간`;
};
const agoText = (iso: string) => {
  const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  if (m < 1) return '방금';
  if (m < 60) return `${m}분 전`;
  if (m < 1440) return `${Math.floor(m / 60)}시간 전`;
  if (m < 10080) return `${Math.floor(m / 1440)}일 전`;
  const d = new Date(iso);
  return `${d.getMonth() + 1}.${d.getDate()}`;
};
/** 행사 한 줄 — '4월 25일(일) 12:10 · 충청권 라포르테 · 1부'(올해가 아니면 '27년 ') */
function eventLine(e: QuickMatch['event']) {
  const m = e.date ? /^(\d{4})-(\d{2})-(\d{2})/.exec(e.date) : null;
  const time = e.time?.slice(0, 5);
  const day = m && `${Number(m[1]) !== new Date().getFullYear() ? `${m[1].slice(2)}년 ` : ''}${Number(m[2])}월 ${Number(m[3])}일(${WEEK[new Date(`${m[0]}T00:00:00Z`).getUTCDay()]})`;
  return [[day, time].filter(Boolean).join(' '), e.location || [e.region, e.venue].filter(Boolean).join(' '), e.part?.replace(/\s*\(.*?\)\s*/g, '').trim()].filter(Boolean).join(' · ') || '행사 정보가 없어요';
}
/** 어디까지 왔나 — 결제 > 견적 > 답장 > 답장 대기 */
function QuickTag({ r }: { r: QuickMatch }) {
  if (r.test) return <Tag sm>테스트</Tag>;
  if (r.paid) return <Tag sm tone="dark">결제 완료</Tag>;
  if (r.quotes > 0) return <Tag sm tone="blue">견적 {num(r.quotes)}건</Tag>;
  if (!r.pros.sent) return <Tag sm>보낸 사회자 없음</Tag>;
  return r.pros.replied > 0 ? <Tag sm tone="green">답장 {r.pros.replied}/{r.pros.sent}</Tag> : <Tag sm tone="orange">답장 대기 0/{r.pros.sent}</Tag>;
}

export default function AdminDashboardPage() {
  const me = useAuthStore((s) => s.user);
  const [pref, setPref] = usePref();
  const on = (k: string) => pref.show.includes(k);
  const get = (path: string) => adminFetch('GET', `/api/v1/admin/${path}`, undefined, { cache: false });
  const stats = useAdOne<HomeStats>('stats', () => get('stats').catch(backupStats));
  const money = useAdOne<MoneySummary | null>('money', async () => { const d = await get('money-summary').catch(() => null); return Array.isArray(d?.daily) && d?.today ? d : null; });
  const visits = useAdOne<{ today: number; todayWeb: number; todayApp: number; yesterday: number }>('visits', () => get('visits'));
  const replies = useAdOne<Map<string, Reply>>('replies', async () => {
    const d = await get('chat-response-stats?limit=60').catch(() => null);
    return new Map((Array.isArray(d?.data) ? d.data : []).map((r: Record<string, unknown>) => [String(r.proProfileId), { name: String(r.proName || '이름 없음'), medianSec: (r.medianSec as number) ?? null, repliedCount: n0(r.repliedCount ?? r.responded), totalRooms: n0(r.totalRooms) }]));
  });
  const funnel = useAdOne<FunnelData>(on('funnel') ? String(pref.days) : null, (d) => get(`funnel?days=${d}`), true);
  const quick = useAdOne<{ today: number; last7d: number; data: QuickMatch[] }>(on('quick') ? 'quick' : null, () => get('quick-matches?limit=20'));

  const s = stats.data;
  const known = (v: unknown) => (s && v != null ? n0(v) : null);
  const income = money.data ? money.data.daily.filter((d) => d.date.startsWith(money.data?.thisMonth || '-')).reduce((a, d) => a + d.income, 0) : null;
  const wait = n0(s?.settlements?.pending);
  const numbers: StatItem[] = [
    { label: '이번 달 수입', value: income, pre: income ? '+' : '', unit: '원', href: '/admin/payments', help: '이번 달에 결제 완료된 금액이에요.', sub: money.data ? `${Number(money.data.thisMonth.slice(5, 7))}월 1일부터` : undefined },
    { label: '오늘 매출', value: known(s?.revenue?.today), unit: '원', href: '/admin/payments', sub: s && `7일 ${won(n0(s.revenue?.last7d))}` },
    { label: '오늘 방문', value: visits.data ? visits.data.today : null, unit: '명', href: '/admin/landing-analytics', sub: visits.data && `웹 ${num(visits.data.todayWeb)} · 앱 ${num(visits.data.todayApp)} · 어제 ${num(visits.data.yesterday)}` },
    { label: '오늘 신규 가입', value: known(s?.newUsersToday), unit: '명', href: '/admin/users', sub: s?.newUsers7d != null && `7일 ${num(s.newUsers7d)}명` },
    { label: '한 달 누적 매출', value: known(s?.revenue?.last30d), unit: '원', href: '/admin/payments', help: '최근 30일 동안 결제 완료된 금액이에요.' },
    { label: '정산 대기', value: known(s?.settlements?.pending), unit: '건', tone: wait ? 'orange' : undefined, href: '/admin/settlements', sub: s && `보낼 금액 ${won(n0(s.settlements?.pendingAmount))}` },
  ];
  const todo = s ? [
    { label: '사회자 승인 대기', sub: '프로필을 보고 승인하거나 반려해요', n: n0(s.pendingPros), unit: '명', href: '/admin/pros?status=pending', hot: true },
    { label: '정산 대기', sub: `보낼 금액 ${won(n0(s.settlements?.pendingAmount))}`, n: wait, unit: '건', href: '/admin/settlements', hot: true },
    { label: '결제 확인', sub: '결제 대기 · 실패', n: n0(s.payments?.pending) + n0(s.payments?.failed), unit: '건', href: '/admin/payments' },
    ...(s.matchRequests ? [{ label: '진행 중인 견적 요청', sub: '사회자 답장을 기다리는 요청', n: n0(s.matchRequests.open), unit: '건', href: '/admin/chat-connections' }] : []),
  ] : null;

  const top = useMemo<TopRow[]>(() => {
    const reply = replies.data;
    const tag = (id: string) => { const r = reply?.get(id); if (!r) return undefined; const t = secText(r.medianSec); return t ? <Tag sm tone={(r.medianSec || 0) <= 300 ? 'green' : 'orange'}>답장 보통 {t}</Tag> : <Tag sm>{r.totalRooms ? '답장 기록 없음' : '요청 없음'}</Tag>; };
    const link = (id: string) => `/admin/pros?open=${id}`;
    if (pref.top === 'reply') {
      return Array.from(reply?.entries() || []).filter(([, r]) => r.medianSec != null && r.repliedCount > 0).sort((a, b) => (a[1].medianSec! - b[1].medianSec!) || (b[1].repliedCount - a[1].repliedCount)).slice(0, 20)
        .map(([id, r], i) => ({ key: id, no: i + 1, title: r.name, right: `보통 ${secText(r.medianSec)}`, rightSub: `답장 ${num(r.repliedCount)}건`, href: link(id) }));
    }
    const viewed = pref.top === 'viewed';
    return ((viewed ? s?.topLists?.viewedPros : s?.topLists?.revenuePros) || []).slice(0, 20).map((x, i) => ({ key: x.id, no: i + 1, title: x.name, tag: tag(x.id), right: viewed ? `${num(x.value)}회` : won(x.value), rightSub: !viewed && x.count ? `${num(x.count)}건` : undefined, href: link(x.id) }));
  }, [pref.top, replies.data, s]);
  const requests = quick.data?.data.map((r): TopRow => ({ key: r.id, title: r.customer.name, tag: <><QuickTag r={r} />{Date.now() - new Date(r.createdAt).getTime() < 86400000 && <Tag sm tone="red">새 요청</Tag>}</>, sub: eventLine(r.event), right: agoText(r.createdAt), rightSub: r.contactMethod, href: `/admin/chat-connections?mr=${r.id}` }));

  const today = kstToday();
  const shown = BLOCKS.filter((b) => on(b.value)).length;
  const metric = METRICS.find((m) => m.value === pref.metric)?.label;
  return (
    <Split
      controlsTitle="보기 바꾸기"
      onReset={() => setPref(FIRST)}
      chips={[
        on('trend') && { key: 'm', label: `14일 ${metric}` },
        on('funnel') && { key: 'd', label: `퍼널 ${pref.days}일` },
        shown < BLOCKS.length && { key: 's', label: `${BLOCKS.length - shown}개 숨김`, onClear: () => setPref({ show: FIRST.show }) },
      ]}
      controls={
        <>
          <Ctl title="홈에 보일 것" help="고른 대로 이 브라우저에 남아요."><CtlChecks label="홈에 보일 것" values={pref.show} options={BLOCKS} onChange={(show) => setPref({ show })} /></Ctl>
          {on('trend') && <Ctl title="최근 14일"><CtlRows label="최근 14일 지표" value={pref.metric} options={METRICS.map(({ value, label }) => ({ value, label }))} onChange={(v) => setPref({ metric: v as Metric })} /></Ctl>}
          {on('funnel') && <Ctl title="전환 퍼널 기간"><CtlSeg label="전환 퍼널 기간" value={String(pref.days)} options={[7, 30, 90].map((d) => ({ value: String(d), label: `${d}일` }))} onChange={(v) => setPref({ days: Number(v) })} /></Ctl>}
          {on('top') && <Ctl title="사회자 순위" help="응답은 최근 7일 동안 견적 요청에 답장한 보통 시간이에요."><CtlSeg label="사회자 순위 기준" value={pref.top} options={RANK} onChange={(v) => setPref({ top: v })} /></Ctl>}
        </>
      }
    >
      <div className="ad3-hello"><p>{Number(today.slice(5, 7))}월 {Number(today.slice(8, 10))}일 {WEEK[new Date(`${today}T00:00:00Z`).getUTCDay()]}요일</p><h1>안녕하세요, {me?.name || '관리자'}님</h1></div>
      {s?.degraded && <p className="ad3-note warn" style={{ marginBottom: 20 }}>통계 서버가 답하지 않아 목록으로 대신 셌어요. 일부 숫자는 비어 있어요</p>}
      <Stats grid items={numbers} />
      {on('cal') && (money.loading ? <Sk h={196} style={{ marginBottom: 30, borderRadius: 18 }} /> : money.data && <Money data={money.data} />)}
      {(on('todo') || on('trend')) && (
        <div className={on('todo') && on('trend') ? 'ad3-cols home' : ''}>
          {on('todo') && (
            <section className="ad3-block">
              <h2 className="ad3-block-t">할 일</h2>
              {!todo ? <TopRowsSkeleton n={4} /> : <div className="ad3-tops todo">{todo.map((t, i) => <Link key={t.label} href={t.href} className="row" style={{ animationDelay: `${i * 0.04}s` }}><span className="body"><span className="t"><b>{t.label}</b></span><span className="s">{t.sub}</span></span><span className={`r ${!t.n ? 'none' : t.hot ? 'hot' : ''}`}>{num(t.n)}{t.unit}</span><IcChev size={16} /></Link>)}</div>}
            </section>
          )}
          {on('trend') && (!s ? <Sk h={270} style={{ borderRadius: 18 }} /> : s.dailySeries?.length ? <Trend points={s.dailySeries} metric={pref.metric} /> : <section className="ad3-block"><h2 className="ad3-block-t">최근 14일</h2><Empty mini title="지금은 날마다 숫자를 볼 수 없어요" /></section>)}
        </div>
      )}
      {on('funnel') && (
        <section className="ad3-block" aria-label="전환 퍼널">
          <h2 className="ad3-block-t">전환 퍼널 <span className="n">최근 {pref.days}일</span><Help label="전환 퍼널">오른쪽 비율은 바로 앞 단계에서 넘어온 비율이에요. 견적 요청부터는 같은 사람들을 따라가요.</Help></h2>
          {funnel.error ? <Empty mini plain title="퍼널을 불러오지 못했어요" action="다시 불러오기" onAction={() => void funnel.reload()} /> : !funnel.data ? <FunnelSkeleton /> : <FunnelCards key={funnel.data.days} data={funnel.data} />}
        </section>
      )}
      {(on('top') || on('quick')) && (
        <div className={on('top') && on('quick') ? 'ad3-cols' : ''}>
          {on('top') && (
            <section className="ad3-block">
              <h2 className="ad3-block-t">{pref.top === 'viewed' ? '많이 본 사회자' : pref.top === 'reply' ? '답장이 빠른 사회자' : '매출이 높은 사회자'}</h2>
              {(pref.top === 'reply' ? !replies.data : !s) ? <TopRowsSkeleton /> : top.length ? <TopRows key={pref.top} rows={top} unit="명" /> : <Empty mini title="아직 순위가 없어요" />}
            </section>
          )}
          {on('quick') && (
            <section className="ad3-block">
              <h2 className="ad3-block-t">새로운 퀵매칭 {quick.data && <span className="n">오늘 {num(quick.data.today)}건 · 7일 {num(quick.data.last7d)}건</span>}</h2>
              {quick.error ? <Empty mini plain title="퀵매칭을 불러오지 못했어요" action="다시 불러오기" onAction={() => void quick.reload()} /> : !requests ? <TopRowsSkeleton /> : requests.length ? <TopRows rows={requests} unit="건" /> : <Empty mini title="아직 퀵매칭 요청이 없어요" />}
            </section>
          )}
        </div>
      )}
    </Split>
  );
}
