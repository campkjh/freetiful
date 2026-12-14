'use client';

/* 플래너 판매(261214 조앤힐컨설팅부터) — 제휴 웨딩플래너가 판 프리티풀 전문사회자.
 *  흐름(사장 261214): 플래너가 고객에게 총액을 말함 → 고객이 프리티풀 계좌로 입금 → 플래너가 빌지를 써서 넘김(/planner, 플래너 계정)
 *  · 판매 현황: 달마다 업체 → 플래너별 빌지 · 입금 확인 · 판매 금액 · 환불 · 판매수수료(매월 말일 마감 · 익월 10일 지급)
 *  · 빌지·입금: 플래너가 넘긴 빌지 전부 — 통장 입금을 빌지에 맞춰 [입금 확인](입금액·입금자명) · 환불 · 사회자 배정 · 메모
 *  · 업체·플래너: 업체(수수료율 · 상품 · 고객 입금 계좌 안내 · 업체 관리자 링크) · 플래너 명단 · 초대 링크 / 계정 연결
 *  · API: /api/v1/admin/planner-sales/*(apps/api/src/sales). 돈 계산 규칙 = sales.rules.ts 한 곳. */
import { useCallback, useEffect, useMemo, useState } from 'react';
import { RollingNumber } from '../_components/AdminNumber';
import { AdminListCard, AdminTableScroll } from '../_components/AdminListCard';
import { AdminSearchField } from '../_components/AdminSearchField';
import { AdminSwitch } from '../_components/AdminSwitch';
import { formatKstDateTime } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { useAdminRefresh } from '../_components/adminRefresh';
import { adminAlert, adminConfirm } from '../_components/adminDialog';

type Tally = { sent: number; paidCount: number; sales: number; refunds: number; net: number; commission: number; freetiful: number };
type Product = { key: string; name: string; price: number };
type PlannerUser = { id: string; name: string; email: string | null; phone: string | null; role: string };
type Planner = { id: string; name: string; phone: string | null; accessToken: string; isActive: boolean; createdAt: string; tally: Tally; user: PlannerUser | null };
type Partner = { id: string; name: string; commissionRate: number; products: Product[]; accessToken: string; isActive: boolean; memo: string | null; depositGuide: string | null; tally: Tally; planners: Planner[] };
type Overview = { month: string; summary: Tally; partners: Partner[] };
type Order = {
  id: string; code: string; partnerId: string; plannerId: string; partnerName: string; plannerName: string;
  productName: string; amount: number; customerName: string; customerPhone: string | null;
  weddingDate: string | null; weddingTime: string | null; venue: string | null; memo: string | null; detail: string | null; depositorName: string | null;
  status: string; payMethod: string | null; paidAt: string | null; refundAmount: number; refundedAt: string | null; refundReason: string | null;
  commissionRate: number; commission: number; tossPaid: boolean;
  assignStatus: string; assignedProProfileId: string | null; assignedProName: string | null; assignedAt: string | null; adminNote: string | null; createdAt: string;
};

const TABS = [
  { key: 'summary', label: '판매 현황' },
  { key: 'orders', label: '빌지·입금' },
  { key: 'setup', label: '업체·플래너' },
] as const;
const ORDER_FILTERS = [
  { key: 'all', label: '전체' },
  { key: 'sent', label: '입금 전' },
  { key: 'waiting_for_deposit', label: '입금 대기' },
  { key: 'paid_all', label: '입금 확인' },
  { key: 'refunded', label: '전액 환불' },
  { key: 'cancelled', label: '취소' },
] as const;
const ASSIGN = [
  { key: 'waiting', label: '배정 전' },
  { key: 'assigned', label: '배정·안내' },
  { key: 'confirmed', label: '고객 확정' },
  { key: 'done', label: '본식 완료' },
];

const won = (n: number) => `${Math.round(n || 0).toLocaleString('ko-KR')}원`;
const phoneView = (d: string | null) => (!d ? '' : d.length === 11 ? `${d.slice(0, 3)}-${d.slice(3, 7)}-${d.slice(7)}` : d);
const nowMonth = () => { const t = new Date(Date.now() + 9 * 3600 * 1000); return `${t.getUTCFullYear()}-${String(t.getUTCMonth() + 1).padStart(2, '0')}`; };
const shift = (m: string, d: number) => { const [y, mo] = m.split('-').map(Number); const t = new Date(Date.UTC(y, mo - 1 + d, 1)); return `${t.getUTCFullYear()}-${String(t.getUTCMonth() + 1).padStart(2, '0')}`; };
const monthLabel = (m: string) => { const [y, mo] = m.split('-'); return `${y}년 ${Number(mo)}월`; };
const origin = () => (typeof window === 'undefined' ? 'https://freetiful.com' : window.location.origin);
const msg = (e: any, f: string) => { const m = e?.response?.data?.message || e?.message; return (Array.isArray(m) ? m[0] : m) || f; };

function statusBadge(o: Pick<Order, 'status' | 'refundAmount'>) {
  if (o.status === 'paid' && o.refundAmount > 0) return <span className="adm-badge red">부분 환불</span>;
  switch (o.status) {
    case 'sent': return <span className="adm-badge orange">입금 전</span>;
    case 'waiting_for_deposit': return <span className="adm-badge orange">입금 대기</span>;
    case 'paid': return <span className="adm-badge green">입금 확인</span>;
    case 'refunded': return <span className="adm-badge red">전액 환불</span>;
    case 'cancelled': return <span className="adm-badge">취소</span>;
    default: return <span className="adm-badge">{o.status}</span>;
  }
}

async function copy(text: string, label = '링크') {
  try {
    await navigator.clipboard.writeText(text);
    await adminAlert(`${label}를 복사했어요\n${text}`);
  } catch {
    await adminAlert(`복사하지 못했어요. 직접 골라 복사해 주세요.\n${text}`);
  }
}

export default function PlannerSalesAdminPage() {
  const [tab, setTab] = useState<(typeof TABS)[number]['key']>('summary');
  const [month, setMonth] = useState(nowMonth());
  const [ov, setOv] = useState<Overview | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [orders, setOrders] = useState<Order[] | null>(null);
  const [oFilter, setOFilter] = useState<(typeof ORDER_FILTERS)[number]['key']>('all');
  const [oPartner, setOPartner] = useState('');
  const [oPlanner, setOPlanner] = useState('');
  const [oMonthOnly, setOMonthOnly] = useState(false);
  const [q, setQ] = useState('');

  const loadOverview = useCallback(async () => {
    try {
      setOv(await adminFetch('GET', `/api/v1/admin/planner-sales/overview?month=${month}`, undefined, { cache: false }));
      setError(null);
    } catch (e) {
      setError(msg(e, '불러오지 못했어요'));
    }
  }, [month]);
  const loadOrders = useCallback(async () => {
    const p = new URLSearchParams();
    if (oFilter !== 'all') p.set('status', oFilter);
    if (oPartner) p.set('partnerId', oPartner);
    if (oPlanner) p.set('plannerId', oPlanner);
    if (oMonthOnly) p.set('month', month);
    if (q.trim()) p.set('search', q.trim());
    try {
      const r = await adminFetch('GET', `/api/v1/admin/planner-sales/orders?${p.toString()}`, undefined, { cache: false });
      setOrders(r.orders);
    } catch (e) {
      setOrders([]);
      setError(msg(e, '빌지를 불러오지 못했어요'));
    }
  }, [oFilter, oPartner, oPlanner, oMonthOnly, month, q]);

  useEffect(() => { loadOverview(); }, [loadOverview]);
  useEffect(() => { if (tab === 'orders') loadOrders(); }, [tab, loadOrders]);
  const reloadAll = useCallback(async () => { await Promise.all([loadOverview(), tab === 'orders' ? loadOrders() : Promise.resolve()]); }, [loadOverview, loadOrders, tab]);
  useAdminRefresh(reloadAll);

  const s = ov?.summary;
  const plannersOf = useMemo(() => (ov?.partners ?? []).flatMap((p) => p.planners.map((pl) => ({ ...pl, partnerId: p.id, partnerName: p.name }))), [ov]);

  const openPlannerOrders = (partnerId: string, plannerId: string) => {
    setOPartner(partnerId);
    setOPlanner(plannerId);
    setOFilter('all');
    setOMonthOnly(true);
    setTab('orders');
  };

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="adm-seg" role="tablist" aria-label="화면">
          {TABS.map((t) => (
            <button key={t.key} type="button" role="tab" aria-selected={tab === t.key} className={tab === t.key ? 'on' : ''} onClick={() => setTab(t.key)}>{t.label}</button>
          ))}
        </div>
        <div className="flex items-center gap-1">
          <button type="button" className="adm-btn ghost sm" aria-label="이전 달" onClick={() => setMonth(shift(month, -1))}>‹</button>
          <b className="min-w-[96px] text-center text-[15px]">{monthLabel(month)}</b>
          <button type="button" className="adm-btn ghost sm" aria-label="다음 달" disabled={month >= nowMonth()} onClick={() => setMonth(shift(month, 1))}>›</button>
        </div>
      </div>

      <div className="adm-grid grid-cols-2 lg:grid-cols-4">
        <div className="adm-stat">
          <p className="adm-stat-label">입금 확인</p>
          <p className="adm-stat-value"><RollingNumber value={s?.paidCount || 0} /><small>건</small></p>
          <p className="adm-stat-sub">넘어온 빌지 {s?.sent || 0}건</p>
        </div>
        <div className="adm-stat">
          <p className="adm-stat-label">판매 금액(환불 뺌)</p>
          <p className="adm-stat-value"><RollingNumber value={Math.round((s?.net || 0) / 10000)} /><small>만원</small></p>
          <p className="adm-stat-sub">{won(s?.net || 0)}{s?.refunds ? ` · 환불 ${won(s.refunds)}` : ''}</p>
        </div>
        <div className="adm-stat">
          <p className="adm-stat-label">업체 판매수수료</p>
          <p className="adm-stat-value"><RollingNumber value={Math.round((s?.commission || 0) / 10000)} /><small>만원</small></p>
          <p className="adm-stat-sub">{won(s?.commission || 0)} · 익월 10일 지급</p>
        </div>
        <div className="adm-stat">
          <p className="adm-stat-label">프리티풀 귀속</p>
          <p className="adm-stat-value"><RollingNumber value={Math.round((s?.freetiful || 0) / 10000)} /><small>만원</small></p>
          <p className="adm-stat-sub">{won(s?.freetiful || 0)}</p>
        </div>
      </div>

      {error && <p className="adm-empty">{error}</p>}

      {tab === 'summary' && <SummaryTab ov={ov} onPlanner={openPlannerOrders} onSetup={() => setTab('setup')} />}
      {tab === 'orders' && (
        <OrdersTab
          orders={orders}
          planners={plannersOf}
          partners={ov?.partners ?? []}
          filter={oFilter} setFilter={setOFilter}
          partnerId={oPartner} setPartnerId={(v) => { setOPartner(v); setOPlanner(''); }}
          plannerId={oPlanner} setPlannerId={setOPlanner}
          monthOnly={oMonthOnly} setMonthOnly={setOMonthOnly} month={month}
          q={q} setQ={setQ}
          reload={reloadAll}
        />
      )}
      {tab === 'setup' && <SetupTab ov={ov} reload={loadOverview} />}
    </div>
  );
}

// ── 판매 현황 ──────────────────────────────────────────────────────────────

function SummaryTab({ ov, onPlanner, onSetup }: { ov: Overview | null; onPlanner: (partnerId: string, plannerId: string) => void; onSetup: () => void }) {
  if (!ov) return <p className="adm-empty">불러오는 중…</p>;
  if (!ov.partners.length) {
    return (
      <div className="adm-card">
        <p className="adm-empty">아직 제휴 업체가 없어요.</p>
        <div className="flex justify-center pb-4"><button type="button" className="adm-btn primary" onClick={onSetup}>업체·플래너 등록하기</button></div>
      </div>
    );
  }
  return (
    <div className="space-y-5">
      {ov.partners.map((p) => {
        const rows = [...p.planners].sort((a, b) => b.tally.net - a.tally.net || b.tally.sent - a.tally.sent);
        return (
          <AdminListCard
            key={p.id}
            filter={
              <div className="adm-toolbar">
                <b className="text-[16px]">{p.name}</b>
                <span className="adm-badge blue">수수료 {p.commissionRate}%</span>
                {!p.isActive && <span className="adm-badge">중지</span>}
                <span className="adm-count grow text-right">플래너 <b>{p.planners.length}</b>명 · 입금 확인 <b>{p.tally.paidCount}</b>건 · 수수료 <b>{won(p.tally.commission)}</b></span>
              </div>
            }
          >
            {rows.length === 0 ? (
              <p className="adm-empty">등록된 플래너가 없어요 — 업체·플래너 탭에서 명단을 붙여 넣어 주세요</p>
            ) : (
              <AdminTableScroll>
                <table className="adm-table">
                  <thead>
                    <tr>
                      <th>플래너</th>
                      <th className="r">빌지</th>
                      <th className="r">입금 확인</th>
                      <th className="r">판매 금액</th>
                      <th className="r">환불</th>
                      <th className="r">판매수수료</th>
                      <th className="r">프리티풀 귀속</th>
                      <th />
                    </tr>
                  </thead>
                  <tbody>
                    {rows.map((pl) => (
                      <tr key={pl.id} style={pl.isActive ? undefined : { opacity: 0.5 }}>
                        <td><b>{pl.name}</b>{pl.phone && <div className="text-[12px] text-[var(--admin-muted)]">{phoneView(pl.phone)}</div>}</td>
                        <td className="r">{pl.tally.sent}</td>
                        <td className="r">{pl.tally.paidCount ? <b>{pl.tally.paidCount}</b> : 0}</td>
                        <td className="r adm-money">{won(pl.tally.net)}</td>
                        <td className="r adm-money">{pl.tally.refunds ? <span style={{ color: 'var(--admin-red)' }}>{won(pl.tally.refunds)}</span> : '-'}</td>
                        <td className="r adm-money">{won(pl.tally.commission)}</td>
                        <td className="r adm-money">{won(pl.tally.freetiful)}</td>
                        <td className="r"><button type="button" className="adm-btn ghost sm" onClick={() => onPlanner(p.id, pl.id)}>빌지 보기</button></td>
                      </tr>
                    ))}
                    <tr>
                      <td><b>합계</b></td>
                      <td className="r"><b>{p.tally.sent}</b></td>
                      <td className="r"><b>{p.tally.paidCount}</b></td>
                      <td className="r adm-money"><b>{won(p.tally.net)}</b></td>
                      <td className="r adm-money">{p.tally.refunds ? won(p.tally.refunds) : '-'}</td>
                      <td className="r adm-money"><b>{won(p.tally.commission)}</b></td>
                      <td className="r adm-money"><b>{won(p.tally.freetiful)}</b></td>
                      <td />
                    </tr>
                  </tbody>
                </table>
              </AdminTableScroll>
            )}
          </AdminListCard>
        );
      })}
      <p className="text-[13px] leading-relaxed text-[var(--admin-muted)]">
        달 기준 = 입금 확인일(KST). 지난달 입금을 이번 달에 환불하면 환불 금액만큼의 수수료가 이번 달 정산에서 빠져요(같은 달 입금·환불은 서로 지워짐). 빌지 = 그 달에 넘어온 빌지 수.
      </p>
    </div>
  );
}

// ── 빌지·입금 ──────────────────────────────────────────────────────────────

type Editing = { id: string; mode: 'assign' | 'refund' | 'paid' | 'note' } | null;

function OrdersTab(props: {
  orders: Order[] | null;
  planners: Array<Planner & { partnerId: string; partnerName: string }>;
  partners: Partner[];
  filter: string; setFilter: (v: any) => void;
  partnerId: string; setPartnerId: (v: string) => void;
  plannerId: string; setPlannerId: (v: string) => void;
  monthOnly: boolean; setMonthOnly: (v: boolean) => void; month: string;
  q: string; setQ: (v: string) => void;
  reload: () => Promise<void>;
}) {
  const { orders } = props;
  const [draft, setDraft] = useState(props.q);
  const [editing, setEditing] = useState<Editing>(null);
  const [busy, setBusy] = useState<string | null>(null);

  const run = async (id: string, fn: () => Promise<any>, done?: string) => {
    setBusy(id);
    try {
      await fn();
      setEditing(null);
      await props.reload();
      if (done) await adminAlert(done);
    } catch (e) {
      await adminAlert(`처리하지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(null);
    }
  };

  const plannerOptions = props.planners.filter((p) => !props.partnerId || p.partnerId === props.partnerId);

  return (
    <AdminListCard
      filter={
        <>
          <div className="adm-toolbar">
            <div className="adm-seg" role="tablist" aria-label="결제 상태">
              {ORDER_FILTERS.map((f) => (
                <button key={f.key} type="button" role="tab" aria-selected={props.filter === f.key} className={props.filter === f.key ? 'on' : ''} onClick={() => props.setFilter(f.key)}>{f.label}</button>
              ))}
            </div>
          </div>
          <div className="adm-toolbar">
            <select className="adm-input sm adm-select-sm" value={props.partnerId} onChange={(e) => props.setPartnerId(e.target.value)} aria-label="업체">
              <option value="">업체 전체</option>
              {props.partners.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
            </select>
            <select className="adm-input sm adm-select-sm" value={props.plannerId} onChange={(e) => props.setPlannerId(e.target.value)} aria-label="플래너">
              <option value="">플래너 전체</option>
              {plannerOptions.map((p) => <option key={p.id} value={p.id}>{p.name}{props.partnerId ? '' : ` · ${p.partnerName}`}</option>)}
            </select>
            <button type="button" className={`adm-chip${props.monthOnly ? ' on' : ''}`} onClick={() => props.setMonthOnly(!props.monthOnly)}>{monthLabel(props.month)}만</button>
            <AdminSearchField className="grow" value={draft} onChange={setDraft} onSubmit={props.setQ} placeholder="고객 · 예식장 · 플래너 · 연락처" />
            <span className="adm-count">총 <b><RollingNumber value={orders?.length || 0} /></b>건</span>
          </div>
        </>
      }
    >
      {!orders ? (
        <p className="adm-empty">불러오는 중…</p>
      ) : orders.length === 0 ? (
        <p className="adm-empty">조건에 맞는 빌지가 없어요</p>
      ) : (
        <AdminTableScroll>
          <table className="adm-table">
            <thead>
              <tr>
                <th>빌지</th>
                <th>플래너</th>
                <th>고객</th>
                <th>예식</th>
                <th className="r">금액</th>
                <th>결제</th>
                <th>사회자</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {orders.map((o) => {
                const isEditing = editing?.id === o.id;
                const paid = o.status === 'paid' || o.status === 'refunded';
                return [
                  <tr key={o.id}>
                    <td className="whitespace-nowrap">
                      {formatKstDateTime(o.createdAt)}
                      <div className="text-[12px] text-[var(--admin-muted)]">
                        <span className="font-mono">{o.code}</span>
                      </div>
                    </td>
                    <td className="whitespace-nowrap"><b>{o.plannerName}</b><div className="text-[12px] text-[var(--admin-muted)]">{o.partnerName}</div></td>
                    <td className="whitespace-nowrap">
                      <b>{o.customerName}</b>
                      <div className="text-[12px] text-[var(--admin-muted)]">{o.customerPhone ? <a href={`tel:${o.customerPhone}`}>{phoneView(o.customerPhone)}</a> : '연락처 없음'}</div>
                      <div className="text-[12px]">입금자 <b>{o.depositorName || o.customerName}</b></div>
                    </td>
                    <td>
                      <div className="whitespace-nowrap">{o.weddingDate}{o.weddingTime ? ` ${o.weddingTime}` : ''}</div>
                      <div className="max-w-[220px] text-[12px] text-[var(--admin-muted)]">{o.venue}</div>
                      <div className="max-w-[220px] text-[12px]">{o.productName}</div>
                      {(o.detail || o.memo) && <div className="max-w-[260px] whitespace-pre-line text-[12px]" title="플래너가 쓴 상세 내용">💬 {o.detail || o.memo}</div>}
                    </td>
                    <td className="r whitespace-nowrap adm-money">
                      {won(o.amount)}
                      <div className="text-[12px] text-[var(--admin-muted)]">수수료 {won(o.commission || (paid ? 0 : Math.round(o.amount * o.commissionRate / 100)))}{paid ? '' : ' 예정'}</div>
                    </td>
                    <td className="whitespace-nowrap">
                      {statusBadge(o)}
                      {o.paidAt && <div className="text-[12px] text-[var(--admin-muted)]">{o.payMethod} · {formatKstDateTime(o.paidAt)}</div>}
                      {o.refundAmount > 0 && <div className="text-[12px]" style={{ color: 'var(--admin-red)' }}>환불 {won(o.refundAmount)}{o.refundReason ? ` · ${o.refundReason}` : ''}</div>}
                    </td>
                    <td className="whitespace-nowrap">
                      {paid ? (
                        <>
                          <span className={`adm-badge ${o.assignStatus === 'waiting' ? 'orange' : o.assignStatus === 'done' ? 'green' : 'blue'}`}>{ASSIGN.find((a) => a.key === o.assignStatus)?.label ?? o.assignStatus}</span>
                          {o.assignedProName && <div className="text-[13px]"><b>{o.assignedProName}</b></div>}
                        </>
                      ) : <span className="text-[12px] text-[var(--admin-muted)]">결제 뒤 배정</span>}
                      {o.adminNote && <div className="max-w-[200px] text-[12px] text-[var(--admin-muted)]" title="운영 메모">📝 {o.adminNote}</div>}
                    </td>
                    <td className="whitespace-nowrap text-right">
                      <div className="flex items-center justify-end gap-1.5">
                        {o.status === 'sent' && <button type="button" className="adm-btn adm-btn-ok sm" disabled={busy === o.id} onClick={() => setEditing({ id: o.id, mode: 'paid' })}>입금 확인</button>}
                        {paid && <button type="button" className="adm-btn primary sm" disabled={busy === o.id} onClick={() => setEditing({ id: o.id, mode: 'assign' })}>사회자</button>}
                        {o.status === 'paid' && <button type="button" className="adm-btn danger sm" disabled={busy === o.id} onClick={() => setEditing({ id: o.id, mode: 'refund' })}>환불</button>}
                        <button type="button" className="adm-btn ghost sm" disabled={busy === o.id} onClick={() => setEditing({ id: o.id, mode: 'note' })}>메모</button>
                        {o.status === 'sent' && (
                          <button type="button" className="adm-btn ghost sm" disabled={busy === o.id} onClick={async () => {
                            if (await adminConfirm({ title: `${o.customerName}님 빌지를 취소할까요?`, description: '판매 집계에서 빠지고, 플래너 화면에 취소로 보여요.', confirmText: '빌지 취소' })) {
                              run(o.id, () => adminFetch('PATCH', `/api/v1/admin/planner-sales/orders/${o.id}`, { status: 'cancelled' }));
                            }
                          }}>취소</button>
                        )}
                        {o.status === 'cancelled' && <button type="button" className="adm-btn ghost sm" disabled={busy === o.id} onClick={() => run(o.id, () => adminFetch('PATCH', `/api/v1/admin/planner-sales/orders/${o.id}`, { status: 'sent' }))}>되살리기</button>}
                        {o.status === 'paid' && !o.tossPaid && o.refundAmount === 0 && (
                          <button type="button" className="adm-btn ghost sm" disabled={busy === o.id} onClick={async () => {
                            if (await adminConfirm({ title: '입금 확인을 되돌릴까요?', description: '입금 전으로 돌아가고 판매 집계에서 빠져요.', confirmText: '되돌리기' })) run(o.id, () => adminFetch('POST', `/api/v1/admin/planner-sales/orders/${o.id}/unpaid`, {}));
                          }}>입금 취소</button>
                        )}
                      </div>
                    </td>
                  </tr>,
                  isEditing ? (
                    <tr key={`${o.id}-edit`}>
                      <td colSpan={8} style={{ background: 'var(--admin-bg, #F7F8FA)' }}>
                        {editing!.mode === 'paid' && <PaidForm o={o} busy={busy === o.id} onCancel={() => setEditing(null)} onSubmit={(b) => run(o.id, () => adminFetch('POST', `/api/v1/admin/planner-sales/orders/${o.id}/paid`, b), '입금 확인했어요 — 판매 집계에 들어갔어요')} />}
                        {editing!.mode === 'refund' && <RefundForm o={o} busy={busy === o.id} onCancel={() => setEditing(null)} onSubmit={(b) => run(o.id, () => adminFetch('POST', `/api/v1/admin/planner-sales/orders/${o.id}/refund`, b), o.tossPaid ? '토스 결제를 취소(환불)했어요' : '환불을 기록했어요 — 고객에게 돈은 직접 보내 주세요')} />}
                        {editing!.mode === 'assign' && <AssignForm o={o} busy={busy === o.id} onCancel={() => setEditing(null)} onSubmit={(b) => run(o.id, () => adminFetch('PATCH', `/api/v1/admin/planner-sales/orders/${o.id}`, b))} />}
                        {editing!.mode === 'note' && <NoteForm o={o} busy={busy === o.id} onCancel={() => setEditing(null)} onSubmit={(b) => run(o.id, () => adminFetch('PATCH', `/api/v1/admin/planner-sales/orders/${o.id}`, b))} />}
                      </td>
                    </tr>
                  ) : null,
                ];
              })}
            </tbody>
          </table>
        </AdminTableScroll>
      )}
    </AdminListCard>
  );
}

function FormRow({ children }: { children: React.ReactNode }) {
  return <div className="flex flex-wrap items-center gap-2 py-1">{children}</div>;
}

/** 통장 입금을 이 빌지에 맞춘다 — 입금액이 빌지 총액과 다르면 입금액으로 고쳐진다(수수료도 그 금액 기준) */
function PaidForm({ o, busy, onCancel, onSubmit }: { o: Order; busy: boolean; onCancel: () => void; onSubmit: (b: any) => void }) {
  const today = new Date(Date.now() + 9 * 3600 * 1000).toISOString().slice(0, 10);
  const [date, setDate] = useState(today);
  const [method, setMethod] = useState('법인계좌 입금');
  const [amount, setAmount] = useState(String(o.amount));
  const [depositor, setDepositor] = useState(o.depositorName || o.customerName);
  const n = Number(amount || 0);
  return (
    <div className="space-y-1 py-1">
      <FormRow>
        <b>{o.customerName}님 빌지 {won(o.amount)} 입금 확인</b>
        <input type="date" className="adm-input sm" value={date} max={today} onChange={(e) => setDate(e.target.value)} aria-label="입금일" />
        <select className="adm-input sm adm-select-sm" value={method} onChange={(e) => setMethod(e.target.value)} aria-label="결제 수단">
          <option>법인계좌 입금</option>
          <option>현장 결제</option>
          <option>기타</option>
        </select>
      </FormRow>
      <FormRow>
        <span className="text-[13px]">입금액</span>
        <input className="adm-input sm" style={{ width: 130 }} inputMode="numeric" value={amount} onChange={(e) => setAmount(e.target.value.replace(/[^0-9]/g, ''))} aria-label="입금액" />
        <span className="text-[13px]">원</span>
        <span className="text-[13px]">입금자명</span>
        <input className="adm-input sm" style={{ width: 140 }} value={depositor} maxLength={30} onChange={(e) => setDepositor(e.target.value)} aria-label="입금자명" />
        <button type="button" className="adm-btn adm-btn-ok sm" disabled={busy || n < 10000} onClick={async () => {
          if (n !== o.amount && !(await adminConfirm({ title: `입금액이 빌지와 달라요`, description: `빌지 ${won(o.amount)} → 입금 ${won(n)}. 입금액으로 고쳐 확인할까요? 수수료도 입금액 기준이에요.`, confirmText: '입금액으로 확인' }))) return;
          onSubmit({ paidAt: date, payMethod: method, amount: n, depositorName: depositor.trim() });
        }}>입금 확인</button>
        <button type="button" className="adm-btn ghost sm" onClick={onCancel}>닫기</button>
      </FormRow>
      <p className="text-[12px] text-[var(--admin-muted)]">통장에 들어온 금액·입금자를 확인한 뒤 눌러 주세요. 이 빌지의 플래너 판매로 잡혀요.</p>
    </div>
  );
}

function RefundForm({ o, busy, onCancel, onSubmit }: { o: Order; busy: boolean; onCancel: () => void; onSubmit: (b: any) => void }) {
  const left = o.amount - o.refundAmount;
  const [amount, setAmount] = useState(String(left));
  const [reason, setReason] = useState('');
  const n = Number(amount.replace(/[^0-9]/g, ''));
  return (
    <FormRow>
      <b>환불</b>
      <input className="adm-input sm" style={{ width: 140 }} inputMode="numeric" value={amount} onChange={(e) => setAmount(e.target.value.replace(/[^0-9]/g, ''))} aria-label="환불 금액" />
      <span className="text-[13px]">원 / 남은 {won(left)}</span>
      <input className="adm-input sm" style={{ width: 260 }} placeholder="환불 사유(5자 이상 권장)" value={reason} maxLength={200} onChange={(e) => setReason(e.target.value)} aria-label="환불 사유" />
      <button type="button" className="adm-btn danger sm" disabled={busy || !n || n > left || reason.trim().length < 2} onClick={async () => {
        const ok = await adminConfirm({
          title: `${won(n)} 환불할까요?`,
          description: o.tossPaid ? '토스 결제를 바로 취소해요(되돌릴 수 없어요). 업체 수수료도 그만큼 줄어요.' : '토스 밖 결제라 기록만 남겨요 — 돈은 고객에게 직접 보내 주세요. 업체 수수료도 그만큼 줄어요.',
          confirmText: '환불',
        });
        if (ok) onSubmit({ amount: n, reason: reason.trim() });
      }}>환불</button>
      <button type="button" className="adm-btn ghost sm" onClick={onCancel}>닫기</button>
    </FormRow>
  );
}

function AssignForm({ o, busy, onCancel, onSubmit }: { o: Order; busy: boolean; onCancel: () => void; onSubmit: (b: any) => void }) {
  const [q, setQ] = useState('');
  const [pros, setPros] = useState<Array<{ id: string; name: string; gender: string | null }>>([]);
  const [status, setStatus] = useState(o.assignStatus);
  useEffect(() => {
    const t = window.setTimeout(async () => {
      try {
        const r = await adminFetch('GET', `/api/v1/admin/planner-sales/pros?q=${encodeURIComponent(q)}`, undefined, { cache: false });
        setPros(r.pros);
      } catch { setPros([]); }
    }, 250);
    return () => window.clearTimeout(t);
  }, [q]);
  return (
    <div className="space-y-2 py-1">
      <FormRow>
        <b>사회자 배정</b>
        <span className="text-[13px]">지금: {o.assignedProName ? <b>{o.assignedProName}</b> : '없음'}</span>
        <select className="adm-input sm adm-select-sm" value={status} onChange={(e) => setStatus(e.target.value)} aria-label="진행 단계">
          {ASSIGN.map((a) => <option key={a.key} value={a.key}>{a.label}</option>)}
        </select>
        <button type="button" className="adm-btn primary sm" disabled={busy || status === o.assignStatus} onClick={() => onSubmit({ assignStatus: status })}>단계 저장</button>
        {o.assignedProProfileId && <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={() => onSubmit({ assignedProProfileId: '' })}>배정 풀기</button>}
        <button type="button" className="adm-btn ghost sm" onClick={onCancel}>닫기</button>
      </FormRow>
      <FormRow>
        <input className="adm-input sm" style={{ width: 220 }} placeholder="사회자 이름 찾기" value={q} onChange={(e) => setQ(e.target.value)} aria-label="사회자 이름" />
        {pros.slice(0, 12).map((p) => (
          <button key={p.id} type="button" className={`adm-chip${p.id === o.assignedProProfileId ? ' on' : ''}`} disabled={busy} onClick={() => onSubmit({ assignedProProfileId: p.id })}>
            {p.name}{p.gender ? ` · ${p.gender === 'male' || p.gender === '남성' ? '남' : p.gender === 'female' || p.gender === '여성' ? '여' : p.gender}` : ''}
          </button>
        ))}
        {!pros.length && <span className="text-[12px] text-[var(--admin-muted)]">찾는 사회자가 없어요</span>}
      </FormRow>
    </div>
  );
}

function NoteForm({ o, busy, onCancel, onSubmit }: { o: Order; busy: boolean; onCancel: () => void; onSubmit: (b: any) => void }) {
  const [note, setNote] = useState(o.adminNote || '');
  return (
    <FormRow>
      <b>운영 메모</b>
      <input className="adm-input sm" style={{ minWidth: 320, flex: 1 }} value={note} maxLength={1000} onChange={(e) => setNote(e.target.value)} placeholder="고객 연락 여부 · 식순 확정 · 특이사항" aria-label="운영 메모" />
      <button type="button" className="adm-btn primary sm" disabled={busy} onClick={() => onSubmit({ adminNote: note })}>저장</button>
      <button type="button" className="adm-btn ghost sm" onClick={onCancel}>닫기</button>
    </FormRow>
  );
}

// ── 업체·플래너 ────────────────────────────────────────────────────────────

function SetupTab({ ov, reload }: { ov: Overview | null; reload: () => Promise<void> }) {
  const [adding, setAdding] = useState(false);
  const [np, setNp] = useState({ name: '', rate: '30', product: '결혼식 1부 전문사회자', price: '350000' });
  const [busy, setBusy] = useState(false);

  const create = async () => {
    setBusy(true);
    try {
      await adminFetch('POST', '/api/v1/admin/planner-sales/partners', {
        name: np.name,
        commissionRate: Number(np.rate),
        products: [{ key: 'p1', name: np.product, price: Number(np.price.replace(/[^0-9]/g, '')) }],
      });
      setAdding(false);
      setNp({ name: '', rate: '30', product: '결혼식 1부 전문사회자', price: '350000' });
      await reload();
    } catch (e) {
      await adminAlert(`업체를 만들지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };

  if (!ov) return <p className="adm-empty">불러오는 중…</p>;
  return (
    <div className="space-y-5">
      {ov.partners.map((p) => <PartnerCard key={p.id} p={p} reload={reload} />)}
      <div className="adm-card">
        {adding ? (
          <div className="space-y-2 p-1">
            <b className="text-[16px]">새 제휴 업체</b>
            <FormRow>
              <input className="adm-input sm" style={{ width: 200, height: 40 }} placeholder="업체 이름" value={np.name} onChange={(e) => setNp({ ...np, name: e.target.value })} />
              <span className="text-[13px]">수수료</span>
              <input className="adm-input sm" style={{ width: 70, height: 40 }} inputMode="numeric" value={np.rate} onChange={(e) => setNp({ ...np, rate: e.target.value.replace(/[^0-9]/g, '') })} />
              <span className="text-[13px]">%</span>
            </FormRow>
            <FormRow>
              <input className="adm-input sm" style={{ width: 240, height: 40 }} placeholder="상품 이름" value={np.product} onChange={(e) => setNp({ ...np, product: e.target.value })} />
              <input className="adm-input sm" style={{ width: 130, height: 40 }} inputMode="numeric" placeholder="가격(VAT 포함)" value={np.price} onChange={(e) => setNp({ ...np, price: e.target.value.replace(/[^0-9]/g, '') })} />
              <span className="text-[13px]">원</span>
              <button type="button" className="adm-btn primary sm" disabled={busy || !np.name.trim() || !np.price} onClick={create}>만들기</button>
              <button type="button" className="adm-btn ghost sm" onClick={() => setAdding(false)}>닫기</button>
            </FormRow>
          </div>
        ) : (
          <button type="button" className="adm-btn weak" onClick={() => setAdding(true)}>＋ 제휴 업체 추가</button>
        )}
      </div>
    </div>
  );
}

function PartnerCard({ p, reload }: { p: Partner; reload: () => Promise<void> }) {
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [edit, setEdit] = useState<{ rate: string; product: string; price: string } | null>(null);
  const [guide, setGuide] = useState<string | null>(null);
  const [linking, setLinking] = useState<string | null>(null);
  const prod = p.products[0];

  const patchPartner = async (body: any, done?: string) => {
    setBusy(true);
    try {
      await adminFetch('PATCH', `/api/v1/admin/planner-sales/partners/${p.id}`, body);
      setEdit(null);
      await reload();
      if (done) await adminAlert(done);
    } catch (e) {
      await adminAlert(`바꾸지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };
  const patchPlanner = async (id: string, body: any) => {
    setBusy(true);
    try {
      await adminFetch('PATCH', `/api/v1/admin/planner-sales/planners/${id}`, body);
      await reload();
    } catch (e) {
      await adminAlert(`바꾸지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };
  const add = async () => {
    setBusy(true);
    try {
      const r = await adminFetch('POST', `/api/v1/admin/planner-sales/partners/${p.id}/planners`, { text });
      setText('');
      await reload();
      await adminAlert(`${r.added}명 넣었어요${r.skipped ? ` · 이미 있는 ${r.skipped}명은 건너뛰었어요` : ''}`);
    } catch (e) {
      await adminAlert(`넣지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };
  const copyAll = () => {
    const lines = p.planners.filter((pl) => pl.isActive && !pl.user).map((pl) => `${pl.name}: ${origin()}/planner/${pl.accessToken}`);
    if (!lines.length) return adminAlert('계정을 아직 안 붙인 플래너가 없어요');
    copy(lines.join('\n'), `${p.name} 플래너 초대 링크 ${lines.length}개`);
  };
  const plannerPost = async (id: string, path: 'link' | 'unlink', body: any, done?: string) => {
    setBusy(true);
    try {
      await adminFetch('POST', `/api/v1/admin/planner-sales/planners/${id}/${path}`, body);
      setLinking(null);
      await reload();
      if (done) await adminAlert(done);
    } catch (e) {
      await adminAlert(`처리하지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <AdminListCard
      filter={
        <>
          <div className="adm-toolbar">
            <b className="text-[16px]">{p.name}</b>
            {edit ? (
              <>
                <span className="text-[13px]">수수료</span>
                <input className="adm-input sm" style={{ width: 64 }} inputMode="numeric" value={edit.rate} onChange={(e) => setEdit({ ...edit, rate: e.target.value.replace(/[^0-9]/g, '') })} />
                <span className="text-[13px]">%</span>
                <input className="adm-input sm" style={{ width: 200 }} value={edit.product} onChange={(e) => setEdit({ ...edit, product: e.target.value })} />
                <input className="adm-input sm" style={{ width: 110 }} inputMode="numeric" value={edit.price} onChange={(e) => setEdit({ ...edit, price: e.target.value.replace(/[^0-9]/g, '') })} />
                <span className="text-[13px]">원</span>
                <button type="button" className="adm-btn primary sm" disabled={busy} onClick={() => patchPartner({ commissionRate: Number(edit.rate), products: [{ key: prod?.key || 'p1', name: edit.product, price: Number(edit.price) }] }, '바꿨어요 — 이미 만든 견적은 만든 때 가격·수수료율 그대로예요')}>저장</button>
                <button type="button" className="adm-btn ghost sm" onClick={() => setEdit(null)}>닫기</button>
              </>
            ) : (
              <>
                <span className="adm-badge blue">수수료 {p.commissionRate}%</span>
                {p.products.map((x) => <span key={x.key} className="adm-badge">{x.name} {won(x.price)}</span>)}
                <button type="button" className="adm-btn ghost sm" onClick={() => setEdit({ rate: String(p.commissionRate), product: prod?.name || '', price: String(prod?.price || '') })}>수정</button>
              </>
            )}
            <span className="grow" />
            <span className="text-[13px]">사용</span>
            <AdminSwitch checked={p.isActive} disabled={busy} onChange={(v) => patchPartner({ isActive: v })} />
          </div>
          <div className="adm-toolbar">
            <span className="text-[13px] text-[var(--admin-muted)]">고객 입금 계좌(플래너 화면에 보여요)</span>
            {guide !== null ? (
              <>
                <input className="adm-input sm" style={{ minWidth: 320, flex: 1 }} value={guide} maxLength={300} onChange={(e) => setGuide(e.target.value)} placeholder="예) 국민은행 000000-00-000000 (주)프리티풀" />
                <button type="button" className="adm-btn primary sm" disabled={busy} onClick={async () => { await patchPartner({ depositGuide: guide }); setGuide(null); }}>저장</button>
                <button type="button" className="adm-btn ghost sm" onClick={() => setGuide(null)}>닫기</button>
              </>
            ) : (
              <>
                <b className="text-[14px]">{p.depositGuide || <span className="text-[var(--admin-red)]">아직 없음</span>}</b>
                <button type="button" className="adm-btn ghost sm" onClick={() => setGuide(p.depositGuide || '')}>{p.depositGuide ? '수정' : '넣기'}</button>
              </>
            )}
          </div>
          <div className="adm-toolbar">
            <span className="text-[13px] text-[var(--admin-muted)]">업체 관리자 링크(플래너별 판매·수수료 읽기만)</span>
            <button type="button" className="adm-btn ghost sm" onClick={() => copy(`${origin()}/partner/${p.accessToken}`, '업체 관리자 링크')}>링크 복사</button>
            <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={async () => {
              if (await adminConfirm({ title: '업체 관리자 링크를 새로 만들까요?', description: '지금 링크는 바로 못 쓰게 돼요.', confirmText: '새로 만들기' })) patchPartner({ rotateToken: true }, '새 링크를 만들었어요 — 복사해서 다시 보내 주세요');
            }}>링크 새로 만들기</button>
            <span className="grow" />
            {p.planners.length > 0 && <button type="button" className="adm-btn weak sm" onClick={copyAll}>초대 링크 전부 복사</button>}
          </div>
        </>
      }
    >
      {p.planners.length > 0 && (
        <AdminTableScroll>
          <table className="adm-table">
            <thead>
              <tr><th>플래너</th><th>연락처</th><th>프리티풀 계정</th><th className="r">이 달 입금 확인</th><th>사용</th><th /></tr>
            </thead>
            <tbody>
              {p.planners.map((pl) => [
                <tr key={pl.id} style={pl.isActive ? undefined : { opacity: 0.5 }}>
                  <td><b>{pl.name}</b></td>
                  <td className="whitespace-nowrap">{phoneView(pl.phone) || '-'}</td>
                  <td className="whitespace-nowrap">
                    {pl.user ? (
                      <>
                        <b>{pl.user.name}</b> <span className={`adm-badge ${pl.user.role === 'planner' ? 'green' : ''}`}>{pl.user.role === 'planner' ? '플래너' : pl.user.role}</span>
                        <div className="text-[12px] text-[var(--admin-muted)]">{pl.user.email || phoneView(pl.user.phone) || '연락처 없음'}</div>
                      </>
                    ) : (
                      <span className="adm-badge orange">연결 전</span>
                    )}
                  </td>
                  <td className="r">{pl.tally.paidCount}건 · {won(pl.tally.net)}</td>
                  <td><AdminSwitch checked={pl.isActive} disabled={busy} onChange={(v) => patchPlanner(pl.id, { isActive: v })} /></td>
                  <td className="r whitespace-nowrap">
                    <div className="flex items-center justify-end gap-1.5">
                      {pl.user ? (
                        <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={async () => {
                          if (await adminConfirm({ title: `${pl.name} 플래너 계정 연결을 풀까요?`, description: '그 계정은 일반 회원으로 돌아가고 빌지 화면을 못 써요. 넘긴 빌지·판매 기록은 그대로예요.', confirmText: '연결 풀기' })) plannerPost(pl.id, 'unlink', {}, '연결을 풀었어요');
                        }}>연결 풀기</button>
                      ) : (
                        <>
                          <button type="button" className="adm-btn weak sm" onClick={() => copy(`${origin()}/planner/${pl.accessToken}`, `${pl.name} 플래너 초대 링크`)}>초대 링크 복사</button>
                          <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={() => setLinking(linking === pl.id ? null : pl.id)}>계정 직접 연결</button>
                          <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={async () => {
                            if (await adminConfirm({ title: `${pl.name} 초대 링크를 새로 만들까요?`, description: '지금 링크는 바로 못 쓰게 돼요.', confirmText: '새로 만들기' })) patchPlanner(pl.id, { rotateToken: true });
                          }}>새 링크</button>
                        </>
                      )}
                    </div>
                  </td>
                </tr>,
                linking === pl.id ? (
                  <tr key={`${pl.id}-link`}>
                    <td colSpan={6} style={{ background: 'var(--admin-bg, #F7F8FA)' }}>
                      <UserLinkForm busy={busy} onCancel={() => setLinking(null)} onPick={(u) => plannerPost(pl.id, 'link', { userId: u.id }, `${u.name} 계정을 ${pl.name} 플래너로 연결했어요`)} />
                    </td>
                  </tr>
                ) : null,
              ])}
            </tbody>
          </table>
        </AdminTableScroll>
      )}
      <div className="space-y-2 p-5">
        <b className="text-[14px]">플래너 넣기</b>
        <textarea className="adm-input adm-textarea" value={text} onChange={(e) => setText(e.target.value)} placeholder={'한 줄에 한 명 — 이름 [휴대폰]\n김하늘 010-1234-5678\n이바다'} />
        <div className="flex items-center gap-2">
          <button type="button" className="adm-btn primary sm" disabled={busy || !text.trim()} onClick={add}>넣기</button>
          <span className="text-[12px] text-[var(--admin-muted)]">넣으면 플래너마다 초대 링크가 생겨요. 플래너가 링크를 열고 로그인하면 그 계정이 플래너 계정이 되고, 빌지를 넘기면 그 플래너 판매로 잡혀요.</span>
        </div>
      </div>
    </AdminListCard>
  );
}

/** 계정 직접 연결 — 업체가 플래너의 프리티풀 계정(이메일·휴대폰)을 알려 줬을 때. 일반 회원이면 플래너로 바뀐다 */
function UserLinkForm({ busy, onCancel, onPick }: { busy: boolean; onCancel: () => void; onPick: (u: { id: string; name: string }) => void }) {
  const [q, setQ] = useState('');
  const [users, setUsers] = useState<Array<{ id: string; name: string; email: string | null; phone: string | null; role: string; salesPlanner: { id: string; name: string } | null }> | null>(null);
  useEffect(() => {
    if (q.trim().length < 2) { setUsers(null); return; }
    const t = window.setTimeout(async () => {
      try {
        const r = await adminFetch('GET', `/api/v1/admin/planner-sales/users?q=${encodeURIComponent(q.trim())}`, undefined, { cache: false });
        setUsers(r.users);
      } catch { setUsers([]); }
    }, 250);
    return () => window.clearTimeout(t);
  }, [q]);
  return (
    <div className="space-y-2 py-1">
      <FormRow>
        <b>계정 직접 연결</b>
        <input className="adm-input sm" style={{ width: 260 }} placeholder="이름 · 이메일 · 휴대폰 4자리 이상" value={q} onChange={(e) => setQ(e.target.value)} aria-label="계정 찾기" autoFocus />
        <button type="button" className="adm-btn ghost sm" onClick={onCancel}>닫기</button>
        <span className="text-[12px] text-[var(--admin-muted)]">일반 회원이면 플래너 계정으로 바뀌어요(사회자·관리자 계정은 그대로 붙이기만).</span>
      </FormRow>
      {users && (
        <FormRow>
          {users.length === 0 && <span className="text-[12px] text-[var(--admin-muted)]">찾는 계정이 없어요</span>}
          {users.map((u) => (
            <button key={u.id} type="button" className="adm-chip" disabled={busy || !!u.salesPlanner} title={u.salesPlanner ? `이미 ${u.salesPlanner.name} 플래너로 연결됨` : undefined} onClick={() => onPick(u)}>
              {u.name} · {u.email || phoneView(u.phone) || '연락처 없음'} · {u.role}{u.salesPlanner ? ' (연결됨)' : ''}
            </button>
          ))}
        </FormRow>
      )}
    </div>
  );
}
