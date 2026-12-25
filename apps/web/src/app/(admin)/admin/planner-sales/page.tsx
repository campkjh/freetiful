'use client';

/* 플래너 판매(261214 조앤힐컨설팅부터) — 제휴 웨딩플래너가 판 프리티풀 전문사회자.
 *  흐름(사장 261215): 플래너가 플래너 화면(/planner)에서 견적서를 쓰고 [공유하기]로 결제 링크를 고객에게 → 고객이 토스로 결제
 *  · 판매 현황 : 달마다 플래너별 견적서 · 결제 · 판매 금액 · 환불 · 업체 수수료. 줄을 누르면 그 플래너 견적서로
 *  · 견적서    : 줄을 누르면 오른쪽에서 결제 링크 복사 · 토스 밖 결제 확인 · 환불 · 사회자 배정 · 메모
 *  · API: /api/v1/admin/planner-sales/*(apps/api/src/sales). 돈 계산 규칙 = sales.rules.ts 한 곳. */
import { useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import toast from 'react-hot-toast';
import { formatKstDateTime, formatYmd, kstYmd } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { adminConfirm } from '../_components/adminDialog';
import { Area, Cell, copyText, ErrorNote, failText, Field, Foot, Hb, Info, Input, Modal, num, PopMenu, Sec, Select, Sk, Stats, Switch, Tag, Tel, toastUndo, won, type Tone } from '../_components/ad3/bits';
import { Ctl, CtlMonth, CtlRows, CtlSearch, CtlSeg, CtlSwitch, CtlWide, monthText, thisMonth } from '../_components/ad3/controls';
import { useSaveKey } from '../_components/ad3/head';
import { useAdList, useAdOne, useDebounced, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcMore } from '../_components/ad3/icons';
import { Detail, Split } from '../_components/ad3/split';
import { Table, useCols, type Col } from '../_components/ad3/table';

type Tally = { sent: number; paidCount: number; sales: number; refunds: number; net: number; commission: number; freetiful: number };
type Planner = { id: string; name: string; phone: string | null; isActive: boolean; tally: Tally };
type Partner = { id: string; name: string; commissionRate: number; isActive: boolean; tally: Tally; planners: Planner[] };
type Overview = { month: string; summary: Tally; partners: Partner[] };
type Row = Planner & { partnerId: string; partnerName: string; rate: number };
type Order = {
  id: string; code: string; partnerId: string; plannerId: string; partnerName: string; plannerName: string;
  productName: string; amount: number; customerName: string; customerPhone: string | null;
  weddingDate: string | null; weddingTime: string | null; venue: string | null; memo: string | null; detail: string | null; depositorName: string | null;
  status: string; payMethod: string | null; paidAt: string | null; refundAmount: number; refundedAt: string | null; refundReason: string | null;
  commissionRate: number; commission: number; tossPaid: boolean;
  assignStatus: string; assignedProProfileId: string | null; assignedProName: string | null; adminNote: string | null; createdAt: string;
};

const API = '/api/v1/admin/planner-sales';
const STATUS = [
  { value: 'all', label: '전체' }, { value: 'sent', label: '결제 전' }, { value: 'waiting_for_deposit', label: '입금 대기' },
  { value: 'paid_all', label: '결제 완료' }, { value: 'refunded', label: '전액 환불' }, { value: 'cancelled', label: '취소' },
];
const ASSIGN = [{ value: 'waiting', label: '배정 전' }, { value: 'assigned', label: '배정했어요' }, { value: 'confirmed', label: '고객이 확정했어요' }, { value: 'done', label: '본식을 마쳤어요' }];
const ASSIGN_TAG: Record<string, [string, Tone]> = { waiting: ['배정 전', 'orange'], assigned: ['배정', 'blue'], confirmed: ['고객 확정', 'blue'], done: ['본식 완료', 'green'] };
const DEFAULTS = { tab: 'summary', month: '', status: 'all', partner: '', planner: '', only: '', q: '', open: '' };

const statusOf = (o: Pick<Order, 'status' | 'refundAmount'>): [string, Tone] => {
  if (o.status === 'paid') return o.refundAmount > 0 ? ['부분 환불', 'red'] : ['결제 완료', 'green'];
  return ({ sent: ['결제 전', 'orange'], waiting_for_deposit: ['입금 대기', 'orange'], refunded: ['전액 환불', 'red'], cancelled: ['취소', 'gray'] } as Record<string, [string, Tone]>)[o.status] || [o.status, 'gray'];
};
const isPaid = (o: Order) => o.status === 'paid' || o.status === 'refunded';
/** 결제 전이면 예정 수수료 */
const cutOf = (o: Order) => o.commission || (isPaid(o) ? 0 : Math.round((o.amount * o.commissionRate) / 100));
const digits = (s: string) => s.replace(/[^0-9]/g, '');
const comma = (s: string) => (s ? Number(s).toLocaleString('ko-KR') : '');
const getOrderId = (o: Order) => o.id;
const getRowId = (r: Row) => r.id;

export default function PlannerSalesAdminPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const month = /^\d{4}-\d{2}$/.test(url.month) ? url.month : thisMonth();
  const orders = url.tab === 'orders';
  const ov = useAdOne<Overview>(month, () => adminFetch('GET', `${API}/overview?month=${month}`, undefined, { cache: false }), true);
  const partners = ov.data?.partners || [];
  const partner = partners.find((p) => p.id === url.partner) || null;
  const planners: Row[] = useMemo(() => (ov.data?.partners || []).flatMap((p) => p.planners.map((x) => ({ ...x, partnerId: p.id, partnerName: p.name, rate: p.commissionRate }))), [ov.data]);
  const planner = planners.find((p) => p.id === url.planner) || null;
  const sum = planner?.tally || partner?.tally || ov.data?.summary;
  const setMonth = (m: string) => setUrl({ month: m === thisMonth() ? '' : m });

  const top = (
    <>
      <Ctl title="보기"><CtlSeg label="보기" value={orders ? 'orders' : 'summary'} options={[{ value: 'summary', label: '판매 현황' }, { value: 'orders', label: '견적서' }]} onChange={(v) => setUrl({ tab: v, open: '' })} /></Ctl>
      <Ctl title="달" help="결제한 날 기준이에요. 지난달 결제를 이번 달에 환불하면 그만큼의 수수료가 이번 달에서 빠져요.">
        <CtlMonth value={month} onChange={setMonth} />
        {orders && <CtlSwitch label="이 달 것만 보기"><Switch on={url.only === '1'} label="이 달 것만 보기" onChange={(v) => setUrl({ only: v ? '1' : '' })} /></CtlSwitch>}
      </Ctl>
    </>
  );
  const stats = (
    <>
      <ErrorNote error={ov.error} what="판매 현황을" onRetry={ov.reload} />
      <Stats
        loading={!sum}
        items={[
          { label: '결제', value: sum?.paidCount || 0, unit: '건', sub: `쓴 견적서 ${num(sum?.sent)}건` },
          { label: '판매 금액', value: sum?.net || 0, unit: '원', sub: sum?.refunds ? `환불 ${won(sum.refunds)} 뺐어요` : undefined, help: '결제 금액에서 환불을 뺀 값이에요.' },
          { label: '업체 수수료', value: sum?.commission || 0, unit: '원', tone: 'blue', help: '매월 말일에 마감하고 다음 달 10일에 줘요.' },
          { label: '프리티풀 몫', value: sum?.freetiful || 0, unit: '원' },
        ]}
      />
    </>
  );

  if (orders) return <Orders link={link} top={top} stats={stats} month={month} partners={partners} planners={planners} onChanged={ov.reload} />;

  const rows = planners.filter((p) => !partner || p.partnerId === partner.id).sort((a, b) => b.tally.net - a.tally.net || b.tally.sent - a.tally.sent);
  const cols: Col<Row>[] = [
    { key: 'name', head: '플래너', sk: 'two', cell: (r) => <Cell main={r.name} sub={`${r.partnerName}${r.isActive ? '' : ' · 꺼 둠'}`} bold /> },
    { key: 'sent', head: '견적서', w: 76, p: 3, align: 'r', cell: (r) => <span className="ad3-num">{num(r.tally.sent)}</span> },
    { key: 'paid', head: '결제', w: 70, p: 2, align: 'r', cell: (r) => <span className={`ad3-num ${r.tally.paidCount ? 'ad3-c1 b' : ''}`}>{num(r.tally.paidCount)}</span> },
    { key: 'net', head: '판매 금액', w: 122, align: 'r', cell: (r) => <span className="ad3-c1 b ad3-num">{won(r.tally.net)}</span> },
    { key: 'refund', head: '환불', w: 104, p: 4, align: 'r', cell: (r) => (r.tally.refunds ? <span className="ad3-num" style={{ color: 'var(--a-red)' }}>{won(r.tally.refunds)}</span> : '—') },
    { key: 'cut', head: '업체 수수료', w: 112, p: 2, align: 'r', cell: (r) => <span className="ad3-num">{won(r.tally.commission)}</span> },
    { key: 'free', head: '프리티풀 몫', w: 112, p: 4, align: 'r', cell: (r) => <span className="ad3-num">{won(r.tally.freetiful)}</span> },
  ];
  return (
    <Split
      viewKey={`${month}|${url.partner}`}
      controlsTitle="보기 · 달"
      count={rows.length}
      unit="명"
      chips={[
        { key: 'month', label: monthText(month) },
        partner && { key: 'partner', label: partner.name, onClear: () => setUrl({ partner: '' }) },
      ]}
      controls={
        <>
          {top}
          <Ctl title="업체">
            <CtlRows label="업체" value={partner?.id || ''} options={[{ value: '', label: '전체', n: `${num(ov.data?.summary.paidCount)}건` }, ...partners.map((p) => ({ value: p.id, label: p.isActive ? p.name : `${p.name} (쉬는 중)`, n: `${num(p.tally.paidCount)}건` }))]} onChange={(v) => setUrl({ partner: v })} />
          </Ctl>
          <Ctl title="업체 관리"><Link className="ad3-wide" href={partner ? `/admin/planner-partners?p=${partner.id}` : '/admin/planner-partners'}>이름 · 수수료 · 플래너 고치기</Link></Ctl>
        </>
      }
    >
      {stats}
      <div className="ad3-listtop">
        <h2 className="ad3-block-t" style={{ margin: 0 }}>플래너별 판매</h2>
        <p className="n"><b>{num(rows.length)}</b>명</p>
      </div>
      <Table
        list={{ rows, loading: !ov.data && !ov.error, stale: ov.loading, round: partners.indexOf(partner as Partner) + Number(digits(month)) }}
        cols={cols}
        getId={getRowId}
        onOpen={(r) => setUrl({ tab: 'orders', partner: r.partnerId, planner: r.id, only: '1', status: 'all', open: '' }, 'push')}
        isOff={(r) => !r.isActive}
        rowLabel={(r) => `${r.name} 견적서 보기`}
        skeleton={6}
        empty={partners.length ? { title: '배정된 플래너가 없어요', desc: '회원 관리에서 권한을 플래너로 바꾸면 배정돼요' } : { title: '아직 제휴 업체가 없어요', desc: '플래너 업체 화면에서 먼저 만들어 주세요' }}
      />
    </Split>
  );
}

/* ── 견적서 ───────────────────────────────────────────────── */

function Orders({ link, top, stats, month, partners, planners, onChanged }: {
  link: ReturnType<typeof useUrlState<typeof DEFAULTS>>;
  top: React.ReactNode;
  stats: React.ReactNode;
  month: string;
  partners: Partner[];
  planners: Row[];
  onChanged: () => Promise<unknown> | void;
}) {
  const [url, setUrl] = link;
  const { status, partner, planner, q } = url;
  const only = url.only === '1';
  const key = [status, partner, planner, q, only ? month : ''].join('|');
  const list = useAdList<Order>({
    key,
    getId: getOrderId,
    load: async () => {
      const sp = new URLSearchParams();
      if (status !== 'all') sp.set('status', status);
      if (partner) sp.set('partnerId', partner);
      if (planner) sp.set('plannerId', planner);
      if (only) sp.set('month', month);
      if (q) sp.set('search', q);
      const r = await adminFetch('GET', `${API}/orders?${sp}`, undefined, { cache: false });
      const rows: Order[] = r.orders || [];
      return { rows, total: rows.length, hasMore: false };
    },
  });
  const view = useOpenRow(list, getOrderId, link);
  const o = view.row;
  const [form, setForm] = useState<'paid' | 'refund' | null>(null);
  const [busy, setBusy] = useState(false);

  const act = async (fn: () => Promise<unknown>, done?: string, fail = '처리하지 못했어요') => {
    setBusy(true);
    try {
      await fn();
      setForm(null);
      await Promise.all([list.refresh(), onChanged()]);
      if (done) toast.success(done);
      return true;
    } catch (e) {
      toast.error(failText(e, fail), { duration: 6000 });
      return false;
    } finally {
      setBusy(false);
    }
  };
  const patch = (x: Order, body: Record<string, unknown>) => adminFetch('PATCH', `${API}/orders/${x.id}`, body);
  const cancel = async (x: Order) => {
    if (!(await adminConfirm({ title: `${x.customerName}님 견적서를 취소할까요?`, description: '고객이 결제 링크를 열면 취소된 견적서로 보이고, 판매에서도 빠져요.', confirmText: '견적서 취소', cancelText: '닫기' }))) return;
    if (await act(() => patch(x, { status: 'cancelled' }))) toastUndo(`${x.customerName}님 견적서를 취소했어요`, () => { void act(() => patch(x, { status: 'sent' }), '되살렸어요'); });
  };
  const unpaid = async (x: Order) => {
    if (await adminConfirm({ title: '결제 확인을 되돌릴까요?', description: '결제 전으로 돌아가고 판매에서 빠져요.', confirmText: '되돌리기' })) void act(() => adminFetch('POST', `${API}/orders/${x.id}/unpaid`, {}), '결제 전으로 되돌렸어요');
  };
  /** 사회자 배정 — 알림이 나가지 않으니 묻지 않고 바꾸고 되돌리기를 준다 */
  const assign = async (x: Order, body: Record<string, unknown>, done: string) => {
    if (await act(() => patch(x, body))) toastUndo(done, () => { void act(() => patch(x, x.assignedProProfileId ? { assignedProProfileId: x.assignedProProfileId, assignStatus: x.assignStatus } : { assignedProProfileId: '', assignStatus: 'waiting' }), '되돌렸어요'); });
  };

  const { cols, control: colControl } = useCols<Order>('planner-orders', [
    { key: 'who', head: '고객', sk: 'two', cell: (x) => <Cell main={x.customerName} sub={x.depositorName ? `입금자 ${x.depositorName}` : x.customerPhone ? <Tel phone={x.customerPhone} /> : '연락처 없음'} bold sm={<><Tag sm tone={statusOf(x)[1]}>{statusOf(x)[0]}</Tag> {x.plannerName} · {x.weddingDate ? formatYmd(x.weddingDate) : '예식일 미정'}</>} /> },
    { key: 'planner', head: '플래너', w: 100, p: 3, sk: 'two', cell: (x) => <Cell main={x.plannerName} sub={x.partnerName} /> },
    { key: 'event', head: '예식', w: 132, p: 2, sk: 'two', cell: (x) => <Cell main={<span className="ad3-num">{x.weddingDate ? formatYmd(x.weddingDate) : '날짜 미정'}</span>} sub={[x.weddingTime, x.venue].filter(Boolean).join(' · ')} /> },
    { key: 'amount', head: '금액', w: 138, align: 'r', sk: 'two', cell: (x) => <Cell main={<span className="ad3-num">{won(x.amount)}</span>} sub={<span className="ad3-num">수수료 {won(cutOf(x))}{isPaid(x) ? '' : ' 예정'}</span>} bold /> },
    { key: 'pay', head: '결제', w: 118, p: 2, sk: 'two', cell: (x) => { const [label, tone] = statusOf(x); return <><Tag sm tone={tone}>{label}</Tag><span className="ad3-c2">{x.refundAmount > 0 ? `환불 ${won(x.refundAmount)}` : x.paidAt ? [x.payMethod, formatYmd(kstYmd(x.paidAt))].filter(Boolean).join(' ') : ''}</span></>; } },
    { key: 'pro', head: '사회자', w: 88, p: 3, sk: 'two', cell: (x) => (isPaid(x) ? <><Tag sm tone={(ASSIGN_TAG[x.assignStatus] || ['', 'gray'])[1]}>{(ASSIGN_TAG[x.assignStatus] || [x.assignStatus])[0]}</Tag>{x.assignedProName && <span className="ad3-c2">{x.assignedProName}</span>}</> : <span className="ad3-c2" style={{ margin: 0 }}>결제 뒤 배정</span>) },
    { key: 'made', head: '쓴 날', w: 104, p: 4, sk: 'two', cell: (x) => <Cell main={<span className="ad3-num">{formatYmd(kstYmd(x.createdAt))}</span>} sub={[formatKstDateTime(x.createdAt).split(' ').pop(), x.adminNote && '메모 있음'].filter(Boolean).join(' · ')} /> },
  ] satisfies Col<Order>[]);

  const shownPlanners = planners.filter((p) => !partner || p.partnerId === partner);
  const pName = planners.find((p) => p.id === planner)?.name;
  return (
    <>
      <Split
        viewKey={key}
        controlsTitle="거르기"
        count={list.total}
        onReset={() => setUrl({ status: 'all', partner: '', planner: '', only: '', q: '' })}
        chips={[
          only && { key: 'month', label: monthText(month), onClear: () => setUrl({ only: '' }) },
          status !== 'all' && { key: 'status', label: STATUS.find((s) => s.value === status)?.label, onClear: () => setUrl({ status: 'all' }) },
          partner && { key: 'partner', label: partners.find((p) => p.id === partner)?.name || '업체', onClear: () => setUrl({ partner: '', planner: '' }) },
          planner && { key: 'planner', label: pName || '플래너', onClear: () => setUrl({ planner: '' }) },
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        ]}
        controls={
          <>
            {top}
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="고객 · 예식장 · 플래너 · 연락처" /></Ctl>
            <Ctl title="결제" help="결제 완료에는 환불한 견적서도 함께 나와요."><CtlRows label="결제 상태" value={status} options={STATUS} onChange={(v) => setUrl({ status: v })} /></Ctl>
            <Ctl title="업체와 플래너">
              <div style={{ display: 'grid', gap: 6 }}>
                <Select value={partner} ariaLabel="업체" options={[{ value: '', label: '모든 업체' }, ...partners.map((p) => ({ value: p.id, label: p.name }))]} onChange={(v) => setUrl({ partner: v, planner: '' })} />
                <Select value={planner} ariaLabel="플래너" options={[{ value: '', label: '모든 플래너' }, ...shownPlanners.map((p) => ({ value: p.id, label: partner ? p.name : `${p.name} · ${p.partnerName}` }))]} onChange={(v) => setUrl({ planner: v })} />
              </div>
            </Ctl>
            {colControl}
          </>
        }
        detail={o && (
          <Detail
            id={o.id}
            title="견적서"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            actions={
              <PopMenu label="더 보기" items={[
                { key: 'open', label: '결제 화면 열어 보기', onClick: () => window.open(`/pay/${o.code}`, '_blank', 'noopener') },
                o.status === 'paid' && !o.tossPaid && o.refundAmount === 0 && { key: 'unpaid', label: '결제 확인 되돌리기', onClick: () => void unpaid(o) },
                o.status === 'sent' && { key: 'cancel', label: '견적서 취소', onClick: () => void cancel(o) },
              ]}
              ><IcMore size={18} /></PopMenu>
            }
            foot={
              <Foot>
                <button type="button" onClick={() => void copyText(`${window.location.origin}/pay/${o.code}`, '결제 링크를 복사했어요')}>결제 링크 복사</button>
                {o.status === 'sent' && <button type="button" className="main" disabled={busy} onClick={() => setForm('paid')}>수동 결제 확인</button>}
                {o.status === 'paid' && <button type="button" className="main" disabled={busy} onClick={() => setForm('refund')}>환불하기</button>}
                {o.status === 'cancelled' && <button type="button" className="main" disabled={busy} onClick={() => void act(() => patch(o, { status: 'sent' }), '되살렸어요')}>되살리기</button>}
              </Foot>
            }
          >
            <div className="ad3-hero">
              <div>
                <p className="ad3-hero-s" style={{ margin: 0 }}>{o.customerName} · {o.productName}</p>
                <p className="ad3-money">{won(o.amount)}</p>
              </div>
              <Tag tone={statusOf(o)[1]}>{statusOf(o)[0]}</Tag>
            </div>
            {isPaid(o) && <AssignSec key={o.id} o={o} busy={busy} onAssign={(body, done) => void assign(o, body, done)} />}
            <Sec title="예식">
              <Info rows={[
                ['날짜', o.weddingDate ? `${formatYmd(o.weddingDate)}${o.weddingTime ? ` ${o.weddingTime}` : ''}` : '날짜 미정'],
                ['장소', o.venue],
                ['상세 내용', (o.detail || o.memo) && <span style={{ whiteSpace: 'pre-line' }}>{o.detail || o.memo}</span>],
              ]}
              />
            </Sec>
            <Sec title="고객과 플래너">
              <Info rows={[
                ['고객', o.customerName],
                ['연락처', o.customerPhone ? <Tel phone={o.customerPhone} /> : '아직 없어요'],
                ['플래너', `${o.plannerName} · ${o.partnerName}`],
                ['쓴 날', formatKstDateTime(o.createdAt)],
              ]}
              />
            </Sec>
            <Sec title="결제">
              <Info rows={[
                ['결제 수단', o.payMethod && `${o.payMethod}${o.tossPaid ? ' · 토스' : ''}`],
                ['결제한 때', o.paidAt && formatKstDateTime(o.paidAt)],
                ['입금자', o.depositorName],
                ['환불', o.refundAmount > 0 && `${won(o.refundAmount)}${o.refundedAt ? ` · ${formatKstDateTime(o.refundedAt)}` : ''}`],
                ['환불한 까닭', o.refundReason],
                ['업체 수수료', `${won(cutOf(o))} (${o.commissionRate}%)${isPaid(o) ? '' : ' 예정'}`],
                ['견적서 번호', o.code],
              ]}
              />
            </Sec>
            <NoteSec key={`n-${o.id}`} o={o} busy={busy} onSave={(note) => void act(() => patch(o, { adminNote: note }), '메모를 저장했어요')} />
          </Detail>
        )}
      >
        {stats}
        <ErrorNote error={list.error} what="견적서를" onRetry={list.reload} />
        <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>건</p></div>
        <Table
          list={list}
          cols={cols}
          getId={getOrderId}
          openId={view.id}
          onOpen={view.open}
          isOff={(x) => x.status === 'cancelled'}
          rowLabel={(x) => `${x.customerName} ${statusOf(x)[0]}`}
          empty={{ title: '여기에 맞는 견적서가 없어요', desc: only ? `${monthText(month)} 말고 다른 달도 볼까요?` : '거르기를 풀면 모두 볼 수 있어요', action: '모두 보기', onAction: () => setUrl({ status: 'all', partner: '', planner: '', only: '', q: '' }) }}
        />
      </Split>
      <PaidModal o={o} open={form === 'paid'} busy={busy} onClose={() => setForm(null)} onSubmit={(b) => void act(() => adminFetch('POST', `${API}/orders/${o?.id}/paid`, b), '결제를 확인했어요. 판매에 들어갔어요')} />
      <RefundModal o={o} open={form === 'refund'} busy={busy} onClose={() => setForm(null)} onSubmit={(b) => void act(() => adminFetch('POST', `${API}/orders/${o?.id}/refund`, b), o?.tossPaid ? '토스 결제를 환불했어요' : '환불을 적어 뒀어요. 돈은 고객에게 직접 보내 주세요')} />
    </>
  );
}

function AssignSec({ o, busy, onAssign }: { o: Order; busy: boolean; onAssign: (body: Record<string, unknown>, done: string) => void }) {
  const [q, setQ] = useState('');
  const [open, setOpen] = useState(!o.assignedProProfileId);
  const term = useDebounced(q, 200);
  const { data } = useAdOne<Array<{ id: string; name: string; gender: string | null }>>(open ? `p:${term}` : null, async () => (await adminFetch('GET', `${API}/pros?q=${encodeURIComponent(term)}`, undefined, { cache: false })).pros || []);
  const sex = (g: string | null) => (!g ? undefined : ['male', '남성'].includes(g) ? '남' : ['female', '여성'].includes(g) ? '여' : g);
  return (
    <Sec title="사회자 배정" right={o.assignedProProfileId && <button type="button" className="ad3-link" onClick={() => setOpen((v) => !v)}>{open ? '그만 고르기' : '다른 사회자로'}</button>}>
      {o.assignedProProfileId && (
        <div style={{ display: 'grid', gap: 10, marginBottom: open ? 14 : 0 }}>
          <Info rows={[['사회자', <Link key="p" className="ad3-link" href={`/admin/pros?open=${o.assignedProProfileId}`}>{o.assignedProName}</Link>]]} />
          <Select value={o.assignStatus} ariaLabel="진행 단계" disabled={busy} options={ASSIGN.filter((a) => a.value !== 'waiting' || o.assignStatus === 'waiting')} onChange={(v) => onAssign({ assignStatus: v }, `‘${ASSIGN.find((a) => a.value === v)?.label}’로 바꿨어요`)} />
          <CtlWide disabled={busy} onClick={() => onAssign({ assignedProProfileId: '' }, `${o.assignedProName}님 배정을 풀었어요`)}>배정 풀기</CtlWide>
        </div>
      )}
      {open && (
        <div className="ad3-morph" style={{ display: 'grid', gap: 10 }}>
          <Input value={q} placeholder="사회자 이름 찾기" aria-label="사회자 이름" onChange={(e) => setQ(e.target.value)} />
          {!data ? <Sk h={34} style={{ borderRadius: 10 }} /> : (
            <div className="ad3-picks">
              {data.slice(0, 12).map((p) => (
                <button key={p.id} type="button" className={p.id === o.assignedProProfileId ? 'on' : ''} disabled={busy} onClick={() => onAssign({ assignedProProfileId: p.id }, `${p.name}님을 배정했어요`)}>{p.name}{sex(p.gender) && <small>{sex(p.gender)}</small>}</button>
              ))}
              {!data.length && <p className="ad3-c2" style={{ margin: 0 }}>찾는 사회자가 없어요</p>}
            </div>
          )}
        </div>
      )}
    </Sec>
  );
}

function NoteSec({ o, busy, onSave }: { o: Order; busy: boolean; onSave: (note: string) => void }) {
  const [note, setNote] = useState(o.adminNote || '');
  const dirty = note !== (o.adminNote || '');
  useSaveKey(() => onSave(note), dirty);
  return (
    <Sec title="운영 메모" right={dirty && <Hb size="sm" tone="blue" busy={busy} onClick={() => onSave(note)}>저장</Hb>}>
      <Area minRows={2} maxLength={1000} value={note} aria-label="운영 메모" placeholder="고객 연락 · 식순 확정 · 특이사항" onChange={(e) => setNote(e.target.value)} />
    </Sec>
  );
}

/** 토스 밖 결제(현장 · 계좌) 확인 — 받은 금액이 견적서와 다르면 받은 금액으로 고쳐진다(수수료도 그 금액 기준) */
function PaidModal({ o, open, busy, onClose, onSubmit }: { o: Order | null; open: boolean; busy: boolean; onClose: () => void; onSubmit: (b: Record<string, unknown>) => void }) {
  const today = new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 10);
  const [f, setF] = useState({ date: today, method: '법인계좌 입금', amount: '', name: '' });
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { if (open && o) setF({ date: today, method: '법인계좌 입금', amount: String(o.amount), name: o.depositorName || '' }); }, [open, o?.id]);
  const n = Number(f.amount || 0);
  const submit = async () => {
    if (!o || n < 10000 || busy) return;
    if (n !== o.amount && !(await adminConfirm({ title: '받은 금액이 견적서와 달라요', description: `견적서 ${won(o.amount)}, 받은 금액 ${won(n)}이에요. 받은 금액으로 고쳐 확인할까요? 수수료도 그 금액으로 셈해요.`, confirmText: '받은 금액으로 확인' }))) return;
    onSubmit({ paidAt: f.date, payMethod: f.method, amount: n, depositorName: f.name.trim() });
  };
  return (
    <Modal
      open={open}
      onClose={onClose}
      busy={busy}
      title="토스 밖에서 받았나요?"
      sub="현장이나 계좌로 받은 결제만 확인해 주세요. 결제 링크로 낸 건 저절로 바뀌어요"
      foot={<Foot><button type="button" disabled={busy} onClick={onClose}>닫기</button><button type="button" className="main" disabled={busy || n < 10000} onClick={() => void submit()}>{busy ? '확인하는 중' : '결제 확인'}</button></Foot>}
    >
      <div className="ad3-form">
        <Field label="받은 금액"><Input unit="원" inputMode="numeric" data-autofocus="" value={comma(f.amount)} onChange={(e) => setF({ ...f, amount: digits(e.target.value) })} /></Field>
        <Field label="받은 날"><Input type="date" value={f.date} max={today} onChange={(e) => setF({ ...f, date: e.target.value })} /></Field>
        <Field label="결제 수단" as="div"><Select value={f.method} ariaLabel="결제 수단" options={['법인계좌 입금', '현장 결제', '기타'].map((v) => ({ value: v, label: v }))} onChange={(v) => setF({ ...f, method: v })} /></Field>
        <Field label="입금자 이름"><Input value={f.name} maxLength={30} placeholder="통장에 찍힌 이름" onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
      </div>
    </Modal>
  );
}

function RefundModal({ o, open, busy, onClose, onSubmit }: { o: Order | null; open: boolean; busy: boolean; onClose: () => void; onSubmit: (b: Record<string, unknown>) => void }) {
  const left = o ? o.amount - o.refundAmount : 0;
  const [amount, setAmount] = useState('');
  const [reason, setReason] = useState('');
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { if (open) { setAmount(String(left)); setReason(''); } }, [open, o?.id]);
  const n = Number(amount || 0);
  const ready = n > 0 && n <= left && reason.trim().length >= 2;
  const submit = async () => {
    if (!o || !ready || busy) return;
    const ok = await adminConfirm({
      title: `${won(n)}을 환불할까요?`,
      description: o.tossPaid ? '토스 결제가 바로 취소되고 되돌릴 수 없어요. 업체 수수료도 그만큼 줄어요.' : '토스 밖 결제라 기록만 남아요. 돈은 고객에게 직접 보내 주세요. 업체 수수료도 그만큼 줄어요.',
      confirmText: '환불하기',
    });
    if (ok) onSubmit({ amount: n, reason: reason.trim() });
  };
  return (
    <Modal
      open={open}
      onClose={onClose}
      busy={busy}
      title={`${o?.customerName || ''}님 결제를 환불해요`}
      sub={o?.tossPaid ? '토스 결제가 바로 취소돼요' : '토스 밖 결제라 기록만 남아요'}
      foot={<Foot><button type="button" disabled={busy} onClick={onClose}>닫기</button><button type="button" className="main" disabled={busy || !ready} onClick={() => void submit()}>{busy ? '환불하는 중' : '환불하기'}</button></Foot>}
    >
      <div className="ad3-form">
        <Field label="환불할 금액" count={`${won(left)}까지`}><Input unit="원" inputMode="numeric" bad={n > left} value={comma(amount)} onChange={(e) => setAmount(digits(e.target.value))} /></Field>
        <Field label="환불하는 까닭" required><Area minRows={2} maxLength={200} value={reason} data-autofocus="" placeholder="예) 예식 날짜가 바뀌었어요" onChange={(e) => setReason(e.target.value)} /></Field>
      </div>
    </Modal>
  );
}
