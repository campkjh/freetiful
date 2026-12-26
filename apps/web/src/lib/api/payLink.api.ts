/** 결제 링크(261226) — 고객이 여는 /pay/link/<code>. 서버 = apps/api/src/pay-link. 로그인 없이 링크 조각이 열쇠 */
import { apiClient } from './client';

export type PayLinkState = 'open' | 'waiting' | 'paid' | 'refunded' | 'closed' | 'expired';
export type PublicPayLink = { code: string; kind: string; title: string; amount: number; detail: string | null; single: boolean; expiresOn: string | null; state: PayLinkState };
export type PayLinkResult = PublicPayLink & {
  payment: {
    orderId: string; status: 'started' | 'checking' | 'waiting' | 'paid' | 'refunded' | 'failed'; amount: number; method: string | null; receiptUrl: string | null; paidAt: string | null; refundAmount: number;
    account: { bank: string | null; number: string | null; due: string | null } | null;
  };
};

const at = (code: string, more = '') => `/api/v1/pay-links/${encodeURIComponent(code)}${more}`;
export const payLinkApi = {
  get: (code: string) => apiClient.get<PublicPayLink>(at(code)).then((r) => r.data),
  order: (code: string, body: { name: string; phone: string }) =>
    apiClient.post<{ orderId: string; amount: number; orderName: string; customerName: string; customerPhone: string }>(at(code, '/order'), body).then((r) => r.data),
  // 토스 승인은 길면 20초 — 서버보다 먼저 포기하지 않는다
  confirm: (code: string, body: { paymentKey: string; orderId: string; amount: number }) => apiClient.post<PayLinkResult>(at(code, '/confirm'), body, { timeout: 45_000 }).then((r) => r.data),
  result: (code: string, orderId: string) => apiClient.get<PayLinkResult>(at(code, `/orders/${encodeURIComponent(orderId)}`), { timeout: 45_000 }).then((r) => r.data),
};
