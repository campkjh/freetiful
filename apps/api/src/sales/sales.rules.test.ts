import { test } from 'node:test';
import assert from 'node:assert/strict';
import { addToTally, cleanDate, customerStage, kstToday, cleanPhone, cleanTime, commissionOf, emptyTally, kstMonth, kstMonthRange, monthLedger, orderCommission, parsePlannerLines, randomToken, readProducts } from './sales.rules';

test('조앤힐 30%: 35만원 → 수수료 10.5만원 · 프리티풀 24.5만원', () => {
  assert.equal(commissionOf(350000, 30), 105000);
  const o = { status: 'paid', amount: 350000, refundAmount: 0, commissionRate: 30 };
  assert.equal(orderCommission(o), 105000);
  assert.equal(orderCommission({ ...o, status: 'sent' }), 0);
  assert.equal(orderCommission({ ...o, status: 'cancelled' }), 0);
  // 반 환불 → 수수료도 반
  assert.equal(orderCommission({ ...o, refundAmount: 175000 }), 52500);
  assert.equal(orderCommission({ ...o, status: 'refunded', refundAmount: 350000 }), 0);
});

test('KST 달 경계 — 12월 31일 23시 KST 는 12월, 1월 1일 0시 KST 는 1월', () => {
  assert.equal(kstMonth('2026-12-31T14:59:59Z'), '2026-12');
  assert.equal(kstMonth('2026-12-31T15:00:00Z'), '2027-01');
  const r = kstMonthRange('2026-12')!;
  assert.equal(r.from.toISOString(), '2026-11-30T15:00:00.000Z');
  assert.equal(r.to.toISOString(), '2026-12-31T15:00:00.000Z');
  assert.equal(kstMonthRange('2026-13'), null);
});

test('월 정산: 지난달 결제를 이번 달 환불하면 이번 달 수수료에서 깎인다(차기 정산금 차감)', () => {
  const o = { status: 'refunded', amount: 350000, refundAmount: 350000, commissionRate: 30, paidAt: '2026-12-10T03:00:00Z', refundedAt: '2027-01-05T03:00:00Z' };
  assert.deepEqual(monthLedger(o, '2026-12'), { sales: 350000, refunds: 0, commission: 105000, paidCount: 1 });
  assert.deepEqual(monthLedger(o, '2027-01'), { sales: 0, refunds: 350000, commission: -105000, paidCount: 0 });
  // 같은 달 결제·환불은 서로 지워진다
  const same = { ...o, refundedAt: '2026-12-20T03:00:00Z' };
  assert.deepEqual(monthLedger(same, '2026-12'), { sales: 350000, refunds: 350000, commission: 0, paidCount: 1 });
});

test('묶음: 보낸 견적 수 · 결제 · 순매출 · 프리티풀 귀속', () => {
  const m = '2026-12';
  let t = emptyTally();
  t = addToTally(t, { createdAt: '2026-12-01T00:00:00Z', status: 'paid', amount: 350000, refundAmount: 0, commissionRate: 30, paidAt: '2026-12-02T00:00:00Z', refundedAt: null }, m);
  t = addToTally(t, { createdAt: '2026-12-03T00:00:00Z', status: 'sent', amount: 350000, refundAmount: 0, commissionRate: 30, paidAt: null, refundedAt: null }, m);
  t = addToTally(t, { createdAt: '2026-12-04T00:00:00Z', status: 'paid', amount: 350000, refundAmount: 175000, commissionRate: 30, paidAt: '2026-12-05T00:00:00Z', refundedAt: '2026-12-06T00:00:00Z' }, m);
  assert.deepEqual(t, { sent: 3, paidCount: 2, sales: 700000, refunds: 175000, net: 525000, commission: 157500, freetiful: 367500 });
});

test('입력 다듬기', () => {
  assert.equal(cleanPhone('010-1234-5678'), '01012345678');
  assert.equal(cleanPhone('+82 10 1234 5678'), '01012345678');
  assert.equal(cleanPhone('02-123-4567'), null);
  assert.equal(cleanDate('2027-02-30'), null);
  assert.equal(cleanDate('2027-03-14'), '2027-03-14');
  assert.equal(cleanTime('9:30'), '09:30');
  assert.equal(cleanTime('24:00'), null);
  assert.deepEqual(readProducts([{ key: 'p1', name: '결혼식 1부 전문사회자', price: 350000 }, { key: '', name: 'x', price: 1 }]), [{ key: 'p1', name: '결혼식 1부 전문사회자', price: 350000 }]);
});

test('플래너 명단 붙여 넣기 — 이름만 · 이름+번호 · 쉼표/탭', () => {
  assert.deepEqual(parsePlannerLines('김하늘\n이바다 010-1111-2222\n\n박구름,01033334444\n최별\t010 5555 6666'), [
    { name: '김하늘', phone: null },
    { name: '이바다', phone: '01011112222' },
    { name: '박구름', phone: '01033334444' },
    { name: '최별', phone: '01055556666' },
  ]);
});

test('링크 조각 — 길이·글자', () => {
  const t = randomToken(22);
  assert.equal(t.length, 22);
  assert.match(t, /^[A-HJ-NP-Za-km-z2-9]+$/);
  assert.notEqual(randomToken(22), t);
});

test('고객 단계(CRM) — 결제 > 보류 > 결제 전 > 상담 중, 예식 지나면 예식 끝', () => {
  const today = '2027-03-10';
  assert.equal(customerStage('lead', [], today), 'lead');
  assert.equal(customerStage('lost', [], today), 'lost');
  assert.equal(customerStage('lead', [{ status: 'cancelled', weddingDate: '2027-04-01' }], today), 'lead');
  assert.equal(customerStage('lead', [{ status: 'sent', weddingDate: '2027-04-01' }], today), 'quoted');
  assert.equal(customerStage('lost', [{ status: 'sent', weddingDate: '2027-04-01' }], today), 'lost');
  assert.equal(customerStage('lost', [{ status: 'paid', weddingDate: '2027-04-01' }], today), 'paid');
  assert.equal(customerStage('lead', [{ status: 'paid', weddingDate: '2027-03-10' }], today), 'paid');
  assert.equal(customerStage('lead', [{ status: 'paid', weddingDate: '2027-03-09' }], today), 'done');
  assert.equal(kstToday(new Date('2027-03-09T15:30:00Z')), '2027-03-10');
});
