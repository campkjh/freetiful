/**
 * 프리티풀 어드민(PC 프로그램) ↔ 웹 다리 — **약속은 이 파일 하나**. 프로그램 쪽 짝:
 *   Windows = apps/desktop/windows/Bridge.cs (여기를 바꾸면 같이 고친다) · Mac 은 2.0.0 부터 웹을 안 쓴다(1.0.0 을 아직 쓰는 사람이 있어 맥 쪽 약속도 남겨 둔다)
 *
 * ■ 언제 켜지나
 *   프로그램이 **freetiful.com 최상위 문서에만** 문서가 열리기 전에 window.__ftDesk = { os:'mac'|'windows', version, post } 를 심는다.
 *   없으면(보통 브라우저) post() 는 아무 일도 안 한다. 오른쪽 방 칸(iframe)은 부모(/desk)의 것을 빌려 쓴다.
 *   프로그램은 받은 말을 그대로 믿지 않는다: 보낸 곳(freetiful.com 최상위 문서)·종류·방 번호(uuid)·글자 길이를 다시 검사한다.
 *   로그인 정보(비밀번호·토큰)는 어느 쪽으로도 오가지 않는다.
 *
 * ■ 웹 → 프로그램 (post)
 *   ready     { page, signedIn }                         화면이 떴다 — 프로그램은 지금 상태(active·pinned)를 다시 보내 준다
 *   perms     { talk, calendar, workspace, admin, name }  왼쪽 메뉴에 보일 것 · 로그인한 사람 이름
 *   unread    { count }                                  안 읽은 수(알림 끈 방은 빼고, 나를 부른 글은 넣는다) → 뱃지
 *   message   { roomId, room, sender, body, count, mention }   남이 쓴 새 글 → 알림(보고 있는 방이면 프로그램이 안 띄운다)
 *   read      { roomId }                                 그 방을 읽었다 → 떠 있던 알림을 거둔다
 *   openRoom  { id, name, mode:'pane'|'window' }          방 열기 — window = 새 창(목록에서 두 번 누름)
 *   title     { id, title, sub }                         지금 보는 방(없으면 id:null) — 창 제목 · 알림 안 띄울 방
 *   section   { section:'talk'|'calendar'|'workspace'|'admin', query }   다른 메뉴로(query = 그 화면이 읽을 주소 쿼리)
 *   find      {}                                         찾기(⌘/Ctrl+K)를 방 창에서 눌렀다 → 목록 창을 앞으로
 *   pin       {}                                         늘 위에 두기 켜고 끄기(방 창)
 *   close     {}                                         이 방 창 닫기(Esc)
 *   external  { url }                                    바깥 주소를 기본 브라우저로(http·https 만)
 *
 * ■ 프로그램 → 웹 (window 의 'ftdesk' 신호 — onCmd)
 *   tick      {}                    5초마다 — 창을 닫아 숨어 있어도 방 목록을 읽어 알림을 보내게(숨은 창은 브라우저가 타이머를 늦춘다)
 *   active    { value }             창이 앞에 있나 — 읽음 처리·알림 판단
 *   room      { id, message? }      이 방을 보여 줘(알림을 눌렀을 때 · 목록에서 고름)
 *   filter    { q }                 목록 거르기(Mac 툴바 찾기 칸)
 *   pinned    { value }             늘 위에 두기 상태
 *   cmd       { name:'find'|'new'|'search'|'drawer'|'compose'|'close'|'up'|'down'|'logout' }   메뉴·단축키·툴바
 */
import { DESK_EVENT, deskHost, deskTop } from '@/lib/desk/env'

export type DeskSection = 'talk' | 'calendar' | 'workspace' | 'admin'

export type DeskMessage =
  | { type: 'ready'; page: DeskSection | 'room' | 'login'; signedIn: boolean }
  | { type: 'perms'; talk: boolean; calendar: boolean; workspace: boolean; admin: boolean; name: string }
  | { type: 'unread'; count: number }
  | { type: 'message'; roomId: string; room: string; sender: string; body: string; count: number; mention: boolean }
  | { type: 'read'; roomId: string }
  | { type: 'openRoom'; id: string; name: string; mode: 'pane' | 'window' }
  | { type: 'title'; id: string | null; title: string; sub: string }
  | { type: 'section'; section: DeskSection; query: string }
  | { type: 'find' } | { type: 'pin' } | { type: 'close' }
  | { type: 'external'; url: string }

export type DeskCmdName = 'find' | 'new' | 'search' | 'drawer' | 'compose' | 'close' | 'up' | 'down' | 'logout'
export type DeskCommand =
  | { type: 'tick' }
  | { type: 'active'; value: boolean }
  | { type: 'room'; id: string; message?: string | null }
  | { type: 'filter'; q: string }
  | { type: 'pinned'; value: boolean }
  | { type: 'cmd'; name: DeskCmdName }

export const ROOM_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

/** 프로그램 안인가(보통 브라우저에서 /desk 를 연 것이면 거짓) */
export const inProgram = (): boolean => !!deskHost()

/** 프로그램에 보낸다 — 없으면 아무 일도 안 한다 */
export function post(m: DeskMessage): void {
  if (typeof window === 'undefined') return
  const host = deskHost()
  if (!host) return
  try {
    if (host.post) { host.post(m); return }
    // post 를 안 심은 프로그램(옛 판) — 통로로 바로
    const top = deskTop() as unknown as {
      webkit?: { messageHandlers?: { desk?: { postMessage: (v: unknown) => void } } }
      chrome?: { webview?: { postMessage: (v: unknown) => void } }
    }
    if (host.os === 'mac') top.webkit?.messageHandlers?.desk?.postMessage(m)
    else top.chrome?.webview?.postMessage(m)
  } catch { /* 프로그램이 닫히는 중 */ }
}

const TYPES: ReadonlySet<string> = new Set(['tick', 'active', 'room', 'filter', 'pinned', 'cmd'])

/** 프로그램이 보낸 말 듣기 — 돌려주는 함수 = 그만 듣기 */
export function onCmd(fn: (c: DeskCommand) => void): () => void {
  if (typeof window === 'undefined') return () => {}
  const h = (e: Event) => {
    const d = (e as CustomEvent<DeskCommand>).detail
    if (d && typeof d === 'object' && TYPES.has(d.type)) fn(d)
  }
  window.addEventListener(DESK_EVENT, h)
  return () => window.removeEventListener(DESK_EVENT, h)
}

/** 다른 창(iframe 포함)에 같은 신호를 보낸다 — 브라우저에서 프로그램 대신 쓰거나, 부모가 방 칸으로 넘길 때 */
export function sendCmd(target: Window, c: DeskCommand): void {
  try {
    const W = target as Window & typeof globalThis
    target.dispatchEvent(new W.CustomEvent(DESK_EVENT, { detail: c }))
  } catch { /* 아직 안 떴거나 닫히는 중 */ }
}

/* ── 방 칸(iframe) → 부모 /desk 화면 ──────────────────────────────
 * 넓은 화면(윈도 프로그램·브라우저)은 오른쪽 방이 iframe 이다. 방이 하는 말 중 '화면을 바꾸는 것'(닫기·새 창·제목)은 부모가 먼저 받는다. */
export type PaneMessage = DeskMessage
export function tellHost(m: PaneMessage): void {
  const top = deskTop()
  if (top !== window && typeof top.__ftDeskHost === 'function') { top.__ftDeskHost(m); return }
  post(m)
}
