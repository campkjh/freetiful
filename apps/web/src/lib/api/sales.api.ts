/**
 * 플래너 판매 제휴(261214) — apps/api/src/sales.
 *  · 플래너 = 로그인 계정(role planner, 어드민 회원관리에서 업체 배정): me · 견적서 쓰기/취소 → 결제 링크(/pay/<code>) 공유 · 고객 관리(CRM)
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
  customerId?: string | null;
  createdAt: string;
};
/** 플래너 고객(CRM) — stage: lead 상담 중 · quoted 결제 전 · paid 결제 완료 · done 예식 끝 · lost 보류 */
export type CustomerStage = 'lead' | 'quoted' | 'paid' | 'done' | 'lost';
export type SalesCustomer = {
  id: string;
  name: string;
  phone: string | null;
  weddingDate: string | null;
  weddingTime: string | null;
  venue: string | null;
  memo: string | null;
  stage: CustomerStage;
  quoteCount: number;
  lastQuote: { code: string; productName: string; amount: number; status: string; assignStatus: string; assignedProName: string | null } | null;
  createdAt: string;
  updatedAt: string;
};
export type CustomerInput = { name?: string; phone?: string | null; weddingDate?: string | null; weddingTime?: string | null; venue?: string | null; memo?: string | null; stage?: 'lead' | 'lost' };
export type PlannerHome = {
  planner: { name: string };
  partner: { name: string; commissionRate: number };
  products: SalesProduct[];
  month: string;
  summary: SalesTally;
  orders: SalesOrderView[];
  customers: SalesCustomer[];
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
  /** 사회자 등급(업체 상품 key — standard · premium). 금액은 서버가 등급 값으로 */
  productKey: string;
  customerId?: string;
  customerName: string;
  customerPhone?: string;
  weddingDate: string;
  weddingTime?: string;
  venue: string;
  detail?: string;
};

export const salesApi = {
  /** 로그인한 플래너 — 플래너가 아니면 403 */
  me: (month?: string) => apiClient.get<PlannerHome>('/api/v1/planner-sales/me', { params: month ? { month } : undefined }).then((r) => r.data),
  createBill: (body: BillInput) => apiClient.post<SalesOrderView>('/api/v1/planner-sales/me/bills', body).then((r) => r.data),
  cancelBill: (code: string) => apiClient.post(`/api/v1/planner-sales/me/bills/${enc(code)}/cancel`).then((r) => r.data),
  createCustomer: (body: CustomerInput) => apiClient.post<SalesCustomer>('/api/v1/planner-sales/me/customers', body).then((r) => r.data),
  updateCustomer: (id: string, body: CustomerInput) => apiClient.patch(`/api/v1/planner-sales/me/customers/${enc(id)}`, body).then((r) => r.data),
  deleteCustomer: (id: string) => apiClient.delete(`/api/v1/planner-sales/me/customers/${enc(id)}`).then((r) => r.data),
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
/** 플래너가 보는 고객 화면 미리보기 — 같은 창에서 열고 뒤로가기 단추가 붙는다(결제는 안 됨) */
export const previewUrl = (code: string) => `/pay/${code}?preview=1`;
/** 등급 — 상품 이름에 '프리미엄'이 있으면 프리미엄 */
export const tierOf = (productName: string) => (productName.includes('프리미엄') ? 'premium' : 'standard');
