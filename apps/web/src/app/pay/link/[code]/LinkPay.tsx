'use client';

/**
 * 결제 링크 — 고객 화면(261226). 무엇을 · 얼마 → 이름 · 휴대폰 → 토스 결제위젯 → 끝 화면.
 *  · 토스가 이 주소 + paymentKey · orderId · amount 로 돌려보내면 승인하고 주소를 ?done=<주문번호> 로 바꾼다(새로고침해도 결과가 남는다).
 *  · 승인 답을 못 받으면 실패라고 하지 않는다 — '확인하고 있어요'로 두고 몇 초마다 다시 묻는다(두 번 결제 막기).
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { ANONYMOUS, loadTossPayments } from '@tosspayments/tosspayments-sdk';
import { errMsg } from '@/lib/api/sales.api';
import { payLinkApi, type PayLinkResult, type PublicPayLink } from '@/lib/api/payLink.api';
import { copyText, dateLabel, kstShort, won } from '@/components/sales/salesUi';

const phoneText = (v: string) => {
  const d = v.replace(/\D/g, '').slice(0, 11);
  return d.length < 4 ? d : d.length < 8 ? `${d.slice(0, 3)}-${d.slice(3)}` : `${d.slice(0, 3)}-${d.slice(3, d.length - 4)}-${d.slice(-4)}`;
};
/** 비어 있는 칸으로 — 머리에 가리지 않게 가운데로 */
const toBox = (el: HTMLInputElement | null) => { el?.focus({ preventScroll: true }); el?.scrollIntoView({ block: 'center', behavior: 'smooth' }); };
const ENDED = {
  waiting: ['입금을 기다리고 있어요', '이 링크로 가상계좌를 받은 분이 있어요. 입금하면 결제가 끝나요.'],
  paid: ['이미 결제한 링크예요', '결제가 끝난 링크라 다시 결제되지 않아요.'],
  refunded: ['환불된 결제예요', '다시 결제하려면 새 링크를 받아 주세요.'],
  closed: ['닫힌 링크예요', '링크를 보내 준 분에게 확인해 주세요.'],
  expired: ['결제할 수 있는 날이 지났어요', '링크를 보내 준 분에게 새 링크를 받아 주세요.'],
} as const;

export default function LinkPay({ code, clientKey }: { code: string; clientKey: string }) {
  const router = useRouter();
  const sp = useSearchParams();
  const [link, setLink] = useState<PublicPayLink | null>(null);
  const [done, setDone] = useState<PayLinkResult | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [confirming, setConfirming] = useState(false);
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [bad, setBad] = useState<'name' | 'phone' | null>(null);
  const [fail, setFail] = useState<string | null>(null);
  const [ready, setReady] = useState(false);
  const [paying, setPaying] = useState(false);
  const [copied, setCopied] = useState(false);
  const widgets = useRef<any>(null);
  const once = useRef(false);
  const nameBox = useRef<HTMLInputElement>(null);
  const phoneBox = useRef<HTMLInputElement>(null);
  const keep = `ft-paylink-${code}`;

  const load = useCallback(async () => {
    try { setLink(await payLinkApi.get(code)); setError(null); } catch (e) { setError(errMsg(e, '결제 링크를 불러오지 못했어요')); }
  }, [code]);
  const showResult = useCallback(async (orderId: string) => {
    try {
      const r = await payLinkApi.result(code, orderId);
      if (r.payment.status === 'started' || r.payment.status === 'failed') { setDone(null); setLink(r); if (r.payment.status === 'failed') setFail('결제가 되지 않았어요. 다시 시도해 주세요'); return; }
      setDone(r);
    } catch (e: any) {
      if (e?.response) { await load(); return; }
      setError('결과를 불러오지 못했어요. 결제는 한 번만 되니 잠시 뒤 새로고침해 주세요');
    }
  }, [code, load]);

  useEffect(() => {
    if (once.current) return;
    once.current = true;
    try { const k = JSON.parse(sessionStorage.getItem(keep) || '{}'); setName(k.name || ''); setPhone(k.phone || ''); } catch { /* 없으면 빈 칸 */ }
    const paymentKey = sp.get('paymentKey'), orderId = sp.get('orderId');
    if (paymentKey && orderId) {
      setConfirming(true);
      payLinkApi.confirm(code, { paymentKey, orderId, amount: Number(sp.get('amount')) })
        .then((r) => { setDone(r); router.replace(`/pay/link/${code}?done=${encodeURIComponent(orderId)}`, { scroll: false }); })
        .catch(async (e: any) => {
          if (e?.response && e.response.status < 500) {
            setFail(errMsg(e, '결제 승인에 실패했어요. 다시 시도해 주세요'));
            router.replace(`/pay/link/${code}`, { scroll: false });
            await load();
          } else { // 답을 못 받음 — 됐는지 안 됐는지는 서버에 묻는다
            router.replace(`/pay/link/${code}?done=${encodeURIComponent(orderId)}`, { scroll: false });
            await showResult(orderId);
          }
        })
        .finally(() => setConfirming(false));
      return;
    }
    const was = sp.get('done');
    if (was) { void showResult(was); return; }
    if (sp.get('fail')) {
      setFail(sp.get('code') === 'PAY_PROCESS_CANCELED' ? '결제를 취소했어요' : sp.get('message') || '결제하지 못했어요');
      router.replace(`/pay/link/${code}`, { scroll: false });
    }
    void load();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // 확인 중 · 입금 대기면 몇 초마다 다시 본다(입금은 화면을 보고 있을 때만)
  const status = done?.payment.status;
  const orderId = done?.payment.orderId;
  useEffect(() => {
    if (!orderId || (status !== 'checking' && status !== 'waiting')) return;
    const t = window.setInterval(() => { if (document.visibilityState === 'visible') void showResult(orderId); }, status === 'checking' ? 4_000 : 15_000);
    return () => window.clearInterval(t);
  }, [status, orderId, showResult]);

  const open = !confirming && !done && link?.state === 'open';
  const amount = link?.amount ?? 0;
  useEffect(() => {
    if (!open || !clientKey) return;
    let off = false;
    (async () => {
      try {
        const w = ((await loadTossPayments(clientKey)) as any).widgets({ customerKey: ANONYMOUS });
        if (off) return;
        await w.setAmount({ currency: 'KRW', value: amount });
        await Promise.all([w.renderPaymentMethods({ selector: '#pl-methods', variantKey: 'DEFAULT' }), w.renderAgreement({ selector: '#pl-agree', variantKey: 'AGREEMENT' })]);
        if (!off) { widgets.current = w; setReady(true); }
      } catch (e) {
        console.error('[toss widgets]', e);
        if (!off) setFail('결제창을 불러오지 못했어요. 새로고침해 주세요');
      }
    })();
    return () => { off = true; widgets.current = null; setReady(false); };
  }, [open, clientKey, amount]);

  const pay = async () => {
    if (paying || !ready || !widgets.current) return;
    const who = name.trim(), tel = phone.replace(/\D/g, '');
    if (who.length < 2) { setBad('name'); toBox(nameBox.current); return; }
    if (!/^01\d{8,9}$/.test(tel)) { setBad('phone'); toBox(phoneBox.current); return; }
    setBad(null); setFail(null); setPaying(true);
    try { sessionStorage.setItem(keep, JSON.stringify({ name: who, phone })); } catch { /* 못 적어도 결제는 된다 */ }
    try {
      const o = await payLinkApi.order(code, { name: who, phone: tel });
      if (o.amount !== amount) { await load(); throw new Error('금액이 바뀌었어요. 다시 확인하고 결제해 주세요'); }
      const here = `${window.location.origin}/pay/link/${code}`;
      await widgets.current.requestPayment({ orderId: o.orderId, orderName: o.orderName, successUrl: here, failUrl: `${here}?fail=1`, customerName: o.customerName, customerMobilePhone: o.customerPhone });
    } catch (e: any) {
      setFail(e?.code === 'USER_CANCEL' ? '결제를 취소했어요' : errMsg(e, e?.message || '결제를 시작하지 못했어요'));
      if (e?.response?.status === 400) await load(); // 그사이 닫혔거나 다른 분이 결제했다
    } finally { setPaying(false); }
  };

  const l = done ?? link;
  const p = done?.payment;
  const summary = l && (
    <dl className="pl-rows">
      <div><dt>결제 내용</dt><dd>{l.title}</dd></div>
      <div><dt>금액</dt><dd>{won(p?.amount ?? l.amount)}</dd></div>
      {p?.method && p.status !== 'waiting' && <div><dt>결제 수단</dt><dd>{p.method}</dd></div>}
      {p?.paidAt && <div><dt>결제한 때</dt><dd>{kstShort(p.paidAt)}</dd></div>}
      {!!p?.refundAmount && <div><dt>환불</dt><dd>{won(p.refundAmount)}</dd></div>}
    </dl>
  );
  const end = (tone: 'ok' | 'wait' | 'off', title: string, desc: string, more?: React.ReactNode) => (
    <main className="pl-wrap pl-end" aria-live="polite">
      <Mark tone={tone} />
      <h1 className="pl-end-t">{title}</h1>
      <p className="pl-end-s">{desc}</p>
      {more}
    </main>
  );

  return (
    <div className="pl">
      <style dangerouslySetInnerHTML={{ __html: CSS }} />
      <header className="pl-head"><img src="/images/logo-freetiful-wordmark.svg" alt="프리티풀" /></header>
      {confirming || p?.status === 'checking' ? end('wait', '결제를 확인하고 있어요', '잠시만 기다려 주세요. 다시 결제하지 않아도 돼요.')
        : p?.status === 'paid' ? end('ok', '결제가 끝났어요', `${won(p.amount - p.refundAmount)}을 결제했어요`, <>{summary}{p.receiptUrl && <a className="pl-btn sub" href={p.receiptUrl} target="_blank" rel="noreferrer">영수증 보기</a>}</>)
        : p?.status === 'refunded' ? end('off', '환불된 결제예요', '카드사에 따라 며칠 걸릴 수 있어요.', summary)
        : p?.status === 'waiting' ? end('wait', '아래 계좌로 입금해 주세요', '입금하면 결제가 끝나요. 입금 안내는 문자로도 보내 드렸어요.', (
          <>
            <dl className="pl-rows">
              <div><dt>계좌</dt><dd>{p.account?.bank} {p.account?.number}</dd></div>
              <div><dt>금액</dt><dd>{won(p.amount)}</dd></div>
              {p.account?.due && <div><dt>입금 기한</dt><dd>{kstShort(p.account.due)}까지</dd></div>}
            </dl>
            <button type="button" className="pl-btn sub" onClick={async () => { if (await copyText(p.account?.number || '')) { setCopied(true); window.setTimeout(() => setCopied(false), 1800); } }}>{copied ? '복사했어요' : '계좌번호 복사'}</button>
          </>
        ))
        : error ? end('off', '링크를 열 수 없어요', error)
        : !link ? <main className="pl-wrap" aria-busy><div className="pl-sk" style={{ width: 90, height: 18, marginTop: 36 }} /><div className="pl-sk" style={{ width: 200, height: 40, marginTop: 14 }} /><div className="pl-sk" style={{ height: 300, marginTop: 40 }} /></main>
        : link.state !== 'open' ? end(link.state === 'paid' ? 'ok' : link.state === 'waiting' ? 'wait' : 'off', ENDED[link.state][0], ENDED[link.state][1], summary)
        : (
          <>
            <main className="pl-wrap">
              <section className="pl-top">
                <h1>{link.title}</h1>
                <p className="pl-amount">{link.amount.toLocaleString('ko-KR')}<small>원</small></p>
                {link.expiresOn && <p className="pl-by">{dateLabel(link.expiresOn, false)}까지 결제할 수 있어요</p>}
                {link.detail && <p className="pl-detail">{link.detail}</p>}
              </section>
              <section className="pl-form" aria-label="결제하는 분">
                <label><span>이름</span>
                  <input ref={nameBox} value={name} onChange={(e) => { setName(e.target.value); if (bad === 'name') setBad(null); }} placeholder="결제하는 분 이름" autoComplete="name" maxLength={30} aria-invalid={bad === 'name'} />
                </label>
                {bad === 'name' && <p className="pl-bad" role="alert">이름을 두 글자 이상 적어 주세요</p>}
                <label><span>휴대폰</span>
                  <input ref={phoneBox} value={phone} onChange={(e) => { setPhone(phoneText(e.target.value)); if (bad === 'phone') setBad(null); }} placeholder="010-0000-0000" type="tel" inputMode="numeric" autoComplete="tel-national" aria-invalid={bad === 'phone'} />
                </label>
                {bad === 'phone' && <p className="pl-bad" role="alert">휴대폰 번호를 다시 확인해 주세요</p>}
              </section>
              <section className="pl-toss" aria-label="결제 수단">
                <div id="pl-methods" />
                <div id="pl-agree" />
                {!clientKey && <p className="pl-end-s" style={{ padding: '80px 24px', textAlign: 'center' }}>결제 설정을 불러오지 못했어요</p>}
              </section>
              <Company />
            </main>
            <div className="pl-bar">
              {fail && <p className="pl-fail" role="alert">{fail}</p>}
              <button type="button" className="pl-btn" disabled={!ready || paying} onClick={pay}>{paying ? '결제창 여는 중' : ready || fail || !clientKey ? `${won(link.amount)} 결제하기` : '결제창 불러오는 중'}</button>
            </div>
          </>
        )}
      {!open && <div className="pl-wrap"><Company /></div>}
    </div>
  );
}

function Mark({ tone }: { tone: 'ok' | 'wait' | 'off' }) {
  return (
    <span className={`pl-mark ${tone}`} aria-hidden>
      <svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round">
        {tone === 'ok' ? <path d="M5 12.6 9.8 17.4 19.2 7.4" /> : tone === 'wait' ? <path d="M12 4.6v7.8l5 3" /> : <path d="M12 4.8v9M12 19v.01" />}
      </svg>
    </span>
  );
}
function Company() {
  return (
    <footer className="pl-foot">
      <p>주식회사커넥트풀 · 대표 서나웅 · 사업자등록번호 391-86-03659</p>
      <p>통신판매업 2026-서울중구-699호 · 서울시 중구 퇴계로36길 2, 충무로관 본관 130호</p>
      <p>freetiful2025@gmail.com</p>
      <p className="lk"><a href="/terms/service" target="_blank" rel="noreferrer">이용약관</a><a href="/terms/privacy" target="_blank" rel="noreferrer">개인정보 처리방침</a><a href="/terms/refund" target="_blank" rel="noreferrer">환불 규정</a></p>
    </footer>
  );
}

const CSS = `
.pl { min-height: 100dvh; background: #fff; color: #191F28; font-family: 'Pretendard Variable', Pretendard, -apple-system, BlinkMacSystemFont, 'Apple SD Gothic Neo', sans-serif; letter-spacing: -0.02em; -webkit-text-size-adjust: 100%; }
.pl * { box-sizing: border-box; margin: 0; }
.pl-head { padding: calc(env(safe-area-inset-top, 0px) + 16px) 24px 12px; max-width: 480px; margin: 0 auto; }
.pl-head img { display: block; height: 20px; width: auto; }
.pl-wrap { max-width: 480px; margin: 0 auto; padding: 0 24px; }
.pl-top { padding: 28px 0 30px; }
.pl-top h1 { font-size: 17px; font-weight: 600; line-height: 1.45; color: #4E5968; word-break: keep-all; overflow-wrap: anywhere; }
.pl-amount { margin-top: 4px; font-size: 36px; font-weight: 700; line-height: 1.25; letter-spacing: -0.035em; font-variant-numeric: tabular-nums; }
.pl-amount small { margin-left: 2px; font-size: 24px; font-weight: 700; }
.pl-by { margin-top: 8px; font-size: 14px; color: #6B7684; }
.pl-detail { margin-top: 20px; padding-top: 20px; border-top: 1px solid #F2F4F6; font-size: 15px; line-height: 1.65; color: #4E5968; white-space: pre-wrap; overflow-wrap: anywhere; }
.pl-form label { display: flex; align-items: center; height: 58px; border-bottom: 1px solid #E5E8EB; transition: border-color .16s ease; }
.pl-form label:focus-within { border-color: #3182F6; }
.pl-form label:has([aria-invalid=true]) { border-color: #F04452; }
.pl-form label span { flex: 0 0 84px; font-size: 15px; color: #6B7684; }
.pl-form input { flex: 1; min-width: 0; height: 100%; padding: 0; border: 0; outline: 0; background: transparent; color: #191F28; font-family: inherit; font-size: 17px; font-weight: 500; letter-spacing: -0.02em; }
.pl-form input::placeholder { color: #B0B8C1; font-weight: 400; }
.pl-bad { padding: 7px 0 2px 84px; font-size: 13px; color: #F04452; }
.pl-toss { margin: 26px -24px 0; min-height: 320px; }
.pl-bar { position: sticky; bottom: 0; z-index: 10; max-width: 480px; margin: 0 auto; padding: 20px 24px calc(env(safe-area-inset-bottom, 0px) + 16px); background: linear-gradient(180deg, rgba(255,255,255,0) 0, #fff 20px); }
.pl-btn { display: flex; align-items: center; justify-content: center; width: 100%; height: 48px; border: 0; border-radius: 14px; background: #3182F6; color: #fff; font-family: inherit; font-size: 17px; font-weight: 600; letter-spacing: -0.02em; text-decoration: none; cursor: pointer; transition: background .16s ease, opacity .16s ease; -webkit-tap-highlight-color: transparent; }
.pl-btn:active { background: #2272EB; } .pl-btn:disabled { opacity: .45; cursor: default; }
.pl-btn.sub { margin-top: 24px; background: #E8F3FF; color: #2272EB; } .pl-btn.sub:active { background: #D6E9FF; }
.pl-fail { margin-bottom: 10px; text-align: center; font-size: 14px; color: #F04452; word-break: keep-all; }
.pl-end { display: flex; flex-direction: column; align-items: center; padding-top: 72px; text-align: center; }
.pl-mark { display: flex; align-items: center; justify-content: center; width: 60px; height: 60px; border-radius: 50%; background: #F2F4F6; color: #6B7684; animation: plPop .42s cubic-bezier(.2,.9,.3,1.2) both; }
.pl-mark.ok { background: #3182F6; color: #fff; } .pl-mark.wait { background: #E8F3FF; color: #3182F6; }
@keyframes plPop { from { transform: scale(.7); opacity: 0; } to { transform: none; opacity: 1; } }
.pl-end-t { margin-top: 20px; font-size: 22px; font-weight: 700; line-height: 1.35; }
.pl-end-s { margin-top: 6px; text-wrap: balance; font-size: 15px; line-height: 1.55; color: #6B7684; word-break: keep-all; }
.pl-rows { width: 100%; margin-top: 32px; padding: 8px 0; border-top: 1px solid #F2F4F6; border-bottom: 1px solid #F2F4F6; }
.pl-rows div { display: flex; justify-content: space-between; gap: 20px; padding: 10px 0; font-size: 15px; line-height: 1.5; }
.pl-rows dt { flex: none; color: #6B7684; } .pl-rows dd { text-align: right; font-weight: 600; overflow-wrap: anywhere; font-variant-numeric: tabular-nums; }
.pl-foot { padding: 32px 0 24px; font-size: 12px; line-height: 1.7; color: #8B95A1; word-break: keep-all; }
.pl-foot .lk { display: flex; gap: 14px; margin-top: 8px; } .pl-foot a { color: #6B7684; text-decoration: none; }
.pl-sk { border-radius: 10px; background: #F2F4F6; }
@media (prefers-reduced-motion: reduce) { .pl * { animation: none !important; transition: none !important; } }
`;
