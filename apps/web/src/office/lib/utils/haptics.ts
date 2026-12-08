// 네이티브 앱(iOS WKWebView / Android WebView) 햅틱·진동 브릿지.
// iOS Safari/WKWebView 는 navigator.vibrate 를 지원하지 않으므로
// 네이티브 메시지 핸들러(haptic)로 UIImpactFeedbackGenerator 호출을 위임하고,
// Android/기타 환경은 표준 Web Vibration API(navigator.vibrate)로 폴백한다.
//
// 네이티브 측 연동(참고):
//  - iOS:   webkit.messageHandlers.haptic 에 'light'|'medium'|'heavy'|'soft'|'rigid'|'selection' 문자열 전달
//  - Android: window.Android.haptic(style) 메서드가 있으면 우선 사용

export type HapticStyle = 'light' | 'medium' | 'heavy' | 'soft' | 'rigid' | 'selection'

type HapticIosBridge = { postMessage: (msg: string) => void }
type WebkitWithHaptic = {
  messageHandlers?: { haptic?: HapticIosBridge; vibrate?: { postMessage: (pattern: number[]) => void } } & Record<string, unknown>
}
type AndroidWithHaptic = { haptic?: (style: string) => void; vibrate?: (pattern: string) => void } & Record<string, unknown>

// Web Vibration 폴백용 지속시간(ms) — 네이티브 햅틱이 없을 때만 사용
const WEB_VIBRATE_MS: Record<HapticStyle, number> = {
  selection: 6,
  light: 8,
  soft: 8,
  medium: 12,
  rigid: 14,
  heavy: 18,
}
let legacyVibrationTimers: ReturnType<typeof setTimeout>[] = []

export function vibrationPattern(value: number | readonly number[]): number[] | null {
  const values = typeof value === 'number' ? [value] : value
  if (values.length > 16 || values.some((ms) => !Number.isFinite(ms) || ms < 0)) return null
  const pattern = values.map((ms) => Math.min(1000, Math.floor(ms)))
  return pattern.reduce((sum, ms) => sum + ms, 0) <= 5000 ? pattern : null
}

/** Native patterns use the same on/off timings as navigator.vibrate, with no repeat. */
export function triggerVibration(value: number | readonly number[]): void {
  if (typeof window === 'undefined' || document.visibilityState === 'hidden') return
  const pattern = vibrationPattern(value)
  if (!pattern) return
  legacyVibrationTimers.forEach(clearTimeout)
  legacyVibrationTimers = []
  const w = window as unknown as { webkit?: WebkitWithHaptic; Android?: AndroidWithHaptic }
  try {
    if (w.webkit?.messageHandlers?.vibrate?.postMessage) {
      w.webkit.messageHandlers.vibrate.postMessage(pattern)
      return
    }
  } catch {}
  try {
    if (typeof w.Android?.vibrate === 'function') {
      w.Android.vibrate(JSON.stringify(pattern))
      return
    }
  } catch {}
  try {
    if (navigator.vibrate?.(pattern)) return
  } catch {}
  // Preserve alarm rhythms on older builds that only expose single impacts.
  let delay = 0
  pattern.forEach((ms, index) => {
    if (index % 2 === 0 && ms > 0) {
      if (delay === 0) triggerHaptic('heavy')
      else legacyVibrationTimers.push(setTimeout(() => triggerHaptic('heavy'), delay))
    }
    delay += ms
  })
}

/** 지금까지 낸 진동 수 — 화면 전체 누름 진동(TapHaptics)이 같은 누름에 화면이 제 진동을 냈는지 본다 */
let hapticSeq = 0
export function hapticCount(): number {
  return hapticSeq
}

/** iOS 앱 진동 다리가 있나(UIImpactFeedbackGenerator) */
export function hasIosHapticBridge(): boolean {
  if (typeof window === 'undefined') return false
  try {
    return !!(window as unknown as { webkit?: WebkitWithHaptic }).webkit?.messageHandlers?.haptic?.postMessage
  } catch { return false }
}

export function triggerHaptic(style: HapticStyle = 'light') {
  if (typeof window === 'undefined' || document.visibilityState === 'hidden') return
  hapticSeq += 1

  const w = window as unknown as {
    webkit?: WebkitWithHaptic
    Android?: AndroidWithHaptic
  }

  // 1) iOS WKWebView 네이티브 브릿지 (UIImpactFeedbackGenerator)
  try {
    if (w.webkit?.messageHandlers?.haptic?.postMessage) {
      w.webkit.messageHandlers.haptic.postMessage(style)
      return
    }
  } catch {}

  // 2) Android 네이티브 브릿지 (제공되는 경우 우선)
  try {
    if (typeof w.Android?.haptic === 'function') {
      w.Android.haptic(style)
      return
    }
  } catch {}

  // 3) 표준 Web Vibration API 폴백 (Android Chrome/WebView 지원, iOS 미지원)
  try {
    navigator.vibrate?.(WEB_VIBRATE_MS[style] ?? 10)
  } catch {}
}
