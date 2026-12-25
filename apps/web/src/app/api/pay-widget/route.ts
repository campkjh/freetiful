/**
 * iOS 앱 주문서 속 토스 칸 — 결제 수단 · 약관만 그리는 작은 문서(앱 웹뷰 전용).
 * 주문서 · 연락처 · 금액 · [결제하기] · 결과 화면은 앱이 그린다(apps/ios …/Native/Screens/Pay). 웹 결제 화면은 /pros/[id]/checkout 그대로.
 *  · 문서 → 앱: webkit.messageHandlers.ftPay {op: 'size' | 'ready' | 'broken' | 'error'}
 *  · 앱 → 문서: ftPay.amount(금액) · ftPay.request({orderId, orderName, amount, proId, name, email, phone})
 *  · 끝나면 토스가 /payment/success · /payment/fail 로 보내고, 그 이동을 앱이 가로채 승인한다(승인은 로그인한 앱이 POST /payment/confirm)
 */
export const dynamic = 'force-dynamic';

export function GET(request: Request) {
  const q = new URL(request.url).searchParams;
  const customer = (q.get('customer') || '').replace(/[^\w\-=.@]/g, '').slice(0, 50);
  const conf = JSON.stringify({
    key: process.env.NEXT_PUBLIC_TOSS_CLIENT_KEY || process.env.TOSS_CLIENT_KEY || '',
    amount: Math.max(100, Math.floor(Number(q.get('amount')) || 0)),
    customer: customer.length > 1 ? customer : '',
  }).replace(/</g, '\\u003c');

  return new Response(
    `<!doctype html>
<html lang="ko"><head><meta charset="utf-8"><title>프리티풀 결제 수단</title>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no"><meta name="robots" content="noindex">
<style>html,body{margin:0;background:#fff;-webkit-text-size-adjust:100%;-webkit-touch-callout:none;-webkit-user-select:none;user-select:none}#agree{margin-top:12px}</style>
</head><body><div id="box"><div id="methods"></div><div id="agree"></div></div>
<script src="https://js.tosspayments.com/v2/standard"></script>
<script>
(function () {
  var conf = ${conf}, box = document.getElementById('box'), widgets = null;
  var post = function (m) { try { window.webkit.messageHandlers.ftPay.postMessage(m); } catch (e) {} };
  var why = function (op, e) { post({ op: op, code: String((e && e.code) || ''), message: String((e && e.message) || '') }); };
  new ResizeObserver(function () { post({ op: 'size', height: box.offsetHeight }); }).observe(box);
  window.ftPay = {
    amount: function (n) { conf.amount = n; if (widgets) widgets.setAmount({ currency: 'KRW', value: n }).catch(function () {}); },
    request: function (o) {
      widgets.setAmount({ currency: 'KRW', value: o.amount }).then(function () {
        return widgets.requestPayment({
          orderId: o.orderId, orderName: o.orderName,
          successUrl: location.origin + '/payment/success?proId=' + encodeURIComponent(o.proId || ''), failUrl: location.origin + '/payment/fail',
          customerName: o.name || undefined, customerEmail: o.email || undefined, customerMobilePhone: o.phone || undefined,
          card: { appScheme: 'freetiful://pay-return' }
        });
      }).catch(function (e) { why('error', e); });
    }
  };
  (async function () {
    try {
      if (!conf.key || !window.TossPayments) throw new Error('결제창을 불러오지 못했습니다');
      var toss = window.TossPayments(conf.key);
      var made = toss.widgets({ customerKey: conf.customer || window.TossPayments.ANONYMOUS });
      await made.setAmount({ currency: 'KRW', value: conf.amount });
      await Promise.all([
        made.renderPaymentMethods({ selector: '#methods', variantKey: 'DEFAULT' }),
        made.renderAgreement({ selector: '#agree', variantKey: 'AGREEMENT' })
      ]);
      widgets = made;
      await made.setAmount({ currency: 'KRW', value: conf.amount });
      post({ op: 'ready' });
    } catch (e) { why('broken', e); }
  })();
})();
</script></body></html>`,
    { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'x-robots-tag': 'noindex' } },
  );
}
