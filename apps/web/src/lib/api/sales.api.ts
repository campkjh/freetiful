/**
 * 플래너 판매 제휴(261214) — 로그인 없는 링크 화면 API(apps/api/src/sales). 링크 조각(token·code)이 열쇠.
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

export const salesApi = {
  plannerHome: (token: string, month?: string) =>
    apiClient.get<PlannerHome>(`/api/v1/planner-sales/planner/${enc(token)}`, { params: month ? { month } : undefined }).then((r) => r.data),
  createOrder: (token: string, body: { productKey?: string; customerName: string; customerPhone?: string; weddingDate: string; weddingTime?: string; venue: string; memo?: string }) =>
    apiClient.post<SalesOrderView>(`/api/v1/planner-sales/planner/${enc(token)}/orders`, body).then((r) => r.data),
  cancelOrder: (token: string, code: string) =>
    apiClient.post(`/api/v1/planner-sales/planner/${enc(token)}/orders/${enc(code)}/cancel`).then((r) => r.data),
  quote: (code: string) => apiClient.get<PublicQuote>(`/api/v1/planner-sales/pay/${enc(code)}`).then((r) => r.data),
  payOrder: (code: string) =>
    apiClient.post<{ orderId: string; amount: number; orderName: string; customerName: string }>(`/api/v1/planner-sales/pay/${enc(code)}/order`).then((r) => r.data),
  confirm: (code: string, body: { paymentKey: string; orderId: string; amount: number }) =>
    apiClient.post<PublicQuote & { virtualAccount?: VirtualAccount | null }>(`/api/v1/planner-sales/pay/${enc(code)}/confirm`, body).then((r) => r.data),
  partnerHome: (token: string, month?: string) =>
    apiClient.get<PartnerHome>(`/api/v1/planner-sales/partner/${enc(token)}`, { params: month ? { month } : undefined }).then((r) => r.data),
};

/** 고객에게 보낼 결제 링크 */
export const payUrl = (code: string) => `${typeof window === 'undefined' ? 'https://freetiful.com' : window.location.origin}/pay/${code}`;
