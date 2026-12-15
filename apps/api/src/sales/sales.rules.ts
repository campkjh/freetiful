/**
 * 플래너 판매 제휴(261214 조앤힐컨설팅부터) — 돈 계산·입력 다듬기 규칙. DB 를 모르는 순수 함수만(sales.rules.test.ts).
 *
 * 수수료 = (결제 금액 − 환불 금액) × 수수료율. 원 단위 반올림.
 * 월 정산(매월 말일 마감 · 익월 10일 지급):
 *   그 달에 결제된 견적  → + 결제 금액 × 율
 *   그 달에 환불된 금액  → − 환불 금액 × 율   (지난달 결제를 이번 달에 환불하면 이번 달 정산에서 깎인다 = '차기 정산금에서 차감')
 *   같은 달에 결제·환불이 다 있으면 서로 지워진다.
 */
import { randomBytes } from 'crypto';

export const SALES_ORDER_STATUSES = ['sent', 'waiting_for_deposit', 'paid', 'cancelled', 'refunded'] as const;
export type SalesOrderStatus = (typeof SALES_ORDER_STATUSES)[number];
export const SALES_ASSIGN_STATUSES = ['waiting', 'assigned', 'confirmed', 'done'] as const;
export type SalesAssignStatus = (typeof SALES_ASSIGN_STATUSES)[number];

export type SalesProduct = { key: string; name: string; price: number };

/** 사회자 등급(사장 261215 '스탠다드 35만원 · 프리미엄 45만원') — 플래너는 둘 중 하나를 골라 견적서를 보낸다(금액 고정). 새 업체 기본 상품 */
export const SALES_TIERS: SalesProduct[] = [
  { key: 'standard', name: '스탠다드 사회자', price: 350_000 },
  { key: 'premium', name: '프리미엄 사회자', price: 450_000 },
];

/** 고객 단계(플래너 CRM) — 저장값은 lead(상담 중)·lost(보류)뿐, 나머지는 그 고객 견적서에서 읽는다 */
export type CustomerStage = 'lead' | 'quoted' | 'paid' | 'done' | 'lost';
export function customerStage(
  stored: string,
  orders: Array<{ status: string; weddingDate: Date | string | null }>,
  todayKst: string,
): CustomerStage {
  const day = (d: Date | string | null) => (d ? new Date(d).toISOString().slice(0, 10) : '');
  const paid = orders.filter((o) => o.status === 'paid');
  if (paid.length) return paid.some((o) => day(o.weddingDate) >= todayKst || !o.weddingDate) ? 'paid' : 'done';
  if (stored === 'lost') return 'lost';
  if (orders.some((o) => o.status === 'sent' || o.status === 'waiting_for_deposit')) return 'quoted';
  return 'lead';
}
/** 오늘(KST) 'YYYY-MM-DD' */
export const kstToday = (now = new Date()) => new Date(now.getTime() + 9 * 3600_000).toISOString().slice(0, 10);

/** 결제가 들어온(돈을 받은) 상태 — 부분 환불도 paid 로 남는다 */
export const isPaidStatus = (s: string) => s === 'paid' || s === 'refunded';

export function commissionOf(amount: number, rate: number): number {
  return Math.round((Math.max(0, amount) * Math.max(0, rate)) / 100);
}

/** 이 견적의 지금 수수료(환불 뺀 금액 기준) — 결제 전·취소면 0 */
export function orderCommission(o: { status: string; amount: number; refundAmount: number; commissionRate: number }): number {
  if (!isPaidStatus(o.status)) return 0;
  return commissionOf(o.amount - (o.refundAmount || 0), o.commissionRate);
}

/** KST 'YYYY-MM' */
export function kstMonth(d: Date | string | null | undefined): string | null {
  if (!d) return null;
  const t = new Date(d);
  if (Number.isNaN(t.getTime())) return null;
  const k = new Date(t.getTime() + 9 * 3600 * 1000);
  return `${k.getUTCFullYear()}-${String(k.getUTCMonth() + 1).padStart(2, '0')}`;
}

/** 'YYYY-MM' 의 KST 첫날 0시 ~ 다음 달 첫날 0시(UTC Date) */
export function kstMonthRange(month: string): { from: Date; to: Date } | null {
  const m = /^(\d{4})-(\d{2})$/.exec(month);
  if (!m) return null;
  const y = Number(m[1]);
  const mo = Number(m[2]);
  if (mo < 1 || mo > 12) return null;
  const from = new Date(Date.UTC(y, mo - 1, 1) - 9 * 3600 * 1000);
  const to = new Date(Date.UTC(mo === 12 ? y + 1 : y, mo === 12 ? 0 : mo, 1) - 9 * 3600 * 1000);
  return { from, to };
}

type LedgerOrder = {
  status: string;
  amount: number;
  refundAmount: number;
  commissionRate: number;
  paidAt: Date | string | null;
  refundedAt: Date | string | null;
};

/**
 * 한 달 정산 줄 — 그 달 결제분(+)과 그 달 환불분(−).
 * 환불 시각은 마지막 환불 시각 하나만 있으니 환불 금액 전부를 그 달에 깎는다(부분 환불을 두 번 하면 마지막 달에 합쳐 깎임).
 */
export function monthLedger(o: LedgerOrder, month: string): { sales: number; refunds: number; commission: number; paidCount: number } {
  let sales = 0;
  let refunds = 0;
  let commission = 0;
  let paidCount = 0;
  if (isPaidStatus(o.status) && kstMonth(o.paidAt) === month) {
    sales += o.amount;
    paidCount += 1;
    commission += commissionOf(o.amount, o.commissionRate);
  }
  if ((o.refundAmount || 0) > 0 && kstMonth(o.refundedAt) === month) {
    refunds += o.refundAmount;
    commission -= commissionOf(o.refundAmount, o.commissionRate);
  }
  return { sales, refunds, commission, paidCount };
}

/** 플래너·업체 판매 묶음(한 달) */
export type SalesTally = { sent: number; paidCount: number; sales: number; refunds: number; net: number; commission: number; freetiful: number };
export const emptyTally = (): SalesTally => ({ sent: 0, paidCount: 0, sales: 0, refunds: 0, net: 0, commission: 0, freetiful: 0 });

/** sent = 그 달에 만든 견적 수 · 나머지는 monthLedger 합 · net = 판매 − 환불 · freetiful = net − 수수료 */
export function addToTally(t: SalesTally, o: LedgerOrder & { createdAt: Date | string }, month: string): SalesTally {
  const l = monthLedger(o, month);
  const created = kstMonth(o.createdAt) === month ? 1 : 0;
  const sales = t.sales + l.sales;
  const refunds = t.refunds + l.refunds;
  const commission = t.commission + l.commission;
  return {
    sent: t.sent + created,
    paidCount: t.paidCount + l.paidCount,
    sales,
    refunds,
    net: sales - refunds,
    commission,
    freetiful: sales - refunds - commission,
  };
}

// ── 입력 다듬기 ──────────────────────────────────────────────────────────

const B62 = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'; // 헷갈리는 0 O 1 l I 뺌
const B62_CUT = Math.floor(256 / B62.length) * B62.length; // 228 — 이 위 바이트는 버려야 글자마다 확률이 같다
/** 추측 못 할 링크 조각(57글자 중 고름 · 쏠림 없게 B62_CUT 이상 바이트는 버림) */
export function randomToken(len: number): string {
  let out = '';
  while (out.length < len) {
    for (const b of randomBytes(len * 2)) {
      if (b >= B62_CUT) continue;
      out += B62[b % B62.length];
      if (out.length >= len) break;
    }
  }
  return out;
}

export const cleanText = (v: unknown, max: number): string => String(v ?? '').replace(/\s+/g, ' ').trim().slice(0, max);
export const cleanMultiline = (v: unknown, max: number): string => String(v ?? '').replace(/\r\n?/g, '\n').trim().slice(0, max);

/** 휴대폰 숫자만(010xxxxxxxx) — 맞지 않으면 null */
export function cleanPhone(v: unknown): string | null {
  const d = String(v ?? '').replace(/[^0-9]/g, '');
  const local = d.startsWith('82') && d.length >= 11 ? `0${d.slice(2)}` : d;
  return /^01[016789]\d{7,8}$/.test(local) ? local : null;
}

/** 'YYYY-MM-DD' — 맞지 않으면 null */
export function cleanDate(v: unknown): string | null {
  const s = String(v ?? '').trim().slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return null;
  const t = new Date(`${s}T00:00:00Z`);
  return Number.isNaN(t.getTime()) || t.toISOString().slice(0, 10) !== s ? null : s;
}

/** 'HH:MM' — 맞지 않으면 null */
export function cleanTime(v: unknown): string | null {
  const m = /^(\d{1,2}):(\d{2})$/.exec(String(v ?? '').trim());
  if (!m) return null;
  const h = Number(m[1]);
  const mi = Number(m[2]);
  return h < 24 && mi < 60 ? `${String(h).padStart(2, '0')}:${m[2]}` : null;
}

/** 업체 상품 목록 JSON → 값이 맞는 것만 */
export function readProducts(v: unknown): SalesProduct[] {
  if (!Array.isArray(v)) return [];
  const out: SalesProduct[] = [];
  for (const p of v) {
    const key = cleanText((p as any)?.key, 40);
    const name = cleanText((p as any)?.name, 60);
    const price = Math.round(Number((p as any)?.price));
    if (key && name && Number.isFinite(price) && price >= 1000 && price <= 50_000_000) out.push({ key, name, price });
  }
  return out;
}

/** 어드민이 붙여 넣은 플래너 명단 — 한 줄에 '이름 [전화]' (쉼표·탭도 됨) */
export function parsePlannerLines(text: string): Array<{ name: string; phone: string | null }> {
  const out: Array<{ name: string; phone: string | null }> = [];
  for (const raw of String(text ?? '').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    const phoneMatch = line.match(/(\+?82[-\s]?)?0?1[016789][-\s.]?\d{3,4}[-\s.]?\d{4}/);
    const phone = phoneMatch ? cleanPhone(phoneMatch[0]) : null;
    const name = cleanText((phoneMatch ? line.replace(phoneMatch[0], ' ') : line).replace(/[,\t/|]+/g, ' '), 30);
    if (name) out.push({ name, phone });
  }
  return out;
}
