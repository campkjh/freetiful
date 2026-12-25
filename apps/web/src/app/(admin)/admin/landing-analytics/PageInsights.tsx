'use client';

import { useMemo, useState } from 'react';
import { kstToday } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { Bars, type Bar } from '../_components/ad3/bars';
import { Cell, ErrorNote, Foot, Info, num, Sec, Sk, Stats, Tag, type Tone } from '../_components/ad3/bits';
import { Ctl, CtlExcel, CtlRange, CtlRows, CtlSearch, CtlSeg, D90, PRESET, rangeOf, rangePatch, rangeQuery, rangeText } from '../_components/ad3/controls';
import { exportRowsToXls } from '../_components/ad3/excel';
import { useAdList, useAdView, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcImage } from '../_components/ad3/icons';
import { Phone } from '../_components/ad3/phone';
import { Detail, Split } from '../_components/ad3/split';
import { Table, useCols, type Col } from '../_components/ad3/table';
import { displayUrl, PAGE_REGISTRY, pageMeta } from './page-registry';

/* ─────────────────────────────────────────────────────────────
 * 페이지별 인사이트(261007 사장 '페이지별 방문자 수 · 잔류시간, 어떤 페이지인지 한글로 + 아래 URL + 오른쪽 그 페이지 그림,
 *  엑셀 추출, 기간별, 가장 많이 방문하는 곳 = 메인 · 중간 = 서브 · 그 외 = 마이너').
 *  데이터 = page_views(화면 한 번 = 한 줄, 떠날 때 머문 시간) — 261007 부터. API GET /admin/landing-analytics/pages.
 * ──────────────────────────────────────────────────────────── */

interface PageRow { path: string; views: number; visitors: number; sessions: number; entries: number; bounces: number; timed: number; avgMs: number; medianMs: number; mobile: number; app: number; prevVisitors: number | null }
interface Insights {
  since: string | null;
  range: { from: string; to: string; bucket: 'hour' | 'day' };
  totals: { views: number; visitors: number; sessions: number; avgMs: number; bounceRate: number; mobile: number; app: number };
  prev: { views: number; visitors: number; avgMs: number } | null;
  series: { t: string; visitors: number; views: number }[];
  pages: PageRow[];
}
type Tier = 'main' | 'sub' | 'minor' | 'none';
interface Ranked extends PageRow { tier: Tier; share: number; rank: number }

const TIER: Record<Tier, [string, Tone]> = { main: ['메인', 'blue'], sub: ['서브', 'green'], minor: ['마이너', 'gray'], none: ['방문 없음', 'gray'] };
const PRESETS = [PRESET.today, PRESET.d7, PRESET.d30, D90, PRESET.all];
const DEFAULTS = { r: 'd7', from: '', to: '', by: 'visitors', tier: 'all', q: '', open: '' };
const getId = (r: Ranked) => r.path;
const DAY = 86400000;
const md = (d: string) => `${Number(d.slice(5, 7))}월 ${Number(d.slice(8, 10))}일`;
const dot = (d: string) => `${Number(d.slice(5, 7))}.${Number(d.slice(8, 10))}`;
const kst = (iso: string) => new Date(new Date(iso).getTime() + 9 * 3600000).toISOString();
const addDays = (d: string, n: number) => new Date(Date.parse(`${d}T00:00:00Z`) + n * DAY).toISOString().slice(0, 10);
const pct = (n: number) => `${Math.round((n || 0) * 100)}%`;
const dur = (ms: number) => { const s = Math.round((ms || 0) / 1000); const m = Math.floor(s / 60); return !m ? `${s}초` : s % 60 ? `${m}분 ${s % 60}초` : `${m}분`; };

/** 앞 기간과 견줘 — 기록이 시작되기 전이라 견줄 수 없으면 없음 */
function Trend({ cur, prev }: { cur: number; prev: number | null | undefined }) {
  if (prev == null || (!prev && !cur)) return null;
  if (!prev) return <span className="ad3-green">새로 생김</span>;
  const p = Math.round(((cur - prev) / prev) * 100);
  return p ? <span className={p > 0 ? 'ad3-green' : 'ad3-red'}>{p > 0 ? '+' : ''}{p}%</span> : <span>그대로</span>;
}

/** 순위 · 등급 — 방문자 많은 순으로 더해 절반까지 메인, 85% 까지 서브, 나머지 마이너. 방문이 없던 화면은 맨 뒤에 */
function rankPages(pages: PageRow[]): Ranked[] {
  const live = pages.filter((p) => p.views > 0).sort((a, b) => b.visitors - a.visitors || b.views - a.views);
  const total = live.reduce((a, p) => a + p.visitors, 0) || 1;
  let sum = 0;
  const rows: Ranked[] = live.map((p, i) => { const before = sum / total; sum += p.visitors; return { ...p, tier: before < 0.5 ? 'main' : before < 0.85 ? 'sub' : 'minor', share: p.visitors / total, rank: i + 1 }; });
  const seen = new Set(rows.map((r) => r.path));
  return [...rows, ...PAGE_REGISTRY.filter((p) => !seen.has(p.path)).map((p) => ({ path: p.path, views: 0, visitors: 0, sessions: 0, entries: 0, bounces: 0, timed: 0, avgMs: 0, medianMs: 0, mobile: 0, app: 0, prevVisitors: null, tier: 'none' as Tier, share: 0, rank: 0 }))];
}

/** 이틀까지는 시간마다, 92일까지는 날마다, 더 길면 주마다. 기록이 시작되기 전은 그리지 않는다(0 막대가 '방문 없음'으로 읽히지 않게) */
function flowOf(d: Insights, by: 'visitors' | 'views'): Bar[] {
  const at = new Map(d.series.map((s) => [s.t, s[by]]));
  const start = Math.max(Date.parse(d.range.from), d.since ? Date.parse(d.since) : 0);
  const end = Date.parse(d.range.to);
  const last = kst(d.range.to).slice(0, 10);
  const days: string[] = [];
  for (let x = kst(new Date(start).toISOString()).slice(0, 10); x <= last; x = addDays(x, 1)) days.push(x);
  if (d.range.bucket === 'hour') {
    return days.flatMap((x) => Array.from({ length: 24 }, (_, h) => ({ x, h, key: `${x}T${String(h).padStart(2, '0')}` })))
      .filter(({ key }) => { const t = Date.parse(`${key}:00:00+09:00`); return t <= end && t + 3600000 > start; })
      .map(({ x, h, key }) => ({ key, label: `${h}시`, tip: `${md(x)} ${h}시`, v: at.get(key) || 0 }));
  }
  if (days.length <= 92) return days.map((x) => ({ key: x, label: dot(x), tip: md(x), v: at.get(x) || 0 }));
  return Array.from({ length: Math.ceil(days.length / 7) }, (_, i) => days.slice(i * 7, i * 7 + 7)).map((wk) => ({ key: wk[0], label: dot(wk[0]), tip: `${md(wk[0])}부터 7일`, v: wk.reduce((a, x) => a + (at.get(x) || 0), 0) }));
}

function Flow({ data, by }: { data: Insights; by: 'visitors' | 'views' }) {
  const [hover, setHover] = useState<number | null>(null);
  const bars = useMemo(() => flowOf(data, by), [data, by]);
  const lastLive = bars.reduce((a, b, i) => (b.v > 0 ? i : a), bars.length - 1);
  const active = hover ?? lastLive;
  const unit = by === 'visitors' ? '명' : '회';
  return (
    <section className="ad3-block">
      <h2 className="ad3-block-t">{data.range.bucket === 'hour' ? '시간마다' : bars.length > 1 && bars[0].tip.includes('7일') ? '주마다' : '날마다'} {by === 'visitors' ? '방문자' : '페이지뷰'}<span className="r">{bars[active] && <span className="ad3-c1">{bars[active].tip} <b className="ad3-blue">{num(bars[active].v)}{unit}</b></span>}</span></h2>
      <Bars key={`${by}${bars.length}${bars[0]?.key}`} bars={bars} active={active} onActive={(i) => setHover(i)} onLeave={() => setHover(null)} short={(v) => num(v)} />
    </section>
  );
}

const Pic = ({ path }: { path: string }) => {
  const src = pageMeta(path).thumbUrl;
  // eslint-disable-next-line @next/next/no-img-element
  return src ? <img className="ad3-pagepic" src={src} alt="" loading="lazy" decoding="async" width={48} height={68} /> : <span className="ad3-pagepic none"><IcImage size={18} /></span>;
};

export default function PageInsights() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { tier, q } = url;
  const by = url.by === 'views' ? 'views' : 'visitors';
  const range = rangeOf(url, PRESETS);
  const period = rangeText(range, PRESETS) || '전체 기간';
  const list = useAdList<Ranked, Insights>({
    key: `${range.from}|${range.to}`,
    getId,
    limit: 100000,
    load: async () => {
      const d: Insights = await adminFetch('GET', `/api/v1/admin/landing-analytics/pages?${rangeQuery(range)}`, undefined, { cache: false });
      const rows = rankPages(Array.isArray(d?.pages) ? d.pages : []);
      return { rows, total: rows.length, extra: d };
    },
  });
  const d = list.extra;
  const word = q.trim().toLowerCase();
  const shown = useAdView(list, `${tier}|${q}`, (r) => {
    if (word) { const m = pageMeta(r.path); return `${m.name} ${m.desc} ${r.path}`.toLowerCase().includes(word) && (tier === 'all' || r.tier === tier); }
    return tier === 'all' ? r.tier !== 'none' : r.tier === tier;
  });
  const view = useOpenRow(shown, getId, link);
  const r = view.row;
  const count = (t: Tier) => list.rows.filter((x) => x.tier === t).length;
  const live = list.rows.length - count('none');
  const t = d?.totals;
  const max = Math.max(1, ...list.rows.map((x) => x.visitors));

  const excel = async () => {
    const pctCell = (a: number, b: number) => (b ? Math.round((a / b) * 1000) / 10 : '');
    exportRowsToXls(`페이지별 인사이트 ${period}`, '페이지별 인사이트', list.rows, [
      { header: '순위', value: (x) => (x.tier === 'none' ? '' : x.rank) }, { header: '구분', value: (x) => TIER[x.tier][0] }, { header: '화면', value: (x) => pageMeta(x.path).name }, { header: '어떤 화면', value: (x) => pageMeta(x.path).desc },
      { header: '주소', value: (x) => displayUrl(x.path) }, { header: '분류', value: (x) => pageMeta(x.path).group }, { header: '방문자(명)', value: (x) => x.visitors }, { header: '방문자 비중(%)', value: (x) => Math.round(x.share * 1000) / 10 },
      { header: '앞 기간 방문자(명)', value: (x) => x.prevVisitors ?? '' }, { header: '페이지뷰(회)', value: (x) => x.views }, { header: '세션', value: (x) => x.sessions }, { header: '첫 화면으로 들어옴(회)', value: (x) => x.entries },
      { header: '바로 나감(%)', value: (x) => pctCell(x.bounces, x.entries) }, { header: '평균 체류(초)', value: (x) => (x.timed ? Math.round(x.avgMs / 100) / 10 : '') }, { header: '중간 체류(초)', value: (x) => (x.timed ? Math.round(x.medianMs / 100) / 10 : '') },
      { header: '모바일 비율(%)', value: (x) => pctCell(x.mobile, x.views) }, { header: '앱 비율(%)', value: (x) => pctCell(x.app, x.views) }, { header: '기간', value: () => period },
    ]);
    return list.rows.length;
  };

  const { cols, control: colControl } = useCols<Ranked>('page-insights', [
    { key: 'page', head: '화면', sk: 'two', cell: (x) => <div className="ad3-pagecell"><span className={`no ${x.tier === 'main' ? 'top' : ''}`}>{x.rank || '—'}</span><div><p className="t"><b>{pageMeta(x.path).name}</b><Tag sm tone={TIER[x.tier][1]}>{TIER[x.tier][0]}</Tag></p><p className="ad3-c2">{pageMeta(x.path).known ? pageMeta(x.path).desc : '아직 이름을 붙이지 않은 화면이에요'}</p><p className="u">{displayUrl(x.path)}</p><div className="ad3-only"><p className="ad3-c2">{num(x.visitors)}명 · 평균 {x.timed ? dur(x.avgMs) : '—'}</p></div></div></div> },
    { key: 'visitors', head: '방문자', w: 150, p: 2, align: 'r', help: '같은 기기는 기간 안에 여러 번 와도 1명이에요.', cell: (x) => (x.tier === 'none' ? '—' : <><Cell bold main={<span className="ad3-num">{num(x.visitors)}명</span>} sub={<>{pct(x.share)} <Trend cur={x.visitors} prev={x.prevVisitors} /></>} /><span className="ad3-minibar"><i style={{ width: `${(x.visitors / max) * 100}%` }} /></span></>) },
    { key: 'views', head: '페이지뷰', w: 104, p: 4, align: 'r', cell: (x) => (x.visitors ? <Cell main={<span className="ad3-num">{num(x.views)}회</span>} sub={`1명이 ${(x.views / x.visitors).toFixed(1)}회`} /> : '—') },
    { key: 'stay', head: '평균 체류', w: 110, p: 3, align: 'r', help: '화면이 실제로 보이던 시간이에요. 다른 앱이나 탭으로 가면 멈추고, 30분까지만 세요.', cell: (x) => (x.timed ? <Cell main={dur(x.avgMs)} sub={`중간값 ${dur(x.medianMs)}`} /> : '—') },
    { key: 'bounce', head: '바로 나감', w: 110, p: 5, align: 'r', help: '이 화면으로 들어와서 다른 화면을 안 보고 나간 비율이에요.', cell: (x) => (x.entries ? <Cell main={pct(x.bounces / x.entries)} sub={`첫 화면 ${num(x.entries)}회`} /> : '—') },
    { key: 'pic', head: '', name: '화면 그림', w: 68, align: 'r', cell: (x) => <Pic path={x.path} /> },
  ] satisfies Col<Ranked>[]);

  const meta = r && pageMeta(r.path);
  const own = r && !r.path.includes(':id');
  return (
    <Split
      controlsTitle="보기 바꾸기"
      viewKey={`${range.from}|${range.to}`}
      count={shown.total}
      unit="곳"
      onReset={() => setUrl({ r: 'd7', from: '', to: '', by: 'visitors', tier: 'all', q: '' })}
      chips={[
        { key: 'r', label: period, onClear: url.from || url.to || url.r !== 'd7' ? () => setUrl({ r: 'd7', from: '', to: '' }) : undefined },
        tier !== 'all' && { key: 't', label: TIER[tier as Tier]?.[0], onClear: () => setUrl({ tier: 'all' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="기간"><CtlRange value={range} presets={PRESETS} onChange={(v) => setUrl(rangePatch(v, PRESETS))} /></Ctl>
          <Ctl title="막대로 볼 것"><CtlSeg label="막대로 볼 것" value={by} options={[{ value: 'visitors', label: '방문자' }, { value: 'views', label: '페이지뷰' }]} onChange={(v) => setUrl({ by: v })} /></Ctl>
          <Ctl title="찾기"><CtlSearch live value={q} onSearch={(v) => setUrl({ q: v })} placeholder="화면 이름 · 주소" /></Ctl>
          <Ctl title="등급" help="방문자가 많은 순으로 더해 전체의 절반까지는 메인, 85%까지는 서브, 나머지는 마이너예요. 관리자 화면과 로봇은 세지 않아요.">
            <CtlRows label="등급" value={tier} options={[{ value: 'all', label: '방문 있는 화면', n: d ? num(live) : undefined }, ...(['main', 'sub', 'minor', 'none'] as Tier[]).map((x) => ({ value: x, label: TIER[x][0], n: d ? num(count(x)) : undefined }))]} onChange={(v) => setUrl({ tier: v })} />
          </Ctl>
          {colControl}
          <Ctl title="내려받기"><CtlExcel run={excel} disabled={!d} /></Ctl>
        </>
      }
      detail={r && meta && (
        <Detail id={r.path} title="화면" onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} foot={own ? <Foot><a className="main" href={`https://${displayUrl(r.path)}`} target="_blank" rel="noopener noreferrer">이 화면 열기</a></Foot> : undefined}>
          <div className="ad3-hero"><div><p className="ad3-hero-t">{meta.name}</p><p className="ad3-hero-s">{meta.desc}</p></div><Tag tone={TIER[r.tier][1]}>{TIER[r.tier][0]}</Tag></div>
          {r.tier !== 'none' && (
            <Stats items={[
              { label: '방문자', value: r.visitors, unit: '명', sub: <>{pct(r.share)} <Trend cur={r.visitors} prev={r.prevVisitors} /></> },
              { label: '페이지뷰', value: r.views, unit: '회', sub: `1명이 ${(r.views / Math.max(1, r.visitors)).toFixed(1)}회` },
              { label: '바로 나감', value: r.entries ? Math.round((r.bounces / r.entries) * 100) : null, unit: '%', sub: r.entries ? `첫 화면 ${num(r.entries)}회` : undefined },
            ]}
            />
          )}
          <Sec title="자세히">
            <Info rows={[
              ['주소', displayUrl(r.path)], ['순위', r.rank ? `${r.rank}위` : null], ['평균 체류', r.timed ? `${dur(r.avgMs)} (중간값 ${dur(r.medianMs)})` : null],
              ['앱에서 본 비율', r.views ? pct(r.app / r.views) : null], ['모바일 비율', r.views ? pct(r.mobile / r.views) : null], ['앞 기간 방문자', r.prevVisitors == null ? null : `${num(r.prevVisitors)}명`],
            ]}
            />
          </Sec>
          {meta.thumbUrl && (
            <Phone tall={520} topKey={r.path}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img key={meta.thumbUrl} src={meta.thumbUrl} alt={`${meta.name} 화면`} style={{ display: 'block', width: '100%' }} />
            </Phone>
          )}
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="방문 기록을" onRetry={list.reload} />
      <Stats
        grid
        items={[
          { key: 'v', label: `${period} 방문자`, value: t ? t.visitors : null, unit: '명', sub: t && (d?.prev ? <>앞 기간보다 <Trend cur={t.visitors} prev={d.prev.visitors} /></> : d?.since ? `${md(kst(d.since).slice(0, 10))}부터 기록` : undefined), help: '같은 기기는 기간 안에 여러 번 와도 1명이에요.' },
          { key: 'p', label: '페이지뷰', value: t ? t.views : null, unit: '회', sub: t?.visitors ? `1명이 ${(t.views / t.visitors).toFixed(1)}페이지` : undefined },
          { key: 's', label: '평균 체류시간', value: t ? Math.round(t.avgMs / 1000) : null, unit: '초', tone: 'blue', sub: t && t.avgMs > 0 ? <>{t.avgMs >= 60000 ? `${dur(t.avgMs)}${d?.prev?.avgMs ? ' · ' : ''}` : ''}{d?.prev?.avgMs ? <>앞 기간보다 <Trend cur={t.avgMs} prev={d.prev.avgMs} /></> : null}</> : undefined, help: '화면이 실제로 보이던 시간이에요.' },
          { key: 'b', label: '바로 나감', value: t?.sessions ? Math.round(t.bounceRate * 100) : null, unit: '%', help: '첫 화면만 보고 나간 비율이에요.' },
          { key: 'a', label: '앱에서 본 비율', value: t?.views ? Math.round((t.app / t.views) * 100) : null, unit: '%', help: '아이폰 · 안드로이드 앱으로 본 비율이에요.' },
          { key: 'm', label: '모바일 비율', value: t?.views ? Math.round((t.mobile / t.views) * 100) : null, unit: '%', sub: t?.views ? `PC ${100 - Math.round((t.mobile / t.views) * 100)}%` : undefined },
        ]}
      />
      {d ? <Flow data={d} by={by} /> : !list.error && <Sk h={250} style={{ marginBottom: 30, borderRadius: 18 }} />}
      <div className="ad3-listtop"><p className="n"><b>{num(shown.total)}</b>곳</p></div>
      <Table
        list={shown}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${pageMeta(x.path).name} 방문자 ${num(x.visitors)}명`}
        empty={q || tier !== 'all' ? { title: '여기에 맞는 화면이 없어요', action: '모두 보기', onAction: () => setUrl({ q: '', tier: 'all' }) } : { title: '이 기간에는 방문이 없어요', desc: kstToday() === range.from ? '오늘 첫 방문을 기다리고 있어요' : undefined }}
      />
    </Split>
  );
}
