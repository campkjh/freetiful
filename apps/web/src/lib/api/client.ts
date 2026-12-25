import axios from 'axios';
import { useAuthStore } from '../store/auth.store';
import { noteMissionSent } from '../mission-sent';

// Same-origin 사용 — Next.js rewrites가 /api/* → NEXT_PUBLIC_API_URL (Railway)로 프록시.
// 이렇게 하면 CORS 없이 freetiful.com 내부에서 모든 API 호출 가능.
const API_BASE = '';

export const apiClient = axios.create({
  baseURL: API_BASE,
  headers: { 'Content-Type': 'application/json' },
  timeout: 15000,
});

function detectClientPlatform() {
  if (typeof window === 'undefined') return 'web';
  const w = window as any;
  const ua = window.navigator.userAgent || '';
  if (w.webkit?.messageHandlers || /iPhone|iPad|iPod/i.test(ua)) return 'ios';
  if (w.Android || w.FreetifulAndroid || /Android/i.test(ua)) return 'android';
  return 'web';
}

apiClient.interceptors.request.use((config) => {
  if (typeof window !== 'undefined') {
    const token = useAuthStore.getState().accessToken;
    if (token) config.headers.Authorization = `Bearer ${token}`;
    config.headers['x-platform'] = detectClientPlatform();
  }
  return config;
});

type TokenPair = { accessToken: string; refreshToken: string };

/** 네이티브 iOS 앱 안(웹으로 남은 화면) — 갱신 토큰은 한 번 쓰면 버려지므로 갱신은 앱 한 곳에서만 한다. 없으면 null */
function nativeRefresh(used: string): Promise<TokenPair> | null {
  if (typeof window === 'undefined') return null;
  const bridge = (window as unknown as { __ftNative?: { refresh?: (used: string) => Promise<TokenPair> } }).__ftNative;
  return bridge?.refresh ? bridge.refresh(used) : null;
}

if (typeof window !== 'undefined') {
  // 앱이 먼저 갱신했을 때 — 열려 있는 웹 화면의 토큰도 같이 바꾼다
  window.addEventListener('freetiful:native-tokens', (e) => {
    const t = (e as CustomEvent<Partial<TokenPair>>).detail;
    if (t?.accessToken && t.refreshToken && useAuthStore.getState().accessToken) useAuthStore.getState().setTokens(t.accessToken, t.refreshToken);
  });
}

let isRefreshing = false;
let failedQueue: Array<{ resolve: (v: string) => void; reject: (e: unknown) => void }> = [];

function promptLoginForExpiredSession(error?: unknown) {
  if (typeof window === 'undefined') return;
  const status = axios.isAxiosError(error) ? error.response?.status : undefined;
  if (status && status !== 401) return;

  try {
    useAuthStore.getState().logout();
    window.dispatchEvent(new Event('freetiful:show-login'));
  } catch {}
}

// 견적 요청(일반 · 퀵) · 견적서 보내기 — 어느 화면에서 보냈든 신규가입 미션 견적 칸을 확인(lib/mission-sent)
const MISSION_QUOTE_POST = /^\/api\/v1\/(match\/(request|quick-request)|quotation)$/;

apiClient.interceptors.response.use(
  (res) => {
    if (res.config.method === 'post' && MISSION_QUOTE_POST.test(res.config.url || '')) noteMissionSent('quote');
    return res;
  },
  async (error) => {
    const original = error.config;
    if (error.response?.status !== 401 || original._retry) return Promise.reject(error);

    if (isRefreshing) {
      return new Promise((resolve, reject) => failedQueue.push({ resolve, reject })).then(
        (token) => { original.headers.Authorization = `Bearer ${token}`; return apiClient(original); },
      );
    }

    original._retry = true;
    isRefreshing = true;

    try {
      const store = useAuthStore.getState();
      if (!store.refreshToken) {
        promptLoginForExpiredSession(error);
        return Promise.reject(error);
      }
      // Bypass apiClient to avoid recursive 401 loops
      const used = String(original.headers?.Authorization || '').replace(/^Bearer /, '');
      const { accessToken, refreshToken: newRefreshToken }: TokenPair =
        (await nativeRefresh(used)) ?? (await axios.post(`/api/v1/auth/refresh`, { refreshToken: store.refreshToken })).data.tokens;
      store.setTokens(accessToken, newRefreshToken || store.refreshToken!);
      failedQueue.forEach((q) => q.resolve(accessToken));
      original.headers.Authorization = `Bearer ${accessToken}`;
      return apiClient(original);
    } catch (e) {
      failedQueue.forEach((q) => q.reject(e));
      if (typeof window !== 'undefined' && window.location.pathname.startsWith('/admin')) {
        useAuthStore.getState().logout();
        window.location.href = '/admin/login';
      } else {
        promptLoginForExpiredSession(e);
      }
      return Promise.reject(e);
    } finally {
      failedQueue = [];
      isRefreshing = false;
    }
  },
);
