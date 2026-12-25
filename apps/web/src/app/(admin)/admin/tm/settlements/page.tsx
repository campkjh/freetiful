'use client';

/* TM 정산 — 사회자별(예식이 있는 달로 묶음) | 계약별 */
import { useMemo } from 'react';
import { exportRowsToXls } from '../../_components/ad3/excel';
import { Cell, ErrorNote, Info, num, Sec, Stats, Tag, toastUndo, won } from '../../_components/ad3/bits';
import { Ctl, CtlExcel, CtlRange, CtlRows, CtlSearch, CtlSeg, rangeText } from '../../_components/ad3/controls';
import { useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, useCols, type Col } from '../../_components/ad3/table';
import { useTm, type TmMcMonth, type TmSettlement } from '../../_components/tm/store';
import { flat, inRange, TTag, useTmRows } from '../../_components/tm/ui';

const pct = (v: number) => `${Math.round(v * 100)}%`;
const Done = ({ done, sm = true }: { done: boolean; sm?: boolean }) => <Tag sm={sm} tone={done ? 'green' : 'orange'}>{done ? '정산 완료' : '정산 대기'}</Tag>;
const NONE = { rows: [], loading: true, stale: false };

export default function TmSettlementsPage() {
  const link = useUrlState({ t: '', q: '', m: '', st: 'wait', from: '', to: '', sort: 'new', open: '' });
  const [url, setUrl] = link;
  const { t, q, st, from, to, sort } = url;
  const deal = t === 'deal';
  const range = { from, to };
  const { data, error, act, busy, reload } = useTm({ view: 'settlements' });
  const k = flat(q);

  const months = data?.months || [];
  const month = months.find((x) => x.key === url.m) || months[0];
  const people = useMemo(() => (data ? (month?.people || []).filter((g) => !k || flat(g.mc).includes(k)) : null), [data, month, k]);
  const byMc = useTmRows(people, `${month?.key}|${q}`);
  const mcView = useOpenRow(deal ? NONE : byMc, (g: TmMcMonth) => g.mc, link);
  const g = mcView.row;

  const found = useMemo(() => data && data.rows.filter((x) => (!k || flat(x.customer + x.mc + x.event).includes(k)) && inRange(x.at, { from, to })), [data, k, from, to]);
  const rows = useMemo(() => found && found.filter((x) => st === 'all' || x.done === (st === 'done')).sort((a, b) => (sort === 'old' ? a.at - b.at : sort === 'amt' ? b.gross - a.gross : b.at - a.at)), [found, st, sort]);
  const byDeal = useTmRows(rows, `${st}|${q}|${from}|${to}|${sort}`);
  const dealView = useOpenRow(deal ? byDeal : NONE, (x: TmSettlement) => x.id, link);
  const x = dealView.row;
  const n = (s: string) => found?.filter((r) => s === 'all' || r.done === (s === 'done')).length;

  const setFee = async (value: number) => {
    const was = data?.fee;
    if (busy || was == null) return;
    if (await act({ action: 'config', key: 'feeRate', value })) toastUndo(`수수료율을 ${pct(value)}로 바꿨어요`, async () => { await act({ action: 'config', key: 'feeRate', value: was }); });
  };

  const { cols, control } = useCols<TmSettlement>('tm-settlements', [
    { key: 'who', head: '고객', w: 120, sk: 'two', cell: (r) => <Cell bold main={`${r.customer}님`} sm={r.event} /> },
    { key: 'mc', head: '사회자', w: 110, p: 3, cell: (r) => (r.mc ? <span className="ad3-c1">{r.mc}</span> : <span className="ad3-c2">미배정</span>) },
    { key: 'ev', head: '행사', p: 2, cell: (r) => <span className="ad3-c1 wrap2" title={r.event}>{r.event || '—'}</span> },
    { key: 'at', head: '결제일', w: 104, p: 4, align: 'r', cell: (r) => <span className="ad3-num">{r.when || '—'}</span> },
    { key: 'gross', head: '결제 금액', w: 110, p: 4, align: 'r', cell: (r) => <span className="ad3-num">{won(r.gross)}</span> },
    { key: 'net', head: '정산액', w: 124, align: 'r', sk: 'two', cell: (r) => <Cell bold main={<span className="ad3-num">{won(r.net)}</span>} sub={`수수료 ${won(r.fee)}`} /> },
    { key: 'st', head: '상태', w: 96, sk: 'tag', cell: (r) => <Done done={r.done} /> },
  ] satisfies Col<TmSettlement>[]);
  const mcCols: Col<TmMcMonth>[] = [
    { key: 'mc', head: '사회자', cell: (r) => <span className="ad3-c1 b">{r.mc}</span> },
    { key: 'n', head: '건수', w: 70, p: 2, align: 'r', cell: (r) => <span className="ad3-num">{num(r.count)}건</span> },
    { key: 'gross', head: '결제 금액', w: 120, p: 3, align: 'r', cell: (r) => <span className="ad3-num">{won(r.gross)}</span> },
    { key: 'fee', head: '수수료', w: 110, p: 4, align: 'r', cell: (r) => <span className="ad3-num">{won(r.fee)}</span> },
    { key: 'net', head: '정산액', w: 124, align: 'r', cell: (r) => <span className="ad3-c1 b ad3-num">{won(r.net)}</span> },
    { key: 'st', head: '상태', w: 96, sk: 'tag', cell: (r) => <TTag t={r.state} /> },
  ];
  const sum = byMc.rows.reduce((a, r) => a + r.net, 0);
  const clear = () => setUrl(deal ? { q: '', st: 'wait', from: '', to: '', sort: 'new' } : { q: '', m: '' });
  const total = deal ? byDeal.rows.length : byMc.rows.length;
  return (
    <Split
      viewKey={deal ? `${st}|${q}|${from}|${to}|${sort}` : `${month?.key}|${q}`}
      count={total}
      unit={deal ? '건' : '명'}
      onReset={clear}
      detailWidth={480}
      chips={[
        !deal && month && { key: 'm', label: `${month.label} 예식` },
        deal && { key: 's', label: st === 'all' ? '전체' : st === 'done' ? '정산 완료' : '정산 대기', onClear: st === 'wait' ? undefined : () => setUrl({ st: 'wait' }) },
        deal && rangeText(range) && { key: 'r', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder={deal ? '고객 · 사회자 · 행사' : '사회자 이름'} /></Ctl>
          {!deal && months.length > 0 && <Ctl title="예식이 있는 달" help="월 1회, 예식이 끝난 달 기준으로 모아서 보내요."><CtlRows label="예식이 있는 달" value={month?.key || ''} options={months.map((m) => ({ value: m.key, label: m.label, n: `${m.people.length}명` }))} onChange={(m) => setUrl({ m })} /></Ctl>}
          {deal && <Ctl title="상태"><CtlRows label="정산 상태" value={st} options={[{ value: 'wait', label: '정산 대기', n: n('wait') }, { value: 'done', label: '정산 완료', n: n('done') }, { value: 'all', label: '전체', n: n('all') }]} onChange={(v) => setUrl({ st: v })} /></Ctl>}
          {deal && <Ctl title="결제일"><CtlRange value={range} onChange={(r) => setUrl({ from: r.from, to: r.to })} /></Ctl>}
          {deal && <Ctl title="순서"><CtlSeg label="순서" value={sort} options={[{ value: 'new', label: '최신순' }, { value: 'old', label: '오래된순' }, { value: 'amt', label: '금액순' }]} onChange={(v) => setUrl({ sort: v })} /></Ctl>}
          {data && <Ctl title="수수료율" help="프리티풀이 가져가는 비율이에요. 바꾸면 모든 정산액이 바로 다시 계산돼요."><CtlSeg label="수수료율" value={String(data.fee)} options={data.fees.map((f) => ({ value: String(f), label: pct(f) }))} onChange={(v) => void setFee(Number(v))} /></Ctl>}
          {deal && control}
          {deal && (
            <Ctl title="내려받기" help="지금 거른 정산 그대로 내려받아요.">
              <CtlExcel
                disabled={!byDeal.rows.length}
                run={async () => {
                  exportRowsToXls('TM_정산', '정산', byDeal.rows, [
                    { header: '사회자', value: (r) => r.mc }, { header: '고객', value: (r) => r.customer }, { header: '행사', value: (r) => r.event }, { header: '결제일', value: (r) => r.when },
                    { header: '결제금액', value: (r) => r.gross }, { header: '정산액', value: (r) => r.net }, { header: '상태', value: (r) => (r.done ? '정산 완료' : '정산 대기') },
                  ]);
                  return byDeal.rows.length;
                }}
              />
            </Ctl>
          )}
        </>
      }
      detail={g ? (
        <Detail id={`${month?.key}|${g.mc}`} title={`${month?.label} 정산`} onClose={mcView.close} onPrev={mcView.onPrev} onNext={mcView.onNext}>
          <div className="ad3-hero"><div><p className="ad3-hero-s">{g.mc} 사회자</p><p className="ad3-money">{won(g.net)}</p></div><TTag t={g.state} sm={false} /></div>
          <p className="ad3-note">월 1회 정산이라 건별로 보내지 않아요. 이 달 정산액 {won(g.net)}을 한 번에 보내요.</p>
          <Sec title="계산"><Info rows={[['건수', `${num(g.count)}건`], ['결제 금액', won(g.gross)], [`수수료 ${pct(data?.fee || 0)}`, won(g.fee)], ['정산액', won(g.net)]]} /></Sec>
          <Sec title={`${month?.label} 예식 정산 내역`} n={g.rows.length}>
            <div className="ad3-tm-lines">{g.rows.map((r) => <div key={r.id}><span><b>{r.customer}님 · {won(r.net)}</b><small>{r.event || '—'}</small><small>결제 {r.when || '—'} · {won(r.gross)}</small></span><Done done={r.done} /></div>)}</div>
          </Sec>
        </Detail>
      ) : x ? (
        <Detail id={x.id} title="정산" onClose={dealView.close} onPrev={dealView.onPrev} onNext={dealView.onNext}>
          <div className="ad3-hero"><div><p className="ad3-hero-s">{x.mc ? `${x.mc} 사회자` : '사회자 미배정'}</p><p className="ad3-money">{won(x.net)}</p></div><Done done={x.done} sm={false} /></div>
          <Sec title="계산"><Info rows={[['결제 금액', won(x.gross)], [`수수료 ${pct(data?.fee || 0)}`, won(x.fee)], ['정산액', won(x.net)], ['결제일', x.when || '—']]} /></Sec>
          <Sec title="행사"><Info rows={[['고객', `${x.customer}님`], ['행사', x.event || '—']]} /></Sec>
        </Detail>
      ) : null}
    >
      <ErrorNote error={error} what="정산을" onRetry={() => void reload()} />
      <Stats
        loading={!data}
        items={[
          { label: '정산 대기', value: data ? data.waiting.count : null, unit: '건', tone: data?.waiting.count ? 'orange' : undefined, sub: data && `보낼 금액 ${won(data.waiting.amount)}` },
          { label: '정산 완료', value: data ? data.done.count : null, unit: '건', sub: data && `보낸 금액 ${won(data.done.amount)}` },
          { label: '수수료율', value: data ? Math.round(data.fee * 100) : null, unit: '%', help: '프리티풀이 가져가는 비율이에요.' },
        ]}
      />
      {deal ? (
        <>
          <div className="ad3-listtop"><p className="n"><b>{num(byDeal.rows.length)}</b>건</p></div>
          <Table list={byDeal} cols={cols} getId={(r) => r.id} openId={dealView.id} onOpen={dealView.open} rowLabel={(r) => `${r.customer} ${won(r.net)}`} empty={q || from ? { title: '찾는 정산이 없어요', action: '거르기 풀기', onAction: clear } : { title: st === 'done' ? '아직 끝난 정산이 없어요' : '기다리는 정산이 없어요' }} />
        </>
      ) : (
        <>
          <div className="ad3-listtop"><p>{month ? <><b>{month.label} 예식</b> · <b>{num(byMc.rows.length)}</b>명 · 보낼 금액 <b>{won(sum)}</b></> : null}</p></div>
          <Table list={byMc} cols={mcCols} getId={(r) => r.mc} openId={mcView.id} onOpen={mcView.open} rowLabel={(r) => `${r.mc} ${won(r.net)}`} empty={q ? { title: '찾는 사회자가 없어요', action: '찾는 말 지우기', onAction: clear } : { title: '아직 정산할 내역이 없어요' }} />
        </>
      )}
    </Split>
  );
}
