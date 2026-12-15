'use client';

/**
 * 고객 견적서 · 결제 화면(261214, 261215 사장 '우리 wedding mc 느낌으로 이쁘게 — 결제 버튼은 주되') — /pay/<code>.
 * 플래너가 플래너 화면에서 견적서를 쓰고 [공유하기]로 보낸 링크. 톤 = /wedding-mc 랜딩(아이보리 #f7f4ef · 잉크 #161616 · 와인 #7a1f2b · 세리프 FREETIFUL · 사진 카드 · 검은 '라이브' 구역).
 * 견적서(사회자 등급·예식·담당 플래너·상세) → 토스 결제위젯(카드·간편결제·계좌이체·가상계좌) → 결제 완료.
 * 토스가 successUrl(이 주소 + paymentKey·orderId·amount)로 돌려보내면 승인(confirm)하고 결과를 보여 준다.
 * ?preview=1 = 플래너 미리보기 — 왼쪽 위 뒤로가기 단추, 결제는 안 된다(사장 '미리보기 화면에서는 뒤로가기 버튼').
 * 로그인 필요 없음(링크 조각이 열쇠). 가상계좌 입금 확정은 토스 웹훅이 한다(서버 SalesService.handleTossWebhook).
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { ANONYMOUS, loadTossPayments } from '@tosspayments/tosspayments-sdk';
import { errMsg, salesApi, tierOf, type PublicQuote, type VirtualAccount } from '@/lib/api/sales.api';
import { dateLabel, kstShort, timeLabel, won } from '@/components/sales/salesUi';

const HALLS = ['더 신라 서울', '빌라드지디', '그랜드 하얏트 서울', '더채플앳청담', '웨스틴 조선 서울', '슈슈몽드', '아펠가모', '라움아트센터', '롯데호텔 서울', '루벨'];
const TIER = {
  premium: { label: 'PREMIUM', photo: '/wedding_mc/wall/19.webp' },
  standard: { label: 'STANDARD', photo: '/wedding_mc/wall/22.webp' },
} as const;

export default function PayClient({ code, clientKey }: { code: string; clientKey: string }) {
  const router = useRouter();
  const sp = useSearchParams();
  const preview = sp.get('preview') === '1';
  const [q, setQ] = useState<PublicQuote | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [confirming, setConfirming] = useState(false);
  const [va, setVa] = useState<VirtualAccount | null>(null);
  const [failMsg, setFailMsg] = useState<string | null>(null);
  const [ready, setReady] = useState(false);
  const [paying, setPaying] = useState(false);
  const [toast, setToast] = useState<string | null>(null);
  const widgetsRef = useRef<any>(null);
  const confirmedRef = useRef(false);

  const load = useCallback(async () => {
    try {
      setQ(await salesApi.quote(code));
      setError(null);
    } catch (e) {
      setError(errMsg(e, '견적서를 불러오지 못했어요'));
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

  // 결제 전 견적서면 토스 결제위젯을 그린다(미리보기도 고객과 같은 모습으로 — 결제 단추만 막는다)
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
          widgets.renderPaymentMethods({ selector: '#pq-toss-methods', variantKey: 'DEFAULT' }),
          widgets.renderAgreement({ selector: '#pq-toss-agreement', variantKey: 'AGREEMENT' }),
        ]);
        if (!cancelled) setReady(true);
      } catch (e) {
        console.error('[toss widgets init]', e);
        if (!cancelled) setFailMsg('결제창을 불러오지 못했어요. 새로고침해 주세요.');
      }
    })();
    return () => { cancelled = true; };
  }, [needsWidget, clientKey, q]);

  const say = (t: string) => {
    setToast(t);
    window.setTimeout(() => setToast((x) => (x === t ? null : x)), 2200);
  };
  const back = () => {
    if (window.history.length > 1) router.back();
    else router.push('/planner');
  };

  const pay = async () => {
    if (preview) return say('미리보기에서는 결제되지 않아요');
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

  const head = (
    <header className="pq-head">
      {preview ? (
        <button type="button" className="pq-back" onClick={back} aria-label="뒤로가기">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" aria-hidden><path d="M15 5l-7 7 7 7" stroke="#161616" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>
        </button>
      ) : <span className="pq-head-side" />}
      <span className="pq-logo">FREETIFUL</span>
      {preview ? <span className="pq-preview-tag">미리보기</span> : <span className="pq-head-side" />}
    </header>
  );

  if (error && !q) {
    return (
      <div className="pq">
        <style dangerouslySetInnerHTML={{ __html: PAY_CSS }} />
        {head}
        <div className="pq-wrap pq-center" style={{ paddingTop: 96 }}>
          <p className="pq-h">견적서를 열 수 없어요</p>
          <p className="pq-sub">{error}<br />담당 웨딩플래너에게 링크를 다시 받아 주세요.</p>
        </div>
      </div>
    );
  }
  if (!q || confirming) {
    return (
      <div className="pq">
        <style dangerouslySetInnerHTML={{ __html: PAY_CSS }} />
        {head}
        <div className="pq-wrap pq-center" style={{ paddingTop: 120 }}>
          <span className="pq-spin" aria-hidden />
          <p className="pq-sub" style={{ marginTop: 16 }}>{confirming ? '결제를 확인하고 있어요…' : '견적서를 불러오고 있어요…'}</p>
        </div>
      </div>
    );
  }

  const tier = TIER[tierOf(q.productName)];
  const quoteCard = (
    <section className="pq-card pq-quote" aria-label="견적 내용">
      <div className="pq-quote-top">
        <span className={`pq-tier ${tierOf(q.productName)}`}>{tier.label}</span>
        <span className="pq-code">No. {q.code}</span>
      </div>
      <p className="pq-product">{q.productName}</p>
      <p className="pq-product-sub">결혼식 전문사회자 · 본식 사회 진행</p>
      <dl className="pq-rows">
        <div><dt>예식 일시</dt><dd>{dateLabel(q.weddingDate)}{q.weddingTime ? ` ${timeLabel(q.weddingTime)}` : ''}</dd></div>
        {q.venue && <div><dt>예식장</dt><dd>{q.venue}</dd></div>}
        <div><dt>신랑 · 신부</dt><dd>{q.customerName}</dd></div>
        <div><dt>담당 플래너</dt><dd>{q.partnerName} · {q.plannerName}</dd></div>
      </dl>
      {q.detail && (
        <div className="pq-detail">
          <p>플래너 메모</p>
          <span>{q.detail}</span>
        </div>
      )}
      <div className="pq-total">
        <span>{q.status === 'sent' ? '결제 금액' : '결제한 금액'}<small>VAT 포함</small></span>
        <b>{won(q.amount)}</b>
      </div>
      {q.refundAmount > 0 && (
        <div className="pq-refund"><span>환불</span><span>−{won(q.refundAmount)}</span></div>
      )}
    </section>
  );

  const steps = (
    <section className="pq-steps" aria-labelledby="pq-steps-title">
      <p className="pq-eyebrow">PROCESS</p>
      <h2 id="pq-steps-title" className="pq-h2">결제 후 이렇게 진행돼요</h2>
      <ol>
        <li><em>01</em><span><b>7일 안에 사회자 배정</b>프리티풀이 예식에 맞는 전문사회자를 배정해요.</span></li>
        <li><em>02</em><span><b>프로필 · 진행 영상 전달</b>마음에 들지 않으면 1회 교체해 드려요.</span></li>
        <li><em>03</em><span><b>사회자 직접 상담</b>확정 뒤 7일 안에 사회자가 연락해 식순 · 대본을 맞춰요.</span></li>
        <li><em>04</em><span><b>본식 당일 사회 진행</b>리허설부터 마지막 인사까지 함께해요.</span></li>
      </ol>
    </section>
  );

  const live = (
    <section className="pq-live" aria-labelledby="pq-live-title">
      <p className="pq-num">9,000<em>+</em></p>
      <p className="pq-num-label">결혼식 사회 진행 횟수</p>
      <h2 id="pq-live-title">결혼식은 라이브입니다.</h2>
      <p className="pq-live-lead">식순이 밀려도, 마이크가 끊겨도, 하객석이 술렁여도.<br />9,000번의 예식이 그대로 대처 경험이 됐습니다.</p>
    </section>
  );

  const halls = (
    <div className="pq-halls" aria-label={`진행한 웨딩홀: ${HALLS.join(', ')}`}>
      <div className="pq-halls-track" aria-hidden="true">
        {[...HALLS, ...HALLS].map((h, i) => <span key={i}>{h}</span>)}
      </div>
    </div>
  );

  return (
    <div className="pq">
      <style dangerouslySetInnerHTML={{ __html: PAY_CSS }} />
      {head}
      {q.status === 'paid' || q.status === 'refunded' ? (
        <div className="pq-wrap pq-rise">
          <div className="pq-center" style={{ padding: '28px 0 22px' }}>
            <span className={`pq-done${q.status === 'refunded' ? ' gray' : ''}`} aria-hidden>
              <svg width="30" height="30" viewBox="0 0 24 24" fill="none"><path d="M5 12.5l4.5 4.5L19 7.5" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" /></svg>
            </span>
            <p className="pq-h" style={{ marginTop: 18 }}>{q.status === 'refunded' ? '환불된 결제예요' : '결제가 완료됐어요'}</p>
            <p className="pq-sub">
              {q.status === 'refunded'
                ? '결제하신 수단으로 환불됐어요. 카드 환불은 카드사에 따라 3~7일 걸려요.'
                : q.assignStatus !== 'waiting' && q.assignedProName
                  ? `${q.assignedProName} 사회자가 배정됐어요.`
                  : '프리티풀이 7일 안에 전문사회자를 배정해 연락드릴게요.'}
            </p>
          </div>
          {quoteCard}
          {q.status === 'paid' && steps}
          {q.paidAt && <p className="pq-foot">결제 {kstShort(q.paidAt)}{q.payMethod ? ` · ${q.payMethod}` : ''}<br />문의는 프리티풀 고객센터 또는 담당 플래너에게 해 주세요.</p>}
        </div>
      ) : q.status === 'waiting_for_deposit' ? (
        <div className="pq-wrap pq-rise">
          <div className="pq-center" style={{ padding: '28px 0 22px' }}>
            <p className="pq-h">입금을 기다리고 있어요</p>
            <p className="pq-sub">아래 계좌로 입금하면 결제가 완료돼요.<br />입금 안내는 문자로도 보내 드렸어요.</p>
          </div>
          {va && (
            <section className="pq-card" style={{ marginBottom: 12 }}>
              <dl className="pq-rows" style={{ marginTop: 0 }}>
                <div><dt>입금 계좌</dt><dd>{va.bank} {va.accountNumber}</dd></div>
                {va.dueDate && <div><dt>입금 기한</dt><dd>{kstShort(va.dueDate)}</dd></div>}
              </dl>
            </section>
          )}
          {quoteCard}
        </div>
      ) : q.status === 'cancelled' ? (
        <div className="pq-wrap pq-rise pq-center" style={{ paddingTop: 96 }}>
          <p className="pq-h">취소된 견적서예요</p>
          <p className="pq-sub">담당 웨딩플래너({q.partnerName} · {q.plannerName})에게<br />새 견적서를 받아 주세요.</p>
        </div>
      ) : (
        <>
          <div className="pq-wrap">
            <section className="pq-hero pq-rise" aria-labelledby="pq-hero-title">
              <img src={tier.photo} alt="" />
              <div className="pq-hero-text">
                <p className="pq-hero-eyebrow">WEDDING MC ESTIMATE</p>
                <h1 id="pq-hero-title">{q.customerName}님을 위한<br />결혼식 사회자 견적서</h1>
                <p>{q.partnerName} · {q.plannerName} 플래너가 보내 드렸어요</p>
              </div>
            </section>
            <div className="pq-rise" style={{ animationDelay: '80ms' }}>{quoteCard}</div>
          </div>
          {live}
          <div className="pq-wrap">
            {steps}
          </div>
          <div className="pq-ref">
            <p className="pq-eyebrow" style={{ textAlign: 'center' }}>REFERENCE</p>
            <p className="pq-ref-title">어떤 예식장이든 진행해 봤습니다</p>
            {halls}
          </div>
          <div className="pq-wrap">
            <section className="pq-card pq-pay" aria-label="결제 수단">
              <p className="pq-pay-title">결제 수단</p>
              <div id="pq-toss-methods" />
              <div id="pq-toss-agreement" />
              {!clientKey && <p className="pq-sub" style={{ padding: '24px 0', textAlign: 'center' }}>결제 설정을 불러오지 못했어요</p>}
            </section>
            {failMsg && <p className="pq-fail">{failMsg}</p>}
            <p className="pq-foot">프리티풀(Freetiful) · 결제는 토스페이먼츠로 안전하게 처리돼요</p>
          </div>
          <div style={{ height: 110 }} />
          <div className="pq-bar">
            <div>
              <button type="button" className="pq-btn" disabled={!preview && (!ready || paying)} onClick={pay}>
                {preview ? `${won(q.amount)} 결제하기 · 미리보기` : paying ? '결제창 여는 중…' : ready ? `${won(q.amount)} 결제하기` : '결제창 불러오는 중…'}
              </button>
            </div>
          </div>
        </>
      )}
      {failMsg && q.status !== 'sent' && <div className="pq-wrap"><p className="pq-fail">{failMsg}</p></div>}
      {toast && <div className="pq-toast" role="status">{toast}</div>}
    </div>
  );
}

const PAY_CSS = `
.pq { --bg: #f7f4ef; --ink: #161616; --muted: #6b6560; --line: #e4ded5; --wine: #7a1f2b; min-height: 100dvh; background: var(--bg); color: var(--ink); font-family: 'Pretendard Variable', Pretendard, -apple-system, BlinkMacSystemFont, system-ui, sans-serif; word-break: keep-all; -webkit-font-smoothing: antialiased; letter-spacing: -0.01em; overflow-x: hidden; }
.pq * { box-sizing: border-box; margin: 0; }
.pq b, .pq strong, .pq h1, .pq h2 { font-weight: 700; }
.pq-wrap { max-width: 560px; margin: 0 auto; padding: 0 20px; }
.pq-center { text-align: center; }
.pq-head { position: sticky; top: 0; z-index: 20; display: flex; align-items: center; justify-content: space-between; height: calc(env(safe-area-inset-top, 0px) + 60px); padding: env(safe-area-inset-top, 0px) 14px 0; background: rgba(247,244,239,.92); -webkit-backdrop-filter: blur(12px); backdrop-filter: blur(12px); border-bottom: 1px solid rgba(228,222,213,.7); }
.pq-logo { font: 20px Georgia, 'Times New Roman', serif; letter-spacing: .02em; color: var(--ink); }
.pq-head-side { width: 40px; }
.pq-back { width: 40px; height: 40px; border-radius: 20px; border: 0; background: #FFFFFF; box-shadow: 0 0 0 1px var(--line); display: flex; align-items: center; justify-content: center; cursor: pointer; -webkit-tap-highlight-color: transparent; }
.pq-back:active { transform: scale(.94); }
.pq-preview-tag { min-width: 40px; height: 26px; padding: 0 9px; border-radius: 13px; background: var(--wine); color: #fff; font-size: 12px; font-weight: 700; display: inline-flex; align-items: center; justify-content: center; }
.pq-hero { position: relative; margin-top: 16px; border-radius: 22px; overflow: hidden; aspect-ratio: 4 / 4.4; background: #1b1b1b; }
.pq-hero img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; object-position: 50% 22%; }
.pq-hero::after { content: ''; position: absolute; inset: 0; background: linear-gradient(180deg, rgba(0,0,0,0) 35%, rgba(0,0,0,.78)); }
.pq-hero-text { position: absolute; left: 22px; right: 22px; bottom: 24px; z-index: 1; color: #fff; }
.pq-hero-eyebrow { font: 12px Georgia, serif; letter-spacing: .18em; color: rgba(255,255,255,.78); }
.pq-hero h1 { margin-top: 10px; font-size: 26px; line-height: 1.35; letter-spacing: -0.02em; }
.pq-hero-text > p:last-child { margin-top: 10px; font-size: 14px; color: rgba(255,255,255,.82); }
.pq-card { background: #FFFFFF; border-radius: 22px; padding: 22px 20px; box-shadow: 0 0 0 1px var(--line); }
.pq-quote { margin-top: 14px; }
.pq-quote-top { display: flex; align-items: center; justify-content: space-between; }
.pq-tier { height: 24px; padding: 0 10px; border-radius: 12px; display: inline-flex; align-items: center; font: 11px Georgia, serif; letter-spacing: .14em; background: #161616; color: #fff; }
.pq-tier.premium { background: var(--wine); }
.pq-code { font-size: 12px; color: #a39b92; font-variant-numeric: tabular-nums; }
.pq-product { margin-top: 14px; font-size: 24px; font-weight: 700; letter-spacing: -0.02em; }
.pq-product-sub { margin-top: 4px; font-size: 14px; color: var(--muted); }
.pq-rows { margin-top: 18px; border-top: 1px solid var(--line); }
.pq-rows > div { display: flex; justify-content: space-between; gap: 16px; padding: 13px 0; border-bottom: 1px solid #f0ebe4; font-size: 15px; line-height: 1.5; }
.pq-rows dt { color: var(--muted); flex-shrink: 0; }
.pq-rows dd { margin: 0; text-align: right; font-weight: 600; color: var(--ink); }
.pq-detail { margin-top: 14px; padding: 14px 16px; border-radius: 14px; background: var(--bg); }
.pq-detail p { font-size: 12.5px; font-weight: 700; color: var(--wine); }
.pq-detail span { display: block; margin-top: 6px; font-size: 14.5px; line-height: 1.65; color: #3d3935; white-space: pre-line; }
.pq-total { margin-top: 18px; display: flex; align-items: flex-end; justify-content: space-between; }
.pq-total span { font-size: 15px; font-weight: 600; color: #3d3935; display: flex; flex-direction: column; gap: 2px; }
.pq-total small { font-size: 12px; font-weight: 500; color: #a39b92; }
.pq-total b { font-size: 28px; letter-spacing: -0.02em; font-variant-numeric: tabular-nums; }
.pq-refund { margin-top: 8px; display: flex; justify-content: space-between; font-size: 14px; color: #c0392b; }
.pq-live { margin-top: 36px; background: #111; color: #fff; text-align: center; padding: 56px 24px 60px; }
.pq-num { font-size: 64px; font-weight: 700; line-height: 1; letter-spacing: -0.03em; font-variant-numeric: tabular-nums; }
.pq-num em { font-style: normal; color: #f06292; }
.pq-num-label { margin-top: 12px; font-size: 14px; color: rgba(255,255,255,.6); }
.pq-live h2 { margin-top: 40px; font-size: 24px; letter-spacing: -0.02em; }
.pq-live-lead { margin: 14px auto 0; max-width: 360px; font-size: 15px; line-height: 1.75; color: rgba(255,255,255,.7); }
.pq-eyebrow { font: 12px Georgia, serif; letter-spacing: .18em; color: var(--wine); }
.pq-h2 { margin-top: 8px; font-size: 22px; letter-spacing: -0.02em; }
.pq-steps { margin-top: 40px; }
.pq-steps ol { margin-top: 18px; padding: 0; list-style: none; border-top: 1px solid var(--line); }
.pq-steps li { display: flex; gap: 16px; padding: 18px 0; border-bottom: 1px solid var(--line); }
.pq-steps em { font: 20px Georgia, serif; font-style: normal; color: var(--wine); width: 28px; flex-shrink: 0; line-height: 1.2; }
.pq-steps span { font-size: 14.5px; line-height: 1.6; color: var(--muted); }
.pq-steps b { display: block; font-size: 16px; color: var(--ink); margin-bottom: 2px; }
.pq-ref { margin-top: 44px; }
.pq-ref-title { margin-top: 8px; text-align: center; font-size: 20px; font-weight: 700; letter-spacing: -0.02em; }
.pq-halls { margin-top: 18px; overflow: hidden; border-top: 1px solid var(--line); border-bottom: 1px solid var(--line); padding: 14px 0; }
.pq-halls-track { display: flex; width: max-content; animation: pqHalls 36s linear infinite; }
.pq-halls-track span { display: inline-flex; align-items: center; font-size: 15px; font-weight: 600; color: #3d3935; white-space: nowrap; }
.pq-halls-track span::before { content: '·'; margin: 0 18px; color: #b8afa5; }
@keyframes pqHalls { from { transform: translateX(0); } to { transform: translateX(-50%); } }
.pq-pay { margin-top: 36px; padding: 18px 4px 8px; }
.pq-pay-title { padding: 0 16px 6px; font-size: 17px; font-weight: 700; }
.pq-fail { margin-top: 12px; border-radius: 14px; background: #fbeeee; color: #b3261e; padding: 13px 16px; font-size: 14px; line-height: 1.55; }
.pq-foot { margin-top: 18px; text-align: center; font-size: 12.5px; line-height: 1.7; color: #a39b92; }
.pq-bar { position: fixed; left: 0; right: 0; bottom: 0; z-index: 30; padding: 14px 20px calc(env(safe-area-inset-bottom, 0px) + 14px); background: linear-gradient(rgba(247,244,239,0), var(--bg) 34%); }
.pq-bar > div { max-width: 520px; margin: 0 auto; }
.pq-btn { width: 100%; height: 58px; border: 0; border-radius: 40px; background: var(--wine); color: #fff; font-size: 17px; font-weight: 700; cursor: pointer; font-variant-numeric: tabular-nums; box-shadow: 0 10px 24px rgba(122,31,43,.22); transition: transform .12s ease, opacity .12s ease; -webkit-tap-highlight-color: transparent; }
.pq-btn:active { transform: scale(.98); }
.pq-btn:disabled { opacity: .45; box-shadow: none; cursor: default; transform: none; }
.pq-h { font-size: 24px; font-weight: 700; letter-spacing: -0.02em; line-height: 1.35; }
.pq-sub { margin-top: 10px; font-size: 15px; line-height: 1.65; color: var(--muted); }
.pq-done { width: 64px; height: 64px; border-radius: 32px; margin: 0 auto; display: flex; align-items: center; justify-content: center; background: var(--wine); color: #fff; }
.pq-done.gray { background: #d9d3ca; }
.pq-spin { display: inline-block; width: 28px; height: 28px; border-radius: 14px; border: 2.5px solid var(--line); border-top-color: var(--wine); animation: pqSpin .8s linear infinite; }
@keyframes pqSpin { to { transform: rotate(360deg); } }
.pq-rise { animation: pqRise .5s cubic-bezier(.22,.61,.36,1) both; }
@keyframes pqRise { from { opacity: 0; transform: translateY(14px); } to { opacity: 1; transform: translateY(0); } }
.pq-toast { position: fixed; left: 50%; bottom: calc(env(safe-area-inset-bottom, 0px) + 92px); transform: translateX(-50%); z-index: 40; background: rgba(22,22,22,.92); color: #fff; font-size: 14.5px; font-weight: 500; padding: 12px 18px; border-radius: 14px; max-width: calc(100vw - 40px); text-align: center; }
@media (prefers-reduced-motion: reduce) { .pq-rise, .pq-halls-track, .pq-spin { animation: none; } }
`;
