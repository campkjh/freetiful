import { BadRequestException, ForbiddenException, Injectable, Logger, NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import axios from 'axios';
import { randomUUID } from 'crypto';
import { tossBankName } from '../common/toss-bank';
import { PrismaService } from '../prisma/prisma.service';
import {
  SALES_ASSIGN_STATUSES,
  SALES_TIERS,
  addToTally,
  cleanDate,
  cleanMultiline,
  cleanPhone,
  cleanText,
  cleanTime,
  customerStage,
  emptyTally,
  isPaidStatus,
  kstMonth,
  kstMonthRange,
  kstToday,
  orderCommission,
  parsePlannerLines,
  randomToken,
  readProducts,
  type SalesTally,
} from './sales.rules';

/**
 * 플래너 판매 제휴(261214 조앤힐컨설팅부터).
 *  · 플래너 = 프리티풀 계정(role planner). 어드민 회원관리에서 업체를 골라 배정한다(adminAssignUser) — 사장 261215.
 *  · 플래너 화면 /planner(로그인, 하단 탭 '플래너') — 사회자 등급(스탠다드·프리미엄, 금액 고정)을 골라 견적서를 쓰면 결제 링크(/pay/<code>)가 생기고 [공유하기]로 고객에게 보낸다
 *    + 고객 관리(CRM, sales_customers) — 견적서를 쓰면 같은 휴대폰(없으면 이름+예식일) 고객에 붙고 없으면 새로 생긴다. 고객 번호는 플래너 본인에게 그대로 보인다
 *  · 고객 /pay/<code> — 상세 확인 → 토스 결제(PG) → 결제 완료 = 플래너 판매·업체 수수료로 잡힌다
 *  · 업체 관리자 /partner/<token> — 플래너별 판매·수수료(읽기만)
 *  · 어드민 /admin/planner-sales(판매 현황·견적서·결제) · /admin/planner-partners(업체·소속 플래너)
 *  · 토스 밖 결제(현장 등)는 어드민 [결제 확인]으로 수동 처리.
 * 화면엔 고객 전화번호를 다시 보여 주지 않는다(가운데 가림).
 */
const PLANNER_TOKEN_LEN = 22;
/** 견적서 총액 범위(원, VAT 포함) */
const BILL_MIN = 10_000;
const BILL_MAX = 50_000_000;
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
      detail: o.detail ?? null,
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
      depositorName: o.depositorName ?? null,
      commission: orderCommission(o),
      plannerName: o.planner?.name ?? null,
      customerId: o.customerId ?? null,
    };
  }

  /** 플래너 CRM 고객 한 줄 — 단계는 견적서에서 읽는다(orders = 이 플래너 견적서, 최근 것 먼저) */
  private static customerView(c: any, orders: any[], today: string) {
    const mine = orders.filter((o) => o.customerId === c.id);
    const last = mine[0];
    return {
      id: c.id,
      name: c.name,
      phone: c.phone,
      weddingDate: c.weddingDate ? new Date(c.weddingDate).toISOString().slice(0, 10) : null,
      weddingTime: c.weddingTime,
      venue: c.venue,
      memo: c.memo,
      stage: customerStage(c.stage, mine, today),
      quoteCount: mine.filter((o) => o.status !== 'cancelled').length,
      lastQuote: last
        ? { code: last.code, productName: last.productName, amount: last.amount, status: last.status, assignStatus: last.assignStatus, assignedProName: last.assignStatus === 'waiting' ? null : last.assignedProName }
        : null,
      createdAt: c.createdAt,
      updatedAt: c.updatedAt,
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

  // ── 플래너(계정) ─────────────────────────────────────────────────────────

  /** 로그인한 계정에 붙은 플래너 — 없거나 멈춘 플래너면 막는다 */
  private async plannerByUser(userId: string) {
    const planner = await this.prisma.salesPlanner.findUnique({ where: { userId }, include: { partner: true } });
    if (!planner) throw new ForbiddenException('플래너 계정이 아니에요. 프리티풀에서 업체 플래너로 배정해야 써요.');
    if (!planner.isActive || !planner.partner.isActive) throw new ForbiddenException('지금은 견적서를 쓸 수 없어요. 프리티풀에 문의해 주세요.');
    return planner;
  }

  async plannerMe(userId: string, month?: string) {
    const planner = await this.plannerByUser(userId);
    const m = SalesService.monthOrNow(month);
    const [orders, customers] = await Promise.all([
      this.prisma.salesOrder.findMany({ where: { plannerId: planner.id }, orderBy: { createdAt: 'desc' }, take: 500 }),
      this.prisma.salesCustomer.findMany({ where: { plannerId: planner.id }, orderBy: { updatedAt: 'desc' }, take: 1000 }),
    ]);
    const { total } = SalesService.tally(orders, m, () => planner.id);
    const today = kstToday();
    return {
      planner: { name: planner.name },
      partner: { name: planner.partner.name, commissionRate: planner.partner.commissionRate },
      products: readProducts(planner.partner.products),
      month: m,
      summary: total,
      orders: orders.map((o) => SalesService.plannerOrder(o)),
      customers: customers.map((c) => SalesService.customerView(c, orders, today)),
    };
  }

  /** 견적서 쓰기 — 사회자 등급(업체 상품: 스탠다드·프리미엄)을 고르면 금액은 그 등급 값 그대로. 만들면 결제 링크(/pay/<code>)가 생기고 플래너가 고객에게 공유한다 */
  async plannerCreateBill(userId: string, body: any) {
    const planner = await this.plannerByUser(userId);
    const product = readProducts(planner.partner.products).find((p) => p.key === cleanText(body?.productKey, 40));
    if (!product) throw new BadRequestException('사회자 등급(스탠다드·프리미엄)을 골라 주세요');
    const productName = product.name;
    const amount = product.price;
    if (amount < BILL_MIN || amount > BILL_MAX) throw new BadRequestException('상품 금액을 프리티풀에 확인해 주세요');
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
    const weddingDate = new Date(`${date}T00:00:00Z`);

    // 고객(CRM) — 고른 고객 > 같은 휴대폰 > 같은 이름+예식일 > 새 고객. 견적서 내용이 최신 정보라 고객 칸도 맞춰 둔다
    let customer = body?.customerId
      ? await this.prisma.salesCustomer.findFirst({ where: { id: cleanText(body.customerId, 60), plannerId: planner.id } })
      : null;
    if (body?.customerId && !customer) throw new BadRequestException('고객을 다시 골라 주세요');
    if (!customer && phone) customer = await this.prisma.salesCustomer.findFirst({ where: { plannerId: planner.id, phone }, orderBy: { updatedAt: 'desc' } });
    if (!customer) customer = await this.prisma.salesCustomer.findFirst({ where: { plannerId: planner.id, name: customerName, weddingDate }, orderBy: { updatedAt: 'desc' } });
    const customerId = customer
      ? (
          await this.prisma.salesCustomer.update({
            where: { id: customer.id },
            data: { phone: phone ?? customer.phone, weddingDate, weddingTime: time ?? customer.weddingTime, venue, stage: 'lead' },
          })
        ).id
      : (await this.prisma.salesCustomer.create({ data: { plannerId: planner.id, name: customerName, phone, weddingDate, weddingTime: time, venue } })).id;

    const order = await this.prisma.salesOrder.create({
      data: {
        customerId,
        code: await this.newOrderCode(),
        partnerId: planner.partnerId,
        plannerId: planner.id,
        productName,
        amount,
        commissionRate: planner.partner.commissionRate,
        customerName,
        customerPhone: phone,
        weddingDate,
        weddingTime: time,
        venue,
        detail: cleanMultiline(body?.detail, 2000) || null,
      },
    });
    this.logger.log(`플래너 견적서 접수 order=${order.id} planner=${planner.id} partner=${planner.partnerId} amount=${order.amount}`);
    return SalesService.plannerOrder(order);
  }

  /** 결제 전 견적서만 플래너가 거둔다(고객이 링크를 열면 '취소된 견적') */
  async plannerCancelBill(userId: string, code: string) {
    const planner = await this.plannerByUser(userId);
    const won = await this.prisma.salesOrder.updateMany({
      where: { code: cleanText(code, 32), plannerId: planner.id, status: 'sent' },
      data: { status: 'cancelled' },
    });
    if (won.count === 0) throw new BadRequestException('결제 전 견적서만 취소할 수 있어요');
    return { ok: true };
  }

  // ── 플래너 고객 관리(CRM) ───────────────────────────────────────────────

  private static customerFields(body: any, partial: boolean) {
    const data: any = {};
    if (!partial || body?.name !== undefined) {
      const name = cleanText(body?.name, 40);
      if (name.length < 1) throw new BadRequestException('고객 이름을 적어 주세요');
      data.name = name;
    }
    if (body?.phone !== undefined) {
      const phone = body.phone ? cleanPhone(body.phone) : null;
      if (body.phone && !phone) throw new BadRequestException('휴대폰 번호를 다시 확인해 주세요');
      data.phone = phone;
    }
    if (body?.weddingDate !== undefined) {
      const d = body.weddingDate ? cleanDate(body.weddingDate) : null;
      if (body.weddingDate && !d) throw new BadRequestException('예식 날짜를 다시 확인해 주세요');
      data.weddingDate = d ? new Date(`${d}T00:00:00Z`) : null;
    }
    if (body?.weddingTime !== undefined) {
      const t = body.weddingTime ? cleanTime(body.weddingTime) : null;
      if (body.weddingTime && !t) throw new BadRequestException('예식 시간을 다시 확인해 주세요');
      data.weddingTime = t;
    }
    if (body?.venue !== undefined) data.venue = cleanText(body.venue, 80) || null;
    if (body?.memo !== undefined) data.memo = cleanMultiline(body.memo, 3000) || null;
    if (body?.stage !== undefined) {
      if (body.stage !== 'lead' && body.stage !== 'lost') throw new BadRequestException('단계를 다시 골라 주세요');
      data.stage = body.stage;
    }
    return data;
  }

  private async plannerCustomer(plannerId: string, id: string) {
    const c = await this.prisma.salesCustomer.findFirst({ where: { id: cleanText(id, 60), plannerId } });
    if (!c) throw new NotFoundException('고객을 찾지 못했어요');
    return c;
  }

  async plannerCreateCustomer(userId: string, body: any) {
    const planner = await this.plannerByUser(userId);
    const c = await this.prisma.salesCustomer.create({ data: { plannerId: planner.id, ...SalesService.customerFields(body, false) } });
    return SalesService.customerView(c, [], kstToday());
  }

  async plannerUpdateCustomer(userId: string, id: string, body: any) {
    const planner = await this.plannerByUser(userId);
    const c = await this.plannerCustomer(planner.id, id);
    await this.prisma.salesCustomer.update({ where: { id: c.id }, data: SalesService.customerFields(body, true) });
    return { ok: true };
  }

  /** 견적서가 살아 있는(취소 말고) 고객은 지우지 않는다 — 보류로 옮긴다 */
  async plannerDeleteCustomer(userId: string, id: string) {
    const planner = await this.plannerByUser(userId);
    const c = await this.plannerCustomer(planner.id, id);
    const live = await this.prisma.salesOrder.count({ where: { customerId: c.id, status: { not: 'cancelled' } } });
    if (live > 0) throw new BadRequestException('견적서를 보낸 고객은 지울 수 없어요. 보류로 옮겨 주세요.');
    await this.prisma.salesCustomer.delete({ where: { id: c.id } });
    return { ok: true };
  }

  // ── 계정 붙이기(어드민 배정에서 씀) ─────────────────────────────────────

  /** 계정 붙이기 — 일반 회원이면 플래너(role planner)로 바꾼다. 사회자·어드민·업체 계정은 역할 그대로 붙이기만 */
  private async linkPlannerUser(plannerId: string, userId: string) {
    const user = await this.prisma.user.findUnique({ where: { id: userId }, select: { id: true, role: true, isActive: true, mergedToUserId: true } });
    if (!user || !user.isActive || user.mergedToUserId) throw new BadRequestException('연결할 수 없는 계정이에요');
    const other = await this.prisma.salesPlanner.findUnique({ where: { userId }, select: { id: true } });
    if (other && other.id !== plannerId) throw new BadRequestException('이 계정은 이미 다른 플래너로 연결돼 있어요');
    await this.prisma.$transaction(async (tx) => {
      const won = await tx.salesPlanner.updateMany({ where: { id: plannerId, userId: null }, data: { userId } });
      if (won.count === 0) {
        const cur = await tx.salesPlanner.findUnique({ where: { id: plannerId }, select: { userId: true } });
        if (cur?.userId !== userId) throw new BadRequestException('이미 다른 계정에 연결된 플래너예요');
      }
      if (user.role === 'general') await tx.user.update({ where: { id: userId }, data: { role: 'planner' } });
    });
    this.logger.log(`플래너 계정 연결 planner=${plannerId} user=${userId} role=${user.role}`);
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
      virtualAccount: tossStatus === 'DONE' || !va ? null : { bank: tossBankName(va.bankCode || va.bank), accountNumber: va.accountNumber || null, dueDate: va.dueDate || null },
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
      this.prisma.salesPartner.findMany({
        orderBy: { createdAt: 'asc' },
        include: { planners: { orderBy: { createdAt: 'asc' }, include: { user: { select: { id: true, name: true, email: true, phone: true, role: true } } } } },
      }),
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
        depositGuide: p.depositGuide ?? null,
        tally: byPartner.by.get(p.id) ?? emptyTally(),
        planners: p.planners.map((pl) => ({
          id: pl.id,
          name: pl.name,
          phone: pl.phone,
          accessToken: pl.accessToken,
          isActive: pl.isActive,
          createdAt: pl.createdAt,
          user: pl.user ? { id: pl.user.id, name: pl.user.name, email: pl.user.email, phone: pl.user.phone, role: pl.user.role } : null,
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
          { depositorName: { contains: s, mode: 'insensitive' } },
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
        depositorName: o.depositorName ?? null,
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
    const given = readProducts(body?.products);
    const products = given.length ? given : SALES_TIERS; // 기본 = 스탠다드·프리미엄(261215)
    const p = await this.prisma.salesPartner.create({
      data: {
        name,
        commissionRate: rate,
        products: products as any,
        accessToken: randomToken(PARTNER_TOKEN_LEN),
        memo: cleanMultiline(body?.memo, 500) || null,
        depositGuide: cleanMultiline(body?.depositGuide, 300) || null,
      },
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
    if (body?.depositGuide !== undefined) data.depositGuide = cleanMultiline(body.depositGuide, 300) || null;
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
    if (!o) throw new NotFoundException('견적서를 찾을 수 없어요');
    return o;
  }

  /**
   * 토스 밖 결제 확인(현장·계좌 입금 등) — 결제 전 견적서만.
   * 받은 금액이 견적서 총액과 다르면 받은 금액으로 고친다(수수료도 그 금액 기준). 입금자명은 통장에 찍힌 이름으로.
   */
  async adminMarkPaid(id: string, body: any) {
    const o = await this.adminOrder(id);
    const method = cleanText(body?.payMethod, 30) || '법인계좌 입금';
    const date = body?.paidAt ? cleanDate(body.paidAt) : null;
    const paidAt = date ? new Date(`${date}T03:00:00Z`) : new Date(); // 날짜만 고르면 그날 정오(KST)
    const data: any = { status: 'paid', payMethod: method, paidAt };
    if (body?.amount !== undefined && body?.amount !== null && body?.amount !== '') {
      const amount = Number(body.amount);
      if (!Number.isInteger(amount) || amount < BILL_MIN || amount > BILL_MAX) throw new BadRequestException('받은 금액을 다시 확인해 주세요');
      data.amount = amount;
    }
    const depositor = cleanText(body?.depositorName, 30);
    if (depositor) data.depositorName = depositor;
    const won = await this.prisma.salesOrder.updateMany({ where: { id: o.id, status: 'sent' }, data });
    if (won.count === 0) throw new BadRequestException('결제 전 견적서만 결제 확인할 수 있어요');
    this.logger.log(`플래너 견적서 결제 확인(어드민·토스 밖) order=${o.id} method=${method} amount=${data.amount ?? o.amount}`);
    return { ok: true };
  }

  /** 결제 확인 되돌리기 — 토스 밖 결제만(토스 결제는 환불로) */
  async adminUnmarkPaid(id: string) {
    const o = await this.adminOrder(id);
    if (o.tossPaymentKey) throw new BadRequestException('토스로 결제한 견적서는 환불로 처리해 주세요');
    if (o.refundAmount > 0) throw new BadRequestException('환불 기록이 있는 견적서는 되돌릴 수 없어요');
    const won = await this.prisma.salesOrder.updateMany({ where: { id: o.id, status: 'paid' }, data: { status: 'sent', payMethod: null, paidAt: null } });
    if (won.count === 0) throw new BadRequestException('결제 완료 견적서만 되돌릴 수 있어요');
    return { ok: true };
  }

  /**
   * 환불 — 토스 결제는 토스 취소(부분 가능)까지, 토스 밖 결제는 기록만(돈은 운영팀이 직접 보냄).
   * 업체 수수료는 환불한 금액만큼 줄고, 환불한 달 정산에서 깎인다(sales.rules monthLedger).
   */
  async adminRefund(id: string, body: any) {
    const o = await this.adminOrder(id);
    if (!isPaidStatus(o.status) || o.status === 'refunded') throw new BadRequestException('결제 완료 견적서만 환불할 수 있어요');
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
      if (o.status !== 'sent') throw new BadRequestException('결제 전 견적서만 취소할 수 있어요');
      data.status = 'cancelled';
    }
    if (body?.status === 'sent' && o.status === 'cancelled') data.status = 'sent';
    if (!Object.keys(data).length) return { ok: true };
    await this.prisma.salesOrder.update({ where: { id: o.id }, data });
    return { ok: true };
  }

  /** 어드민이 플래너에 계정 붙이기(업체가 플래너 계정을 알려 줬을 때) */
  async adminLinkPlanner(plannerId: string, body: any) {
    const id = cleanText(plannerId, 60);
    const userId = cleanText(body?.userId, 60);
    if (!userId) throw new BadRequestException('연결할 계정을 골라 주세요');
    const planner = await this.prisma.salesPlanner.findUnique({ where: { id }, select: { id: true, userId: true } });
    if (!planner) throw new NotFoundException('플래너를 찾을 수 없어요');
    if (planner.userId && planner.userId !== userId) throw new BadRequestException('먼저 지금 연결을 풀어 주세요');
    await this.linkPlannerUser(planner.id, userId);
    return { ok: true };
  }

  /** 계정 연결 풀기 — 플래너 역할이었으면 일반 회원으로 되돌린다(쓴 견적서·판매 기록은 그대로) */
  async adminUnlinkPlanner(plannerId: string) {
    const planner = await this.prisma.salesPlanner.findUnique({ where: { id: cleanText(plannerId, 60) }, select: { id: true, userId: true } });
    if (!planner) throw new NotFoundException('플래너를 찾을 수 없어요');
    if (!planner.userId) return { ok: true };
    const userId = planner.userId;
    await this.prisma.$transaction(async (tx) => {
      await tx.salesPlanner.update({ where: { id: planner.id }, data: { userId: null } });
      await tx.user.updateMany({ where: { id: userId, role: 'planner' }, data: { role: 'general' } });
    });
    this.logger.log(`플래너 계정 연결 풀기 planner=${planner.id} user=${userId}`);
    return { ok: true };
  }

  /** 업체 고르기용 짧은 목록(회원관리 배정 · 업체 관리) */
  async adminPartnerList() {
    const partners = await this.prisma.salesPartner.findMany({
      orderBy: { createdAt: 'asc' },
      select: { id: true, name: true, isActive: true, commissionRate: true, _count: { select: { planners: { where: { userId: { not: null } } } } } },
    });
    return { partners: partners.map((p) => ({ id: p.id, name: p.name, isActive: p.isActive, commissionRate: p.commissionRate, plannerCount: p._count.planners })) };
  }

  /** 이 회원이 어느 업체 플래너인지 */
  async adminUserPlanner(userId: string) {
    const p = await this.prisma.salesPlanner.findUnique({
      where: { userId: cleanText(userId, 60) },
      select: { id: true, name: true, isActive: true, partner: { select: { id: true, name: true } } },
    });
    return { planner: p ? { id: p.id, name: p.name, isActive: p.isActive, partnerId: p.partner.id, partnerName: p.partner.name } : null };
  }

  /**
   * 업체 배정(사장 261215 '회원관리에서 업체를 골라 배정') — 이 계정을 그 업체 플래너로 붙인다.
   *  · 다른 업체 플래너였으면 옮긴다: 옛 업체 줄은 계정만 떼고 꺼 둔다(그동안 판매 기록은 옛 업체에 그대로).
   *  · setRole=true(회원관리 권한 고르기)면 권한을 planner 로, 아니면 일반 회원만 planner 로 바꾼다(사회자·관리자 계정은 그대로 붙이기만).
   */
  async adminAssignUser(userId: string, body: any) {
    const uid = cleanText(userId, 60);
    const partnerId = cleanText(body?.partnerId, 60);
    if (!partnerId) throw new BadRequestException('업체를 골라 주세요');
    const [user, partner] = await Promise.all([
      this.prisma.user.findUnique({ where: { id: uid }, select: { id: true, name: true, phone: true, role: true, isActive: true, mergedToUserId: true } }),
      this.prisma.salesPartner.findUnique({ where: { id: partnerId }, select: { id: true, name: true } }),
    ]);
    if (!user || !user.isActive || user.mergedToUserId) throw new BadRequestException('배정할 수 없는 계정이에요');
    if (!partner) throw new NotFoundException('업체를 찾을 수 없어요');
    await this.prisma.$transaction(async (tx) => {
      const cur = await tx.salesPlanner.findUnique({ where: { userId: uid } });
      if (cur && cur.partnerId === partner.id) {
        if (!cur.isActive) await tx.salesPlanner.update({ where: { id: cur.id }, data: { isActive: true } });
      } else {
        if (cur) await tx.salesPlanner.update({ where: { id: cur.id }, data: { userId: null, isActive: false } });
        const phone = cleanPhone(user.phone);
        // 같은 업체에 계정 없이 넣어 둔 같은 번호 플래너가 있으면 그 줄에 붙인다
        const spare = phone ? await tx.salesPlanner.findFirst({ where: { partnerId: partner.id, userId: null, phone } }) : null;
        if (spare) await tx.salesPlanner.update({ where: { id: spare.id }, data: { userId: uid, isActive: true } });
        else await tx.salesPlanner.create({ data: { partnerId: partner.id, name: cleanText(user.name, 30) || '플래너', phone, accessToken: randomToken(PLANNER_TOKEN_LEN), userId: uid } });
      }
      if (user.role === 'general' || (body?.setRole === true && user.role !== 'planner')) {
        await tx.user.update({ where: { id: uid }, data: { role: 'planner' } });
      }
    });
    this.logger.log(`플래너 업체 배정 user=${uid} partner=${partner.id} role=${user.role} setRole=${body?.setRole === true}`);
    return { ok: true, partnerName: partner.name };
  }

  /** 업체 배정 풀기 — 플래너 권한이었으면 일반 회원으로(쓴 견적서·판매 기록은 그대로) */
  async adminUnassignUser(userId: string) {
    const p = await this.prisma.salesPlanner.findUnique({ where: { userId: cleanText(userId, 60) }, select: { id: true } });
    if (!p) return { ok: true };
    return this.adminUnlinkPlanner(p.id);
  }

  /** 계정 찾기 — 이름 · 이메일 · 휴대폰(4자리 이상) */
  async adminSearchUsers(q: string) {
    const s = cleanText(q, 40);
    if (s.length < 2) return { users: [] };
    const digits = s.replace(/[^0-9]/g, '');
    const users = await this.prisma.user.findMany({
      where: {
        isActive: true,
        mergedToUserId: null,
        OR: [
          { name: { contains: s, mode: 'insensitive' } },
          { email: { contains: s, mode: 'insensitive' } },
          ...(digits.length >= 4 ? [{ phone: { contains: digits } }] : []),
        ],
      },
      select: { id: true, name: true, email: true, phone: true, role: true, createdAt: true, salesPlanner: { select: { id: true, name: true } } },
      orderBy: { createdAt: 'desc' },
      take: 20,
    });
    return { users };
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
