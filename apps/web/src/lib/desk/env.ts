/**
 * PC 프로그램(프리티풀 어드민 · Mac/Windows)과 /desk 화면인지 — 공용 부품이 부르는 아주 작은 조각.
 *
 * 규칙: 폰·앱·보통 웹에서는 여기 있는 것들이 **아무 일도 안 한다**(isDesk() === false → 예전 그대로).
 *  · isDesk()       = 프로그램 안(window.__ftDesk) 이거나 주소가 /desk 로 시작
 *  · canMarkRead()  = 지금 '읽음'으로 쳐도 되나 — 보통 웹은 늘 참. 프로그램은 창이 앞에 있을 때만(카카오톡 PC 와 같음:
 *                     창을 띄워만 두고 다른 일을 하는 동안 온 글은 안 읽음으로 남고 알림이 간다)
 *  · goOffice()     = 사내 화면끼리 오가는 주소(/chat?office=…) — 프로그램이면 왼쪽 메뉴를 바꾸고, 아니면 받은 fallback 그대로
 * 프로그램과 주고받는 약속(다리 계약)은 app/desk/bridge.ts 에 적어 둔다.
 */

export type DeskHost = { os: 'mac' | 'windows'; version: string; post?: (m: unknown) => void }

type DeskWindow = Window & {
  /** 프로그램이 freetiful.com 최상위 문서에만 심는다 */
  __ftDesk?: DeskHost
  /** 창이 앞에 있나 — 프로그램이 알려 준 마지막 값('active') */
  __ftDeskActive?: boolean
  /** 넓은 /desk 화면(부모)이 오른쪽 방 칸(iframe)의 말을 받는 손잡이 */
  __ftDeskHost?: (m: unknown) => void
}

/** 프로그램 → 웹 신호 이름(CustomEvent) */
export const DESK_EVENT = 'ftdesk'
/** 사내 화면 이동 부탁(공용 부품 → DeskRoot) */
export const DESK_GO_EVENT = 'ftdesk:go'
/** 방을 읽었다(공용 부품 → DeskRoom) */
export const DESK_READ_EVENT = 'ftdesk:read'

const DESK_PATH = /^\/desk(\/|$)/

export function isDesk(): boolean {
  if (typeof window === 'undefined') return false
  return !!(window as DeskWindow).__ftDesk || DESK_PATH.test(window.location.pathname)
}

/** 주소가 /desk 인가(프로그램 안의 /admin 은 아님) */
export function isDeskPath(): boolean {
  return typeof window !== 'undefined' && DESK_PATH.test(window.location.pathname)
}

/** 이 화면을 품은 맨 위 /desk 창(같은 출처일 때만) — 아니면 자기 자신 */
export function deskTop(): DeskWindow {
  const self = window as DeskWindow
  if (window.parent === window) return self
  try {
    return DESK_PATH.test(window.parent.location.pathname) ? (window.parent as DeskWindow) : self
  } catch { return self }
}

export function deskHost(): DeskHost | null {
  if (typeof window === 'undefined') return null
  return deskTop().__ftDesk ?? null
}

/** 창이 지금 앞에 있나(글 읽는 중으로 볼 수 있나) */
export function deskActive(): boolean {
  const top = deskTop()
  if (top.__ftDesk) return top.__ftDeskActive !== false
  try { return top.document.hasFocus() } catch { return true }
}

export function canMarkRead(): boolean {
  return isDesk() ? deskActive() : true
}

/** 창이 앞으로 나올 때 부른다(프로그램·/desk 만) — 돌려주는 함수 = 그만 듣기 */
export function onDeskActive(fn: () => void): () => void {
  if (typeof window === 'undefined' || !isDesk()) return () => {}
  const h = (e: Event) => {
    const d = (e as CustomEvent<{ type?: string; value?: unknown }>).detail
    if (d?.type === 'active' && d.value === true) fn()
  }
  window.addEventListener(DESK_EVENT, h)
  return () => window.removeEventListener(DESK_EVENT, h)
}

export function noteDeskRead(roomId: string): void {
  if (!isDesk()) return
  window.dispatchEvent(new CustomEvent(DESK_READ_EVENT, { detail: { roomId } }))
}

/** /chat?office=… 주소 → /desk 쪽 주소(사내 화면 주소가 아니면 null) */
export function deskPathOf(path: string): { section: 'talk' | 'calendar' | 'workspace'; query: string; href: string } | null {
  let u: URL
  try { u = new URL(path, window.location.origin) } catch { return null }
  if (u.pathname !== '/chat') return null
  const office = u.searchParams.get('office')
  const section = office === 'schedule' ? 'calendar' : office === 'workspace' ? 'workspace' : office === 'chat' ? 'talk' : null
  if (!section) return null
  u.searchParams.delete('office')
  u.searchParams.delete('from')
  const query = u.searchParams.toString()
  const base = section === 'talk' ? '/desk' : `/desk/${section}`
  return { section, query, href: query ? `${base}?${query}` : base }
}

/** 사내 화면끼리 이동 — 프로그램·/desk 면 메뉴를 바꾸고(DeskRoot 가 받는다), 그 밖에는 fallback(path) 그대로 */
export function goOffice(path: string, fallback: (path: string) => void): void {
  const to = isDesk() ? deskPathOf(path) : null
  if (!to) { fallback(path); return }
  window.dispatchEvent(new CustomEvent(DESK_GO_EVENT, { detail: to }))
}

/** 제자리에서 주소만 바꿀 때(router.replace) 쓸 주소 — 보통 웹은 받은 그대로 */
export function officePath(path: string): string {
  return isDesk() ? deskPathOf(path)?.href ?? path : path
}

/**
 * 파일 받기(프로그램·/desk 만 · 보통 웹이면 false 를 돌려주고 부른 쪽이 예전 방식으로) — 보이지 않는 틀로 받는다.
 * 파일 주소는 다른 호스트(API 직접 주소)라 a[download] 가 안 먹고, 화면째 옮겨 가면 프로그램이 바깥 링크로 알고 기본 브라우저에 넘긴다.
 */
export function deskDownload(url: string): boolean {
  if (!isDesk()) return false
  const f = document.createElement('iframe')
  f.style.display = 'none'
  f.src = url
  document.body.appendChild(f)
  window.setTimeout(() => f.remove(), 120_000)
  return true
}

// 프로그램이 알려 준 '앞에 있음'을 기억해 둔다(부르는 쪽이 늦게 떠도 맞는 값)
if (typeof window !== 'undefined' && isDesk()) {
  window.addEventListener(DESK_EVENT, (e) => {
    const d = (e as CustomEvent<{ type?: string; value?: unknown }>).detail
    if (d?.type === 'active') (window as DeskWindow).__ftDeskActive = d.value === true
  })
}
