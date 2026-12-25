'use client';

import { useState } from 'react';
import Link from 'next/link';
import toast from 'react-hot-toast';
import { adminConfirm } from '../_components/adminDialog';
import { adminFetch } from '../_components/adminFetch';
import { AdminBillModal } from '../_components/AdminBillModal';
import { formatKstDateTime, formatPhone, formatYmd, kstYmd, type AdminEvent } from '../_components/adminEvent';
import { copyText, ErrorNote, failText, Foot, Hb, Info, Sec, Stats, Tag, won, type Tone } from '../_components/ad3/bits';
import { EventCell, EventInfo, PartyCell, PartyInfo } from '../_components/ad3/cells';
import { Ctl, CtlExcel, CtlRange, CtlRows, CtlSearch, rangeText } from '../_components/ad3/controls';
import { exportRowsToXls, fetchAllAdminRows, formatExportDate } from '../_components/ad3/excel';
import { useAdList, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { PAY_SORTS, sortHead } from '../_components/ad3/paySort';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols } from '../_components/ad3/table';

/* 정산 내역 — 기본은 '정산 대기'. 정산하기 → 사회자 알림 → 빌지(명세서) 창이 바로 뜬다(261005 사장). */

interface Row {
  id: string;
  paymentId: string;
  proProfileId: string;
  amount: number;
  platformFee: number;
  netAmount: number;
  status: 'pending' | 'settled' | 'cancelled';
  settledAt: string | null;
  note: string | null;
  createdAt: string;
  proProfile: { id: string; user: { id: string; name: string; email: string } };
  payment: {
    id: string;
    amount: number;
    method?: string | null;
    createdAt: string;
    /** 결제일(입금일) — 가상계좌는 입금 확인 시각(261026). 옛 서버면 없음 → createdAt */
    paidAt?: string;
    /** 'refunded' 면 정산 로그가 '대기'여도 고객에게 돌려준 돈(261026) */
    status?: string;
    refundAmount?: number | null;
    refundedAt?: string | null;
    user: { id: string; name: string; phone?: string | null };
    customerPhone?: string | null;
    quotations: { title: string; eventDate: string | null }[];
    event?: AdminEvent;
  };
  settledBy: { id: string; name: string } | null;
}
type Summary = { pendingCount: number; pendingAmount: number; settledCount: number; settledAmount: number };

const STATUS: Record<string, [string, Tone]> = { pending: ['정산 대기', 'orange'], settled: ['정산 완료', 'green'], cancelled: ['취소', 'gray'] };
const statusOf = (s: string): [string, Tone] => STATUS[s] || [s, 'gray'];

/** 행사 — 새 서버는 event 를 주고, 옛 서버면 견적 제목·날짜로 */
function eventOf(it: Row): AdminEvent {
  const quote = it.payment?.quotations?.[0];
  const e = it.payment?.event;
  return {
    title: e?.title || quote?.title || null,
    kind: e?.kind || null,
    date: e?.date || (quote?.eventDate ? String(quote.eventDate).slice(0, 10) : null),
    time: e?.time || null,
    location: e?.location || null,
  };
}
const paidAtOf = (it: Row) => it.payment?.paidAt || it.payment?.createdAt || null;
const phoneOf = (it: Row) => it.payment?.customerPhone || it.payment?.user?.phone || null;
const refunded = (it: Row) => it.payment?.status === 'refunded';
const refundLine = (it: Row) => `${won(it.payment.refundAmount ?? it.payment.amount)} 환불${it.payment.refundedAt ? ` · ${formatYmd(kstYmd(it.payment.refundedAt))}` : ''}`;

const getId = (r: Row) => r.id;
const DEFAULTS = { status: 'pending', q: '', sort: 'paid_desc', from: '', to: '', open: '' };

export default function AdminSettlementsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q, sort, from, to } = url;
  const range = { from, to };
  const [busy, setBusy] = useState<string | null>(null);
  /** 정산 명세서(빌지) 창 — 정산하기 뒤 바로(fresh), 줄의 '빌지'로 다시 */
  const [bill, setBill] = useState<{ id: string; fresh: boolean } | null>(null);

  const params = (page: number, limit: number) => {
    const sp = new URLSearchParams({ page: String(page), limit: String(limit), sort });
    if (status !== 'all') sp.set('status', status);
    if (from) sp.set('startDate', from);
    if (to) sp.set('endDate', to);
    if (q) sp.set('search', q);
    return sp.toString();
  };
  const key = [status, q, sort, from, to].join('|');
  const list = useAdList<Row, Summary>({
    key,
    getId,
    load: async (page, limit) => {
      const d = await adminFetch('GET', `/api/v1/admin/settlements?${params(page, limit)}`);
      return { rows: d.data || [], total: d.meta?.total ?? 0, hasMore: d.meta?.hasMore, extra: d.summary };
    },
  });
  const view = useOpenRow(list, getId, link);
  const sum = list.extra || { pendingCount: 0, pendingAmount: 0, settledCount: 0, settledAmount: 0 };
  const filtered = status !== 'all' || !!from || !!to;

  const settle = async (it: Row) => {
    if (!(await adminConfirm({ title: '정산을 마쳤나요?', description: `${it.proProfile?.user?.name || '사회자'}님에게 ${won(it.netAmount)}을 보냈다고 표시하고, 알림도 보내요.`, confirmText: '정산 완료' }))) return;
    setBusy(it.id);
    try {
      await adminFetch('POST', `/api/v1/admin/settlements/${it.id}/settle`, {});
      toast.success('정산 완료로 바꿨어요');
      if (view.id === it.id && status === 'pending') view.close();
      await list.reload();
      setBill({ id: it.id, fresh: true });
    } catch (e) {
      toast.error(failText(e, '정산 완료로 바꾸지 못했어요'));
    } finally {
      setBusy(null);
    }
  };
  const unsettle = async (it: Row) => {
    if (!(await adminConfirm({ title: '정산을 되돌릴까요?', description: '다시 ‘정산 대기’로 돌아가요. 이미 보낸 돈은 바뀌지 않아요.', confirmText: '되돌리기' }))) return;
    setBusy(it.id);
    try {
      await adminFetch('POST', `/api/v1/admin/settlements/${it.id}/unsettle`, {});
      toast.success('정산 대기로 되돌렸어요');
      if (view.id === it.id && status === 'settled') view.close();
      await list.reload();
    } catch (e) {
      toast.error(failText(e, '되돌리지 못했어요'));
    } finally {
      setBusy(null);
    }
  };
  // 환불된 결제는 정산하기 없음(서버도 막는다) · 취소된 줄은 되돌리기 없음
  const canSettle = (it: Row) => it.status === 'pending' && !refunded(it);

  const { cols, control: colControl } = useCols<Row>('settlements', [
    { key: 'who', head: '사회자 · 고객', sk: 'two', cell: (it) => <PartyCell pro={it.proProfile?.user?.name} customer={it.payment?.user?.name} phone={phoneOf(it)} sm={`정산액 ${won(it.netAmount)}`} /> },
    { key: 'event', head: '행사', w: '25%', p: 3, sk: 'two', sort: sortHead('event', sort, (v) => setUrl({ sort: v })), cell: (it) => <EventCell ev={eventOf(it)} /> },
    {
      key: 'paid', head: '결제일', w: 108, p: 4, sk: 'two', sort: sortHead('paid', sort, (v) => setUrl({ sort: v })),
      cell: (it) => {
        const at = paidAtOf(it);
        if (!at) return <span className="ad3-c2" style={{ margin: 0 }}>—</span>;
        const when = formatKstDateTime(at);
        const cut = when.lastIndexOf(' ');
        return <><span className="ad3-c1 ad3-num">{when.slice(0, cut)}</span><span className="ad3-c2">{[when.slice(cut + 1), it.payment?.method].filter(Boolean).join(' · ')}</span></>;
      },
    },
    { key: 'amount', head: '결제 금액', w: 116, p: 5, align: 'r', sk: 'two', cell: (it) => <><span className="ad3-c1 ad3-num">{won(it.amount)}</span><span className="ad3-c2">수수료 {won(it.platformFee)}</span></> },
    { key: 'net', head: '정산액', help: '결제 금액에서 플랫폼 수수료를 뺀, 사회자에게 보낼 돈이에요.', w: 106, p: 2, align: 'r', sk: 'one', cell: (it) => <span className="ad3-c1 b ad3-num">{won(it.netAmount)}</span> },
    {
      key: 'status', head: '상태', w: 98, p: 2, align: 'c', sk: 'tag',
      cell: (it) => { const [label, tone] = statusOf(it.status); return <><Tag tone={tone}>{label}</Tag>{refunded(it) ? <span className="ad3-c2" style={{ color: 'var(--a-red)' }} title={refundLine(it)}>결제 환불됨</span> : it.settledAt && <span className="ad3-c2 ad3-num">{formatYmd(kstYmd(it.settledAt))}</span>}</>; },
    },
    {
      key: 'act', name: '빌지 · 정산하기', w: 138, align: 'r', sk: 'tag',
      cell: (it) => (
        <span className="ad3-acts r">
          <Hb size="sm" tone="line" title="정산 명세서 · 카카오톡으로 이미지 보내기" onClick={() => setBill({ id: it.id, fresh: false })}>빌지</Hb>
          {canSettle(it) && <Hb size="sm" tone="blue" busy={busy === it.id} onClick={() => void settle(it)}>정산하기</Hb>}
          {it.status === 'settled' && <Hb size="sm" tone="line" busy={busy === it.id} onClick={() => void unsettle(it)}>되돌리기</Hb>}
        </span>
      ),
    },
  ]);

  const excel = async () => {
    const rows = await fetchAllAdminRows<Row>({
      fetchPage: async (page, limit) => {
        const d = await adminFetch('GET', `/api/v1/admin/settlements?${params(page, limit)}`, undefined, { cache: false });
        return { rows: d.data || [], total: d.meta?.total, hasMore: d.meta?.hasMore };
      },
    });
    if (!rows.length) return 0;
    exportRowsToXls('admin-settlements', '정산 관리', rows, [
      { header: '순번', value: (_, i) => i + 1 },
      { header: '정산ID', value: (r) => r.id },
      { header: '결제ID', value: (r) => r.paymentId },
      { header: '사회자', value: (r) => r.proProfile?.user?.name || '' },
      { header: '사회자이메일', value: (r) => r.proProfile?.user?.email || '' },
      { header: '고객', value: (r) => r.payment?.user?.name || '' },
      { header: '고객연락처', value: (r) => formatPhone(phoneOf(r)) },
      { header: '행사', value: (r) => eventOf(r).title },
      { header: '행사 종류', value: (r) => eventOf(r).kind },
      { header: '행사일', value: (r) => formatExportDate(eventOf(r).date) },
      { header: '행사 시간', value: (r) => eventOf(r).time || '' },
      { header: '행사 장소', value: (r) => eventOf(r).location },
      { header: '결제일', value: (r) => formatExportDate(paidAtOf(r), true) },
      { header: '결제 수단', value: (r) => r.payment?.method || '' },
      { header: '금액', value: (r) => r.amount },
      { header: '플랫폼수수료', value: (r) => r.platformFee },
      { header: '정산액', value: (r) => r.netAmount },
      { header: '상태', value: (r) => statusOf(r.status)[0] },
      { header: '정산일', value: (r) => formatExportDate(r.settledAt, true) },
      { header: '결제 환불', value: (r) => (refunded(r) ? Number(r.payment.refundAmount ?? r.payment.amount) : '') },
      { header: '처리자', value: (r) => r.settledBy?.name || '' },
      { header: '메모', value: (r) => r.note || '' },
      { header: '생성일', value: (r) => formatExportDate(r.createdAt, true) },
    ]);
    return rows.length;
  };

  const it = view.row;

  return (
    <>
      <Split
        viewKey={key}
        count={list.total}
        onReset={() => setUrl({ ...DEFAULTS, open: url.open })}
        chips={[
          { key: 'status', label: status === 'all' ? '전체' : statusOf(status)[0], onClear: status === 'pending' ? undefined : () => setUrl({ status: 'pending' }) },
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
          rangeText(range) && { key: 'range', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
          sort !== 'paid_desc' && { key: 'sort', label: PAY_SORTS.find((s) => s.value === sort)?.label, onClear: () => setUrl({ sort: 'paid_desc' }) },
        ]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 연락처 · 행사" /></Ctl>
            <Ctl title="상태">
              <CtlRows
                label="정산 상태"
                value={status}
                options={[
                  { value: 'pending', label: '정산 대기', n: list.extra ? sum.pendingCount.toLocaleString('ko-KR') : null },
                  { value: 'settled', label: '정산 완료', n: list.extra ? sum.settledCount.toLocaleString('ko-KR') : null },
                  { value: 'cancelled', label: '취소' },
                  { value: 'all', label: '전체' },
                ]}
                onChange={(v) => setUrl({ status: v })}
              />
            </Ctl>
            <Ctl title="순서"><CtlRows label="순서" value={sort} options={PAY_SORTS} onChange={(v) => setUrl({ sort: v })} /></Ctl>
            <Ctl title="결제한 날"><CtlRange value={range} onChange={(r) => setUrl(r)} /></Ctl>
            {colControl}
            <Ctl title="내려받기" help="지금 거르기 그대로 모두 받아요."><CtlExcel run={excel} /></Ctl>
          </>
        }
        detail={it && (
          <Detail
            id={it.id}
            title="정산 상세"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            foot={
              <Foot>
                <button type="button" onClick={() => setBill({ id: it.id, fresh: false })}>빌지 보기</button>
                {canSettle(it) && <button type="button" className="main" disabled={busy === it.id} onClick={() => void settle(it)}>정산하기</button>}
                {it.status === 'settled' && <button type="button" disabled={busy === it.id} onClick={() => void unsettle(it)}>되돌리기</button>}
              </Foot>
            }
          >
            <div className="ad3-hero">
              <div>
                <p className="ad3-hero-s" style={{ margin: 0 }}>{it.proProfile?.user?.name || '사회자'}님에게 {it.status === 'settled' ? '보낸' : '보낼'} 돈</p>
                <p className="ad3-money">{it.netAmount.toLocaleString('ko-KR')}<small>원</small></p>
              </div>
              <Tag tone={statusOf(it.status)[1]}>{statusOf(it.status)[0]}</Tag>
            </div>
            {refunded(it) && <p className="ad3-note bad" style={{ marginBottom: 16 }}>고객에게 돌려준 결제예요 · {refundLine(it)}</p>}
            <Sec title="금액">
              <Info
                rows={[
                  ['결제 금액', <span key="a" className="ad3-num">{won(it.amount)}</span>],
                  ['수수료', <span key="f" className="ad3-num">-{won(it.platformFee)}</span>],
                  ['정산액', <b key="n" className="ad3-num">{won(it.netAmount)}</b>],
                  ['결제일', paidAtOf(it) && [formatKstDateTime(paidAtOf(it)), it.payment?.method].filter(Boolean).join(' · ')],
                  ['보낸 날', it.settledAt && [formatKstDateTime(it.settledAt), it.settledBy?.name].filter(Boolean).join(' · ')],
                  ['결제 번호', <button key="id" type="button" className="ad3-link" onClick={() => void copyText(it.paymentId, '결제 번호를 복사했어요')}>{it.paymentId}</button>],
                ]}
              />
            </Sec>
            <Sec title="거래" right={<Link className="ad3-hb sm" href={`/admin/payments?q=${encodeURIComponent(it.payment?.user?.name || '')}`}>결제 보기</Link>}>
              <PartyInfo pro={it.proProfile?.user?.name} customer={it.payment?.user?.name} phone={phoneOf(it)} more={[['사회자 이메일', it.proProfile?.user?.email]]} />
            </Sec>
            <Sec title="행사"><EventInfo ev={eventOf(it)} /></Sec>
            {it.note && <Sec title="메모"><p className="ad3-note">{it.note}</p></Sec>}
          </Detail>
        )}
      >
        <Stats
          loading={list.loading}
          items={[
            { label: '정산 대기', value: sum.pendingCount, unit: '건', tone: 'orange', help: '아직 사회자에게 보내지 않은 정산이에요.' },
            { label: '보낼 돈', value: sum.pendingAmount, unit: '원' },
            { label: '정산 완료', value: sum.settledCount, unit: '건' },
            { label: '보낸 돈', value: sum.settledAmount, unit: '원' },
          ]}
        />
        <ErrorNote error={list.error} what="정산을" onRetry={list.reload} />
        <Table
          list={list}
          cols={cols}
          getId={getId}
          openId={view.id}
          onOpen={view.open}
          rowLabel={(r) => `${r.proProfile?.user?.name || '사회자'} 정산 ${won(r.netAmount)}`}
          empty={q
            ? { title: `‘${q}’에 맞는 정산이 없어요`, desc: filtered ? '이미 정산했을 수 있어요. 상태와 기간을 풀고 다시 찾아볼까요?' : '이름이나 연락처를 다시 확인해 주세요', ...(filtered ? { action: '전체에서 다시 찾기', onAction: () => setUrl({ status: 'all', from: '', to: '' }) } : {}) }
            : { title: status === 'pending' ? '보낼 정산이 없어요' : '정산이 없어요', ...(filtered ? { action: '모두 보기', onAction: () => setUrl({ status: 'all', from: '', to: '' }) } : {}) }}
        />
        <More list={list} />
      </Split>
      <AdminBillModal id={bill?.id || null} fresh={bill?.fresh} onClose={() => setBill(null)} />
    </>
  );
}
