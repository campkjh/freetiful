import { BadRequestException, ConflictException, Injectable, Logger, NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PayLink, PayLinkPayment, Prisma } from '@prisma/client';
import axios from 'axios';
import { randomUUID } from 'crypto';
import { NotificationService } from '../notification/notification.service';
import { PrismaService } from '../prisma/prisma.service';
import { cleanText, randomToken } from '../sales/sales.rules';
import { linkState, parseLink, parsePayer, readToss, type LinkState } from './pay-link.rules';

/**
 * 결제 링크(261226 사장 '수강료나 뭐 등등 이제 결제페이지를 만들 수 있게끔 · 앱에서 결제링크를 보낼 수 있게').
 *  · 어드민(AdminGuard 통과한 사람 모두)이 이름 · 금액으로 링크를 만들어 보낸다 → 고객은 /pay/link/<code> 에서 토스로 결제.
 *  · 금액은 늘 우리 표의 값. 고객이 보낸 금액은 같은지 보기만 한다.
 *  · 한 번짜리(single)는 승인 직전에 claimId 로 자리를 잡는다 — 둘이 동시에 결제해도 하나만 승인된다.
 *  · 승인 답을 못 받으면(끊김) 실패로 치지 않고 checking 으로 두고 토스에 다시 물어 정한다(돈은 나갔는데 실패로 보이는 일 막기).
 *  · 가상계좌 입금은 토스 웹훅이 확정(PaymentService → handleTossWebhook). 본문은 초인종 — 토스에 다시 물은 값으로만 바꾼다.
 */
const TOSS = 'https://api.tosspayments.com/v1/payments';
type WithPays = PayLink & { payments: PayLinkPayment[] };
export type PayLinkWebhook = 'not_mine' | 'handled' | 'unavailable';
type TossAnswer = { kind: 'ok'; toss: any } | { kind: 'no'; message: string } | { kind: 'unknown' };

@Injectable()
export class PayLinkService {
  private readonly log = new Logger('PayLink');
  constructor(private readonly prisma: PrismaService, private readonly config: ConfigService, private readonly noti: NotificationService) {}

  // ── 토스 ────────────────────────────────────────────────────────────────

  /** 토스 부르기 — 4xx 는 '안 됨'(no), 끊김 · 5xx 는 '모름'(unknown). 시험에서 갈아 끼운다 */
  protected async callToss(method: 'GET' | 'POST', path: string, body?: unknown, idem?: string): Promise<TossAnswer> {
    const auth = `Basic ${Buffer.from(`${this.config.get<string>('TOSS_SECRET_KEY', '')}:`).toString('base64')}`;
    try {
      const res = await axios.request({ method, url: `${TOSS}${path}`, data: body, timeout: 20_000, headers: { Authorization: auth, 'Content-Type': 'application/json', ...(idem ? { 'Idempotency-Key': idem } : {}) } });
      return { kind: 'ok', toss: res.data };
    } catch (e: any) {
      const http = Number(e?.response?.status);
      const message = String(e?.response?.data?.message || '');
      this.log.warn(`토스 ${method} 실패 http=${http || 'network'} ${e?.response?.data?.code || e?.code || ''}`);
      if (http >= 400 && http < 500 && http !== 401 && http !== 429) return { kind: 'no', message };
      return { kind: 'unknown' };
    }
  }

  // ── 고객 ────────────────────────────────────────────────────────────────

  private async byCode(code: string): Promise<PayLink> {
    const c = cleanText(code, 32);
    const link = c.length >= 8 ? await this.prisma.payLink.findUnique({ where: { code: c } }) : null;
    if (!link) throw new NotFoundException('결제 링크를 찾을 수 없어요');
    return link;
  }
  private async stateOf(l: PayLink): Promise<LinkState> {
    if (!l.claimId) return linkState(l, null);
    let claimed = await this.prisma.payLinkPayment.findUnique({ where: { id: l.claimId } });
    if (claimed && this.stuck(claimed)) {
      // 승인 답을 못 받고 멈춘 결제가 자리를 잡고 있다 — 링크를 여는 것만으로 다시 물어 풀리게
      if ((await this.settle(claimed)) === 'failed') return linkState({ ...l, claimId: null }, null);
      claimed = await this.prisma.payLinkPayment.findUnique({ where: { id: claimed.id } });
    }
    return linkState(l, claimed);
  }

  private stuck(p: PayLinkPayment) { return p.status === 'checking' && Date.now() - p.updatedAt.getTime() > 3_000; }

  async publicLink(code: string) {
    const l = await this.byCode(code);
    return { code: l.code, kind: l.kind, title: l.title, amount: l.amount, detail: l.detail, single: l.single, expiresOn: ymd(l.expiresOn), state: await this.stateOf(l) };
  }

  /** 결제창 열기 직전 — 주문번호를 새로 만든다(토스는 같은 번호를 다시 못 쓴다) */
  async startPay(code: string, body: unknown) {
    const l = await this.byCode(code);
    const state = await this.stateOf(l);
    if (state !== 'open') throw new BadRequestException(CLOSED[state]);
    const payer = parsePayer(body);
    if (payer.ok === false) throw new BadRequestException(payer.error);
    const orderId = `PL-${Date.now()}-${randomUUID().slice(0, 13)}`;
    await this.prisma.payLinkPayment.create({ data: { linkId: l.id, orderId, amount: l.amount, payerName: payer.value.name, payerPhone: payer.value.phone } });
    return { orderId, amount: l.amount, orderName: l.title.slice(0, 100), customerName: payer.value.name, customerPhone: payer.value.phone };
  }

  async confirmPay(code: string, body: { paymentKey?: string; orderId?: string; amount?: number }) {
    const l = await this.byCode(code);
    const paymentKey = cleanText(body?.paymentKey, 200);
    const p = await this.prisma.payLinkPayment.findUnique({ where: { orderId: cleanText(body?.orderId, 100) || '-' } });
    if (!paymentKey || !p || p.linkId !== l.id) throw new BadRequestException('결제 정보가 이 링크와 맞지 않아요');
    if (p.status !== 'started' && p.status !== 'checking') return this.result(code, p.orderId); // 새로고침 · 두 번 부름
    if (p.status === 'checking') { await this.settle(p); return this.result(code, p.orderId); }
    if (Number(body?.amount) !== p.amount || p.amount !== l.amount) throw new BadRequestException('결제 금액이 달라요. 링크를 다시 열어 주세요');
    if (l.closedAt) throw new BadRequestException(CLOSED.closed);
    // 승인을 부르기 전에 자리를 잡고 '확인 중'으로 — 답을 못 받아도 키가 남아 다시 물을 수 있다. 둘은 함께 되거나 함께 안 된다
    const mine = await this.prisma.$transaction(async (tx) => {
      const n = await tx.payLinkPayment.updateMany({ where: { id: p.id, status: 'started' }, data: { status: 'checking', paymentKey } });
      if (!n.count) return false; // 같은 결제를 두 번 부름 — 진 쪽은 결과만 본다
      if (l.single) {
        const got = await tx.payLink.updateMany({ where: { id: l.id, closedAt: null, claimId: null }, data: { claimId: p.id } });
        if (!got.count) throw new ConflictException(CLOSED.paid);
      }
      return true;
    });
    if (!mine) return this.result(code, p.orderId);
    const a = await this.callToss('POST', '/confirm', { paymentKey, orderId: p.orderId, amount: p.amount }, `pl-confirm-${p.id}`);
    if (a.kind === 'ok') await this.apply(p, a.toss);
    else if (a.kind === 'no') {
      // '이미 처리된 결제' 같은 거절일 수도 있다 — 토스가 말하는 지금 상태로 정한다
      const settled = await this.settle({ ...p, paymentKey }, true);
      if (settled === 'failed') throw new BadRequestException(a.message || '결제 승인에 실패했어요. 다시 시도해 주세요');
    }
    return this.result(code, p.orderId);
  }

  /** 결제 끝 화면 — 주문번호가 열쇠. 이름 · 번호는 내보내지 않는다 */
  async result(code: string, orderId: string) {
    const l = await this.byCode(code);
    let p = await this.prisma.payLinkPayment.findUnique({ where: { orderId: cleanText(orderId, 100) || '-' } });
    if (!p || p.linkId !== l.id) throw new NotFoundException('결제를 찾을 수 없어요');
    if (this.stuck(p)) { await this.settle(p); p = (await this.prisma.payLinkPayment.findUnique({ where: { id: p.id } }))!; }
    return {
      ...(await this.publicLink(code)),
      payment: {
        orderId: p.orderId, status: p.status, amount: p.amount, method: p.method, receiptUrl: p.receiptUrl, paidAt: p.paidAt, refundAmount: p.refundAmount,
        account: p.status === 'waiting' ? { bank: p.vaBank, number: p.vaNumber, due: p.vaDue } : null,
      },
    };
  }

  // ── 토스가 말한 대로 적기 ───────────────────────────────────────────────────

  /** 토스에 지금 상태를 물어 정한다. unknown = 아직 모름 */
  private async settle(p: PayLinkPayment, refused = false): Promise<'paid' | 'waiting' | 'failed' | 'unknown'> {
    const a = await this.callToss('GET', p.paymentKey ? `/${encodeURIComponent(p.paymentKey)}` : `/orders/${encodeURIComponent(p.orderId)}`);
    if (a.kind === 'unknown') return 'unknown';
    if (a.kind === 'ok') return this.apply(p, a.toss, refused);
    await this.fail(p);
    return 'failed';
  }

  private async apply(p: PayLinkPayment, toss: any, refused = false): Promise<'paid' | 'waiting' | 'failed' | 'unknown'> {
    if (toss?.orderId !== p.orderId || Number(toss?.totalAmount) !== p.amount) {
      this.log.error(`토스 답이 주문과 달라요 payment=${p.id}`);
      return 'unknown';
    }
    const read = readToss(toss);
    if (!read) {
      // 아직 승인 전(READY · IN_PROGRESS). 토스가 승인을 거절했거나 승인 기한(10분)이 넉넉히 지났을 때만 실패로 —
      // 답을 못 받은 직후라면 토스가 처리하는 중일 수 있어 두고 본다(돈은 나갔는데 실패로 적는 일 막기)
      if (!refused && Date.now() - p.createdAt.getTime() < 60 * 60_000) return 'unknown';
      await this.fail(p);
      return 'failed';
    }
    if (read.status === 'failed') { await this.fail(p); return 'failed'; }
    // 실패로 적었어도 토스가 '결제됨'이라면 돈은 들어온 것이다 — 그대로 적는다
    const from = read.status === 'paid' ? ['started', 'checking', 'waiting', 'failed'] : ['started', 'checking'];
    const won = await this.prisma.payLinkPayment.updateMany({ where: { id: p.id, status: { in: from } }, data: { ...read.data, status: read.status, paymentKey: String(toss.paymentKey || p.paymentKey || '') || null } });
    if (won.count) {
      this.log.log(`결제 링크 ${read.status === 'paid' ? '결제 완료' : '입금 대기'} payment=${p.id} amount=${p.amount}`);
      if (read.status === 'paid') {
        await this.prisma.payLink.updateMany({ where: { id: p.linkId, single: true, claimId: null }, data: { claimId: p.id } });
        await this.tell(p);
      }
    }
    return read.status;
  }
  private async fail(p: PayLinkPayment) {
    const n = await this.prisma.payLinkPayment.updateMany({ where: { id: p.id, status: { in: ['started', 'checking', 'waiting'] } }, data: { status: 'failed' } });
    if (n.count) await this.prisma.payLink.updateMany({ where: { id: p.linkId, claimId: p.id }, data: { claimId: null } });
  }

  /** 만든 사람에게 알림(푸시만) */
  private async tell(p: PayLinkPayment) {
    try {
      const l = await this.prisma.payLink.findUnique({ where: { id: p.linkId } });
      if (l) await this.noti.createNotification(l.createdById, 'payment', '결제가 들어왔어요', `${p.payerName}님 · ${l.title} ${p.amount.toLocaleString('ko-KR')}원`, { url: `/admin/payments/links?open=${l.id}`, skipBizTalk: true });
    } catch { this.log.warn(`결제 알림을 보내지 못했어요 payment=${p.id}`); }
  }

  async handleTossWebhook(input: { orderId: string | null; paymentKey: string | null }): Promise<PayLinkWebhook> {
    const or = [input.orderId && { orderId: input.orderId }, input.paymentKey && { paymentKey: input.paymentKey }].filter(Boolean) as Prisma.PayLinkPaymentWhereInput[];
    const p = or.length ? await this.prisma.payLinkPayment.findFirst({ where: { OR: or } }) : null;
    if (!p) return 'not_mine';
    // 결제창만 연 건(started)은 고객 화면이 승인을 부른다 — 웹훅이 먼저 와서 실패로 적으면 안 된다
    if (p.status !== 'waiting' && p.status !== 'checking' && p.status !== 'failed') return 'handled';
    return (await this.settle(p)) === 'unknown' ? 'unavailable' : 'handled';
  }

  // ── 어드민 ───────────────────────────────────────────────────────────────

  async create(user: { id: string }, body: unknown) {
    const v = parseLink(body);
    if (v.ok === false) throw new BadRequestException(v.error);
    const me = await this.prisma.user.findUnique({ where: { id: user.id }, select: { name: true } });
    const { expiresOn, ...rest } = v.value;
    const data = { ...rest, expiresOn: expiresOn ? new Date(`${expiresOn}T00:00:00Z`) : null, createdById: user.id, createdByName: me?.name || '관리자' };
    for (let i = 0; i < 5; i++) {
      try { return adminShape({ ...(await this.prisma.payLink.create({ data: { ...data, code: randomToken(10) } })), payments: [] }); } catch (e: any) { if (e?.code !== 'P2002') throw e; }
    }
    throw new ServiceUnavailableException('잠시 뒤 다시 시도해 주세요');
  }

  async list(q: { state?: string; search?: string; page?: string; limit?: string }) {
    const page = Math.max(1, Number(q.page) || 1), limit = Math.min(100, Math.max(1, Number(q.limit) || 30));
    const term = cleanText(q.search, 40), digits = term.replace(/\D/g, '');
    const text: Prisma.PayLinkWhereInput = term
      ? { OR: [{ title: { contains: term, mode: 'insensitive' } }, { createdByName: { contains: term } }, { code: term }, { payments: { some: { status: { in: SHOWN }, OR: [{ payerName: { contains: term } }, ...(digits.length >= 4 ? [{ payerPhone: { contains: digits } }] : [])] } } }] }
      : {};
    const today = new Date(`${new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 10)}T00:00:00Z`);
    const paid: Prisma.PayLinkWhereInput = { payments: { some: { status: { in: ['paid', 'refunded'] } } } };
    const pick: Prisma.PayLinkWhereInput =
      q.state === 'paid' ? paid
        : q.state === 'open' ? { closedAt: null, OR: [{ expiresOn: null }, { expiresOn: { gte: today } }], NOT: { AND: [{ single: true }, { claimId: { not: null } }] } }
          : q.state === 'closed' ? { NOT: paid, OR: [{ closedAt: { not: null } }, { expiresOn: { lt: today } }] }
            : {};
    const where = { AND: [text, pick] };
    const month = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), 1) - 9 * 3600_000);
    const [rows, total, sum, back] = await Promise.all([
      this.prisma.payLink.findMany({ where, include: { payments: { where: { status: { in: SHOWN } }, orderBy: { createdAt: 'desc' } } }, orderBy: { createdAt: 'desc' }, skip: (page - 1) * limit, take: limit }),
      this.prisma.payLink.count({ where }),
      this.prisma.payLinkPayment.aggregate({ where: { status: { in: ['paid', 'refunded'] }, paidAt: { gte: month } }, _sum: { amount: true, refundAmount: true }, _count: true }),
      this.prisma.payLinkPayment.aggregate({ where: { status: 'waiting' }, _sum: { amount: true }, _count: true }),
    ]);
    return { data: rows.map(adminShape), total, page, limit, month: { count: sum._count, amount: (sum._sum.amount || 0) - (sum._sum.refundAmount || 0) }, waiting: { count: back._count, amount: back._sum.amount || 0 } };
  }

  private async one(id: string): Promise<WithPays> {
    const l = await this.prisma.payLink.findUnique({ where: { id: cleanText(id, 64) || '-' }, include: { payments: { where: { status: { in: SHOWN } }, orderBy: { createdAt: 'desc' } } } });
    if (!l) throw new NotFoundException('결제 링크를 찾을 수 없어요');
    return l;
  }
  async get(id: string) {
    const l = await this.one(id);
    const stuck = l.payments.filter((p) => this.stuck(p));
    if (!stuck.length) return adminShape(l);
    for (const p of stuck) await this.settle(p);
    return adminShape(await this.one(id));
  }

  /** 고치기 — 결제한 사람이 있으면 금액 · 쓰는 방식은 못 바꾼다(받은 돈과 링크가 달라지지 않게) */
  async update(id: string, body: any) {
    const l = await this.one(id);
    if (typeof body?.closed === 'boolean') await this.prisma.payLink.update({ where: { id: l.id }, data: { closedAt: body.closed ? l.closedAt || new Date() : null } });
    if (['kind', 'title', 'amount', 'detail', 'single', 'expiresOn'].some((k) => body?.[k] !== undefined)) {
      const v = parseLink({ kind: l.kind, title: l.title, amount: l.amount, detail: l.detail, single: l.single, expiresOn: null, ...body });
      if (v.ok === false) throw new BadRequestException(v.error);
      const { expiresOn, ...rest } = v.value;
      const locked = l.payments.length > 0 || !!l.claimId;
      if (locked && (rest.amount !== l.amount || rest.single !== l.single)) throw new BadRequestException('이미 결제한 분이 있어서 금액은 바꿀 수 없어요. 새 링크를 만들어 주세요');
      await this.prisma.payLink.update({ where: { id: l.id }, data: { ...rest, ...(body.expiresOn !== undefined ? { expiresOn: expiresOn ? new Date(`${expiresOn}T00:00:00Z`) : null } : {}) } });
    }
    return this.get(l.id);
  }

  /** 지우기 — 아무도 결제하지 않은 링크만 */
  async remove(id: string) {
    const l = await this.one(id);
    if (l.payments.length || l.claimId) throw new BadRequestException('결제 기록이 있는 링크는 지울 수 없어요. 닫아 주세요');
    await this.prisma.$transaction([this.prisma.payLinkPayment.deleteMany({ where: { linkId: l.id, status: { in: ['started', 'failed'] }, paymentKey: null } }), this.prisma.payLink.delete({ where: { id: l.id } })]).catch(() => { throw new BadRequestException('결제를 시도한 기록이 있어서 지울 수 없어요. 닫아 주세요'); });
    return { ok: true };
  }

  /** 환불 — 카드 · 간편결제는 토스 취소까지. 가상계좌는 토스가 받을 계좌를 요구해서 기록만(돈은 직접 보낸다) */
  async refund(paymentId: string, body: any) {
    const p = await this.prisma.payLinkPayment.findUnique({ where: { id: cleanText(paymentId, 64) || '-' } });
    if (!p || p.status !== 'paid') throw new BadRequestException('결제 완료된 건만 환불할 수 있어요');
    const left = p.amount - p.refundAmount;
    const amount = body?.amount === undefined || body?.amount === null || body?.amount === '' ? left : Number(body.amount);
    if (!Number.isInteger(amount) || amount <= 0 || amount > left) throw new BadRequestException(`환불 금액은 1원~${left.toLocaleString('ko-KR')}원 사이로 적어 주세요`);
    const reason = cleanText(body?.reason, 200);
    if (reason.length < 2) throw new BadRequestException('환불하는 까닭을 적어 주세요');
    const claimed = await this.prisma.payLinkPayment.updateMany({ where: { id: p.id, status: 'paid', refundAmount: p.refundAmount }, data: { refundAmount: p.refundAmount + amount, refundedAt: new Date(), refundReason: reason, status: amount === left ? 'refunded' : 'paid' } });
    if (!claimed.count) throw new ConflictException('다른 곳에서 먼저 바뀌었어요. 새로고침해 주세요');
    const viaToss = p.method !== '가상계좌';
    if (viaToss) {
      const undo = () => this.prisma.payLinkPayment.update({ where: { id: p.id }, data: { refundAmount: p.refundAmount, refundedAt: p.refundedAt, refundReason: p.refundReason, status: 'paid' } });
      const a = await this.callToss('POST', `/${encodeURIComponent(p.paymentKey!)}/cancel`, amount === p.amount ? { cancelReason: reason } : { cancelReason: reason, cancelAmount: amount }, `pl-refund-${p.id}-${randomUUID()}`);
      if (a.kind === 'no') { await undo(); throw new BadRequestException(`토스가 환불을 받아 주지 않았어요${a.message ? `: ${a.message}` : ''}`); }
      if (a.kind === 'unknown') {
        // 됐는지 모른다 — 토스가 말하는 취소 합계로 정한다. 그것도 모르면 '환불함'으로 두고 확인을 부탁한다(두 번 환불 막기)
        const now = await this.callToss('GET', `/${encodeURIComponent(p.paymentKey!)}`);
        const done = now.kind === 'ok' ? (now.toss?.cancels || []).reduce((n: number, c: any) => n + (Number(c?.cancelAmount) || 0), 0) : null;
        if (done === p.refundAmount) { await undo(); throw new ServiceUnavailableException('토스와 연결이 끊겨 환불하지 못했어요. 다시 시도해 주세요'); }
        if (done !== p.refundAmount + amount) throw new ServiceUnavailableException('환불이 됐는지 확인하지 못했어요. 토스 상점관리자에서 확인해 주세요');
      }
    }
    this.log.log(`결제 링크 환불 payment=${p.id} amount=${amount} toss=${viaToss}`);
    return { link: await this.get(p.linkId), viaToss };
  }
}

const SHOWN = ['checking', 'waiting', 'paid', 'refunded'];
const CLOSED: Record<Exclude<LinkState, 'open'>, string> = {
  paid: '이미 결제한 링크예요', refunded: '환불된 결제예요. 새 링크를 받아 주세요', waiting: '입금을 기다리는 결제가 있어요',
  closed: '닫힌 링크예요. 보내 준 분에게 확인해 주세요', expired: '결제할 수 있는 날이 지났어요. 보내 준 분에게 확인해 주세요',
};
const ymd = (d: Date | null) => (d ? d.toISOString().slice(0, 10) : null);

function adminShape(l: WithPays) {
  const got = l.payments.filter((p) => p.status === 'paid' || p.status === 'refunded');
  return {
    id: l.id, code: l.code, kind: l.kind, title: l.title, amount: l.amount, detail: l.detail, single: l.single, expiresOn: ymd(l.expiresOn),
    state: linkState(l, l.payments.find((p) => p.id === l.claimId)),
    createdByName: l.createdByName, createdAt: l.createdAt,
    paidCount: got.length, paidAmount: got.reduce((n, p) => n + p.amount - p.refundAmount, 0),
    payments: l.payments.map((p) => ({ id: p.id, name: p.payerName, phone: p.payerPhone, status: p.status, amount: p.amount, method: p.method, receiptUrl: p.receiptUrl, paidAt: p.paidAt, vaDue: p.vaDue, refundAmount: p.refundAmount, refundedAt: p.refundedAt, refundReason: p.refundReason, createdAt: p.createdAt })),
  };
}
