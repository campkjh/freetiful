import { apiClient } from './client';

const BASE = '/api/v1/match';

/** quick-request 응답 — 기존 계정이면 토큰·user 없이 신청 id 와 테스트 표시만 온다 */
export type QuickRequestResult =
  | {
      existingAccount: true;
      matchRequest: { id: string; rawUserInput?: { suppressedAsTestLead?: boolean } };
      accessToken?: undefined;
      refreshToken?: undefined;
      user?: undefined;
    }
  | {
      existingAccount?: false;
      accessToken: string;
      refreshToken: string;
      expiresIn?: number;
      user: any;
      matchRequest: any;
    };

export const matchApi = {
  createRequest: (data: {
    categoryId: string;
    eventCategoryId?: string;
    eventDate?: string;
    eventTime?: string;
    eventLocation?: string;
    budgetMin?: number;
    budgetMax?: number;
    type?: 'multi' | 'single';
    styleOptionIds?: string[];
    personalityOptionIds?: string[];
    selectedProProfileIds?: string[];
    rawUserInput?: Record<string, unknown>;
  }) => apiClient.post(`${BASE}/request`, data).then((r) => r.data),

  /**
   * 비로그인 신청 — 번호로 찾은 기존 계정이면 서버가 토큰·계정 정보를 주지 않는다(existingAccount: true, 261207 보안).
   * 토큰은 로그인한 본인 또는 이 신청으로 새로 만든 계정일 때만 온다 → 쓰는 쪽은 토큰 유무를 꼭 확인할 것.
   */
  quickRequest: (data: {
    name?: string;
    phone: string;
    categoryId: string;
    eventCategoryId?: string;
    eventDate?: string;
    eventTime?: string;
    eventLocation?: string;
    type?: 'multi' | 'single';
    selectedProProfileIds?: string[];
    rawUserInput?: Record<string, unknown>;
  }): Promise<QuickRequestResult> => apiClient.post(`${BASE}/quick-request`, data).then((r) => r.data),

  /** 퀵매칭 후보 순서 — 지정 사회자(첫 화면)·매칭 제외·나머지는 최근 견적 보낸 순(260927) */
  getQuickPool: () =>
    apiClient.get<{ featured: { male: string[]; female: string[] }; excluded: string[]; order: string[] }>(`${BASE}/quick-pool`).then((r) => r.data),

  getMyRequests: (params?: { skip?: number; take?: number }) =>
    apiClient.get(`${BASE}/requests`, { params }).then((r) => r.data),

  /** 사회자 한 명에게 보낸 요청만 취소 — 아직 답하지 않은 요청만 */
  cancelDelivery: (deliveryId: string) =>
    apiClient.post(`${BASE}/deliveries/${deliveryId}/cancel`).then((r) => r.data),

  /** 내 요청 취소 — 아직 답하지 않은 사회자에게 간 요청을 거둔다(대화 중인 방은 그대로) */
  cancelRequest: (requestId: string) =>
    apiClient.post(`${BASE}/requests/${requestId}/cancel`).then((r) => r.data),

  getProRequests: (params?: { limit?: number; skip?: number }) =>
    apiClient.get(`${BASE}/pro/requests`, { params }).then((r) => r.data),

  /** 사회자 거절 사유 추천 — AI 4개 + 규칙 프리셋(최대 6개) */
  declineSuggestions: (deliveryId: string) =>
    apiClient
      .get(`${BASE}/delivery/${deliveryId}/decline-suggestions`, { timeout: 8000 })
      .then((r) => r.data as { items: { label: string; text: string }[]; source: 'ai' | 'rule' }),

  respond: (deliveryId: string, action: 'accept' | 'reject' | 'archive', message?: string) =>
    apiClient.post(`${BASE}/delivery/${deliveryId}/respond`, { action, message }).then((r) => r.data),
};
