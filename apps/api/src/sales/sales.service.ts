import { BadRequestException, ForbiddenException, Injectable, Logger, NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import axios from 'axios';
import { randomUUID } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import {
  SALES_ASSIGN_STATUSES,
  addToTally,
  cleanDate,
  cleanMultiline,
  cleanPhone,
  cleanText,
  cleanTime,
  emptyTally,
  isPaidStatus,
  kstMonth,
  kstMonthRange,
  orderCommission,
  parsePlannerLines,
  randomToken,
  readProducts,
  type SalesTally,
} from './sales.rules';

/**
 * 플래너 판매 제휴(261214 조앤힐컨설팅부터).
 *  · 플래너 화면 /planner/<token> — 견적 만들기 · 내가 보낸 견적 · 이번 달 판매
 *  · 고객 결제 /pay/<code> — 견적 보기 → 토스 결제(카드·간편결제·계좌이체·가상계좌) → 결제 완료
 *  · 업체 관리자 /partner/<token> — 플래너별 판매·수수료(읽기만)
 *  · 어드민 /admin/planner-sales — 업체·플래너 관리 · 판매 집계 · 법인계좌 입금 확인 · 환불 · 사회자 배정
 * 링크 조각(token·code)이 곧 열쇠다(로그인 없음) — 추측 못 하게 길고, 화면엔 고객 전화번호를 다시 보여 주지 않는다.
 */
const PLANNER_TOKEN_LEN = 22;
const PARTNER_TOKEN_LEN = 24;
const ORDER_CODE_LEN = 10;

/** 토스 웹훅을 이 표가 맡았는지 — unavailable = 토스 조회 장애(웹훅을 503 으로 다시 받기) */
export type SalesWebhookResult = 'not_mine' | 'handled' | 'unavailable';

@Injectable()
export class SalesService {
  private readonly logger = new Logger(SalesService.name);
  private readonly tossBaseUrl = 'https://api.tosspayments.com/v1/payments';

  constructor(
    private prisma: PrismaService,
    private config: ConfigService,
  ) {}

  private tossAuth(): string {
    return `Basic ${Buffer.from(`${this.config.get<string>('TOSS_SECRET_KEY', '')}:`).toString('base64')}`;
  }

  private static payMethodOf(toss: any): string {
    const m = String(toss?.method || '');
    const easy = String(toss?.easyPay?.provider || '');
    if (easy) return easy;
    return m || '토스 결제';
  }

  // ── 공통 모양 ────────────────────────────────────────────────────────────

  private static publicOrder(o: any) {
    return {
      code: o.code,
      productName: o.productName,
      amount: o.amount,
      customerName: o.customerName,
      weddingDate: o.weddingDate ? new Date(o.weddingDate).toISOString().slice(0, 10) : null,
      weddingTime: o.weddingTime,
      venue: o.venue,
      status: o.status,
      payMethod: o.payMethod,
      paidAt: o.paidAt,
      refundAmount: o.refundAmount,
      assignStatus: o.assignStatus,
      assignedProName: o.assignStatus === 'waiting' ? null : o.assignedProName,
      createdAt: o.createdAt,
    };
  }

  /** 플래너·업체 화면 줄 — 전화번호는 가운데를 가린다 */
  private static plannerOrder(o: any) {
    const phone = o.customerPhone ? `${o.customerPhone.slice(0, 3)}-****-${o.customerPhone.slice(-4)}` : null;
    return {
      ...SalesService.publicOrder(o),
      id: o.id,
      customerPhone: phone,
      memo: o.memo,
      commission: orderCommission(o),
      plannerName: o.planner?.name ?? null,
    };
  }

  private async newOrderCode(): Promise<string> {
    for (let i = 0; i < 5; i++) {
      const code = randomToken(ORDER_CODE_LEN);
      const hit = await this.prisma.salesOrder.findUnique({ where: { code }, select: { id: true } });
      if (!hit) return code;
    }
    throw new BadRequestException('잠시 뒤 다시 시도해 주세요');
  }

  private static monthOrNow(month?: string): string {
    return month && kstMonthRange(month) ? month : (kstMonth(new Date()) as string);
  }

  /** 한 달 묶음 — 그 달에 만든 견적 · 결제 · 환불이 하나라도 있는 견적 */
  private monthWhere(month: string) {
    const r = kstMonthRange(month)!;
    const inMonth = { gte: r.from, lt: r.to };
    return { OR: [{ createdAt: inMonth }, { paidAt: inMonth }, { refundedAt: inMonth }] };
  }

  private static tally<T extends { createdAt: Date; status: string; amount: number; refundAmount: number; commissionRate: number; paidAt: Date | null; refundedAt: Date | null }>(
    orders: T[],
    month: string,
    keyOf: (o: T) => string,
  ): { total: SalesTally; by: Map<string, SalesTally> } {
    let total = emptyTally();
    const by = new Map<string, SalesTally>();
    for (const o of orders) {
      total = addToTally(total, o, month);
      const k = keyOf(o);
      by.set(k, addToTally(by.get(k) ?? emptyTally(), o, month));
    }
    return { total, by };
  }

  // ── 플래너 화면 ──────────────────────────────────────────────────────────

  private async plannerByToken(token: string) {
    const t = cleanText(token, 64);
    if (t.length < 16) throw new NotFoundException('링크를 다시 확인해 주세요');
    const planner = await this.prisma.salesPlanner.findUnique({ where: { accessToken: t }, include: { partner: true } });
    if (!planner || !planner.isActive || !planner.partner.isActive) throw new NotFoundException('링크를 다시 확인해 주세요');
    return planner;
  }

  async plannerHome(token: string, month?: string) {
    const planner = await this.plannerByToken(token);
    const m = SalesService.monthOrNow(month);
    const orders = await this.prisma.salesOrder.findMany({
      where: { plannerId: planner.id },
      orderBy: { createdAt: 'desc' },
      take: 300,
    });
    const { total } = SalesService.tally(orders, m, () => planner.id);
    return {
      planner: { name: planner.name },
      partner: { name: planner.partner.name, commissionRate: planner.partner.commissionRate },
      products: readProducts(planner.partner.products),
      month: m,
      summary: total,
      orders: orders.map((o) => SalesService.plannerOrder(o)),
    };
  }

  async plannerCreateOrder(token: string, body: any) {
    const planner = await this.plannerByToken(token);
    const products = readProducts(planner.partner.products);
    const product = products.find((p) => p.key === cleanText(body?.productKey, 40)) ?? (products.length === 1 ? products[0] : null);
    if (!product) throw new BadRequestException('상품을 골라 주세요');
    const customerName = cleanText(body?.customerName, 40);
    if (customerName.length < 2) throw new BadRequestException('고객 이름을 적어 주세요');
    const phone = body?.customerPhone ? cleanPhone(body.customerPhone) : null;
    if (body?.customerPhone && !phone) throw new BadRequestException('고객 휴대폰 번호를 다시 확인해 주세요');
    const date = body?.weddingDate ? cleanDate(body.weddingDate) : null;
    if (!date) throw new BadRequestException('예식 날짜를 골라 주세요');
    const time = body?.weddingTime ? cleanTime(body.weddingTime) : null;
    if (body?.weddingTime && !time) throw new BadRequestException('예식 시간을 다시 확인해 주세요');
    const venue = cleanText(body?.venue, 80);
    if (!venue) throw new BadRequestException('예식장을 적어 주세요');

    const order = await this.prisma.salesOrder.create({
      data: {
        code: await this.newOrderCode(),
        partnerId: planner.partnerId,
        plannerId: planner.id,
        productName: product.name,
        amount: product.price,
        commissionRate: planner.partner.commissionRate,
        customerName,
        customerPhone: phone,
        weddingDate: new Date(`${date}T00:00:00Z`),
        weddingTime: time,
        venue,
        memo: cleanMultiline(body?.memo, 500) || null,
      },
    });
    this.logger.log(`플래너 견적 생성 order=${order.id} planner=${planner.id} partner=${planner.partnerId} amount=${order.amount}`);
    return SalesService.plannerOrder(order);
  }

  /** 결제 전 견적만 플래너가 거둔다 */
  async plannerCancelOrder(token: string, code: string) {
    const planner = await this.plannerByToken(token);
    const won = await this.prisma.salesOrder.updateMany({
      where: { code: cleanText(code, 32), plannerId: planner.id, status: 'sent' },
      data: { status: 'cancelled' },
    });
    if (won.count === 0) throw new BadRequestException('결제 전 견적만 취소할 수 있어요');
    return { ok: true };
  }

  // ── 고객 결제 ────────────────────────────────────────────────────────────

  private async orderByCode(code: string) {
    const c = cleanText(code, 32);
    if (c.length < 8) throw new NotFoundException('견적을 찾을 수 없어요');
    const order = await this.prisma.salesOrder.findUnique({ where: { code: c }, include: { partner: true, planner: true } });
    if (!order) throw new NotFoundException('견적을 찾을 수 없어요');
    return order;
  }

  async publicQuote(code: string) {
    const o = await this.orderByCode(code);
    return {
      ...SalesService.publicOrder(o),
      partnerName: o.partner.name,
      plannerName: o.planner.name,
    };
  }

  /** 토스 주문번호 발급 — 결제 전(sent)만. 결제창을 다시 열 때마다 새 번호(토스는 같은 orderId 재사용을 막는다) */
  async createPayOrder(code: string) {
    const o = await this.orderByCode(code);
    if (o.status !== 'sent') {
      throw new BadRequestException(o.status === 'cancelled' ? '취소된 견적이에요. 담당 플래너에게 문의해 주세요.' : '이미 결제한 견적이에요');
    }
    const orderId = `PQ-${Date.now()}-${randomUUID().slice(0, 8)}`;
    await this.prisma.salesOrder.update({ where: { id: o.id }, data: { tossOrderId: orderId } });
    return { orderId, amount: o.amount, orderName: `프리티풀 ${o.productName}`.slice(0, 100), customerName: o.customerName };
  }

  /** 토스 결제 승인(결제창 → successUrl → 화면이 부름) */
  async confirmPay(code: string, body: { paymentKey?: string; orderId?: string; amount?: number }) {
    const o = await this.orderByCode(code);
    const paymentKey = cleanText(body?.paymentKey, 200);
    const orderId = cleanText(body?.orderId, 100);
    if (!paymentKey || !orderId) throw new BadRequestException('결제 정보가 없어요');
    // 새로고침·두 번 부름 — 이미 끝난 결제는 지금 상태를 돌려준다
    if (o.tossPaymentKey === paymentKey && (o.status === 'paid' || o.status === 'waiting_for_deposit')) return this.publicQuote(code);
    if (o.status !== 'sent') throw new BadRequestException('이미 처리된 견적이에요');
    if (o.tossOrderId !== orderId) throw new ForbiddenException('결제 정보가 이 견적과 맞지 않아요');
    if (Number(body?.amount) !== o.amount) throw new BadRequestException('결제 금액이 견적과 달라요');

    let toss: any;
    try {
      const res = await axios.post(
        `${this.tossBaseUrl}/confirm`,
        { paymentKey, orderId, amount: o.amount },
        { headers: { Authorization: this.tossAuth(), 'Content-Type': 'application/json' }, timeout: 20000 },
      );
      toss = res.data;
    } catch (e: any) {
      const msg = e?.response?.data?.message || '결제 승인에 실패했어요';
      this.logger.warn(`플래너 견적 결제 승인 실패 order=${o.id} ${e?.response?.data?.code || e?.message}`);
      throw new BadRequestException(msg);
    }
    const tossStatus = String(toss?.status || '');
    if (tossStatus === 'DONE') {
      await this.prisma.salesOrder.updateMany({
        where: { id: o.id, status: 'sent' },
        data: { status: 'paid', tossPaymentKey: paymentKey, payMethod: SalesService.payMethodOf(toss), paidAt: new Date(toss?.approvedAt || Date.now()) },
      });
      this.logger.log(`플래너 견적 결제 완료 order=${o.id} amount=${o.amount}`);
    } else {
      // 가상계좌 — 입금은 토스 웹훅이 확정한다(PaymentService.handleTossWebhook → handleTossWebhook)
      await this.prisma.salesOrder.updateMany({
        where: { id: o.id, status: 'sent' },
        data: { status: 'waiting_for_deposit', tossPaymentKey: paymentKey, payMethod: SalesService.payMethodOf(toss) },
      });
      this.logger.log(`플래너 견적 가상계좌 발급 order=${o.id} status=${tossStatus}`);
    }
    const va = toss?.virtualAccount;
    return {
      ...(await this.publicQuote(code)),
      virtualAccount: tossStatus === 'DONE' || !va ? null : { bank: va.bankCode || va.bank || null, accountNumber: va.accountNumber || null, dueDate: va.dueDate || null },
    };
  }

  /**
   * 토스 웹훅 — PaymentService 가 결제(payments) 표에서 못 찾은 키를 넘긴다.
   * 본문은 초인종 — 우리 DB 에 적힌 키로 토스에 다시 물어 토스가 말하는 상태·금액으로만 바꾼다(위조 본문 무시).
   */
  async handleTossWebhook(input: { orderId: string | null; paymentKey: string | null; toss?: any }): Promise<SalesWebhookResult> {
    const { orderId, paymentKey } = input;
    const order = await this.prisma.salesOrder.findFirst({
      where: {
        OR: [orderId ? { tossOrderId: orderId } : undefined, paymentKey ? { tossPaymentKey: paymentKey } : undefined].filter(Boolean) as any[],
      },
    });
    if (!order) return 'not_mine';
    if (order.status !== 'sent' && order.status !== 'waiting_for_deposit') return 'handled';
    let toss = input.toss ?? null;
    try {
      if (!toss || (order.tossPaymentKey && toss.paymentKey !== order.tossPaymentKey)) {
        const path = order.tossPaymentKey ? encodeURIComponent(order.tossPaymentKey) : `orders/${encodeURIComponent(order.tossOrderId || '')}`;
        const res = await axios.get(`${this.tossBaseUrl}/${path}`, { headers: { Authorization: this.tossAuth() }, timeout: 5000 });
        toss = res.data;
      }
    } catch (e: any) {
      const code = Number(e?.response?.status);
      if (code >= 400 && code < 500 && code !== 401 && code !== 429) return 'handled';
      this.logger.error(`플래너 견적 웹훅 토스 조회 장애 order=${order.id} http=${code || 'network'}`);
      return 'unavailable';
    }
    // 본문에 실린 키는 토스가 돌려준 결제의 키와 같아야 한다(남의 키를 섞은 본문 거르기)
    const bodyAgrees = (!orderId || toss?.orderId === orderId) && (!paymentKey || toss?.paymentKey === paymentKey);
    if (!toss || toss.orderId !== order.tossOrderId || !bodyAgrees) {
      this.logger.warn(`플래너 견적 웹훅 거부(키 불일치) order=${order.id}`);
      return 'handled';
    }
    const status = String(toss.status || '');
    if (status === 'DONE') {
      if (Number(toss.totalAmount) !== order.amount) {
        this.logger.warn(`플래너 견적 웹훅 거부(금액) order=${order.id} toss=${toss.totalAmount} db=${order.amount}`);
        return 'handled';
      }
      await this.prisma.salesOrder.updateMany({
        where: { id: order.id, status: order.status },
        data: { status: 'paid', tossPaymentKey: String(toss.paymentKey), payMethod: order.payMethod || SalesService.payMethodOf(toss), paidAt: new Date() },
      });
      this.logger.log(`플래너 견적 입금 확인 → 결제 완료 order=${order.id}`);
    } else if (status === 'CANCELED' || status === 'EXPIRED' || status === 'ABORTED') {
      // 입금 기한이 지나거나 취소된 가상계좌 → 다시 결제할 수 있게 결제 전으로
      await this.prisma.salesOrder.updateMany({
        where: { id: order.id, status: 'waiting_for_deposit' },
        data: { status: 'sent', tossPaymentKey: null, tossOrderId: null, payMethod: null },
      });
      this.logger.log(`플래너 견적 가상계좌 ${status} → 결제 전 order=${order.id}`);
    }
    return 'handled';
  }

  // ── 업체 관리자 화면(읽기만) ──────────────────────────────────────────────

  async partnerHome(token: string, month?: string) {
    const t = cleanText(token, 64);
    if (t.length < 16) throw new NotFoundException('링크를 다시 확인해 주세요');
    const partner = await this.prisma.salesPartner.findUnique({ where: { accessToken: t }, include: { planners: { orderBy: { createdAt: 'asc' } } } });
    if (!partner || !partner.isActive) throw new NotFoundException('링크를 다시 확인해 주세요');
    const m = SalesService.monthOrNow(month);
    const orders = await this.prisma.salesOrder.findMany({
      where: { partnerId: partner.id, ...this.monthWhere(m) },
      include: { planner: { select: { name: true } } },
      orderBy: { createdAt: 'desc' },
    });
    const { total, by } = SalesService.tally(orders, m, (o) => o.plannerId);
    return {
      partner: { name: partner.name, commissionRate: partner.commissionRate },
      month: m,
      summary: total,
      planners: partner.planners
        .filter((p) => p.isActive || by.has(p.id))
        .map((p) => ({ id: p.id, name: p.name, ...(by.get(p.id) ?? emptyTally()) }))
        .sort((a, b) => b.net - a.net || b.sent - a.sent),
      orders: orders.map((o) => SalesService.plannerOrder(o)),
    };
  }

  // ── 어드민 ──────────────────────────────────────────────────────────────

  async adminOverview(month?: string) {
    const m = SalesService.monthOrNow(month);
    const [partners, orders] = await Promise.all([
      this.prisma.salesPartner.findMany({ orderBy: { createdAt: 'asc' }, include: { planners: { orderBy: { createdAt: 'asc' } } } }),
      this.prisma.salesOrder.findMany({ where: this.monthWhere(m), select: { id: true, partnerId: true, plannerId: true, createdAt: true, status: true, amount: true, refundAmount: true, commissionRate: true, paidAt: true, refundedAt: true } }),
    ]);
    const byPartner = SalesService.tally(orders, m, (o) => o.partnerId);
    const byPlanner = SalesService.tally(orders, m, (o) => o.plannerId);
    return {
      month: m,
      summary: byPartner.total,
      partners: partners.map((p) => ({
        id: p.id,
        name: p.name,
        commissionRate: p.commissionRate,
        products: readProducts(p.products),
        accessToken: p.accessToken,
        isActive: p.isActive,
        memo: p.memo,
        tally: byPartner.by.get(p.id) ?? emptyTally(),
        planners: p.planners.map((pl) => ({
          id: pl.id,
          name: pl.name,
          phone: pl.phone,
          accessToken: pl.accessToken,
          isActive: pl.isActive,
          createdAt: pl.createdAt,
          tally: byPlanner.by.get(pl.id) ?? emptyTally(),
        })),
      })),
    };
  }

  async adminOrders(q: { status?: string; partnerId?: string; plannerId?: string; month?: string; search?: string }) {
    const where: any = {};
    if (q.status && q.status !== 'all') {
      if (q.status === 'paid_all') where.status = { in: ['paid', 'refunded'] };
      else where.status = cleanText(q.status, 30);
    }
    if (q.partnerId) where.partnerId = cleanText(q.partnerId, 60);
    if (q.plannerId) where.plannerId = cleanText(q.plannerId, 60);
    if (q.month && kstMonthRange(q.month)) Object.assign(where, this.monthWhere(q.month));
    const s = cleanText(q.search, 40);
    if (s) {
      const digits = s.replace(/[^0-9]/g, '');
      where.AND = [{
        OR: [
          { customerName: { contains: s, mode: 'insensitive' } },
          { venue: { contains: s, mode: 'insensitive' } },
          { code: s },
          { planner: { name: { contains: s, mode: 'insensitive' } } },
          ...(digits.length >= 4 ? [{ customerPhone: { contains: digits } }] : []),
        ],
      }];
    }
    const orders = await this.prisma.salesOrder.findMany({
      where,
      include: { partner: { select: { name: true } }, planner: { select: { name: true } } },
      orderBy: { createdAt: 'desc' },
      take: 500,
    });
    return {
      orders: orders.map((o) => ({
        ...SalesService.publicOrder(o),
        id: o.id,
        partnerId: o.partnerId,
        plannerId: o.plannerId,
        partnerName: o.partner.name,
        plannerName: o.planner.name,
        customerPhone: o.customerPhone,
        memo: o.memo,
        commissionRate: o.commissionRate,
        commission: orderCommission(o),
        refundedAt: o.refundedAt,
        refundReason: o.refundReason,
        tossPaid: !!o.tossPaymentKey && o.payMethod !== '법인계좌 입금',
        assignedProProfileId: o.assignedProProfileId,
        assignedProName: o.assignedProName,
        assignedAt: o.assignedAt,
        adminNote: o.adminNote,
      })),
    };
  }

  async adminCreatePartner(body: any) {
    const name = cleanText(body?.name, 60);
    if (!name) throw new BadRequestException('업체 이름을 적어 주세요');
    const rate = Math.round(Number(body?.commissionRate ?? 30));
    if (!Number.isFinite(rate) || rate < 0 || rate > 90) throw new BadRequestException('수수료율은 0~90% 사이로 적어 주세요');
    const products = readProducts(body?.products);
    if (!products.length) throw new BadRequestException('상품(이름·가격)을 하나 이상 적어 주세요');
    const p = await this.prisma.salesPartner.create({
      data: { name, commissionRate: rate, products: products as any, accessToken: randomToken(PARTNER_TOKEN_LEN), memo: cleanMultiline(body?.memo, 500) || null },
    });
    return { id: p.id };
  }

  async adminUpdatePartner(id: string, body: any) {
    const data: any = {};
    if (body?.name !== undefined) {
      const name = cleanText(body.name, 60);
      if (!name) throw new BadRequestException('업체 이름을 적어 주세요');
      data.name = name;
    }
    if (body?.commissionRate !== undefined) {
      const rate = Math.round(Number(body.commissionRate));
      if (!Number.isFinite(rate) || rate < 0 || rate > 90) throw new BadRequestException('수수료율은 0~90% 사이로 적어 주세요');
      data.commissionRate = rate; // 이미 만든 견적은 만든 때 율 그대로(SalesOrder.commissionRate)
    }
    if (body?.products !== undefined) {
      const products = readProducts(body.products);
      if (!products.length) throw new BadRequestException('상품(이름·가격)을 하나 이상 적어 주세요');
      data.products = products;
    }
    if (body?.isActive !== undefined) data.isActive = !!body.isActive;
    if (body?.memo !== undefined) data.memo = cleanMultiline(body.memo, 500) || null;
    if (body?.rotateToken) data.accessToken = randomToken(PARTNER_TOKEN_LEN);
    await this.prisma.salesPartner.update({ where: { id: cleanText(id, 60) }, data });
    return { ok: true };
  }

  /** 명단 붙여 넣기 — 한 줄에 '이름 [전화]'. 같은 업체에 같은 이름·같은 번호가 이미 있으면 건너뛴다 */
  async adminAddPlanners(partnerId: string, text: string) {
    const partner = await this.prisma.salesPartner.findUnique({ where: { id: cleanText(partnerId, 60) }, include: { planners: true } });
    if (!partner) throw new NotFoundException('업체를 찾을 수 없어요');
    const lines = parsePlannerLines(text);
    if (!lines.length) throw new BadRequestException('플래너 이름을 한 줄에 한 명씩 적어 주세요');
    if (lines.length > 200) throw new BadRequestException('한 번에 200명까지 넣을 수 있어요');
    const seen = new Set(partner.planners.map((p) => `${p.name}|${p.phone ?? ''}`));
    let added = 0;
    let skipped = 0;
    for (const l of lines) {
      const key = `${l.name}|${l.phone ?? ''}`;
      if (seen.has(key)) { skipped++; continue; }
      seen.add(key);
      await this.prisma.salesPlanner.create({ data: { partnerId: partner.id, name: l.name, phone: l.phone, accessToken: randomToken(PLANNER_TOKEN_LEN) } });
      added++;
    }
    return { added, skipped };
  }

  async adminUpdatePlanner(id: string, body: any) {
    const data: any = {};
    if (body?.name !== undefined) {
      const name = cleanText(body.name, 30);
      if (!name) throw new BadRequestException('이름을 적어 주세요');
      data.name = name;
    }
    if (body?.phone !== undefined) {
      const phone = body.phone ? cleanPhone(body.phone) : null;
      if (body.phone && !phone) throw new BadRequestException('휴대폰 번호를 다시 확인해 주세요');
      data.phone = phone;
    }
    if (body?.isActive !== undefined) data.isActive = !!body.isActive;
    if (body?.rotateToken) data.accessToken = randomToken(PLANNER_TOKEN_LEN);
    await this.prisma.salesPlanner.update({ where: { id: cleanText(id, 60) }, data });
    return { ok: true };
  }

  private async adminOrder(id: string) {
    const o = await this.prisma.salesOrder.findUnique({ where: { id: cleanText(id, 60) } });
    if (!o) throw new NotFoundException('견적을 찾을 수 없어요');
    return o;
  }

  /** 법인계좌 입금 등 토스 밖 결제 확인 — 결제 전 견적만 */
  async adminMarkPaid(id: string, body: any) {
    const o = await this.adminOrder(id);
    const method = cleanText(body?.payMethod, 30) || '법인계좌 입금';
    const date = body?.paidAt ? cleanDate(body.paidAt) : null;
    const paidAt = date ? new Date(`${date}T03:00:00Z`) : new Date(); // 날짜만 고르면 그날 정오(KST)
    const won = await this.prisma.salesOrder.updateMany({
      where: { id: o.id, status: 'sent' },
      data: { status: 'paid', payMethod: method, paidAt },
    });
    if (won.count === 0) throw new BadRequestException('결제 전 견적만 입금 확인할 수 있어요');
    this.logger.log(`플래너 견적 입금 확인(어드민) order=${o.id} method=${method}`);
    return { ok: true };
  }

  /** 입금 확인 되돌리기 — 토스 밖 결제만(토스 결제는 환불로) */
  async adminUnmarkPaid(id: string) {
    const o = await this.adminOrder(id);
    if (o.tossPaymentKey) throw new BadRequestException('토스로 결제한 견적은 환불로 처리해 주세요');
    if (o.refundAmount > 0) throw new BadRequestException('환불 기록이 있는 견적은 되돌릴 수 없어요');
    const won = await this.prisma.salesOrder.updateMany({ where: { id: o.id, status: 'paid' }, data: { status: 'sent', payMethod: null, paidAt: null } });
    if (won.count === 0) throw new BadRequestException('결제 완료 견적만 되돌릴 수 있어요');
    return { ok: true };
  }

  /**
   * 환불 — 토스 결제는 토스 취소(부분 가능)까지, 토스 밖 결제는 기록만(돈은 운영팀이 직접 보냄).
   * 업체 수수료는 환불한 금액만큼 줄고, 환불한 달 정산에서 깎인다(sales.rules monthLedger).
   */
  async adminRefund(id: string, body: any) {
    const o = await this.adminOrder(id);
    if (!isPaidStatus(o.status) || o.status === 'refunded') throw new BadRequestException('결제 완료 견적만 환불할 수 있어요');
    const left = o.amount - o.refundAmount;
    const amount = body?.amount === undefined || body?.amount === null || body?.amount === '' ? left : Math.round(Number(body.amount));
    if (!Number.isFinite(amount) || amount <= 0 || amount > left) throw new BadRequestException(`환불 금액은 1원~${left.toLocaleString('ko-KR')}원 사이로 적어 주세요`);
    const reason = cleanText(body?.reason, 200);
    if (reason.length < 2) throw new BadRequestException('환불 사유를 적어 주세요');

    // 먼저 DB 에서 잡는다(두 번 눌러 두 번 취소 방지) — 토스 취소가 실패하면 되돌린다
    const claimed = await this.prisma.salesOrder.updateMany({
      where: { id: o.id, status: 'paid', refundAmount: o.refundAmount },
      data: {
        refundAmount: o.refundAmount + amount,
        refundedAt: new Date(),
        refundReason: reason,
        status: amount === left ? 'refunded' : 'paid',
      },
    });
    if (claimed.count === 0) throw new BadRequestException('다른 곳에서 먼저 바뀌었어요. 새로고침해 주세요.');
    const viaToss = !!o.tossPaymentKey && o.payMethod !== '법인계좌 입금';
    if (viaToss) {
      try {
        await axios.post(
          `${this.tossBaseUrl}/${encodeURIComponent(o.tossPaymentKey!)}/cancel`,
          amount === o.amount && o.refundAmount === 0 ? { cancelReason: reason } : { cancelReason: reason, cancelAmount: amount },
          { headers: { Authorization: this.tossAuth(), 'Content-Type': 'application/json', 'Idempotency-Key': `pq-refund-${o.id}-${o.refundAmount}` }, timeout: 20000 },
        );
      } catch (e: any) {
        await this.prisma.salesOrder.update({
          where: { id: o.id },
          data: { refundAmount: o.refundAmount, refundedAt: o.refundedAt, refundReason: o.refundReason, status: o.status },
        });
        const msg = e?.response?.data?.message || e?.message || '토스 취소 실패';
        this.logger.warn(`플래너 견적 환불 토스 취소 실패 order=${o.id} ${e?.response?.data?.code || ''} ${msg}`);
        throw new BadRequestException(`토스 결제 취소에 실패했어요: ${msg}`);
      }
    }
    this.logger.log(`플래너 견적 환불 order=${o.id} amount=${amount} toss=${viaToss}`);
    return { ok: true, viaToss };
  }

  /** 사회자 배정·진행 단계·메모 */
  async adminUpdateOrder(id: string, body: any) {
    const o = await this.adminOrder(id);
    const data: any = {};
    if (body?.assignedProProfileId !== undefined) {
      const pid = cleanText(body.assignedProProfileId, 60);
      if (pid) {
        const pro = await this.prisma.proProfile.findUnique({ where: { id: pid }, select: { id: true, user: { select: { name: true } } } });
        if (!pro) throw new BadRequestException('사회자를 찾을 수 없어요');
        data.assignedProProfileId = pro.id;
        data.assignedProName = pro.user?.name || '사회자';
        data.assignedAt = new Date();
        if (o.assignStatus === 'waiting' && body?.assignStatus === undefined) data.assignStatus = 'assigned';
      } else {
        data.assignedProProfileId = null;
        data.assignedProName = null;
        data.assignedAt = null;
        if (body?.assignStatus === undefined) data.assignStatus = 'waiting';
      }
    }
    if (body?.assignStatus !== undefined) {
      const s = cleanText(body.assignStatus, 20);
      if (!(SALES_ASSIGN_STATUSES as readonly string[]).includes(s)) throw new BadRequestException('진행 단계가 이상해요');
      if (s !== 'waiting' && !(data.assignedProProfileId ?? o.assignedProProfileId)) throw new BadRequestException('사회자를 먼저 배정해 주세요');
      data.assignStatus = s;
    }
    if (body?.adminNote !== undefined) data.adminNote = cleanMultiline(body.adminNote, 1000) || null;
    if (body?.status === 'cancelled') {
      if (o.status !== 'sent') throw new BadRequestException('결제 전 견적만 취소할 수 있어요');
      data.status = 'cancelled';
    }
    if (body?.status === 'sent' && o.status === 'cancelled') data.status = 'sent';
    if (!Object.keys(data).length) return { ok: true };
    await this.prisma.salesOrder.update({ where: { id: o.id }, data });
    return { ok: true };
  }

  /** 사회자 고르기 — 승인된 사회자 이름 찾기 */
  async adminSearchPros(q: string) {
    const s = cleanText(q, 30);
    const pros = await this.prisma.proProfile.findMany({
      where: { status: 'approved', ...(s ? { user: { name: { contains: s, mode: 'insensitive' } } } : {}) },
      select: { id: true, gender: true, user: { select: { name: true } } },
      orderBy: { createdAt: 'asc' },
      take: 30,
    });
    return { pros: pros.map((p) => ({ id: p.id, name: p.user?.name || '이름 없음', gender: p.gender })) };
  }
}
