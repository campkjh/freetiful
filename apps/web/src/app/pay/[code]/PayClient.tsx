'use client';

/**
 * 고객 결제 화면(261214) — 플래너가 플래너 화면에서 빌지를 쓰고 [공유하기]로 보낸 결제 링크 /pay/<code>.
 * 견적(상품·금액·예식·담당 플래너·상세 내용) → 토스 결제위젯(카드·간편결제·계좌이체·가상계좌) → 결제 완료.
 * 토스가 successUrl(이 주소 + paymentKey·orderId·amount)로 돌려보내면 승인(confirm)하고 결과를 보여 준다.
 * 로그인 필요 없음(링크 조각이 열쇠). 가상계좌 입금 확정은 토스 웹훅이 한다(서버 SalesService.handleTossWebhook).
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { ANONYMOUS, loadTossPayments } from '@tosspayments/tosspayments-sdk';
import { errMsg, salesApi, type PublicQuote, type VirtualAccount } from '@/lib/api/sales.api';
import { CheckIcon, SalesStyles, dateLabel, kstShort, timeLabel, won } from '@/components/sales/salesUi';

export default function PayClient({ code, clientKey }: { code: string; clientKey: string }) {
  const router = useRouter();
  const sp = useSearchParams();
  const [q, setQ] = useState<PublicQuote | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [confirming, setConfirming] = useState(false);
  const [va, setVa] = useState<VirtualAccount | null>(null);
  const [failMsg, setFailMsg] = useState<string | null>(null);
  const [ready, setReady] = useState(false);
  const [paying, setPaying] = useState(false);
  const widgetsRef = useRef<any>(null);
  const confirmedRef = useRef(false);

  const load = useCallback(async () => {
    try {
      setQ(await salesApi.quote(code));
      setError(null);
    } catch (e) {
      setError(errMsg(e, '견적을 불러오지 못했어요'));
    }
  }, [code]);

  // 토스가 돌려보낸 자리 — 성공이면 승인, 실패면 안내 후 다시 결제할 수 있게
  useEffect(() => {
    const paymentKey = sp.get('paymentKey');
    const orderId = sp.get('orderId');
    const amount = Number(sp.get('amount'));
    if (paymentKey && orderId && !confirmedRef.current) {
      confirmedRef.current = true;
      setConfirming(true);
      salesApi
        .confirm(code, { paymentKey, orderId, amount })
        .then((r) => { setQ(r); setVa(r.virtualAccount ?? null); setError(null); })
        .catch(async (e) => { setFailMsg(errMsg(e, '결제 승인에 실패했어요')); await load(); })
        .finally(() => {
          setConfirming(false);
          router.replace(`/pay/${code}`, { scroll: false });
        });
      return;
    }
    if (sp.get('fail')) {
      const m = sp.get('message');
      setFailMsg(sp.get('code') === 'PAY_PROCESS_CANCELED' ? '결제를 취소했어요' : m || '결제하지 못했어요');
      router.replace(`/pay/${code}`, { scroll: false });
    }
    load();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // 결제 전 견적이면 토스 결제위젯을 그린다
  const needsWidget = q?.status === 'sent' && !confirming;
  useEffect(() => {
    if (!needsWidget || !clientKey || widgetsRef.current || !q) return;
    let cancelled = false;
    (async () => {
      try {
        const toss = await loadTossPayments(clientKey);
        const widgets = (toss as any).widgets({ customerKey: ANONYMOUS });
        if (cancelled) return;
        widgetsRef.current = widgets;
        await widgets.setAmount({ currency: 'KRW', value: q.amount });
        await Promise.all([
          widgets.renderPaymentMethods({ selector: '#sl-toss-methods', variantKey: 'DEFAULT' }),
          widgets.renderAgreement({ selector: '#sl-toss-agreement', variantKey: 'AGREEMENT' }),
        ]);
        if (!cancelled) setReady(true);
      } catch (e) {
        console.error('[toss widgets init]', e);
        if (!cancelled) setFailMsg('결제창을 불러오지 못했어요. 새로고침해 주세요.');
      }
    })();
    return () => { cancelled = true; };
  }, [needsWidget, clientKey, q]);

  const pay = async () => {
    if (paying || !widgetsRef.current || !ready || !q) return;
    setPaying(true);
    setFailMsg(null);
    try {
      const o = await salesApi.payOrder(code);
      await widgetsRef.current.requestPayment({
        orderId: o.orderId,
        orderName: o.orderName,
        successUrl: `${window.location.origin}/pay/${code}`,
        failUrl: `${window.location.origin}/pay/${code}?fail=1`,
        customerName: o.customerName || undefined,
      });
    } catch (e: any) {
      if (e?.code === 'USER_CANCEL') setFailMsg('결제를 취소했어요');
      else setFailMsg(errMsg(e, e?.message || '결제를 시작하지 못했어요'));
    } finally {
      setPaying(false);
    }
  };

  if (error && !q) {
    return (
      <div className="sl-root white">
        <SalesStyles />
        <div className="sl-page sl-center" style={{ paddingTop: 120 }}>
          <p className="sl-h1">견적을 열 수 없어요</p>
          <p className="sl-sub">{error}<br />담당 웨딩플래너에게 링크를 다시 받아 주세요.</p>
        </div>
      </div>
    );
  }
  if (!q || confirming) {
    return (
      <div className="sl-root white">
        <SalesStyles />
        <div className="sl-page sl-center" style={{ paddingTop: 140 }}>
          <p className="sl-sub">{confirming ? '결제를 확인하고 있어요…' : '불러오는 중…'}</p>
        </div>
      </div>
    );
  }

  const info = (
    <div className="sl-card">
      <div className="sl-row"><span>상품</span><span>{q.productName}</span></div>
      <div className="sl-row"><span>고객</span><span>{q.customerName}</span></div>
      <div className="sl-row"><span>예식</span><span>{dateLabel(q.weddingDate)}{q.weddingTime ? ` ${timeLabel(q.weddingTime)}` : ''}</span></div>
      {q.venue && <div className="sl-row"><span>예식장</span><span>{q.venue}</span></div>}
      <div className="sl-row"><span>담당 플래너</span><span>{q.partnerName} · {q.plannerName}</span></div>
      {q.detail && (
        <div style={{ marginTop: 8, padding: '12px 14px', borderRadius: 14, background: '#F7F8FA', fontSize: 14, lineHeight: 1.6, color: '#4E5968', whiteSpace: 'pre-line', wordBreak: 'keep-all' }}>{q.detail}</div>
      )}
      <div className="sl-line" />
      <div className="sl-total"><span>{q.status === 'sent' ? '결제할 금액' : '결제 금액'}</span><span>{won(q.amount)}</span></div>
      {q.refundAmount > 0 && <div className="sl-row" style={{ paddingTop: 10 }}><span>환불</span><span style={{ color: '#E42939' }}>−{won(q.refundAmount)}</span></div>}
    </div>
  );

  const steps = (
    <div className="sl-card">
      <p style={{ fontSize: 16, fontWeight: 700, marginBottom: 6 }}>결제 뒤 이렇게 진행돼요</p>
      <ol className="sl-steps">
        <li>프리티풀이 7일 안에 전문사회자를 배정해요</li>
        <li>배정된 사회자의 프로필·진행 영상을 보내 드려요 <span style={{ color: '#8B95A1' }}>(마음에 안 들면 1회 교체)</span></li>
        <li>확정 뒤 7일 안에 사회자가 직접 연락해 식순·대본을 상담해요</li>
        <li>본식 당일 사회 진행</li>
      </ol>
    </div>
  );

  return (
    <div className="sl-root">
      <SalesStyles />
      <div className="sl-page">
        {q.status === 'paid' || q.status === 'refunded' ? (
          <div className="sl-rise">
            <div className="sl-center" style={{ padding: '24px 0 18px' }}>
              <div className="sl-done-ic" style={q.status === 'refunded' ? { background: '#F2F4F6' } : undefined}><CheckIcon color={q.status === 'refunded' ? '#8B95A1' : '#3182F6'} /></div>
              <p className="sl-h1" style={{ marginTop: 16 }}>{q.status === 'refunded' ? '환불된 결제예요' : '결제가 완료됐어요'}</p>
              <p className="sl-sub">
                {q.status === 'refunded'
                  ? '결제하신 수단으로 환불됐어요. 카드 환불은 카드사에 따라 3~7일 걸려요.'
                  : q.assignStatus !== 'waiting' && q.assignedProName
                    ? `${q.assignedProName} 사회자가 배정됐어요.`
                    : '프리티풀이 7일 안에 전문사회자를 배정해 연락드릴게요.'}
              </p>
            </div>
            {info}
            {q.status === 'paid' && steps}
            {q.paidAt && <p className="sl-note">결제 {kstShort(q.paidAt)}{q.payMethod ? ` · ${q.payMethod}` : ''} · 문의는 프리티풀 고객센터(앱 › 마이 › 고객센터) 또는 담당 플래너에게 해 주세요.</p>}
          </div>
        ) : q.status === 'waiting_for_deposit' ? (
          <div className="sl-rise">
            <div className="sl-center" style={{ padding: '24px 0 18px' }}>
              <p className="sl-h1">입금을 기다리고 있어요</p>
              <p className="sl-sub">아래 계좌로 입금하면 결제가 완료돼요.<br />입금 안내는 문자로도 보내 드렸어요.</p>
            </div>
            {va && (
              <div className="sl-card">
                <div className="sl-row"><span>입금 계좌</span><span>{va.bank} {va.accountNumber}</span></div>
                {va.dueDate && <div className="sl-row"><span>입금 기한</span><span>{kstShort(va.dueDate)}</span></div>}
              </div>
            )}
            {info}
          </div>
        ) : q.status === 'cancelled' ? (
          <div className="sl-rise sl-center" style={{ paddingTop: 100 }}>
            <p className="sl-h1">취소된 견적이에요</p>
            <p className="sl-sub">담당 웨딩플래너({q.partnerName} · {q.plannerName})에게 새 견적을 받아 주세요.</p>
          </div>
        ) : (
          <>
            <div className="sl-rise" style={{ padding: '4px 4px 18px' }}>
              <p className="sl-eyebrow">프리티풀 전문사회자</p>
              <p className="sl-h1">{q.customerName}님,<br />{q.plannerName} 플래너가 보내 드린 견적이에요</p>
            </div>
            <div className="sl-rise" style={{ animationDelay: '60ms' }}>{info}</div>
            <div className="sl-rise" style={{ animationDelay: '120ms', marginTop: 12 }}>{steps}</div>
            <div className="sl-rise sl-card" style={{ animationDelay: '180ms', marginTop: 12, padding: '8px 0' }}>
              <div id="sl-toss-methods" />
              <div id="sl-toss-agreement" />
              {!clientKey && <p className="sl-empty">결제 설정을 불러오지 못했어요</p>}
            </div>
            {failMsg && <p className="sl-note" style={{ color: '#E42939', background: '#FFF5F5' }}>{failMsg}</p>}
            <div style={{ height: 96 }} />
            <div style={{ position: 'fixed', left: 0, right: 0, bottom: 0, padding: '12px 20px calc(env(safe-area-inset-bottom, 0px) + 12px)', background: 'linear-gradient(rgba(244,246,250,0), #F4F6FA 30%)' }}>
              <div style={{ maxWidth: 520, margin: '0 auto' }}>
                <button type="button" className="sl-btn" disabled={!ready || paying} onClick={pay}>{paying ? '결제창 여는 중…' : ready ? `${won(q.amount)} 결제하기` : '결제창 불러오는 중…'}</button>
              </div>
            </div>
          </>
        )}
        {failMsg && q.status !== 'sent' && <p className="sl-note" style={{ color: '#E42939', background: '#FFF5F5' }}>{failMsg}</p>}
      </div>
    </div>
  );
}
