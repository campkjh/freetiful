/* 돌리기: (cd apps/api && npx tsx --test src/pay-link/pay-link.test.ts) — DB · 토스 없이 가짜로 */
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { linkState, parseLink, parsePayer } from './pay-link.rules';
import { PayLinkService } from './pay-link.service';

type Row = Record<string, any>;
const hit = (r: Row, w: Row = {}): boolean => Object.entries(w).every(([k, v]) => {
  if (k === 'OR') return (v as Row[]).some((x) => hit(r, x));
  if (v && typeof v === 'object' && !(v instanceof Date)) return 'in' in v ? v.in.includes(r[k]) : 'not' in v ? r[k] !== v.not : false;
  return (r[k] ?? null) === v;
});
/** 표 두 개 */
const fakeDb = () => {
  const t: { link: Row[]; pay: Row[] } = { link: [], pay: [] };
  let n = 0;
  const table = (name: 'link' | 'pay', init: Row) => ({
    create: async ({ data }: any) => { const r = { ...init, id: `${name}${++n}`, createdAt: new Date(), updatedAt: new Date(), ...data }; t[name].push(r); return { ...r }; },
    findUnique: async ({ where, include }: any) => { const r = t[name].find((x) => hit(x, where)); return r ? { ...r, ...(include ? { payments: t.pay.filter((p) => p.linkId === r.id && hit(p, include.payments.where)) } : {}) } : null; },
    findFirst: async ({ where }: any) => { const r = t[name].find((x) => hit(x, where)); return r ? { ...r } : null; },
    updateMany: async ({ where, data }: any) => { await null; const l = t[name].filter((x) => hit(x, where)); l.forEach((r) => Object.assign(r, data, { updatedAt: new Date() })); return { count: l.length }; },
    update: async ({ where, data }: any) => { const r = t[name].find((x) => hit(x, where))!; Object.assign(r, data); return { ...r }; },
  });
  const prisma: any = { payLink: table('link', { closedAt: null, claimId: null, expiresOn: null, detail: null, single: true }), payLinkPayment: table('pay', { status: 'started', paymentKey: null, refundAmount: 0, refundedAt: null, refundReason: null }), user: { findUnique: async () => ({ name: '만든이' }) } };
  // 트랜잭션 — 하나씩 돌고, 던지면 자기가 바꾼 줄만 되돌린다(다른 요청이 바꾼 것은 그대로)
  let chain = Promise.resolve();
  prisma.$transaction = (fn: any) => {
    const run = chain.then(async () => {
      const undo: Array<() => void> = [];
      const noted = (name: 'link' | 'pay') => ({ updateMany: async ({ where, data }: any) => {
        const l = t[name].filter((x) => hit(x, where));
        l.forEach((r) => { const was = Object.fromEntries(Object.keys(data).map((k) => [k, r[k]])); undo.push(() => Object.assign(r, was)); Object.assign(r, data); });
        return { count: l.length };
      } });
      try { return await fn({ payLink: noted('link'), payLinkPayment: noted('pay') }); } catch (e) { undo.reverse().forEach((f) => f()); throw e; }
    });
    chain = run.then(() => undefined, () => undefined);
    return run;
  };
  return { t, prisma };
};
const make = async (body: Row = {}) => {
  const { t, prisma } = fakeDb(), told: string[] = [], calls: string[] = [];
  const answers: Row = {};
  class Fake extends PayLinkService {
    protected async callToss(method: 'GET' | 'POST', path: string, b?: any): Promise<any> {
      calls.push(`${method} ${path}`);
      const key = path === '/confirm' ? 'confirm' : path.endsWith('/cancel') ? 'cancel' : 'get';
      return typeof answers[key] === 'function' ? answers[key](b, path) : answers[key] ?? { kind: 'unknown' };
    }
  }
  const s = new Fake(prisma, { get: () => '' } as any, { createNotification: async (_u: string, _t: string, _h: string, text: string) => { told.push(text); } } as any);
  const link = await s.create({ id: 'u1' }, { kind: 'lesson', amount: 300000, ...body });
  const start = (name = '김하나') => s.startPay(link.code, { name, phone: '010-1111-2222' });
  const toss = (orderId: string, status = 'DONE', more: Row = {}) => ({ kind: 'ok', toss: { orderId, paymentKey: `k-${orderId}`, totalAmount: 300000, status, method: '카드', approvedAt: '2026-12-26T21:00:00+09:00', ...more } });
  const confirm = (o: string) => s.confirmPay(link.code, { orderId: o, paymentKey: `k-${o}`, amount: 300000 });
  answers.confirm = (b: any) => toss(b.orderId);
  return { s, t, link, start, confirm, toss, answers, told, calls };
};

test('만들기 — 금액만 정하면 된다, 범위 밖 · 지난 마감일은 안 된다', () => {
  assert.deepEqual(parseLink({ kind: 'lesson', amount: 300000 }), { ok: true, value: { kind: 'lesson', title: '수강료', amount: 300000, detail: null, single: true, expiresOn: null } });
  for (const amount of [0, 999, 1.5, 50_000_001, 'x', null]) assert.equal(parseLink({ amount }).ok, false);
  assert.equal(parseLink({ amount: 5000, expiresOn: '2026-12-25' }, '2026-12-26').ok, false);
  assert.equal(parseLink({ kind: 'constructor', amount: 5000 }).ok && (parseLink({ kind: 'constructor', amount: 5000 }) as any).value.kind, 'etc');
  assert.equal(parsePayer({ name: '김', phone: '01011112222' }).ok, false);
  assert.equal(parsePayer({ name: '김하나', phone: '02-123-4567' }).ok, false);
  assert.equal(linkState({ single: true, closedAt: null, expiresOn: new Date('2026-12-26T00:00:00Z'), claimId: null }, null, '2026-12-26'), 'open'); // 마감일 당일은 된다
  assert.equal(linkState({ single: true, closedAt: null, expiresOn: new Date('2026-12-26T00:00:00Z'), claimId: null }, null, '2026-12-27'), 'expired');
});

test('카드 결제 — 결제되고, 만든 사람에게 한 번 알리고, 한 번짜리 링크는 끝난다', async () => {
  const m = await make(), o = await m.start();
  const r = await m.confirm(o.orderId);
  assert.deepEqual([r.payment.status, r.state, m.told.length], ['paid', 'paid', 1]);
  assert.ok(!JSON.stringify(r).includes('01011112222') && !JSON.stringify(r).includes('김하나')); // 고객 화면에 이름 · 번호 안 나감
  await m.confirm(o.orderId); // 새로고침
  assert.equal(m.calls.filter((c) => c.endsWith('/confirm')).length, 1);
  await assert.rejects(m.start('이두리'), /이미 결제한 링크/);
});

test('금액을 고쳐 보내면 승인하지 않는다', async () => {
  const m = await make(), o = await m.start();
  await assert.rejects(m.s.confirmPay(m.link.code, { orderId: o.orderId, paymentKey: 'k', amount: 1000 }), /금액이 달라요/);
  assert.equal(m.calls.length, 0);
  const other = await make();
  await assert.rejects(other.s.confirmPay(other.link.code, { orderId: o.orderId, paymentKey: 'k', amount: 300000 }), /맞지 않아요/);
});

test('한 번짜리 링크를 둘이 동시에 결제하면 하나만 승인된다 · 여러 명 링크는 모두', async () => {
  const m = await make(), a = await m.start(), b = await m.start('이두리');
  const r = await Promise.allSettled([m.confirm(a.orderId), m.confirm(b.orderId)]);
  assert.deepEqual(r.map((x) => x.status).sort(), ['fulfilled', 'rejected']);
  assert.equal(m.calls.filter((c) => c.endsWith('/confirm')).length, 1);
  assert.deepEqual(m.t.pay.map((p) => p.status).sort(), ['paid', 'started']); // 진 쪽은 돈이 안 나갔다
  const many = await make({ single: false }), c = await many.start(), d = await many.start('이두리');
  await Promise.all([many.confirm(c.orderId), many.confirm(d.orderId)]);
  assert.deepEqual([many.t.pay.map((p) => p.status), (await many.s.get(many.link.id)).paidAmount], [['paid', 'paid'], 600000]);
});

test('승인 답을 못 받으면 실패로 치지 않고, 다시 물어 결제 완료로', async () => {
  const m = await make(), o = await m.start();
  m.answers.confirm = { kind: 'unknown' };
  assert.equal((await m.confirm(o.orderId)).payment.status, 'checking');
  m.t.pay[0].updatedAt = new Date(Date.now() - 5000);
  m.answers.get = m.toss(o.orderId, 'IN_PROGRESS'); // 토스가 아직 처리하는 중
  assert.equal((await m.s.result(m.link.code, o.orderId)).payment.status, 'checking');
  await assert.rejects(m.start('이두리')); // 그동안 다른 사람이 또 결제하지 못한다
  m.answers.get = m.toss(o.orderId);
  assert.equal((await m.s.result(m.link.code, o.orderId)).payment.status, 'paid');
  assert.equal(m.told.length, 1);
});

test('카드가 거절되면 링크가 풀려 다시 결제할 수 있고, 늦게라도 결제됐다면 놓치지 않는다', async () => {
  const m = await make(), o = await m.start();
  m.answers.confirm = { kind: 'no', message: '한도 초과' };
  m.answers.get = m.toss(o.orderId, 'IN_PROGRESS');
  await assert.rejects(m.confirm(o.orderId), /한도 초과/);
  assert.deepEqual([m.t.pay[0].status, m.t.link[0].claimId], ['failed', null]);
  await m.start(); // 다시 된다
  m.answers.get = m.toss(o.orderId);
  assert.equal(await m.s.handleTossWebhook({ orderId: o.orderId, paymentKey: null }), 'handled');
  assert.deepEqual([m.t.pay[0].status, m.t.link[0].claimId], ['paid', m.t.pay[0].id]);
});

test('가상계좌 — 입금 전에는 대기, 웹훅이 오면 토스에 물어 확정, 기한이 지나면 링크가 풀린다', async () => {
  const m = await make(), o = await m.start();
  m.answers.confirm = m.toss(o.orderId, 'WAITING_FOR_DEPOSIT', { method: '가상계좌', virtualAccount: { bankCode: '20', accountNumber: '123', dueDate: '2026-12-29T23:59:59' } });
  const r = await m.confirm(o.orderId);
  assert.deepEqual([r.payment.status, r.payment.account?.bank, r.payment.account?.number, r.state, m.told.length], ['waiting', '우리은행', '123', 'waiting', 0]);
  assert.equal(r.payment.account?.due?.toISOString(), '2026-12-29T14:59:59.000Z');
  m.answers.get = m.answers.confirm; // 위조한 웹훅 — 토스는 아직 입금 전이라 한다
  await m.s.handleTossWebhook({ orderId: o.orderId, paymentKey: null });
  assert.equal(m.t.pay[0].status, 'waiting');
  m.answers.get = { kind: 'unknown' };
  assert.equal(await m.s.handleTossWebhook({ orderId: o.orderId, paymentKey: null }), 'unavailable'); // 다시 보내 달라고
  m.answers.get = m.toss(o.orderId, 'EXPIRED');
  await m.s.handleTossWebhook({ orderId: o.orderId, paymentKey: null });
  assert.deepEqual([m.t.pay[0].status, m.t.link[0].claimId], ['failed', null]);
  assert.equal(await m.s.handleTossWebhook({ orderId: '남의 주문', paymentKey: null }), 'not_mine');
});

test('답을 못 받고 멈춘 결제 — 링크를 다시 열기만 해도 토스에 물어 풀린다', async () => {
  const m = await make(), o = await m.start();
  m.answers.confirm = { kind: 'unknown' };
  await m.confirm(o.orderId);
  m.t.pay[0].updatedAt = new Date(Date.now() - 5000);
  m.t.pay[0].createdAt = new Date(Date.now() - 2 * 3600_000);
  m.answers.get = m.toss(o.orderId, 'IN_PROGRESS'); // 두 시간이 지나도 승인 전 = 돈이 안 나갔다
  assert.equal((await m.s.publicLink(m.link.code)).state, 'open');
  assert.deepEqual([m.t.pay[0].status, m.t.link[0].claimId], ['failed', null]);
});

test('환불 — 나눠서 되고, 넘치면 안 되고, 두 번 눌러도 한 번, 토스가 거절하면 되돌린다', async () => {
  const m = await make(), o = await m.start();
  await m.confirm(o.orderId);
  const id = m.t.pay[0].id;
  m.answers.cancel = { kind: 'ok', toss: {} };
  await assert.rejects(m.s.refund(id, { amount: 300001, reason: '테스트' }));
  await assert.rejects(m.s.refund(id, { amount: 1000, reason: '' }), /까닭/);
  const two = await Promise.allSettled([m.s.refund(id, { amount: 100000, reason: '일부 환불' }), m.s.refund(id, { amount: 100000, reason: '일부 환불' })]);
  assert.deepEqual([two.filter((x) => x.status === 'fulfilled').length, m.t.pay[0].refundAmount, m.t.pay[0].status], [1, 100000, 'paid']);
  m.answers.cancel = { kind: 'no', message: '취소할 수 없음' };
  await assert.rejects(m.s.refund(id, { reason: '나머지' }), /취소할 수 없음/);
  assert.deepEqual([m.t.pay[0].refundAmount, m.t.pay[0].status], [100000, 'paid']);
  m.answers.cancel = { kind: 'unknown' }; // 답은 못 받았지만 토스에는 취소가 됐다
  m.answers.get = { kind: 'ok', toss: { cancels: [{ cancelAmount: 100000 }, { cancelAmount: 200000 }] } };
  await m.s.refund(id, { reason: '나머지' });
  assert.deepEqual([m.t.pay[0].refundAmount, m.t.pay[0].status, (await m.s.publicLink(m.link.code)).state], [300000, 'refunded', 'refunded']);
});

test('결제한 분이 있으면 금액은 못 바꾸고, 닫으면 결제할 수 없다', async () => {
  const m = await make({ single: false }), o = await m.start();
  await m.s.update(m.link.id, { amount: 200000 });
  await assert.rejects(m.confirm(o.orderId), /금액이 달라요/); // 고치기 전에 연 결제창
  await m.s.update(m.link.id, { amount: 300000 });
  await m.confirm((await m.start()).orderId);
  await assert.rejects(m.s.update(m.link.id, { amount: 1000 }), /금액은 바꿀 수 없어요/);
  assert.equal((await m.s.update(m.link.id, { title: '1월 수강료' })).title, '1월 수강료');
  assert.equal((await m.s.update(m.link.id, { closed: true })).state, 'closed');
  await assert.rejects(m.start(), /닫힌 링크/);
  await assert.rejects(m.s.remove(m.link.id), /지울 수 없어요/);
});
