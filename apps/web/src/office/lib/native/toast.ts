/**
 * iOS 네이티브 유리 토스트 다리(261202 사장 "원라인 ios 에서 모든 토스트 알럿은 리퀴드 글래스 네이티브 토스트로 · 모든 코드 전부 다 ·
 * 세이프티에어리어 아래에서 보이게").
 *
 * 계약(iOS OnelineApp/WebView/NativeToast.swift 머리와 같아야 한다)
 *   웹 → 앱  webkit.messageHandlers.onelineToast.postMessage({ text, kind?, description?, duration?, id?, action? })
 *            kind = success | error | info | warning | default · duration ms · id 같으면 떠 있는 것을 바꿔 쓴다 · action = 단추 글(누르면 아래 이벤트)
 *            { dismiss: true, id? } = 닫기
 *   앱 → 웹  window 'oneline:toast-action' { detail: { id } } — 단추를 누르면
 *   자리 = 안전영역(상태 막대·다이내믹 아일랜드) 바로 아래 가운데 · iOS 26 유리 알약(그 전 = 얇은 흐림).
 * 다리가 있으면(앱 46+) 웹은 자기 토스트를 그리지 않는다 — sonner(NativeSonnerBridge) · 유앤미 ymToast · NOX · 주류 · 통합관리자 · 화면별 토스트 모두 여기로.
 * 다리가 없으면(옛 앱·안드·웹) false 를 돌려주고 부른 쪽이 웹 토스트를 그린다.
 */

export type NativeToastKind = 'success' | 'error' | 'info' | 'warning' | 'default'
export type NativeToastOptions = {
  kind?: NativeToastKind
  description?: string
  /** 보이는 시간(ms) — 없으면 앱 기본(2초, 오류 3초) */
  duration?: number
  /** 같은 id 로 다시 보내면 떠 있는 토스트 글을 바꾼다 */
  id?: string | number
  action?: { label: string; onClick: () => void }
}

type Bridge = { postMessage: (m: unknown) => void }
export const NATIVE_TOAST_ACTION_EVENT = 'oneline:toast-action'
const MAX_TEXT = 200

function bridge(): Bridge | null {
  if (typeof window === 'undefined') return null
  try {
    const h = (window as unknown as { webkit?: { messageHandlers?: Record<string, Bridge | undefined> } }).webkit?.messageHandlers?.onelineToast
    return h && typeof h.postMessage === 'function' ? h : null
  } catch { return null }
}

/** 앱이 유리 토스트를 그릴 수 있나(iOS 앱 46+) */
export function hasNativeToast(): boolean {
  return bridge() !== null
}

/** 글 한 줄로 — 줄바꿈·연속 공백 정리, 너무 길면 자름 */
export function toastPlainText(v: unknown): string {
  const s = String(v ?? '').replace(/\s+/gu, ' ').trim()
  return Array.from(s).slice(0, MAX_TEXT).join('')
}

const actions = new Map<string, () => void>()
let seq = 0
let listening = false

function listen() {
  if (listening || typeof window === 'undefined') return
  listening = true
  window.addEventListener(NATIVE_TOAST_ACTION_EVENT, (e) => {
    const id = String((e as CustomEvent<{ id?: unknown }>).detail?.id ?? '')
    const fn = actions.get(id)
    actions.delete(id)
    try { fn?.() } catch (err) { console.error('native toast action', err) }
  })
}

/**
 * 앱 유리 토스트로 띄운다. 띄웠으면 true(부른 쪽은 웹 토스트를 안 그린다) · 다리가 없거나 실패면 false.
 * 빈 글은 아무것도 안 띄우고 true(웹도 안 그리게).
 */
export function nativeToast(text: unknown, opts: NativeToastOptions = {}): boolean {
  const h = bridge()
  if (!h) return false
  const body = toastPlainText(text)
  const description = opts.description ? toastPlainText(opts.description) : ''
  if (!body && !description) return true
  const id = opts.id != null && String(opts.id) !== '' ? String(opts.id) : `t${Date.now().toString(36)}${++seq}`
  const label = opts.action ? toastPlainText(opts.action.label).slice(0, 12) : ''
  if (opts.action && label) {
    listen()
    actions.set(id, opts.action.onClick)
    if (actions.size > 40) actions.delete(actions.keys().next().value as string)
  }
  const duration = Number.isFinite(opts.duration) && (opts.duration as number) > 0 ? Math.round(opts.duration as number) : undefined
  try {
    h.postMessage({
      text: body || description,
      kind: opts.kind ?? 'default',
      ...(body && description ? { description } : {}),
      ...(duration ? { duration } : {}),
      id,
      ...(label ? { action: label } : {}),
    })
    return true
  } catch {
    actions.delete(id)
    return false
  }
}

/** 떠 있는 앱 토스트 닫기(id 없으면 지금 것) */
export function dismissNativeToast(id?: string | number): boolean {
  const h = bridge()
  if (!h) return false
  try { h.postMessage({ dismiss: true, ...(id != null ? { id: String(id) } : {}) }); return true } catch { return false }
}
