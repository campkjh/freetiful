'use client';

/* TM 결제 — 상담으로 들어온 결제 · 환불. 입금을 눈으로 본 뒤 [입금 확인] 하면 예약이 확정된다 */
import Link from 'next/link';
import { useMemo } from 'react';
import { adminConfirm } from '../../_components/adminDialog';
import { exportRowsToXls } from '../../_components/ad3/excel';
import { Cell, ErrorNote, Foot, Hb, Info, num, Sec, Stats, Tag, won } from '../../_components/ad3/bits';
import { Ctl, CtlExcel, CtlRange, CtlRows, CtlSearch, CtlSeg, PRESET, rangeText } from '../../_components/ad3/controls';
import { useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, useCols, type Col } from '../../_components/ad3/table';
import { useTm, type TmPayment } from '../../_components/tm/store';
import { flat, inRange, TTag, useTmRows } from '../../_components/tm/ui';

const STATES = [['all', '전체'], ['완료', '완료'], ['입금대기', '입금 대기'], ['대기', '대기'], ['실패', '실패'], ['환불', '환불']] as const;
const WEEK = '일월화수목금토';
const getId = (p: TmPayment) => p.id;

export default function TmPaymentsPage() {
  const link = useUrlState({ st: 'all', q: '', from: '', to: '', sort: 'new', open: '' });
  const [url, setUrl] = link;
  const { st, q, from, to, sort } = url;
  const range = { from, to };
  const { data, error, act, busy, reload } = useTm({ view: 'payments' });
  const k = flat(q);
  // 상태별 수는 찾기 · 기간을 건 뒤의 수
  const found = useMemo(() => data && data.rows.filter((p) => (!k || flat(p.customer + p.mc + p.event + p.staff).includes(k)) && inRange(p.at, { from, to })), [data, k, from, to]);
  const rows = useMemo(() => found && found.filter((p) => st === 'all' || p.status === st).sort((a, b) => (sort === 'old' ? a.at - b.at : sort === 'amt' ? b.amount - a.amount : b.at - a.at)), [found, st, sort]);
  const list = useTmRows(rows, `${st}|${q}|${from}|${to}|${sort}`);
  const view = useOpenRow(list, getId, link);
  const p = view.row;
  const n = (s: string) => found?.filter((x) => s === 'all' || x.status === s).length;

  const confirm = async (x: TmPayment) => {
    if (!x.confirm || busy) return;
    if (!(await adminConfirm({ title: `${x.customer}님 ${won(x.amount)}, ${x.confirm.label}할까요?`, description: `${x.product} · ${x.method}\n확인하면 예약이 확정되고 고객과 직원에게 알림이 가요.`, confirmText: x.confirm.label }))) return;
    void act({ action: 'payConfirm', room: x.confirm.room, ts: x.confirm.ts }, { ok: `${x.customer}님 결제를 확인했어요` });
  };

  const { cols, control } = useCols<TmPayment>('tm-payments', [
    { key: 'who', head: '고객', w: 'min(150px, 36vw)', sk: 'two', cell: (x) => <Cell bold main={`${x.customer}님`} sub={x.staff} sm={x.event} /> },
    { key: 'mc', head: '사회자', w: 110, p: 4, cell: (x) => (x.mc ? <span className="ad3-c1">{x.mc}</span> : <span className="ad3-c2">미배정</span>) },
    { key: 'ev', head: '행사', p: 2, cell: (x) => <span className="ad3-c1 wrap2" title={x.event}>{x.event || '—'}</span> },
    { key: 'amt', head: '결제 금액', w: 'min(124px, 28vw)', align: 'r', sk: 'two', cell: (x) => <Cell bold main={<span className="ad3-num">{won(x.amount)}</span>} sub={x.method} /> },
    { key: 'at', head: '결제일', w: 104, p: 3, align: 'r', cell: (x) => <span className="ad3-num">{x.when}</span> },
    { key: 'rf', head: '환불', w: 100, p: 5, sk: 'tag', cell: (x) => <Tag sm>{x.refund}</Tag> },
    { key: 'st', head: '상태', w: 'min(156px, 25vw)', sk: 'tag', cell: (x) => <span className="ad3-tm-tags"><TTag t={x.tag} />{x.settle && <TTag t={x.settle} />}{x.confirm && <Hb size="sm" tone="blue" disabled={busy} onClick={() => void confirm(x)}>{x.confirm.label}</Hb>}</span> },
  ] satisfies Col<TmPayment>[]);

  const days = useMemo(() => Array.from({ length: 7 }, (_, i) => { const d = new Date(); d.setDate(d.getDate() - 6 + i); const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; return { key, label: `${WEEK[d.getDay()]} ${d.getDate()}` }; }), []);
  const clear = () => setUrl({ st: 'all', q: '', from: '', to: '', sort: 'new' });
  return (
    <Split
      viewKey={`${st}|${q}|${from}|${to}|${sort}`}
      count={list.rows.length}
      onReset={clear}
      chips={[
        st !== 'all' && { key: 's', label: STATES.find((x) => x[0] === st)?.[1], onClear: () => setUrl({ st: 'all' }) },
        rangeText(range) && { key: 'r', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="고객 · 사회자 · 행사" /></Ctl>
          <Ctl title="상태"><CtlRows label="결제 상태" value={st} options={STATES.map(([value, label]) => ({ value: value as string, label, n: n(value) }))} onChange={(v) => setUrl({ st: v })} /></Ctl>
          <Ctl title="기간">
            <CtlRange value={range} onChange={(r) => setUrl({ from: r.from, to: r.to })} />
          </Ctl>
          <Ctl title="하루만 보기" help="최근 7일이에요. 날짜를 누르면 그날 결제만, 다시 누르면 전체를 봐요.">
            <div className="ad3-picks">{days.map((d) => { const on = from === d.key && to === d.key; return <button key={d.key} type="button" className={on ? 'on' : ''} aria-pressed={on} onClick={() => setUrl(on ? PRESET.all.range() : { from: d.key, to: d.key })}>{d.label}</button>; })}</div>
          </Ctl>
          <Ctl title="순서"><CtlSeg label="순서" value={sort} options={[{ value: 'new', label: '최신순' }, { value: 'old', label: '오래된순' }, { value: 'amt', label: '금액순' }]} onChange={(v) => setUrl({ sort: v })} /></Ctl>
          {control}
          <Ctl title="내려받기" help="지금 거른 결제 그대로 내려받아요.">
            <CtlExcel
              disabled={!list.rows.length}
              run={async () => {
                exportRowsToXls('TM_결제', '결제', list.rows, [
                  { header: '고객', value: (x) => x.customer }, { header: '사회자', value: (x) => x.mc }, { header: 'TM', value: (x) => x.staff }, { header: '행사', value: (x) => x.event }, { header: '상품', value: (x) => x.product },
                  { header: '금액', value: (x) => x.amount }, { header: '수단', value: (x) => x.method }, { header: '결제일', value: (x) => x.when }, { header: '환불', value: (x) => x.refund }, { header: '상태', value: (x) => x.tag.text },
                ]);
                return list.rows.length;
              }}
            />
          </Ctl>
        </>
      }
      detail={p && (
        <Detail
          id={p.id}
          title="결제"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={p.confirm && <Foot><Link href={`/admin/tm/chat?room=${p.confirm.room}`}>상담 보기</Link><button type="button" className="main" disabled={busy} onClick={() => void confirm(p)}>{busy ? '처리하는 중' : `${p.confirm.label}하기`}</button></Foot>}
        >
          <div className="ad3-hero"><div><p className="ad3-hero-s">{p.customer}님 · {p.product}</p><p className="ad3-money">{won(p.amount)}</p></div><TTag t={p.tag} sm={false} /></div>
          <Sec title="결제"><Info rows={[['수단', p.method], ['결제일', p.when], ['환불', p.refund], ['정산', p.settle && <TTag key="s" t={p.settle} />], ['상담한 직원', p.staff]]} /></Sec>
          <Sec title="행사"><Info rows={[['행사', p.event || '—'], ['사회자', p.mc || '미배정']]} /></Sec>
        </Detail>
      )}
    >
      <ErrorNote error={error} what="결제를" onRetry={() => void reload()} />
      <Stats
        loading={!data}
        items={[
          { key: 'm', label: `${data?.month.label || '이번 달'} 결제 완료`, value: data ? data.month.amount : null, unit: '원', sub: data && `${num(data.month.count)}건` },
          { label: '입금 대기', value: data ? data.waiting : null, unit: '건', tone: data?.waiting ? 'orange' : undefined },
          { label: '환불', value: data ? data.refunded : null, unit: '건' },
        ]}
      />
      <div className="ad3-listtop"><p className="n"><b>{num(list.rows.length)}</b>건</p></div>
      <Table list={list} cols={cols} getId={getId} openId={view.id} onOpen={view.open} rowLabel={(x) => `${x.customer} ${x.tag.text}`} empty={q || from || st !== 'all' ? { title: '찾는 결제가 없어요', action: '거르기 풀기', onAction: clear } : { title: '아직 결제가 없어요' }} />
    </Split>
  );
}
