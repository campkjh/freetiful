'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import { adminFetch } from '../_components/adminFetch';
import { AdminMoneyCalendar, type MoneySummary } from '../_components/AdminMoneyCalendar';
import { RollingNumber } from '../_components/AdminNumber';
import { daysBetween, formatKstDateTime, formatPhone, formatYmd, kstToday, kstYmd, type AdminEvent } from '../_components/adminEvent';
import { copyText, ErrorNote, Foot, Info, Sec, Tag, won, type Tone } from '../_components/ad3/bits';
import { EventCell, EventInfo, PartyCell, PartyInfo } from '../_components/ad3/cells';
import { Ctl, CtlExcel, CtlRange, CtlRows, CtlSearch, rangeText } from '../_components/ad3/controls';
import { exportRowsToXls, fetchAllAdminRows, formatExportDate } from '../_components/ad3/excel';
import { useAdList, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { PAY_SORTS, sortHead } from '../_components/ad3/paySort';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols } from '../_components/ad3/table';

/* 결제 조회 — 왼쪽(상태 · 순서 · 기간)을 바꾸면 달력과 표가 바로 따라온다. 줄을 누르면 오른쪽에서 상세가 밀려 나온다.
 * 칸은 정산 내역과 같다(261004 사장 '결제조회도 정산내역이랑 동일하게'). */

/** 환불 가능 기간 — 서버가 cancelPayment 와 같은 함수(refund-policy.ts)로 계산해 준다(완료 결제만) */
type RefundVerdict =
  | { ok: true; day: number; rate: 100 | 50; until: string }
  | { ok: false; day: number; reason: 'event_within_7' | 'expired' };

interface Payment {
  id: string;
  amount: number;
  status: string;
  method?: string | null;
  userName: string | null;
  proName: string | null;
  /** 결제 시 입력받은 연락처 우선, 없으면 계정 번호 */
  customerPhone?: string | null;
  createdAt: string;
  /** 입금일(환불 규정 기준일) — 가상계좌는 입금 확인 시각 */
  paidAt?: string;
  /** 입금일로부터 며칠 지났나(0 = 오늘, KST) */
  elapsedDays?: number;
  event?: AdminEvent;
  refund?: RefundVerdict | null;
  refundAmount?: number | null;
  refundReason?: string | null;
  refundedAt?: string | null;
  settlement?: { status: 'pending' | 'settled' | 'cancelled'; settledAt: string | null } | null;
}

const STATUS: Record<string, [string, Tone]> = {
  completed: ['완료', 'green'],
  waiting_for_deposit: ['입금 대기', 'orange'],
  pending: ['대기', 'orange'],
  failed: ['실패', 'red'],
  refunded: ['환불', 'gray'],
  escrowed: ['보관', 'blue'],
  settled: ['정산됨', 'blue'],
};
const statusOf = (s: string): [string, Tone] => STATUS[s] || [s, 'gray'];
const FILTERS = [{ value: 'all', label: '전체' }, ...['completed', 'waiting_for_deposit', 'pending', 'failed', 'refunded'].map((v) => ({ value: v, label: STATUS[v][0] }))];
const SETTLE: Record<string, string> = { pending: '정산 대기', settled: '정산 완료', cancelled: '정산 취소' };
const BLOCK: Record<string, string> = { expired: '입금 7일 지남', event_within_7: '행사가 입금 7일 이내' };
const RULE = '플랫폼 환불 규정 제1조예요.\n입금한 날부터 4일 안이면 전액, 5~7일이면 50%, 그 뒤에는 환불할 수 없어요.\n행사일이 입금 7일 안이거나 사전 미팅을 했다면 환불할 수 없어요(사전 미팅은 시스템이 몰라요).';

const paidAtOf = (p: Payment) => p.paidAt || p.createdAt;
/** 입금일로부터 며칠 지났나 — 옛 서버면 결제 시각으로 계산 */
const elapsedOf = (p: Payment) => p.elapsedDays ?? daysBetween(kstYmd(paidAtOf(p)), kstToday());
const elapsedText = (n: number) => (n <= 0 ? '오늘' : `${n}일 지남`);

/** 환불 — 지금 고객이 취소하면 몇 %, 언제까지 / 이미 환불된 건 얼마 · 언제 */
function refundOf(p: Payment): { label: string; tone: Tone; sub: string } | null {
  if (p.status === 'refunded') {
    const amt = p.refundAmount ?? p.amount;
    const rate = p.amount ? Math.round((amt / p.amount) * 100) : 0;
    const when = p.refundedAt ? ` · ${formatYmd(kstYmd(p.refundedAt))}` : '';
    return { label: '환불 완료', tone: 'gray', sub: `${won(amt)}${rate && rate !== 100 ? ` (${rate}%)` : ''}${when}` };
  }
  const r = p.refund;
  if (!r) return null;
  if ('reason' in r) return { label: '환불 불가', tone: 'gray', sub: BLOCK[r.reason] || '' };
  const left = daysBetween(kstToday(), r.until);
  return {
    label: r.rate === 100 ? '전액 환불 가능' : '50% 환불 가능',
    tone: r.rate === 100 ? 'green' : 'orange',
    sub: left <= 0 ? '오늘까지' : `${formatYmd(r.until).split(' ')[0]}까지 · ${left}일 남음`,
  };
}

const getId = (p: Payment) => p.id;
const DEFAULTS = { status: 'all', q: '', sort: 'paid_desc', from: '', to: '', open: '' };

export default function AdminPaymentsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q, sort, from, to } = url;
  const range = { from, to };

  const params = (page: number, limit: number) => {
    const sp = new URLSearchParams({ page: String(page), limit: String(limit), sort });
    if (status !== 'all') sp.set('status', status);
    if (from) sp.set('startDate', from);
    if (to) sp.set('endDate', to);
    if (q) sp.set('search', q);
    return sp.toString();
  };
  const key = [status, q, sort, from, to].join('|');
  const list = useAdList<Payment>({
    key,
    getId,
    load: async (page, limit) => {
      const d = await adminFetch('GET', `/api/v1/admin/payments?${params(page, limit)}`);
      return { rows: d.data || [], total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link);

  /** 위 달력 — 홈과 같은 날마다 결제 완료(서버 money-summary). 못 받으면 달력만 안 보인다 */
  const [money, setMoney] = useState<MoneySummary | null | 'error'>(null);
  useEffect(() => {
    let alive = true;
    adminFetch('GET', '/api/v1/admin/money-summary', undefined, { cache: false })
      .then((d: any) => { if (alive) setMoney(Array.isArray(d?.daily) && d?.today ? d : 'error'); })
      .catch(() => { if (alive) setMoney('error'); });
    return () => { alive = false; };
  }, []);
  // 날짜를 누르면 그날 결제만, 고른 날을 다시 누르면 전체
  const picked = from && from === to ? from : null;
  const pickDay = (day: string) => setUrl(picked === day ? { from: '', to: '' } : { from: day, to: day });
  const month = money && money !== 'error' ? { no: Number(money.thisMonth.split('-')[1]), sum: money.daily.filter((d) => d.date.startsWith(money.thisMonth)).reduce((a, d) => a + d.income, 0) } : null;

  const shown = list.rows.reduce((a, p) => a + (p.amount || 0), 0);
  const filtered = status !== 'all' || !!from || !!to;

  const { cols, control: colControl } = useCols<Payment>('payments', [
    { key: 'who', head: '사회자 · 고객', sk: 'two', cell: (p) => <PartyCell pro={p.proName} customer={p.userName} phone={p.customerPhone} sm={`${won(p.amount)} · ${formatYmd(kstYmd(paidAtOf(p)))}`} /> },
    { key: 'event', head: '행사', w: '27%', p: 3, sk: 'two', sort: sortHead('event', sort, (v) => setUrl({ sort: v })), cell: (p) => <EventCell ev={p.event} /> },
    { key: 'amount', head: '금액', w: 104, p: 2, align: 'r', sk: 'two', cell: (p) => <><span className="ad3-c1 b ad3-num">{won(p.amount)}</span>{p.method && <span className="ad3-c2">{p.method}</span>}</> },
    {
      key: 'paid', head: '결제일', w: 108, p: 2, sk: 'two', sort: sortHead('paid', sort, (v) => setUrl({ sort: v })),
      cell: (p) => { const when = formatKstDateTime(paidAtOf(p)); const cut = when.lastIndexOf(' '); return <><span className="ad3-c1 ad3-num">{when.slice(0, cut)}</span><span className="ad3-c2">{when.slice(cut + 1)} · {elapsedText(elapsedOf(p))}</span></>; },
    },
    {
      key: 'refund', head: '환불', help: RULE, w: 152, p: 4, sk: 'two',
      cell: (p) => { const r = refundOf(p); return r ? <><Tag sm tone={r.tone}>{r.label}</Tag><span className="ad3-c2" title={p.refundReason || undefined}>{[r.sub, p.status === 'refunded' && p.refundReason].filter(Boolean).join(' · ')}</span></> : <span className="ad3-c2" style={{ margin: 0 }}>—</span>; },
    },
    {
      key: 'status', head: '상태', w: 88, align: 'r', sk: 'tag',
      cell: (p) => { const [label, tone] = statusOf(p.status); return <><Tag tone={tone}>{label}</Tag>{p.settlement && p.status !== 'refunded' && <span className="ad3-c2">{SETTLE[p.settlement.status] || p.settlement.status}</span>}</>; },
    },
  ]);

  const excel = async () => {
    const rows = await fetchAllAdminRows<Payment>({
      fetchPage: async (page, limit) => {
        const d = await adminFetch('GET', `/api/v1/admin/payments?${params(page, limit)}`, undefined, { cache: false });
        return { rows: d.data || [], total: d.total };
      },
    });
    if (!rows.length) return 0;
    exportRowsToXls('admin-payments', '결제 조회', rows, [
      { header: '순번', value: (_, i) => i + 1 },
      { header: '결제ID', value: (r) => r.id },
      { header: '사회자', value: (r) => r.proName || '' },
      { header: '고객', value: (r) => r.userName || '' },
      { header: '고객연락처', value: (r) => formatPhone(r.customerPhone) },
      { header: '행사', value: (r) => r.event?.title || '' },
      { header: '행사 종류', value: (r) => r.event?.kind || '' },
      { header: '행사일', value: (r) => formatExportDate(r.event?.date) },
      { header: '행사 시간', value: (r) => r.event?.time || '' },
      { header: '행사 장소', value: (r) => r.event?.location || '' },
      { header: '금액', value: (r) => r.amount },
      { header: '결제 수단', value: (r) => r.method || '' },
      { header: '상태', value: (r) => statusOf(r.status)[0] },
      { header: '결제일', value: (r) => formatExportDate(paidAtOf(r), true) },
      { header: '경과일', value: (r) => elapsedOf(r) },
      { header: '환불', value: (r) => refundOf(r)?.label || '' },
      { header: '환불 기한·내역', value: (r) => refundOf(r)?.sub || '' },
      { header: '환불 사유', value: (r) => r.refundReason || '' },
      { header: '정산', value: (r) => (r.settlement ? SETTLE[r.settlement.status] || r.settlement.status : '') },
    ]);
    return rows.length;
  };

  const p = view.row;
  const refund = p ? refundOf(p) : null;
  const back = (extra: string) => `${extra}${extra.includes('?') ? '&' : '?'}q=${encodeURIComponent(p?.userName || '')}`;

  return (
    <Split
      viewKey={key}
      count={list.total}
      onReset={() => setUrl({ ...DEFAULTS, open: url.open })}
      chips={[
        status !== 'all' && { key: 'status', label: statusOf(status)[0], onClear: () => setUrl({ status: 'all' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        rangeText(range) && { key: 'range', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
        sort !== 'paid_desc' && { key: 'sort', label: PAY_SORTS.find((s) => s.value === sort)?.label, onClear: () => setUrl({ sort: 'paid_desc' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 연락처 · 행사" /></Ctl>
          <Ctl title="상태"><CtlRows label="결제 상태" value={status} options={FILTERS} onChange={(v) => setUrl({ status: v })} /></Ctl>
          <Ctl title="순서"><CtlRows label="순서" value={sort} options={PAY_SORTS} onChange={(v) => setUrl({ sort: v })} /></Ctl>
          <Ctl title="결제한 날"><CtlRange value={range} onChange={(r) => setUrl(r)} /></Ctl>
          {colControl}
          <Ctl title="내려받기" help="지금 거르기 그대로 모두 받아요."><CtlExcel run={excel} /></Ctl>
        </>
      }
      detail={p && (
        <Detail
          id={p.id}
          title="결제 상세"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={
            <Foot>
              <Link href={back('/admin/chat-connections')}>대화 보기</Link>
              {p.settlement && <Link href={back('/admin/settlements?status=all')}>정산 보기</Link>}
            </Foot>
          }
        >
          <div className="ad3-hero">
            <div>
              <p className="ad3-money">{p.amount.toLocaleString('ko-KR')}<small>원</small></p>
              <p className="ad3-hero-s">{[p.method, formatKstDateTime(paidAtOf(p)), elapsedText(elapsedOf(p))].filter(Boolean).join(' · ')}</p>
            </div>
            <Tag tone={statusOf(p.status)[1]}>{statusOf(p.status)[0]}</Tag>
          </div>
          <Sec title="거래">
            <PartyInfo
              pro={p.proName}
              customer={p.userName}
              phone={p.customerPhone}
              more={[
                ['결제 수단', p.method],
                ['결제 번호', <button key="id" type="button" className="ad3-link" onClick={() => void copyText(p.id, '결제 번호를 복사했어요')}>{p.id}</button>],
              ]}
            />
          </Sec>
          <Sec title="행사"><EventInfo ev={p.event} /></Sec>
          {refund && (
            <Sec title="환불" help={RULE}>
              <Info rows={[['지금', <Tag key="t" tone={refund.tone}>{refund.label}</Tag>], [p.status === 'refunded' ? '금액' : '기한', refund.sub], ['까닭', p.refundReason]]} />
            </Sec>
          )}
          {p.settlement && p.status !== 'refunded' && (
            <Sec title="정산">
              <Info rows={[['상태', <Tag key="t" tone={p.settlement.status === 'settled' ? 'green' : p.settlement.status === 'pending' ? 'orange' : 'gray'}>{SETTLE[p.settlement.status] || p.settlement.status}</Tag>], ['보낸 날', p.settlement.settledAt && formatKstDateTime(p.settlement.settledAt)]]} />
            </Sec>
          )}
        </Detail>
      )}
    >
      {/* 날마다 결제 완료 — 날짜를 누르면 아래 표가 그날 결제만(261005 사장 '결제 조회도 상단에 달력') */}
      {money === null ? <div className="ad3-sk" style={{ height: 176, borderRadius: 20, marginBottom: 22 }} /> : month && money !== 'error' ? (
        <section className="ad3-paycal" aria-label="날마다 결제 완료">
          <div className="ad3-paycal-head">
            <div>
              <p className="ad3-stat-l">{month.no}월 결제 완료</p>
              <p className="ad3-money"><RollingNumber value={month.sum} /><small>원</small></p>
            </div>
            <p className={`ad3-paycal-hint ${picked ? 'on' : ''}`}>
              {picked ? `${Number(picked.slice(5, 7))}월 ${Number(picked.slice(8, 10))}일 결제만 보는 중이에요` : '날짜를 누르면 그날 결제만 봐요'}
            </p>
          </div>
          <AdminMoneyCalendar data={money} selected={picked} onPick={pickDay} />
        </section>
      ) : null}
      <ErrorNote error={list.error} what="결제를" onRetry={list.reload} />
      <div className="ad3-listtop">
        <p className="n"><b>{list.total.toLocaleString('ko-KR')}</b>건</p>
        {list.rows.length > 0 && <p className="r">{list.hasMore ? `펼친 ${list.rows.length.toLocaleString('ko-KR')}건` : '모두'} 합쳐 <b>{won(shown)}</b></p>}
      </div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(r) => `${r.userName || '고객'} ${won(r.amount)} 결제`}
        empty={q
          ? { title: `‘${q}’에 맞는 결제가 없어요`, desc: filtered ? '상태와 기간을 풀고 다시 찾아볼까요?' : '이름이나 연락처를 다시 확인해 주세요', ...(filtered ? { action: '전체에서 다시 찾기', onAction: () => setUrl({ status: 'all', from: '', to: '' }) } : {}) }
          : { title: '결제가 없어요', desc: filtered ? '다른 상태나 기간을 골라 보세요' : undefined, ...(filtered ? { action: '모두 보기', onAction: () => setUrl({ status: 'all', from: '', to: '' }) } : {}) }}
      />
      <More list={list} />
    </Split>
  );
}
