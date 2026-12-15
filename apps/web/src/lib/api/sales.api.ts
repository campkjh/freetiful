/**
 * 플래너 판매 제휴(261214) — apps/api/src/sales.
 *  · 플래너 = 로그인 계정(role planner, 어드민 회원관리에서 업체 배정): me · 빌지 쓰기/취소 → 결제 링크(/pay/<code>) 공유
 *  · 업체 관리자 링크 · 고객 결제 링크(토스)는 로그인 없이 링크 조각이 열쇠
 */
import { apiClient } from './client';

export type SalesTally = { sent: number; paidCount: number; sales: number; refunds: number; net: number; commission: number; freetiful: number };
export type SalesProduct = { key: string; name: string; price: number };
export type SalesOrderView = {
  id?: string;
  code: string;
  productName: string;
  amount: number;
  customerName: string;
  customerPhone?: string | null;
  weddingDate: string | null;
  weddingTime: string | null;
  venue: string | null;
  memo?: string | null;
  detail?: string | null;
  depositorName?: string | null;
  status: string;
  payMethod: string | null;
  paidAt: string | null;
  refundAmount: number;
  assignStatus: string;
  assignedProName: string | null;
  commission?: number;
  plannerName?: string | null;
  createdAt: string;
};
export type PlannerHome = {
  planner: { name: string };
  partner: { name: string; commissionRate: number };
  products: SalesProduct[];
  month: string;
  summary: SalesTally;
  orders: SalesOrderView[];
};
export type PublicQuote = SalesOrderView & { partnerName: string; plannerName: string };
export type PartnerHome = {
  partner: { name: string; commissionRate: number };
  month: string;
  summary: SalesTally;
  planners: Array<{ id: string; name: string } & SalesTally>;
  orders: SalesOrderView[];
};
export type VirtualAccount = { bank: string | null; accountNumber: string | null; dueDate: string | null };

const enc = encodeURIComponent;
export const errMsg = (e: any, fallback: string) => {
  const m = e?.response?.data?.message;
  return (Array.isArray(m) ? m[0] : m) || fallback;
};

export type BillInput = {
  productName: string;
  amount: number;
  customerName: string;
  customerPhone?: string;
  weddingDate: string;
  weddingTime?: string;
  venue: string;
  depositorName?: string;
  detail?: string;
};

export const salesApi = {
  /** 로그인한 플래너 — 플래너가 아니면 403 */
  me: (month?: string) => apiClient.get<PlannerHome>('/api/v1/planner-sales/me', { params: month ? { month } : undefined }).then((r) => r.data),
  createBill: (body: BillInput) => apiClient.post<SalesOrderView>('/api/v1/planner-sales/me/bills', body).then((r) => r.data),
  cancelBill: (code: string) => apiClient.post(`/api/v1/planner-sales/me/bills/${enc(code)}/cancel`).then((r) => r.data),
  quote: (code: string) => apiClient.get<PublicQuote>(`/api/v1/planner-sales/pay/${enc(code)}`).then((r) => r.data),
  payOrder: (code: string) =>
    apiClient.post<{ orderId: string; amount: number; orderName: string; customerName: string }>(`/api/v1/planner-sales/pay/${enc(code)}/order`).then((r) => r.data),
  confirm: (code: string, body: { paymentKey: string; orderId: string; amount: number }) =>
    apiClient.post<PublicQuote & { virtualAccount?: VirtualAccount | null }>(`/api/v1/planner-sales/pay/${enc(code)}/confirm`, body).then((r) => r.data),
  partnerHome: (token: string, month?: string) =>
    apiClient.get<PartnerHome>(`/api/v1/planner-sales/partner/${enc(token)}`, { params: month ? { month } : undefined }).then((r) => r.data),
};

/** 고객에게 보낼 결제 링크(토스 결제 화면) */
export const payUrl = (code: string) => `${typeof window === 'undefined' ? 'https://freetiful.com' : window.location.origin}/pay/${code}`;
