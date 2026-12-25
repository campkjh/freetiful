'use client';

/* TM 고객 — 가입 없이 신청서를 낸 고객(연락처 기준) | 등록 사회자 */
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useMemo } from 'react';
import { exportRowsToXls } from '../../_components/ad3/excel';
import { Cell, DetailSkeleton, Empty, ErrorNote, Foot, num, Sec, Tel, Who, won } from '../../_components/ad3/bits';
import { Ctl, CtlExcel, CtlRange, CtlSearch, rangeText } from '../../_components/ad3/controls';
import { useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { IcStar } from '../../_components/ad3/icons';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, useCols, type Col } from '../../_components/ad3/table';
import { useTm, type TmCustomer, type TmCustomerRow, type TmMcCard } from '../../_components/tm/store';
import { day, flat, inRange, TmLog, TTag, useTmRows, when } from '../../_components/tm/ui';

function CustomerBody({ c }: { c: TmCustomer }) {
  return (
    <>
      <div className="ad3-hero"><div><p className="ad3-hero-t">{c.name}</p><p className="ad3-hero-s"><Tel phone={c.phone} /> · 가입 없이 신청서로 등록된 고객</p></div></div>
      <div className="ad3-tm-kv">
        <div><small>신청</small><b>{num(c.count)}건</b></div>
        <div><small>계약</small><b>{num(c.paid)}건</b></div>
        <div><small>결제 완료</small><b>{won(c.paidAmount)}</b></div>
        <div><small>첫 신청일</small><b>{day(c.firstAt)}</b></div>
      </div>
      <Sec title="신청 내역" n={c.rooms.length}>
        <div className="ad3-tm-lines">
          {c.rooms.map((r) => (
            <Link key={r.room} href={`/admin/tm/chat?room=${r.room}`}>
              <span><b>{r.when}</b><small>{[r.place, r.mc && `사회자 ${r.mc}`].filter(Boolean).join(' · ')}</small><small>{day(r.at)} 신청 · {r.lastBy ? `마지막 답장 ${r.lastBy}` : '답장 전'}</small></span>
              <TTag t={r.status} />
            </Link>
          ))}
        </div>
      </Sec>
      <Sec title="결제 내역" n={c.pays.length || undefined}>
        {c.pays.length ? <div className="ad3-tm-lines">{c.pays.map((p, i) => <div key={i}><span><b>{p.product} · {p.amount}</b><small>{p.method} · {p.when}</small></span><TTag t={p.status} /></div>)}</div> : <Empty mini title="결제 내역이 없어요" />}
      </Sec>
      <Sec title="받은 알림톡" help="최근 6건이에요.">
        {c.alims.length ? <div className="ad3-tm-lines">{c.alims.map((a, i) => <div key={i}><span><b>{a.kind}</b><small>{when(a.at)}</small></span><TTag t={a.result} /></div>)}</div> : <Empty mini title="받은 알림톡이 없어요" />}
      </Sec>
      <Sec title="최근 상담" n={[c.chat.ev, c.chat.region].filter(Boolean).join(' · ')}><TmLog msgs={c.chat.msgs} /></Sec>
    </>
  );
}

export default function TmCustomersPage() {
  const router = useRouter();
  const link = useUrlState({ t: '', q: '', from: '', to: '', open: '' });
  const [url, setUrl] = link;
  const { t, q, from, to } = url;
  const mc = t === 'mc';
  const range = { from, to };
  const { data, error, reload } = useTm({ view: 'customers', ...(url.open && !mc ? { open: url.open } : {}) });
  const k = flat(q);
  const people = useMemo(() => data && data.customers.filter((c) => (!k || flat(c.name + c.phone).includes(k)) && inRange(c.firstAt, { from, to })), [data, k, from, to]);
  const mcs = useMemo(() => data && data.mcs.filter((m) => !k || flat(m.name + m.area).includes(k)), [data, k]);
  const list = useTmRows(people, `${q}|${from}|${to}`);
  const mcList = useTmRows(mcs, q);
  const view = useOpenRow(mc ? { rows: [], loading: true, stale: false } : list, (c: TmCustomerRow) => c.phone, link);
  const d = data?.detail && data.detail.phone === view.id ? data.detail : null;

  const { cols, control } = useCols<TmCustomerRow>('tm-customers', [
    { key: 'who', head: '고객', sk: 'who', cell: (c) => <Who name={c.name} sub={<Tel phone={c.phone} />} /> },
    { key: 'n', head: '신청', w: 110, p: 3, cell: (c) => <Cell main={`${num(c.count)}건`} sub={c.paid ? `계약 ${num(c.paid)}건` : undefined} /> },
    { key: 'last', head: '최근 신청', p: 2, sk: 'two', cell: (c) => <Cell main={c.last.ev || '—'} sub={c.last.region} /> },
    { key: 'by', head: '마지막 답장', w: 140, p: 4, cell: (c) => <span className="ad3-c1">{c.last.lastBy || '—'}</span> },
    { key: 'st', head: '상태', w: 96, sk: 'tag', cell: (c) => <TTag t={c.last.status} /> },
    { key: 'at', head: '첫 신청일', w: 110, p: 3, align: 'r', cell: (c) => <span className="ad3-num">{day(c.firstAt)}</span> },
  ] satisfies Col<TmCustomerRow>[]);
  const mcCols: Col<TmMcCard>[] = [
    { key: 'who', head: '사회자', sk: 'who', cell: (m) => <Who src={m.photo} name={m.name} sub={m.area} /> },
    { key: 'y', head: '경력', w: 80, p: 3, align: 'r', cell: (m) => <span className="ad3-num">{m.years}년</span> },
    { key: 'r', head: '평점', w: 90, align: 'r', cell: (m) => <span className="ad3-star ad3-c1"><IcStar size={13} />{m.rate}</span> },
    { key: 'v', head: '후기', w: 80, p: 3, align: 'r', cell: (m) => <span className="ad3-num">{num(m.reviews)}건</span> },
    { key: 't', head: '분야', p: 2, cell: (m) => <span className="ad3-c1" title={m.tags.join(' · ')}>{m.tags.join(' · ')}</span> },
  ];
  const clear = () => setUrl({ q: '', from: '', to: '' });
  const total = mc ? mcList.rows.length : list.rows.length;
  return (
    <Split
      viewKey={`${t}|${q}|${from}|${to}`}
      count={total}
      unit="명"
      onReset={clear}
      detailWidth={480}
      chips={[
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        !mc && rangeText(range) && { key: 'r', label: `첫 신청일 ${rangeText(range)}`, onClear: () => setUrl({ from: '', to: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder={mc ? '사회자 이름 · 활동 지역' : '이름 · 연락처'} /></Ctl>
          {!mc && <Ctl title="첫 신청일"><CtlRange value={range} onChange={(r) => setUrl({ from: r.from, to: r.to })} /></Ctl>}
          {!mc && control}
          {!mc && (
            <Ctl title="내려받기" help="지금 거른 고객 그대로 내려받아요.">
              <CtlExcel
                disabled={!list.rows.length}
                run={async () => {
                  exportRowsToXls('TM_고객', '고객', list.rows, [
                    { header: '이름', value: (c) => c.name }, { header: '연락처', value: (c) => c.phone }, { header: '신청', value: (c) => c.count }, { header: '계약', value: (c) => c.paid },
                    { header: '최근 예식일', value: (c) => c.last.ev }, { header: '최근 지역', value: (c) => c.last.region }, { header: '마지막 답장', value: (c) => c.last.lastBy }, { header: '첫 신청일', value: (c) => day(c.firstAt) },
                  ]);
                  return list.rows.length;
                }}
              />
            </Ctl>
          )}
        </>
      }
      detail={!mc && view.row && (
        <Detail
          id={view.id}
          title="고객"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={<Foot><Link className="main" href={`/admin/tm/chat?room=${view.row.last.room}`}>채팅 열어서 응대하기</Link></Foot>}
        >
          {d ? <CustomerBody c={d} /> : <DetailSkeleton />}
        </Detail>
      )}
    >
      <ErrorNote error={error} what="고객을" onRetry={() => void reload()} />
      <div className="ad3-listtop"><p className="n"><b>{num(total)}</b>명</p></div>
      {mc
        ? <Table list={mcList} cols={mcCols} getId={(m) => m.id} onOpen={(m) => router.push(`/admin/tm/mcs?t=people&open=${encodeURIComponent(m.id)}`)} rowLabel={(m) => m.name} empty={{ title: '찾는 사회자가 없어요', action: '찾는 말 지우기', onAction: clear }} />
        : <Table list={list} cols={cols} getId={(c) => c.phone} openId={view.id} onOpen={view.open} rowLabel={(c) => c.name} empty={q || from || to ? { title: '찾는 고객이 없어요', action: '거르기 풀기', onAction: clear } : { title: '아직 신청한 고객이 없어요' }} />}
    </Split>
  );
}
