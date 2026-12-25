'use client';

/* TM 홈 — 운영 현황 | 페이지별 유입(원본 #home). 숫자는 TM 서비스 자료를 서버가 계산해 준다 */
import Link from 'next/link';
import { useMemo, useState } from 'react';
import { Cell, ErrorNote, Help, num, Sk, Stats, Tag, won } from '../_components/ad3/bits';
import { Bars, TopRows, TopRowsSkeleton } from '../_components/ad3/bars';
import { Ctl, CtlRows } from '../_components/ad3/controls';
import { useUrlState } from '../_components/ad3/hooks';
import { IcChev } from '../_components/ad3/icons';
import { Split } from '../_components/ad3/split';
import { Table, type Col } from '../_components/ad3/table';
import { useTm, type TmHome } from '../_components/tm/store';
import { TmNow, useTmRows } from '../_components/tm/ui';

type Page = TmHome['traffic']['pages'][number];
const KINDS = ['메인', '서브', '마이너'] as const;
const BASE_NOTE = 'TM 서비스가 정해 둔 기준값에 실제로 들어온 수를 더한 숫자예요.';

function Now({ d }: { d: TmHome | null }) {
  const todo = d && [
    { label: '응대 대기 신청', sub: '아직 아무도 답장하지 않은 신청', n: d.todo.waiting, href: '/admin/tm/chat', hot: true },
    { label: '답변 대기', sub: '답장을 보냈지만 고객이 아직 확인하지 않았어요', n: d.todo.noAnswer, href: '/admin/tm/alimtalk' },
    { label: '사회자 배정 대기', sub: '결제를 마치고 사회자를 기다리는 고객', n: d.todo.toAssign, href: '/admin/tm/mcs', hot: true },
    { label: '결제 대기 · 실패', sub: '입금을 확인하거나 다시 안내해요', n: d.todo.payWaiting, href: '/admin/tm/payments' },
  ];
  const f = d?.funnel;
  const steps = f && [{ k: '랜딩 방문', v: f.landing }, { k: '신청', v: f.applied }, { k: 'TM 응대', v: f.answered }, { k: '계약', v: f.contracted }];
  const top = steps ? Math.max(1, ...steps.map((s) => s.v)) : 1;
  return (
    <>
      <Stats
        loading={!d}
        items={[
          { label: '오늘 신청', value: d ? d.today : null, unit: '건', sub: d && `전체 ${num(d.total)}건`, href: '/admin/tm/chat' },
          { label: 'TM 응대 대기', value: d ? d.waiting : null, unit: '건', tone: d?.waiting ? 'orange' : undefined, sub: '빨리 응대해야 해요', href: '/admin/tm/chat' },
          { label: '상품 매출', value: d ? d.sales : null, unit: '원', help: '결제를 마친 상품 금액이에요(사회자 DB 상품은 빼요).', href: '/admin/tm/payments' },
          { label: '정산 대기', value: d ? d.settle.amount : null, unit: '원', sub: d && `${num(d.settle.count)}건 · 사회자에게 보낼 금액`, href: '/admin/tm/settlements' },
        ]}
      />
      <div className="ad3-cols">
        <section className="ad3-block">
          <h2 className="ad3-block-t">할 일</h2>
          {!todo ? <TopRowsSkeleton n={4} /> : (
            <div className="ad3-tops todo">
              {todo.map((t, i) => (
                <Link key={t.label} href={t.href} className="row" style={{ animationDelay: `${i * 0.04}s` }}>
                  <span className="body"><span className="t"><b>{t.label}</b></span><span className="s">{t.sub}</span></span>
                  <span className={`r ${!t.n ? 'none' : t.hot ? 'hot' : ''}`}>{num(t.n)}건</span>
                  <IcChev size={16} />
                </Link>
              ))}
            </div>
          )}
        </section>
        <section className="ad3-block">
          <h2 className="ad3-block-t">전환 퍼널 <span className="n">누적</span><Help label="전환 퍼널">{`광고 방문에서 계약까지예요. 오른쪽 비율은 바로 앞 단계에서 넘어온 비율이에요. 랜딩 방문은 ${BASE_NOTE}`}</Help></h2>
          {!steps ? <TopRowsSkeleton n={4} /> : <TopRows first={4} unit="개" rows={steps.map((s, i) => ({ key: s.k, title: s.k, bar: s.v / top, right: num(s.v), rightSub: i ? `${steps[i - 1].v ? ((s.v / steps[i - 1].v) * 100).toFixed(1) : 0}%` : undefined }))} />}
        </section>
      </div>
    </>
  );
}

function Traffic({ d, kind }: { d: TmHome['traffic'] | null; kind: string }) {
  const [at, setAt] = useState<number | null>(null);
  const bars = d?.days || [];
  const pages = useMemo(() => d && d.pages.filter((p) => kind === 'all' || p.kind === kind), [d, kind]);
  const list = useTmRows(pages, kind);
  const cols: Col<Page>[] = [
    { key: 'page', head: '페이지', cell: (p) => <Cell bold main={p.page} sm={`신청 ${num(p.applies)}건`} /> },
    { key: 'kind', head: '구분', w: 90, p: 3, sk: 'tag', cell: (p) => <Tag sm>{p.kind}</Tag> },
    { key: 'visits', head: '방문', w: 100, align: 'r', cell: (p) => <span className="ad3-num">{num(p.visits)}회</span> },
    { key: 'applies', head: '신청', w: 90, p: 2, align: 'r', cell: (p) => <span className="ad3-num">{num(p.applies)}건</span> },
    { key: 'rate', head: '전환율', w: 96, align: 'r', sk: 'tag', cell: (p) => <Tag sm tone={p.rate >= 10 ? 'green' : 'gray'}>{p.rate.toFixed(1)}%</Tag> },
  ];
  return (
    <>
      <Stats
        loading={!d}
        items={[
          { label: '누적 방문', value: d ? d.visits : null, unit: '회', help: `어느 화면에서 사람이 오고 신청으로 이어지는지 봐요. ${BASE_NOTE}` },
          { label: '신청', value: d ? d.applied : null, unit: '건' },
          { label: '랜딩 신청 전환', value: d ? d.landingRate : null, unit: '%', decimals: 1 },
          { label: '모바일 비율', value: d ? d.mobileRate : null, unit: '%', help: 'TM 서비스가 정해 둔 기준값이에요. 실제로 재는 값은 아직 없어요.' },
        ]}
      />
      <section className="ad3-block">
        <h2 className="ad3-block-t">최근 7일 흐름 <span className="n">날짜별 방문</span><Help label="최근 7일 흐름">오늘 막대만 실제 방문이 더해져요. 앞날들은 TM 서비스가 정해 둔 기준값이에요.</Help></h2>
        {!d ? <Sk h={230} style={{ borderRadius: 18 }} /> : <Bars bars={bars.map((b) => ({ key: b.label, label: b.label, tip: b.label, v: b.count }))} active={at ?? bars.length - 1} onActive={(i) => setAt(i)} onLeave={() => setAt(null)} short={(v) => num(v)} />}
      </section>
      <Table list={list} cols={cols} getId={(p) => p.page} skeleton={4} empty={{ title: '이 구분의 페이지가 없어요' }} />
    </>
  );
}

export default function TmHomePage() {
  const [url, setUrl] = useUrlState({ t: '', kind: 'all' });
  const { data, error, reload } = useTm({ view: 'home' });
  const traffic = url.t === 'traffic';
  const n = (k: string) => data?.traffic.pages.filter((p) => k === 'all' || p.kind === k).length;
  return (
    <Split
      viewKey={url.t}
      onReset={() => setUrl({ kind: 'all' })}
      chips={traffic ? [{ key: 'k', label: url.kind === 'all' ? '전체 구분' : url.kind, onClear: url.kind === 'all' ? undefined : () => setUrl({ kind: 'all' }) }] : undefined}
      controls={traffic ? <Ctl title="구분"><CtlRows label="페이지 구분" value={url.kind} options={[{ value: 'all', label: '전체', n: n('all') }, ...KINDS.map((k) => ({ value: k as string, label: k, n: n(k) }))]} onChange={(kind) => setUrl({ kind })} /></Ctl> : undefined}
    >
      <ErrorNote error={error} what="TM 현황을" onRetry={() => void reload()} />
      {!traffic && <TmNow />}
      {traffic ? <Traffic d={data?.traffic || null} kind={url.kind} /> : <Now d={data} />}
    </Split>
  );
}
