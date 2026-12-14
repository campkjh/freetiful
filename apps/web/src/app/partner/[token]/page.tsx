'use client';

/**
 * 제휴 업체 관리자 판매 현황(261214) — /partner/<업체 링크>. 읽기만.
 * 달마다: 플래너별 빌지 · 입금 확인 · 판매 금액 · 판매수수료 + 빌지 목록. 정산 = 매월 말일 마감, 익월 10일 지급.
 * 지난달 입금을 이번 달에 환불하면 이번 달 수수료에서 깎인다(서버 sales.rules monthLedger).
 */
import { useCallback, useEffect, useState } from 'react';
import { useParams } from 'next/navigation';
import { errMsg, salesApi, type PartnerHome } from '@/lib/api/sales.api';
import { ASSIGN_LABEL, Badge, SalesStyles, dateLabel, kstShort, monthLabel, shiftMonth, statusView, won } from '@/components/sales/salesUi';

export default function PartnerPage() {
  const { token } = useParams<{ token: string }>();
  const [month, setMonth] = useState<string | undefined>(undefined);
  const [data, setData] = useState<PartnerHome | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const load = useCallback(async (m?: string) => {
    setLoading(true);
    try {
      setData(await salesApi.partnerHome(token, m));
      setError(null);
    } catch (e) {
      setError(errMsg(e, '불러오지 못했어요'));
    } finally {
      setLoading(false);
    }
  }, [token]);
  useEffect(() => { load(month); }, [load, month]);

  if (error && !data) {
    return (
      <div className="sl-root white">
        <SalesStyles />
        <div className="sl-page sl-center" style={{ paddingTop: 120 }}>
          <p className="sl-h1">링크를 열 수 없어요</p>
          <p className="sl-sub">{error}<br />프리티풀 담당자에게 링크를 다시 받아 주세요.</p>
        </div>
      </div>
    );
  }
  if (!data) {
    return <div className="sl-root"><SalesStyles /><div className="sl-page"><p className="sl-sub" style={{ paddingTop: 60, textAlign: 'center' }}>불러오는 중…</p></div></div>;
  }
  const s = data.summary;
  const thisMonth = (() => { const t = new Date(Date.now() + 9 * 3600 * 1000); return `${t.getUTCFullYear()}-${String(t.getUTCMonth() + 1).padStart(2, '0')}`; })();
  const [y, mo] = data.month.split('-').map(Number);
  const payDay = `${mo === 12 ? y + 1 : y}년 ${mo === 12 ? 1 : mo + 1}월 10일`;

  return (
    <div className="sl-root">
      <SalesStyles />
      <div className="sl-page" style={{ maxWidth: 720, opacity: loading ? 0.6 : 1, transition: 'opacity .15s' }}>
        <p className="sl-eyebrow">프리티풀 제휴 판매 현황</p>
        <div style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between', gap: 12, flexWrap: 'wrap' }}>
          <p className="sl-h1">{data.partner.name}</p>
          <div className="sl-month" aria-label="달 고르기">
            <button type="button" aria-label="이전 달" onClick={() => setMonth(shiftMonth(data.month, -1))}>‹</button>
            <span>{monthLabel(data.month)}</span>
            <button type="button" aria-label="다음 달" disabled={data.month >= thisMonth} onClick={() => setMonth(shiftMonth(data.month, 1))}>›</button>
          </div>
        </div>

        <div className="sl-sec">
          <div className="sl-stats" style={{ gridTemplateColumns: 'repeat(2, 1fr)' }}>
            <div className="sl-stat"><p>입금 확인</p><p>{s.paidCount}<small>건</small> <small style={{ fontWeight: 500 }}>/ 빌지 {s.sent}건</small></p></div>
            <div className="sl-stat"><p>판매 금액(환불 뺌)</p><p>{won(s.net)}</p></div>
            <div className="sl-stat"><p>판매수수료 {data.partner.commissionRate}%</p><p style={{ color: '#1B64DA' }}>{won(s.commission)}</p></div>
            <div className="sl-stat"><p>지급 예정일</p><p style={{ fontSize: 17 }}>{payDay}</p></div>
          </div>
          {s.refunds > 0 && <p className="sl-note">이 달 환불 {won(s.refunds)} — 환불한 금액만큼 수수료를 다시 계산해 이 달 정산에서 뺐어요.</p>}
        </div>

        <div className="sl-sec">
          <div className="sl-sec-title"><span>플래너별 판매</span></div>
          <div className="sl-card" style={{ padding: '8px 14px', overflowX: 'auto' }}>
            {data.planners.length === 0 ? <p className="sl-empty">등록된 플래너가 없어요</p> : (
              <table className="sl-table">
                <thead>
                  <tr><th>플래너</th><th className="r">빌지</th><th className="r">입금 확인</th><th className="r">판매 금액</th><th className="r">수수료</th></tr>
                </thead>
                <tbody>
                  {data.planners.map((p) => (
                    <tr key={p.id}>
                      <td><b style={{ fontWeight: 600 }}>{p.name}</b></td>
                      <td className="r">{p.sent}</td>
                      <td className="r">{p.paidCount}</td>
                      <td className="r">{won(p.net)}</td>
                      <td className="r">{won(p.commission)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
        </div>

        <div className="sl-sec">
          <div className="sl-sec-title"><span>이 달 빌지</span><span style={{ fontSize: 14, color: '#8B95A1', fontWeight: 500 }}>{data.orders.length}건</span></div>
          {data.orders.length === 0 ? <div className="sl-card sl-empty">이 달 빌지가 없어요</div> : data.orders.map((o) => {
            const st = statusView(o.status, o.refundAmount);
            return (
              <div key={o.code} className="sl-item">
                <div className="sl-item-top">
                  <span className="sl-item-name">{o.customerName} <span style={{ fontSize: 14, fontWeight: 500, color: '#8B95A1' }}>· {o.plannerName}</span></span>
                  <Badge tone={st.tone}>{st.label}</Badge>
                </div>
                <p className="sl-item-meta">{dateLabel(o.weddingDate)} · {o.venue}<br />빌지 {kstShort(o.createdAt)}{o.paidAt ? ` · 입금 확인 ${kstShort(o.paidAt)}` : ''}</p>
                <p className="sl-item-amount">{won(o.amount)}{o.refundAmount > 0 ? ` (환불 ${won(o.refundAmount)})` : ''}{o.commission ? ` · 수수료 ${won(o.commission)}` : ''}</p>
                {(o.status === 'paid' || o.status === 'refunded') && <p className="sl-item-meta" style={{ marginTop: 4 }}>{ASSIGN_LABEL[o.assignStatus] ?? o.assignStatus}{o.assignedProName ? ` · ${o.assignedProName}` : ''}</p>}
              </div>
            );
          })}
        </div>
        <p className="sl-note">매월 말일 기준 입금 확인된 건으로 정산을 마감하고, 익월 10일까지 판매수수료를 보내 드려요. 고객 환불이 생기면 환불 비율만큼 수수료를 다시 계산해 다음 정산에서 빼요.</p>
      </div>
    </div>
  );
}
