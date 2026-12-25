/**
 * PC 프로그램은 창이 여럿이다(목록 · 방 창들 · 캘린더 · 어드민) — 창마다 로그인 토큰을 따로 들고 있으면 이렇게 된다:
 *   접속 토큰은 15분, 갱신 토큰은 **한 번 쓰면 없어진다**(서버 popSession). 15분 뒤 창 다섯이 같은 갱신 토큰으로 동시에 갱신하면
 *   하나만 되고 나머지는 401 → 로그아웃 처리 → 저장소가 지워져 **전부 로그아웃**된다.
 * 그래서 프로그램·/desk 에서만:
 *   ① 갱신은 한 창씩(Web Locks) · 차례가 왔을 때 다른 창이 이미 받아 둔 토큰이 있으면 그걸 쓴다
 *   ② 다른 창에서 로그인·로그아웃·갱신하면(storage) 이 창도 바로 맞춘다
 *   ③ 인터넷이 끊겨 갱신을 못 한 것은 로그아웃이 아니다(노트북을 덮었다 열 때)
 * 토큰은 지금처럼 웹 저장소(prettyful-auth)에만 있다 — 프로그램 코드는 읽지도 저장하지도 않는다.
 */
import axios from 'axios'
import { useAuthStore } from '@/lib/store/auth.store'
import { isDesk } from './env'

const KEY = 'prettyful-auth'
const LOCK = 'ft-desk-auth'

type Saved = Pick<ReturnType<typeof useAuthStore.getState>, 'user' | 'accessToken' | 'refreshToken'>

function readSaved(): Saved | null {
  try {
    const raw = window.localStorage.getItem(KEY)
    if (!raw) return null
    const s = (JSON.parse(raw) as { state?: Partial<Saved> }).state
    return s ? { user: s.user ?? null, accessToken: s.accessToken ?? null, refreshToken: s.refreshToken ?? null } : null
  } catch { return null }
}

/** 저장소에 있는 것(다른 창이 바꾼 값)을 이 창 기억으로 — 같으면 아무 일도 안 한다 */
export function adoptSavedAuth(): void {
  const saved = readSaved() ?? { user: null, accessToken: null, refreshToken: null }
  const cur = useAuthStore.getState()
  if (saved.accessToken === cur.accessToken && saved.refreshToken === cur.refreshToken && (saved.user?.id ?? null) === (cur.user?.id ?? null)) return
  useAuthStore.setState(saved)
}

let installed = false
/** 다른 창의 로그인·로그아웃·토큰 갱신을 따라간다(프로그램·/desk 만 · 한 번) */
export function installDeskSession(): void {
  if (installed || typeof window === 'undefined' || !isDesk()) return
  installed = true
  window.addEventListener('storage', (e) => { if (e.key === KEY || e.key === null) adoptSavedAuth() })
}

/** 갱신 — usedToken 은 방금 401 을 받은 접속 토큰(그새 다른 창이 새로 받아 뒀으면 그걸 돌려준다) */
export async function deskRefreshToken(usedToken: string | null): Promise<string> {
  const run = async (): Promise<string> => {
    adoptSavedAuth()
    const cur = useAuthStore.getState()
    if (cur.accessToken && cur.accessToken !== usedToken) return cur.accessToken
    if (!cur.refreshToken) throw new DeskSignedOut()
    const res = await axios.post('/api/v1/auth/refresh', { refreshToken: cur.refreshToken }, { timeout: 15_000, headers: { Authorization: `Bearer ${cur.accessToken ?? ''}` } })
    const { accessToken, refreshToken } = res.data?.tokens ?? {}
    if (!accessToken) throw new Error('갱신 답에 토큰이 없어요')
    useAuthStore.getState().setTokens(accessToken, refreshToken || cur.refreshToken)
    return accessToken as string
  }
  const locks = typeof navigator !== 'undefined' ? navigator.locks : undefined
  return locks ? await locks.request(LOCK, run) : run()
}

/** 저장된 갱신 토큰이 없다 = 로그아웃된 상태 */
export class DeskSignedOut extends Error {}

/** 이 실패가 진짜 '로그인이 끝남'인가 — 끊김·시간 초과·서버 오류(5xx)는 아니다 */
export function isDeskSignedOut(e: unknown): boolean {
  return e instanceof DeskSignedOut || (axios.isAxiosError(e) && e.response?.status === 401)
}
