'use client';

import { useMemo, useState } from 'react';
import toast from 'react-hot-toast';
import { formatKstDateTime, kstToday } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { TopRows, TopRowsSkeleton, type TopRow } from '../_components/ad3/bars';
import { Empty, ErrorNote, failText, Field, Hb, Help, Input, num, Stats, Tag, won, type Tone } from '../_components/ad3/bits';
import { Ctl, CtlBox, CtlMonth, CtlRange, CtlRows, D90, monthText, PRESET, rangeOf, rangePatch, rangeQuery, rangeText, thisMonth } from '../_components/ad3/controls';
import { useLeaveGuard, useSaveKey } from '../_components/ad3/head';
import { useAdOne, useUrlState } from '../_components/ad3/hooks';
import { Split } from '../_components/ad3/split';

/* ─────────────────────────────────────────────────────────────
 * 퀵매칭 · 웨딩MC · 비즈MC 유입 — 숫자 줄 → 달력 → 유입 경로 → 광고 효율 → 유입 상세, 오른쪽에 방문 기록(261006 사장)
 *  · 왼쪽에서 하루 광고비를 고치면 1건당 · 방문당 비용이 바로 다시 계산되고, 저장하면 남는다.
 *  · 달력의 날짜를 누르면 숫자 · 유입 경로 · 방문 기록이 그날 기준으로 바뀐다.
 *  · 비교는 늘 지난달 '같은 기간'(이번 달 며칠치를 지난달 한 달과 견주면 늘 크게 줄어 보였다).
 * ──────────────────────────────────────────────────────────── */

export const PAGES = {
  'quick-match': { label: '퀵매칭', conv: '견적 요청', asked: '의뢰 완료' },
  'wedding-mc': { label: '웨딩MC', conv: '견적 신청', asked: '의뢰 완료' },
  'corporate-mc': { label: '비즈MC', conv: '견적 신청', asked: '문의 접수' },
} as const;
export type LandingKey = keyof typeof PAGES;

interface Bucket { key: string; visits: number; conversions: number; rate: number }
interface PageStat { page: string; visits: number; conversions: number; rate: number; bySource: Bucket[]; byMedium: Bucket[]; byCampaign: Bucket[] }
interface Analytics { pages: PageStat[]; totalVisits: number; totalConversions: number; daily: { date: string; visits: number; conversions: number }[] }
interface VisitRow {
  id: string; source: string | null; medium: string | null; campaign: string | null; referrerHost: string | null; referrer: string | null; converted: boolean; createdAt: string;
  visitor?: { id: string | null; name: string | null; imageUrl: string | null; kind: 'member' | 'contact' | 'anonymous' }; requested?: boolean; connected?: boolean | null; paid?: boolean | null;
}

const PRESETS = [PRESET.d7, PRESET.d30, D90, PRESET.all];
const DEFAULTS = { m: '', r: 'd30', from: '', to: '', dim: 'source' };
const DIMS = [{ value: 'source', label: '들어온 곳' }, { value: 'medium', label: '매체' }, { value: 'campaign', label: '캠페인' }];
const WEEK = ['일', '월', '화', '수', '목', '금', '토'];
const API = '/api/v1/admin/landing-analytics';
const pct = (n: number) => `${(n * 100).toFixed(1)}%`;
const md = (d: string) => `${Number(d.slice(5, 7))}월 ${Number(d.slice(8, 10))}일`;
const addDays = (d: string, n: number) => new Date(Date.parse(`${d}T00:00:00Z`) + n * 86400000).toISOString().slice(0, 10);
const kstYmd = (iso: string) => new Date(new Date(iso).getTime() + 9 * 3600000).toISOString().slice(0, 10);
const get = (path: string, sp: URLSearchParams) => adminFetch('GET', `${path}?${sp}`, undefined, { cache: false });

/** 그달 1일 · 말일, 그리고 앞뒤 달 칸을 채운 달력 */
function monthOf(m: string) {
  const [y, mo] = m.split('-').map(Number);
  const first = `${m}-01`;
  const last = new Date(Date.UTC(y, mo, 0)).toISOString().slice(0, 10);
  const start = addDays(first, -new Date(Date.UTC(y, mo - 1, 1)).getUTCDay());
  const n = Math.ceil((Date.parse(`${last}T00:00:00Z`) - Date.parse(`${start}T00:00:00Z`)) / 86400000 / 7 + 1 / 7) * 7;
  return { no: mo, first, last, cells: Array.from({ length: n }, (_, i) => addDays(start, i)) };
}

/* ── 들어온 곳 이름 · 아이콘(public/admin-icons/src-*.svg) ── */
const SRC: Array<[RegExp, string, string]> = [
  [/^(instagram|insta|ig)$|instagram/, 'src-instagram', '인스타그램'], [/^(facebook|fb)$|facebook/, 'src-facebook', '페이스북'], [/^threads$|threads/, 'src-threads', '스레드'],
  [/naver/, 'src-naver', '네이버'], [/google/, 'src-google', '구글'], [/kakao/, 'src-kakao', '카카오'], [/tiktok/, 'src-tiktok', '틱톡'], [/meta/, 'src-meta', '메타'],
];
const EXACT: Record<string, string> = { instagram: '인스타그램', facebook: '페이스북', meta: '메타', threads: '스레드', naver: '네이버', youtube: '유튜브', tiktok: '틱톡', kakao: '카카오', google: '구글', daum: '다음', '직접/기타': '바로 들어옴', '(없음)': '표시 없음' };
const srcName = (k: string) => EXACT[k.toLowerCase()] || k;
function SrcIcon({ k, size = 28 }: { k: string; size?: number }) {
  const file = SRC.find(([re]) => re.test(k.toLowerCase().trim()))?.[1];
  // eslint-disable-next-line @next/next/no-img-element
  return file ? <img className="ad3-src" src={`/admin-icons/${file}.svg`} alt="" width={size} height={size} /> : <span className="ad3-src none" style={{ width: size, height: size }} aria-hidden="true">{srcName(k).slice(0, 1)}</span>;
}

/** 광고 채널 — 들어온 곳을 광고비 단위로 묶는다(메타 = 인스타 · 페북 · 스레드 한 계정) */
const CHANNELS = [
  { key: 'meta', label: '메타', sources: ['meta', 'instagram', 'insta', 'ig', 'facebook', 'fb', 'threads'] }, { key: 'naver', label: '네이버', sources: ['naver'] },
  { key: 'google', label: '구글', sources: ['google'] }, { key: 'kakao', label: '카카오', sources: ['kakao'] }, { key: 'tiktok', label: '틱톡', sources: ['tiktok'] },
];

const rowsOf = (list: Bucket[], conv: string, icon: boolean): TopRow[] => {
  const live = list.filter((r) => r.visits > 0 || r.conversions > 0);
  const total = live.reduce((a, r) => a + r.visits, 0);
  const max = Math.max(1, ...live.map((r) => r.visits));
  return live.map((r, i) => ({
    key: r.key, no: i + 1, icon: icon ? <SrcIcon k={r.key} /> : undefined, title: srcName(r.key), tag: <span className="ad3-c2">{total ? pct(r.visits / total) : ''}</span>,
    bar: r.visits / max, right: `${num(r.visits)}회`, rightSub: <span className={r.conversions ? 'ad3-green' : ''}>{conv} {num(r.conversions)}</span>,
  }));
};

/** 오른쪽 방문 기록 — 날마다 묶어 최근 순. 누가 · 어디서 · 언제 · 그 뒤 어디까지 갔는지 */
function VisitLog({ visits, asked, conv }: { visits: VisitRow[] | null; asked: string; conv: string }) {
  const today = kstToday();
  const days = useMemo(() => {
    const m = new Map<string, VisitRow[]>();
    for (const v of visits || []) { const d = kstYmd(v.createdAt); m.set(d, [...(m.get(d) || []), v]); }
    return Array.from(m.entries());
  }, [visits]);
  if (!visits) return <TopRowsSkeleton n={7} />;
  if (!visits.length) return <Empty mini title="이 기간에는 방문이 없어요" />;
  return (
    <>
      {days.map(([d, rows]) => {
        const got = rows.filter((r) => r.converted).length;
        return (
          <div key={d} className="ad3-visitday">
            <p className="d">{d === today ? '오늘' : d === addDays(today, -1) ? '어제' : md(d)}<span>{num(rows.length)}건{got ? ` · ${conv} ${got}` : ''}</span></p>
            {rows.map((v) => {
              const k = v.source || v.referrerHost || '';
              const from = [k ? srcName(k) : '바로 들어옴', v.medium, v.campaign].filter(Boolean).join(' · ');
              const step: Array<[boolean | null | undefined, string, string, Tone]> = [[v.requested ?? v.converted, asked, `${asked.slice(0, 2)} 전`, 'blue'], [v.connected, '사회자 연결', '연결 전', 'green'], [v.paid, '결제 완료', '결제 전', 'dark']];
              return (
                <div key={v.id} className="ad3-visit">
                  <SrcIcon k={k || '바로'} />
                  <div>
                    <p className="t"><b>{v.visitor?.name || '모르는 방문자'}</b>{v.visitor?.kind === 'contact' && <Tag sm>문의한 사람</Tag>}<time title={formatKstDateTime(v.createdAt)}>{formatKstDateTime(v.createdAt).slice(-5)}</time></p>
                    <p className="s" title={v.referrer || from}>{from}</p>
                    <p className="g">{step.map(([on, yes, no, tone]) => <Tag key={yes} sm tone={on ? tone : 'gray'} title={on == null ? '이 방문과 이어진 의뢰 · 결제 기록을 찾지 못했어요' : undefined}>{on ? yes : on === false ? no : `${no.slice(0, 2)} 모름`}</Tag>)}</p>
                  </div>
                </div>
              );
            })}
          </div>
        );
      })}
    </>
  );
}

export function Landing({ page }: { page: LandingKey }) {
  const { conv, asked } = PAGES[page];
  const [url, setUrl] = useUrlState(DEFAULTS);
  const m = url.m || thisMonth();
  const cur = useMemo(() => monthOf(m), [m]);
  const range = rangeOf(url, PRESETS);
  const today = kstToday();
  const picked = range.from && range.from === range.to && (url.from || url.to) ? range.from : '';
  const q = (from: string, to: string) => { const sp = rangeQuery({ from, to }); sp.set('page', page); return sp; };

  /* 오늘 · 어제 */
  const now = useAdOne<{ today: Analytics; yesterday: Analytics }>(today, async () => {
    const [a, b] = await Promise.all([get(API, q(today, today)), get(API, q(addDays(today, -1), addDays(today, -1)))]);
    return { today: a, yesterday: b };
  });
  /* 고른 달 — 달력 칸(앞뒤 달 포함) · 1일~말일 · 지난달 같은 기간 · 하루 광고비 */
  const mon = useAdOne<{ m: string; days: Map<string, { visits: number; conversions: number }>; exact: Analytics; prev: Analytics; spend: Record<string, number> }>(m, async (key) => {
    const c = monthOf(key);
    const before = monthOf(addDays(c.first, -1).slice(0, 7));
    const span = key === thisMonth() ? Number(today.slice(8, 10)) : 31;
    const beforeEnd = `${before.first.slice(0, 8)}${String(Math.min(span, Number(before.last.slice(8, 10)))).padStart(2, '0')}`;
    const [grid, exact, prev, spend] = await Promise.all([
      get(API, q(c.cells[0], c.cells[c.cells.length - 1])), get(API, q(c.first, c.last)), get(API, q(before.first, beforeEnd)),
      adminFetch('GET', `${API}/ad-spend?month=${key}`, undefined, { cache: false }).catch(() => null),
    ]);
    const map: Record<string, number> = {};
    for (const it of spend?.items ?? []) map[it.channel] = Number(it.amount) || 0;
    return { m: key, days: new Map((grid?.daily ?? []).map((d: { date: string }) => [d.date, d])), exact, prev, spend: map };
  }, true);
  /* 고른 기간 — 유입 상세 · 방문 기록 */
  const span = useAdOne<{ stat: Analytics; visits: VisitRow[] }>(`${range.from}|${range.to}`, async () => {
    const sp = q(range.from, range.to);
    const recent = new URLSearchParams(sp);
    recent.set('limit', '150');
    const [stat, log] = await Promise.all([get(API, sp), get(`${API}/recent`, recent)]);
    return { stat, visits: Array.isArray(log?.data) ? log.data : [] };
  });

  /* 하루 광고비 — 쓰는 대로 오른쪽이 다시 계산된다. 저장 전에는 이 화면에서만 */
  const [draft, setDraft] = useState<{ m: string; v: Record<string, string> } | null>(null);
  const [saving, setSaving] = useState(false);
  const saved = mon.data?.m === m ? mon.data.spend : {};
  const mine = draft?.m === m ? draft.v : {};
  const dailyOf = (key: string) => (mine[key] !== undefined ? Number(mine[key] || 0) : saved[key] || 0);
  const changed = CHANNELS.filter((c) => dailyOf(c.key) !== (saved[c.key] || 0));
  const dirty = changed.length > 0;
  useLeaveGuard(dirty);
  const save = async () => {
    if (!dirty || saving || !mon.data) return;
    setSaving(true);
    try {
      await Promise.all(changed.map((c) => adminFetch('POST', `${API}/ad-spend`, { month: m, channel: c.key, amount: dailyOf(c.key) }, { cache: false })));
      mon.put({ ...mon.data, spend: { ...saved, ...Object.fromEntries(changed.map((c) => [c.key, dailyOf(c.key)])) } });
      setDraft(null);
      toast.success(`${cur.no}월 하루 광고비를 저장했어요`);
    } catch (e) { toast.error(failText(e, '저장하지 못했어요. 잠시 뒤 다시 눌러 주세요')); } finally { setSaving(false); }
  };
  useSaveKey(() => void save(), dirty);

  // 광고비는 '하루에 쓰는 돈'이라 달 누적은 날수를 곱한다. 이번 달은 오늘까지만(아직 안 온 날은 안 쓴 돈)
  const end = cur.last > today ? today : cur.last;
  const spendDays = end < cur.first ? 0 : Math.round((Date.parse(end) - Date.parse(cur.first)) / 86400000) + 1;
  const exact = mon.data?.exact;
  const bySrc = new Map((exact?.pages ?? []).flatMap((p) => p.bySource).map((b) => [b.key.toLowerCase().trim(), b]));
  const ads = CHANNELS.map((c) => {
    const hit = c.sources.map((s) => bySrc.get(s)).filter((x): x is Bucket => !!x);
    const visits = hit.reduce((a, b) => a + b.visits, 0);
    const conversions = hit.reduce((a, b) => a + b.conversions, 0);
    const spend = dailyOf(c.key) * spendDays;
    return { ...c, daily: dailyOf(c.key), visits, conversions, spend };
  });
  const sum = (k: 'daily' | 'visits' | 'conversions' | 'spend') => ads.reduce((a, r) => a + r[k], 0);
  const ad = { daily: sum('daily'), visits: sum('visits'), conversions: sum('conversions'), spend: sum('spend') };

  const pickDay = (d: string) => setUrl(picked === d ? { from: '', to: '' } : { from: d, to: d });
  const day = picked ? span.data?.stat : now.data?.today;
  const dayName = picked ? md(picked) : '오늘';
  const cvr = (a?: Analytics) => (a && a.totalVisits > 0 ? pct(a.totalConversions / a.totalVisits) : '—');
  const prev = mon.data?.prev;
  const say = (() => {
    if (!exact || !prev) return null;
    const a = exact.totalVisits || 0;
    const b = prev.totalVisits || 0;
    if (!a && !b) return <>아직 방문이 없어요</>;
    if (!b) return <>지난달 같은 기간에는 방문이 없었어요</>;
    const p = Math.round((Math.abs(a - b) / b) * 100);
    if (p < 5) return <>지난달 같은 기간과 비슷해요</>;
    return <>지난달 같은 기간보다 방문이 <b className={a > b ? 'up' : 'down'}>{p}%</b> {a > b ? '늘었어요' : '줄었어요'}</>;
  })();
  const stat = span.data?.stat.pages?.[0];
  const dimRows = (url.dim === 'medium' ? stat?.byMedium : url.dim === 'campaign' ? stat?.byCampaign : stat?.bySource) || [];
  const period = rangeText(range, PRESETS) || '전체 기간';
  const [firstErr, retry] = now.error ? [now.error, now.reload] : mon.error ? [mon.error, mon.reload] : [span.error, span.reload];

  return (
    <Split
      controlsTitle="보기 바꾸기"
      viewKey={page}
      onReset={() => setUrl(DEFAULTS)}
      chips={[
        { key: 'm', label: `${cur.no}월`, onClear: url.m ? () => setUrl({ m: '' }) : undefined },
        { key: 'r', label: period, onClear: url.from || url.to || url.r !== 'd30' ? () => setUrl({ r: 'd30', from: '', to: '' }) : undefined },
        url.dim !== 'source' && { key: 'd', label: DIMS.find((d) => d.value === url.dim)?.label, onClear: () => setUrl({ dim: 'source' }) },
      ]}
      controls={
        <>
          <Ctl title="달" help="달력 · 이번 달 숫자 · 광고 효율이 이 달 기준이에요."><CtlMonth value={m} onChange={(v) => setUrl({ m: v >= thisMonth() ? '' : v })} /></Ctl>
          <Ctl title={`${cur.no}월 하루 광고비`} help="채널마다 하루에 쓰는 돈이에요. 고치면 오른쪽 비용이 바로 다시 계산되고, 저장해야 남아요. 메타는 인스타그램 · 페이스북 · 스레드를 합친 값이에요.">
            <CtlBox>
              {CHANNELS.map((c) => (
                <Field key={c.key} label={c.label}>
                  <Input inputMode="numeric" unit="원" placeholder="0" value={mine[c.key] !== undefined ? (mine[c.key] ? num(Number(mine[c.key])) : '') : saved[c.key] ? num(saved[c.key]) : ''} onChange={(e) => setDraft({ m, v: { ...mine, [c.key]: e.target.value.replace(/\D/g, '').slice(0, 9) } })} />
                </Field>
              ))}
            </CtlBox>
            {dirty && <div className="ad3-acts ad3-morph" style={{ marginTop: 10 }}><Hb tone="blue" busy={saving} title="저장하기 ⌘S" onClick={() => void save()}>{saving ? '저장하는 중' : '저장하기'}</Hb><Hb disabled={saving} onClick={() => setDraft(null)}>되돌리기</Hb></div>}
          </Ctl>
          <Ctl title="기간" help="유입 상세와 방문 기록이 이 기간을 따라요."><CtlRange value={range} presets={PRESETS} onChange={(v) => setUrl(rangePatch(v, PRESETS))} /></Ctl>
          <Ctl title="나눠 보기" help="유입 상세를 무엇으로 나눌지 골라요."><CtlRows label="나눠 보기" value={url.dim} options={DIMS} onChange={(v) => setUrl({ dim: v })} /></Ctl>
        </>
      }
    >
      <ErrorNote error={firstErr} what="유입 기록을" onRetry={retry} />
      <Stats
        grid
        items={[
          { key: 'dv', label: `${dayName} 방문`, value: day ? day.totalVisits || 0 : null, unit: '회', help: '같은 기기가 한 번 들어오면 1회예요.', sub: picked ? <button type="button" className="ad3-link" onClick={() => setUrl({ from: '', to: '' })}>오늘로 돌아가기</button> : now.data && `어제 ${num(now.data.yesterday.totalVisits)}회` },
          { key: 'dc', label: `${dayName} ${conv}`, value: day ? day.totalConversions || 0 : null, unit: '건', tone: 'green', sub: `전환율 ${cvr(day)}`, help: '신청서를 끝까지 보낸 건이에요.' },
          { key: 'mv', label: `${cur.no}월 방문`, value: exact ? exact.totalVisits || 0 : null, unit: '회', sub: prev && `지난달 같은 기간 ${num(prev.totalVisits)}회` },
          { key: 'mc', label: `${cur.no}월 ${conv}`, value: exact ? exact.totalConversions || 0 : null, unit: '건', tone: 'green', sub: `전환율 ${cvr(exact)}` },
          { key: 'ms', label: `${cur.no}월 광고비`, value: mon.data ? ad.spend : null, unit: '원', sub: ad.daily ? `하루 ${won(ad.daily)} × ${spendDays}일` : '하루 광고비를 넣어 주세요' },
          { key: 'cpa', label: `${conv} 1건당`, value: mon.data && ad.conversions && ad.spend ? Math.round(ad.spend / ad.conversions) : null, unit: '원', tone: 'blue', sub: ad.visits && ad.spend ? `방문 1회당 ${won(ad.spend / ad.visits)}` : undefined, help: '광고 채널로 들어온 신청 1건에 든 광고비예요.' },
        ]}
      />
      <div className="ad3-la">
        <div>
          <section className="ad3-block" aria-label={`${monthText(m)} 달력`}>
            <h2 className="ad3-block-t"><span key={`${m}${exact ? 1 : 0}`} className="ad3-say">{say || monthText(m)}</span></h2>
            <div className="ad3-cal-row head">{WEEK.map((w) => <span key={w} className="ad3-cal-d"><span className="wd">{w}</span></span>)}</div>
            <div className="ad3-cal-row mon lines" key={m}>
              {cur.cells.map((d, i) => {
                const off = d < cur.first || d > cur.last || d > today;
                const v = off ? undefined : mon.data?.days.get(d);
                const tip = off ? undefined : [`${md(d)} 방문 ${num(v?.visits || 0)}회`, `${conv} ${num(v?.conversions || 0)}건`, ad.daily > 0 && v?.visits && `방문 1회당 ${won(ad.daily / v.visits)}`, ad.daily > 0 && v?.conversions && `${conv} 1건당 ${won(ad.daily / v.conversions)}`].filter(Boolean).join(' · ');
                return (
                  <button key={d} type="button" className={`ad3-cal-d ${d === today ? 'today' : ''} ${off ? 'future' : ''} ${picked === d ? 'pick' : ''}`} style={{ ['--i' as string]: i }} disabled={off} aria-pressed={picked === d} aria-label={tip || md(d)} title={tip} onClick={() => pickDay(d)}>
                    <span className="no">{Number(d.slice(8, 10))}</span><span className="won">{v?.visits ? num(v.visits) : ''}</span><span className="ok">{v?.conversions ? `+${num(v.conversions)}` : ''}</span>
                  </button>
                );
              })}
            </div>
            <p className="ad3-legend"><span className="v">방문</span><span className="c">{conv}</span></p>
          </section>

          <div className="ad3-cols">
            <section className="ad3-block">
              <h2 className="ad3-block-t">{dayName} 유입 경로</h2>
              {!day ? <TopRowsSkeleton n={4} /> : (day.pages?.[0]?.bySource || []).length ? <TopRows key={dayName} rows={rowsOf(day.pages[0].bySource, conv, true)} unit="곳" /> : <Empty mini title={`${dayName} 방문이 아직 없어요`} />}
            </section>
            <section className="ad3-block">
              <h2 className="ad3-block-t">{cur.no}월 유입 경로</h2>
              {!exact ? <TopRowsSkeleton n={4} /> : (exact.pages?.[0]?.bySource || []).length ? <TopRows key={m} rows={rowsOf(exact.pages[0].bySource, conv, true)} unit="곳" /> : <Empty mini title={`${cur.no}월에는 방문이 없어요`} />}
            </section>
          </div>

          <section className="ad3-block">
            <h2 className="ad3-block-t">{cur.no}월 광고 효율 <Help label="광고 효율">{`하루 광고비 × ${spendDays}일로 계산해요. 이번 달은 오늘까지만 세요.`}</Help></h2>
            <div className="ad3-ads" role="table" aria-label="채널별 광고 효율">
              <div role="row" className="h"><span role="columnheader">채널</span><span role="columnheader">방문</span><span role="columnheader">{conv}</span><span role="columnheader">1건당</span><span role="columnheader">방문 1회당</span></div>
              {[...ads, { key: 'all', label: '합계', sources: [], ...ad }].map((r) => (
                <div key={r.key} role="row" className={r.key === 'all' ? 'all' : ''}>
                  <span role="cell" className="ch">{r.key !== 'all' && <SrcIcon k={r.key} size={24} />}<span><b>{r.label}</b><small>{r.daily ? `하루 ${won(r.daily)}` : '광고비 없음'}</small></span></span>
                  <span role="cell">{num(r.visits)}</span>
                  <span role="cell"><b className={r.conversions ? 'ad3-green' : ''}>{num(r.conversions)}</b><small>{r.visits ? pct(r.conversions / r.visits) : '—'}</small></span>
                  <span role="cell">{r.conversions && r.spend ? won(r.spend / r.conversions) : '—'}</span>
                  <span role="cell">{r.visits && r.spend ? won(r.spend / r.visits) : '—'}</span>
                </div>
              ))}
            </div>
          </section>

          <section className="ad3-block">
            <h2 className="ad3-block-t">유입 상세 <span className="n">{period} · 방문 {num(stat?.visits)}회 · {conv} {num(stat?.conversions)}건 · 전환율 {pct(stat?.rate || 0)}</span></h2>
            {!span.data ? <TopRowsSkeleton n={5} /> : dimRows.some((r) => r.visits || r.conversions) ? <TopRows key={`${url.dim}${period}`} first={8} rows={rowsOf(dimRows, conv, url.dim === 'source')} unit="곳" /> : <Empty mini title="이 기간에는 기록이 없어요" />}
          </section>
        </div>

        <aside className="ad3-log" aria-label="방문 기록">
          <h2 className="ad3-block-t">방문 기록 <span className="n">{span.data ? `${period} · 최근 ${num(span.data.visits.length)}건` : ''}</span><Help label="방문 기록">들어온 곳은 광고 주소의 표시로 알고, 없으면 바로 앞에 보던 사이트로 짐작해요. 의뢰 · 연결 · 결제는 이 방문에서 보낸 의뢰를 따라가요. 예전 기록은 누구인지 모를 수 있어요.</Help></h2>
          <div key={`${range.from}|${range.to}`} className="in"><VisitLog visits={span.data?.visits || null} asked={asked} conv={conv} /></div>
        </aside>
      </div>
    </Split>
  );
}
