import { tossBankName } from '../common/toss-bank';
import { cleanDate, cleanMultiline, cleanPhone, cleanText, kstToday } from '../sales/sales.rules';

/** 결제 링크 규칙 한 곳(261226) — 화면(웹 · 앱)은 서버가 준 state 를 그대로 보여 준다 */
export const PAY_KINDS = { lesson: '수강료', event: '행사비', extra: '추가 비용', etc: '기타' } as const;
export type PayKind = keyof typeof PAY_KINDS;
export const PAY_MIN = 1_000;
export const PAY_MAX = 50_000_000;

export type LinkInput = { kind: PayKind; title: string; amount: number; detail: string | null; single: boolean; expiresOn: string | null };
export type Parsed<T> = { ok: true; value: T } | { ok: false; error: string };

/** 만들기 — 꼭 정할 것은 금액뿐. 이름을 비우면 종류 이름으로 */
export function parseLink(b: any, today = kstToday()): Parsed<LinkInput> {
  const kind: PayKind = Object.prototype.hasOwnProperty.call(PAY_KINDS, String(b?.kind)) ? (b.kind as PayKind) : 'etc';
  const amount = Number(b?.amount);
  if (!Number.isInteger(amount) || amount < PAY_MIN || amount > PAY_MAX) return { ok: false, error: `금액은 ${PAY_MIN.toLocaleString('ko-KR')}원~${PAY_MAX.toLocaleString('ko-KR')}원 사이로 적어 주세요` };
  const title = cleanText(b?.title, 60) || (kind === 'etc' ? '프리티풀 결제' : PAY_KINDS[kind]);
  let expiresOn: string | null = null;
  if (b?.expiresOn) {
    expiresOn = cleanDate(b.expiresOn);
    if (!expiresOn) return { ok: false, error: '마감일을 다시 골라 주세요' };
    if (expiresOn < today) return { ok: false, error: '마감일이 이미 지났어요' };
  }
  return { ok: true, value: { kind, title, amount, detail: cleanMultiline(b?.detail, 1000) || null, single: b?.single !== false, expiresOn } };
}

export function parsePayer(b: any): Parsed<{ name: string; phone: string }> {
  const name = cleanText(b?.name, 30);
  if (name.length < 2) return { ok: false, error: '결제하는 분 이름을 적어 주세요' };
  const phone = cleanPhone(b?.phone);
  if (!phone) return { ok: false, error: '휴대폰 번호를 다시 확인해 주세요' };
  return { ok: true, value: { name, phone } };
}

/** 링크의 지금 — paid(한 번짜리가 결제됨) · waiting(가상계좌 입금 전) · refunded · closed · expired · open */
export type LinkState = 'open' | 'waiting' | 'paid' | 'refunded' | 'closed' | 'expired';
export function linkState(l: { single: boolean; closedAt: Date | null; expiresOn: Date | null; claimId: string | null }, claimed: { status: string } | null | undefined, today = kstToday()): LinkState {
  if (l.single && l.claimId && claimed) {
    if (claimed.status === 'paid' || claimed.status === 'refunded' || claimed.status === 'waiting') return claimed.status;
    if (claimed.status === 'checking') return 'waiting';
  }
  if (l.closedAt) return 'closed';
  if (l.expiresOn && l.expiresOn.toISOString().slice(0, 10) < today) return 'expired';
  return 'open';
}

/** 토스 결제 한 건 → 우리 표에 적을 것. 모르는 상태는 null(아직 두고 본다) */
export function readToss(t: any): { status: 'paid' | 'waiting' | 'failed'; data: Record<string, unknown> } | null {
  const s = String(t?.status || '');
  const method = String(t?.easyPay?.provider || '') || String(t?.method || '') || '토스 결제';
  const receiptUrl = typeof t?.receipt?.url === 'string' && /^https:\/\//.test(t.receipt.url) ? t.receipt.url : null;
  if (s === 'DONE') return { status: 'paid', data: { method, receiptUrl, paidAt: when(t?.approvedAt) ?? new Date() } };
  if (s === 'WAITING_FOR_DEPOSIT') {
    const va = t?.virtualAccount;
    return { status: 'waiting', data: { method, receiptUrl, vaBank: tossBankName(va?.bankCode || va?.bank), vaNumber: va?.accountNumber || null, vaDue: when(va?.dueDate) } };
  }
  if (s === 'CANCELED' || s === 'EXPIRED' || s === 'ABORTED') return { status: 'failed', data: {} };
  return null;
}
function when(v: unknown): Date | null {
  if (typeof v !== 'string' || !v) return null;
  const d = new Date(/[zZ]|[+-]\d\d:?\d\d$/.test(v) ? v : `${v}+09:00`);
  return Number.isNaN(d.getTime()) ? null : d;
}
