'use client';

/**
 * 고객 견적서 · 결제 화면(261214, 261215 사장 '우리 wedding mc 느낌으로 — 결제 버튼은 주되' → '지금 wedding-mc 말고 옛날 웨딩엠씨로') — /pay/<code>.
 * 플래너가 플래너 화면에서 견적서를 쓰고 [공유하기]로 보낸 링크. 톤 = 261029 개편 전 옛 /wedding-mc 랜딩(흰 바탕 · 토스 파랑 #3182F6 · Allura 필기체 머리말 ·
 * 글자 튀어오름 · 파랑 흐름 글씨 · 1:1 사진 슬라이드 · Certificate 방송사 · 짙은 #333D4B 만족도 구역 · 흰 페이드 위 파랑 r16 단추). 그림은 public/images/wedding-mc.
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

// 옛 /wedding-mc 랜딩(261029 개편 전) 그림 — public/images/wedding-mc
const HERO_SLIDES = ['_01', '_02', '_04', '_05', ''].map((x) => `/images/wedding-mc/wed/KakaoTalk_20260508_181443595${x}.jpg`);
const PROOF = [
  { src: '/images/wedding-mc/redesign/proof-kim-yuseok.jpg', alt: '김유석 아나운서' },
  { src: '/images/wedding-mc/redesign/proof-yonhap.jpg', alt: '연합뉴스TV 함현지 캐스터' },
  { src: '/images/wedding-mc/redesign/proof-mbc.jpg', alt: 'MBC 정미정 아나운서' },
  { src: '/images/wedding-mc/redesign/proof-kbs.jpg', alt: 'KBS 이원영 기상캐스터' },
];
const TIER = {
  premium: { label: 'PREMIUM' },
  standard: { label: 'STANDARD' },
} as const;

/* 히어로 1:1 슬라이드 — 2초마다 크로스페이드(옛 wedding-mc HeroSlides) */
function HeroSlides() {
  const [idx, setIdx] = useState(0);
  useEffect(() => {
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return;
    const t = window.setInterval(() => setIdx((i) => (i + 1) % HERO_SLIDES.length), 2000);
    return () => window.clearInterval(t);
  }, []);
  return (
    <div className="pq-slides">
      {HERO_SLIDES.map((src, i) => (
        <img key={src} src={src} alt={i === 0 ? '프리티풀 전문사회자가 진행한 결혼식' : ''} loading={i === 0 ? 'eager' : 'lazy'} style={{ opacity: i === idx ? 1 : 0 }} />
      ))}
    </div>
  );
}

/* 화면에 들어오면 아래에서 떠오른다(옛 wedding-mc .wmc-reveal) */
function useReveal(dep: unknown) {
  useEffect(() => {
    const els = Array.from(document.querySelectorAll<HTMLElement>('.pq-reveal:not(.pq-in)'));
    if (!('IntersectionObserver' in window)) { els.forEach((el) => el.classList.add('pq-in')); return; }
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => { if (e.isIntersecting) { e.target.classList.add('pq-in'); io.unobserve(e.target); } });
    }, { threshold: 0.12 });
    els.forEach((el) => io.observe(el));
    return () => io.disconnect();
  }, [dep]);
}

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

  useReveal(`${q?.status ?? ''}${confirming ? 'c' : ''}`);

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
      <div className="pq-head-in">
        {preview ? (
          <button type="button" className="pq-back" onClick={back} aria-label="뒤로가기" data-native-glass="icon">
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden><path d="M15 5l-7 7 7 7" stroke="#191F28" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" /></svg>
          </button>
        ) : <span className="pq-head-side" />}
        <img src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" className="pq-logo" />
        {preview ? <span className="pq-preview-tag">미리보기</span> : <span className="pq-head-side" />}
      </div>
    </header>
  );
  const shell = (children: React.ReactNode) => (
    <div className="pq">
      <style dangerouslySetInnerHTML={{ __html: PAY_CSS }} />
      <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Allura&display=swap" />
      {head}
      {children}
      {toast && <div className="pq-toast" role="status">{toast}</div>}
    </div>
  );

  if (error && !q) {
    return shell(
      <div className="pq-wrap pq-center" style={{ paddingTop: 96 }}>
        <p className="pq-h">견적서를 열 수 없어요</p>
        <p className="pq-sub">{error}<br />담당 웨딩플래너에게 링크를 다시 받아 주세요.</p>
      </div>,
    );
  }
  if (!q || confirming) {
    return shell(
      <div className="pq-wrap pq-center" style={{ paddingTop: 120 }}>
        <span className="pq-spin" aria-hidden />
        <p className="pq-sub" style={{ marginTop: 16 }}>{confirming ? '결제를 확인하고 있어요…' : '견적서를 불러오고 있어요…'}</p>
      </div>,
    );
  }

  const tierKey = tierOf(q.productName);
  const quoteCard = (
    <section className="pq-card pq-quote" aria-label="견적 내용">
      <div className="pq-quote-top">
        <span className={`pq-tier ${tierKey}`}>{TIER[tierKey].label}</span>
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
    <section className="pq-reveal pq-steps" aria-labelledby="pq-steps-title">
      <p className="pq-script">Process</p>
      <h2 id="pq-steps-title" className="pq-h2">결제 후 이렇게 진행돼요</h2>
      <ol>
        <li><em>1</em><span><b>7일 안에 사회자 배정</b>프리티풀이 예식에 맞는 전문사회자를 배정해요.</span></li>
        <li><em>2</em><span><b>프로필 · 진행 영상 전달</b>마음에 들지 않으면 1회 교체해 드려요.</span></li>
        <li><em>3</em><span><b>사회자 직접 상담</b>확정 뒤 7일 안에 사회자가 연락해 식순 · 대본을 맞춰요.</span></li>
        <li><em>4</em><span><b>본식 당일 사회 진행</b>리허설부터 마지막 인사까지 함께해요.</span></li>
      </ol>
    </section>
  );

  const cert = (
    <section className="pq-reveal pq-cert" aria-labelledby="pq-cert-title">
      <p className="pq-script">Certificate</p>
      <h2 id="pq-cert-title" className="pq-h1">검증된 <span className="pq-blue">프리티풀</span>의<br />사회자들!</h2>
      <p className="pq-cert-sub">방송 3사 및 JTBC YTN등 공인</p>
      <div className="pq-grid2">{PROOF.slice(0, 2).map((p) => <img key={p.src} src={p.src} alt={p.alt} loading="lazy" />)}</div>
      <div className="pq-logos">
        <div>
          <img src="/images/wedding-mc/redesign/logos/kbs.svg" alt="KBS" style={{ height: 26 }} />
          <img src="/images/wedding-mc/redesign/logos/sbs.svg" alt="SBS" style={{ height: 28 }} />
          <img src="/images/wedding-mc/redesign/logos/mbc.svg" alt="MBC" style={{ height: 20 }} />
        </div>
        <div>
          <img src="/images/wedding-mc/redesign/logos/ytn.svg" alt="YTN" style={{ height: 16 }} />
          <img src="/images/wedding-mc/redesign/logos/jtbc.svg" alt="JTBC" style={{ height: 30 }} />
        </div>
      </div>
      <div className="pq-grid2">{PROOF.slice(2).map((p) => <img key={p.src} src={p.src} alt={p.alt} loading="lazy" />)}</div>
    </section>
  );

  const sat = (
    <section className="pq-reveal pq-sat" aria-labelledby="pq-sat-title">
      <img src="/images/wedding-mc/redesign/rings.png" alt="" className="pq-rings" loading="lazy" />
      <p className="pq-script dark">satisfaction</p>
      <h2 id="pq-sat-title" className="pq-h1">예식에서도<br />전문성있는 만족도</h2>
      <div className="pq-stars" aria-label="별점 5점">
        {[0, 1, 2, 3, 4].map((i) => (
          <svg key={i} width="30" height="30" viewBox="0 0 24 24" aria-hidden style={{ animationDelay: `${0.2 + i * 0.13}s` }}>
            <path d="M12 2.8l2.75 5.6 6.15.9-4.45 4.33 1.05 6.12L12 16.87l-5.5 2.88 1.05-6.12L3.1 9.3l6.15-.9L12 2.8z" fill="#FFC42E" />
          </svg>
        ))}
        <span>5</span>
      </div>
      <p className="pq-sat-sub">실제 결혼식 후기</p>
      <div className="pq-stats">
        <div><b>0건</b><span>노쇼 당일사고</span></div>
        <div><b>99.7%</b><span>아나운서 출신 사회자</span></div>
      </div>
      <div className="pq-revs" aria-hidden="true">
        <div className="pq-revs-track">
          {[1, 2, 3, 4, 5, 1, 2, 3, 4, 5].map((n, i) => <img key={i} src={`/images/wedding-mc/redesign/rev-${n}.png`} alt="" loading="lazy" />)}
        </div>
      </div>
    </section>
  );

  const nameChars = Array.from(`${q.customerName}님을 위한`);
  const titleChars = Array.from('결혼식 사회자 견적서');

  return shell(
    q.status === 'paid' || q.status === 'refunded' ? (
      <div className="pq-wrap pq-rise">
        <div className="pq-center" style={{ padding: '32px 0 24px' }}>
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
        {failMsg && <p className="pq-fail">{failMsg}</p>}
        <div style={{ height: 40 }} />
      </div>
    ) : q.status === 'waiting_for_deposit' ? (
      <div className="pq-wrap pq-rise">
        <div className="pq-center" style={{ padding: '32px 0 24px' }}>
          <p className="pq-h">입금을 기다리고 있어요</p>
          <p className="pq-sub">아래 계좌로 입금하면 결제가 완료돼요.<br />입금 안내는 문자로도 보내 드렸어요.</p>
        </div>
        {va && (
          <section className="pq-card" style={{ marginBottom: 12 }}>
            <dl className="pq-rows" style={{ marginTop: 0, borderTop: 0 }}>
              <div><dt>입금 계좌</dt><dd>{va.bank} {va.accountNumber}</dd></div>
              {va.dueDate && <div><dt>입금 기한</dt><dd>{kstShort(va.dueDate)}</dd></div>}
            </dl>
          </section>
        )}
        {quoteCard}
        {failMsg && <p className="pq-fail">{failMsg}</p>}
        <div style={{ height: 40 }} />
      </div>
    ) : q.status === 'cancelled' ? (
      <div className="pq-wrap pq-rise pq-center" style={{ paddingTop: 96 }}>
        <p className="pq-h">취소된 견적서예요</p>
        <p className="pq-sub">담당 웨딩플래너({q.partnerName} · {q.plannerName})에게<br />새 견적서를 받아 주세요.</p>
      </div>
    ) : (
      <>
        <div className="pq-wrap">
          <section className="pq-hero" aria-labelledby="pq-hero-title">
            <p className="pq-script">Estimate</p>
            <h1 id="pq-hero-title" className="pq-h1" aria-label={`${q.customerName}님을 위한 결혼식 사회자 견적서`}>
              <span aria-hidden>
                {nameChars.map((ch, i) => <span key={i} className="pq-char" style={{ animationDelay: `${i * 0.04}s` }}>{ch === ' ' ? ' ' : ch}</span>)}
                <br />
                {titleChars.map((ch, i) => <span key={`t${i}`} className="pq-char pq-blue" style={{ animationDelay: `${(nameChars.length + i) * 0.04}s` }}>{ch === ' ' ? ' ' : ch}</span>)}
              </span>
            </h1>
            <p className="pq-grad">사회자 한 명이,<br />평생의 장면을 결정합니다.</p>
            <p className="pq-from">{q.partnerName} · {q.plannerName} 플래너가 보내 드렸어요</p>
            <HeroSlides />
          </section>
          <div className="pq-rise" style={{ animationDelay: '120ms' }}>{quoteCard}</div>
        </div>
        <div className="pq-wrap">{cert}</div>
        {sat}
        <div className="pq-wrap">
          {steps}
          <section className="pq-reveal pq-card pq-pay" aria-label="결제 수단">
            <p className="pq-pay-title">결제 수단</p>
            <div id="pq-toss-methods" />
            <div id="pq-toss-agreement" />
            {!clientKey && <p className="pq-sub" style={{ padding: '24px 0', textAlign: 'center' }}>결제 설정을 불러오지 못했어요</p>}
          </section>
          {failMsg && <p className="pq-fail">{failMsg}</p>}
          <p className="pq-foot">프리티풀(Freetiful) · 결제는 토스페이먼츠로 안전하게 처리돼요</p>
        </div>
        <div style={{ height: 130 }} />
        <div className="pq-bar">
          <div className="pq-bar-fade" />
          <div className="pq-bar-in">
            <div>
              <button type="button" className={`pq-btn${ready || preview ? ' bounce' : ''}`} disabled={!preview && (!ready || paying)} onClick={pay}>
                {preview ? `${won(q.amount)} 결제하기 · 미리보기` : paying ? '결제창 여는 중…' : ready ? `${won(q.amount)} 결제하기` : '결제창 불러오는 중…'}
              </button>
              <p className="pq-bar-note">{q.partnerName} · {q.plannerName} 플래너가 보낸 견적서예요</p>
            </div>
          </div>
        </div>
      </>
    ),
  );
}

const PAY_CSS = `
.pq { --ink: #191F28; --sub: #4E5968; --muted: #8B95A1; --line: #E5E8EB; --blue: #3182F6; --gray: #F2F5F9; min-height: 100dvh; background: #FFFFFF; color: var(--ink); font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Display', 'SF Pro Text', 'Apple SD Gothic Neo', 'Pretendard Variable', Pretendard, system-ui, sans-serif; word-break: keep-all; -webkit-font-smoothing: antialiased; letter-spacing: -0.01em; overflow-x: hidden; }
.pq * { box-sizing: border-box; margin: 0; }
.pq b, .pq strong, .pq h1, .pq h2 { font-weight: 700; }
.pq-wrap { max-width: 448px; margin: 0 auto; padding: 0 20px; }
.pq-center { text-align: center; }
.pq-blue { color: var(--blue); }
.pq-head { position: sticky; top: 0; z-index: 20; background: #FFFFFF; padding-top: env(safe-area-inset-top, 0px); }
.pq-head-in { max-width: 448px; margin: 0 auto; height: 56px; padding: 0 12px; display: flex; align-items: center; justify-content: space-between; }
.pq-logo { height: 24px; width: auto; }
.pq-head-side { width: 40px; }
.pq-back { width: 40px; height: 40px; margin-left: -4px; border-radius: 20px; border: 0; background: transparent; display: flex; align-items: center; justify-content: center; cursor: pointer; -webkit-tap-highlight-color: transparent; }
.pq-back:active { background: rgba(24,28,36,.08); }
.pq-preview-tag { height: 26px; padding: 0 10px; border-radius: 13px; background: #E8F3FF; color: var(--blue); font-size: 12px; font-weight: 700; display: inline-flex; align-items: center; }
.pq-script { font-family: 'Allura', cursive; font-size: 40px; line-height: 1; color: #D7DEE8; margin-bottom: -6px; font-weight: 400; }
.pq-script.dark { color: rgba(255,255,255,.15); font-size: 38px; }
.pq-h1 { font-size: 30px; line-height: 1.25; letter-spacing: -0.03em; color: #1A1A1A; }
.pq-hero { padding: 26px 0 8px; text-align: center; }
.pq-char { display: inline-block; opacity: 0; animation: pqChar .5s cubic-bezier(.34,1.56,.64,1) both; }
@keyframes pqChar { 0% { opacity: 0; transform: translateY(14px) scale(.85); } 100% { opacity: 1; transform: none; } }
.pq-grad { margin-top: 14px; font-size: 18px; line-height: 1.45; font-weight: 700; background-image: linear-gradient(90deg, #8B95A1 0%, #3182F6 25%, #8B95A1 50%, #3182F6 75%, #8B95A1 100%); background-size: 200% auto; -webkit-background-clip: text; background-clip: text; -webkit-text-fill-color: transparent; color: transparent; animation: pqGrad 5s linear infinite; }
@keyframes pqGrad { from { background-position: 0% center; } to { background-position: -200% center; } }
.pq-from { margin-top: 10px; font-size: 14px; color: var(--muted); }
.pq-slides { position: relative; margin-top: 24px; aspect-ratio: 1 / 1; border-radius: 30px; overflow: hidden; background: #EEF1F6; }
.pq-slides img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; transition: opacity .9s ease-in-out; }
.pq-card { background: #FFFFFF; border-radius: 24px; padding: 22px 20px; box-shadow: 0 0 0 1px #EEF1F6, 0 8px 28px rgba(49,130,246,.08); }
.pq-quote { margin-top: 16px; }
.pq-quote-top { display: flex; align-items: center; justify-content: space-between; }
.pq-tier { height: 24px; padding: 0 10px; border-radius: 12px; display: inline-flex; align-items: center; font-size: 11px; font-weight: 700; letter-spacing: .16em; background: #EEF1F6; color: #6B7684; }
.pq-tier.premium { background: #191F28; color: #E3C577; }
.pq-code { font-size: 12px; color: #B0B8C1; font-variant-numeric: tabular-nums; }
.pq-product { margin-top: 14px; font-size: 24px; font-weight: 700; letter-spacing: -0.02em; }
.pq-product-sub { margin-top: 4px; font-size: 14px; color: var(--muted); }
.pq-rows { margin-top: 18px; border-top: 1px solid #F2F4F6; }
.pq-rows > div { display: flex; justify-content: space-between; gap: 16px; padding: 13px 0; border-bottom: 1px solid #F2F4F6; font-size: 15px; line-height: 1.5; }
.pq-rows dt { color: var(--muted); flex-shrink: 0; }
.pq-rows dd { margin: 0; text-align: right; font-weight: 600; color: var(--ink); }
.pq-detail { margin-top: 14px; padding: 14px 16px; border-radius: 16px; background: var(--gray); }
.pq-detail p { font-size: 12.5px; font-weight: 700; color: var(--blue); }
.pq-detail span { display: block; margin-top: 6px; font-size: 14.5px; line-height: 1.65; color: var(--sub); white-space: pre-line; }
.pq-total { margin-top: 18px; display: flex; align-items: flex-end; justify-content: space-between; }
.pq-total span { font-size: 15px; font-weight: 600; color: var(--sub); display: flex; flex-direction: column; gap: 2px; }
.pq-total small { font-size: 12px; font-weight: 500; color: #B0B8C1; }
.pq-total b { font-size: 28px; letter-spacing: -0.02em; color: var(--blue); font-variant-numeric: tabular-nums; }
.pq-refund { margin-top: 8px; display: flex; justify-content: space-between; font-size: 14px; color: #F04452; }
.pq-reveal { opacity: 0; transform: translateY(24px); transition: opacity .95s cubic-bezier(.22,1,.36,1), transform .95s cubic-bezier(.22,1,.36,1); }
.pq-reveal.pq-in { opacity: 1; transform: none; }
.pq-cert { padding: 56px 0 8px; text-align: center; }
.pq-cert-sub { margin-top: 8px; font-size: 13px; color: #9AA4B2; }
.pq-grid2 { margin-top: 20px; display: grid; grid-template-columns: 1fr 1fr; gap: 10px; }
.pq-grid2 img { width: 100%; aspect-ratio: 1 / 1; border-radius: 30px; object-fit: cover; background: #EEF1F6; }
.pq-logos { margin: 16px 0 -4px; border-radius: 16px; background: #F9FAFB; padding: 24px 16px; }
.pq-logos div { display: flex; flex-wrap: wrap; align-items: center; justify-content: center; gap: 16px 20px; }
.pq-logos div + div { margin-top: 20px; }
.pq-logos img { width: auto; }
.pq-sat { position: relative; overflow: hidden; margin-top: 48px; background: #333D4B; color: #FFFFFF; text-align: center; padding: 56px 20px; }
.pq-sat .pq-h1 { position: relative; color: #FFFFFF; }
.pq-rings { position: absolute; right: 12px; top: 16px; width: 128px; pointer-events: none; filter: drop-shadow(0 16px 22px rgba(0,0,0,.45)); animation: pqFloat 4.5s ease-in-out infinite; }
@keyframes pqFloat { 0%, 100% { transform: translateY(0) rotate(0deg); } 50% { transform: translateY(-13px) rotate(-4deg); } }
.pq-stars { margin-top: 20px; display: flex; align-items: center; justify-content: center; gap: 6px; }
.pq-stars svg { opacity: 0; transform: scale(.2); }
.pq-in .pq-stars svg { animation: pqStar .55s cubic-bezier(.34,1.56,.64,1) forwards; }
@keyframes pqStar { 0% { opacity: 0; transform: scale(.2); } 70% { opacity: 1; transform: scale(1.28); } 100% { opacity: 1; transform: scale(1); } }
.pq-stars span { margin-left: 8px; font-size: 18px; font-weight: 700; }
.pq-sat-sub { margin-top: 8px; font-size: 14px; color: rgba(255,255,255,.7); }
.pq-stats { margin: 32px auto 0; max-width: 408px; display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
.pq-stats b { display: block; font-size: 30px; font-variant-numeric: tabular-nums; }
.pq-stats span { display: block; margin-top: 4px; font-size: 12px; color: rgba(255,255,255,.6); }
.pq-revs { margin: 32px -20px 0; overflow: hidden; -webkit-mask-image: linear-gradient(90deg, transparent 0%, #000 7%, #000 93%, transparent 100%); mask-image: linear-gradient(90deg, transparent 0%, #000 7%, #000 93%, transparent 100%); }
.pq-revs-track { display: flex; gap: 12px; padding: 0 20px; width: max-content; animation: pqScroll 36s linear infinite; }
.pq-revs-track img { width: 270px; flex: none; border-radius: 20px; background: #FFFFFF; box-shadow: 0 10px 28px rgba(0,0,0,.28); display: block; }
@keyframes pqScroll { from { transform: translateX(0); } to { transform: translateX(-50%); } }
.pq-h2 { font-size: 24px; letter-spacing: -0.02em; color: #1A1A1A; }
.pq-steps { padding-top: 56px; text-align: center; }
.pq-steps ol { margin-top: 22px; padding: 0; list-style: none; display: grid; gap: 10px; text-align: left; }
.pq-steps li { display: flex; gap: 14px; align-items: flex-start; padding: 18px; border-radius: 20px; background: var(--gray); }
.pq-steps em { width: 28px; height: 28px; flex-shrink: 0; border-radius: 14px; background: var(--blue); color: #FFFFFF; font-style: normal; font-size: 14px; font-weight: 700; display: flex; align-items: center; justify-content: center; }
.pq-steps span { font-size: 14.5px; line-height: 1.6; color: var(--sub); }
.pq-steps b { display: block; font-size: 16px; color: var(--ink); margin-bottom: 2px; }
.pq-pay { margin-top: 40px; padding: 18px 4px 8px; }
.pq-pay-title { padding: 0 16px 6px; font-size: 17px; font-weight: 700; }
.pq-fail { margin-top: 12px; border-radius: 14px; background: #FFEEEE; color: #E42939; padding: 13px 16px; font-size: 14px; line-height: 1.55; }
.pq-foot { margin-top: 18px; text-align: center; font-size: 12.5px; line-height: 1.7; color: #B0B8C1; }
.pq-bar { position: fixed; left: 0; right: 0; bottom: 0; z-index: 30; }
.pq-bar-fade { height: 36px; background: linear-gradient(rgba(255,255,255,0), #FFFFFF); }
.pq-bar-in { background: #FFFFFF; padding: 0 20px calc(env(safe-area-inset-bottom, 0px) + 16px); }
.pq-bar-in > div { max-width: 408px; margin: 0 auto; }
.pq-btn { width: 100%; height: 56px; border: 0; border-radius: 16px; background: var(--blue); color: #FFFFFF; font-size: 17px; font-weight: 700; cursor: pointer; font-variant-numeric: tabular-nums; transition: transform .12s ease, opacity .12s ease, background .12s ease; -webkit-tap-highlight-color: transparent; }
.pq-btn:active { transform: scale(.98); background: #1B64DA; }
.pq-btn:disabled { background: #F2F4F6; color: #8B95A1; cursor: default; transform: none; animation: none; }
.pq-btn.bounce:not(:disabled) { animation: pqBounce 2.6s ease-in-out infinite; }
@keyframes pqBounce { 0%, 70%, 100% { transform: translateY(0); } 80% { transform: translateY(-7px); } 88% { transform: translateY(0); } 93% { transform: translateY(-3px); } 98% { transform: translateY(0); } }
.pq-bar-note { margin-top: 10px; text-align: center; font-size: 13px; line-height: 1.5; color: rgba(0,19,43,.58); }
.pq-h { font-size: 24px; font-weight: 700; letter-spacing: -0.02em; line-height: 1.35; }
.pq-sub { margin-top: 10px; font-size: 15px; line-height: 1.65; color: var(--sub); }
.pq-done { width: 64px; height: 64px; border-radius: 32px; margin: 0 auto; display: flex; align-items: center; justify-content: center; background: var(--blue); color: #FFFFFF; }
.pq-done.gray { background: #D1D6DB; }
.pq-spin { display: inline-block; width: 28px; height: 28px; border-radius: 14px; border: 2.5px solid #E5E8EB; border-top-color: var(--blue); animation: pqSpin .8s linear infinite; }
@keyframes pqSpin { to { transform: rotate(360deg); } }
.pq-rise { animation: pqRise .5s cubic-bezier(.22,.61,.36,1) both; }
@keyframes pqRise { from { opacity: 0; transform: translateY(14px); } to { opacity: 1; transform: translateY(0); } }
.pq-toast { position: fixed; left: 50%; bottom: calc(env(safe-area-inset-bottom, 0px) + 112px); transform: translateX(-50%); z-index: 40; background: rgba(25,31,40,.92); color: #FFFFFF; font-size: 14.5px; font-weight: 500; padding: 12px 18px; border-radius: 14px; max-width: calc(100vw - 40px); text-align: center; }
@media (prefers-reduced-motion: reduce) {
  .pq-rise, .pq-revs-track, .pq-spin, .pq-rings, .pq-btn.bounce:not(:disabled) { animation: none; }
  .pq-char { animation: none; opacity: 1; }
  .pq-grad { animation: none; -webkit-text-fill-color: #7A828F; color: #7A828F; }
  .pq-reveal { opacity: 1; transform: none; }
  .pq-stars svg { opacity: 1; transform: none; animation: none !important; }
}
`;
