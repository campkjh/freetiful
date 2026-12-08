/**
 * 프리티풀 이식(261208) — 원라인 직원앱 로그아웃·기기 계정 정리는 없다.
 * 사내 채팅 화면이 쓰는 건 '지금 로그인 토큰 읽기' 하나 → 프리티풀 로그인(useAuthStore) 접속 토큰을 돌려준다.
 */
import { useAuthStore } from '@/lib/store/auth.store'

export function readEmployeeSessionToken(_key = 'employee-session'): string | null {
  try {
    return useAuthStore.getState().accessToken || null
  } catch {
    return null
  }
}
