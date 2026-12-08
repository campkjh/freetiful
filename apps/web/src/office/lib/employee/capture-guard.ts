/**
 * 직원앱 화면 보안 두 가지 — 순수 함수 + 화면 표지 카운터(시험 = ./capture-guard.test.ts).
 * 2026-11-27: 채팅 경로와 열린 채팅 화면은 두 보호 기능 모두 제외. 다른 페이지 보호는 유지.
 *
 * ① 캡처 토스트(261121 사장 "한눈보기,채팅,홈,근무기록 캡쳐했을 때 … 내가 첨부한 영상의 토스트 … 도깨비 강기석전무님이 캡쳐 이런식으로")
 *    웹은 스크린샷을 알 수 없다 → 앱이 알려 준다: iOS UIApplication.userDidTakeScreenshotNotification ·
 *    Android 14+ Activity.ScreenCaptureCallback → 웹뷰에 `window.dispatchEvent(new Event('oneline:screenshot'))`.
 *    옛 앱(신호 없음)에선 아무 일도 없다.
 *
 * ② 카메라 감지 블러(261121 사장 "한눈보기,채팅부분에 … 다른 카메라로 해당부분을 찍는 것 같으면 블러로 '카메라가 감지되었습니다
 *    보안처리로 인해 사진촬영이 금지됩니다' … 카메라가 안보이면 블러가 사라지게 … 딱 보이면 바로 반응 … 진동 징징징")
 *    전면 카메라 영상을 폰 안에서만(MediaPipe 물체 인식 'cell phone') 본다 — 영상은 저장·전송하지 않는다.
 *    켜짐·꺼짐 판정 = stepGuard(아래). 앱 카메라 권한은 QR 스캔 때 쓰던 다리 그대로(iOS requestMediaCapturePermissionFor · Android onPermissionRequest).
 */

/** 앱 → 웹 스크린샷 신호(window 이벤트) */
export const SCREENSHOT_EVENT = 'oneline:screenshot'

/** Home protection remains enabled; chat surfaces are exempt (2026-11-27). */
export const CAPTURE_PATHS: readonly string[] = ['/employee/rooms', '/employee/daily']

export function isChatPath(pathname: string | null | undefined): boolean {
  const path = pathname?.replace(/\/+$/, '')
  // Settlement under chat-mode is not a chat surface.
  return path === '/employee/chat-mode' || ['/employee/messages', '/employee/office-chat'].some((p) => path === p || path?.startsWith(p + '/'))
}

export function isChatProtectionExempt(pathname: string | null | undefined): boolean {
  return isChatPath(pathname) || screenMarkCount('chat') > 0
}

export function isCapturePath(pathname: string | null | undefined): boolean {
  if (!pathname) return false
  const p = pathname.replace(/\/+$/, '') || '/'
  return CAPTURE_PATHS.includes(p)
}

/** '가게 닉네임' — 한눈보기 워터마크와 같은 모양(닉네임 띄어쓰기 없앰) */
export function captureWho(company: string | null | undefined, nickname: string | null | undefined): string {
  const c = (company || '').trim()
  const n = (nickname || '').replace(/\s+/g, '')
  return [c, n].filter(Boolean).join(' ')
}

/** 토스트 글 — '도깨비 강기석전무님이 캡쳐함' · 이름이 없으면 '화면 캡쳐가 감지됨' */
export function captureToastText(company: string | null | undefined, nickname: string | null | undefined): string {
  const who = captureWho(company, nickname)
  return who ? `${who}님이 캡쳐함` : '화면 캡쳐가 감지됨'
}

/* ───────── 카메라 감지 ───────── */

/** COCO 라벨 — EfficientDet-Lite0 가 폰(앞·뒤)을 부르는 이름 */
export const PHONE_LABELS: readonly string[] = ['cell phone']
/**
 * 261121 사장 "지금 눈으로 봐도 카메라 블러가 되는데" — 얼굴만 봐도 켜졌다 → 기준을 올리고 작은 상자는 버린다.
 *  · 폰으로 화면을 찍으려면 폰이 화면 앞 30~60cm 안에 있다 → 전면 카메라 화각에서 상자가 화면의 2% 이상(60cm ≈ 2% · 40cm ≈ 4.5%)
 *  · 얼굴·손·안경·뒤 배경의 네모난 것은 대개 낮은 점수·작은 상자로 잡힌다
 */
/** 한 장만으로 바로 켜는 점수 */
export const GUARD_ON_SCORE = 0.55
/** 두 장 이어서 보이면 켜는 점수 */
export const GUARD_ON_STREAK_SCORE = 0.42
/** 켜진 뒤 '아직 보인다'로 치는 점수 */
export const GUARD_KEEP_SCORE = 0.3
/** 마지막으로 보인 뒤 이만큼 안 보이면 끈다(ms) — 한두 장 놓쳐도 깜빡이지 않게 */
export const GUARD_OFF_AFTER_MS = 650
/** 폰 상자가 화면에서 차지해야 하는 최소 넓이 비율 */
export const GUARD_MIN_AREA = 0.02

type Det = {
  categories?: ReadonlyArray<{ categoryName?: string; displayName?: string; score?: number }>
  boundingBox?: { width?: number; height?: number } | null
}

/**
 * 한 장의 '폰' 최고 점수(0~1) — 이름이 'cell phone' 인 것만(엔진 거름 설정을 믿지 않는다).
 * frame(프레임 크기)을 주면 상자 넓이가 GUARD_MIN_AREA 보다 작은 것은 버린다.
 */
export function phoneScore(detections: ReadonlyArray<Det> | null | undefined, frame?: { width: number; height: number } | null): number {
  let best = 0
  const area = frame && frame.width > 0 && frame.height > 0 ? frame.width * frame.height : 0
  for (const d of detections ?? []) {
    if (area) {
      const w = d.boundingBox?.width ?? 0, h = d.boundingBox?.height ?? 0
      if (!(w > 0 && h > 0) || (w * h) / area < GUARD_MIN_AREA) continue
    }
    for (const c of d.categories ?? []) {
      const name = (c.categoryName || c.displayName || '').toLowerCase()
      const s = typeof c.score === 'number' && Number.isFinite(c.score) ? c.score : 0
      if (PHONE_LABELS.includes(name) && s > best) best = s
    }
  }
  return best
}

export type GuardState = { on: boolean; streak: number; lastSeen: number }
export const GUARD_IDLE: GuardState = { on: false, streak: 0, lastSeen: -Infinity }

/**
 * 한 장 볼 때마다 부른다. 켜기 = 높은 점수 한 장, 또는 중간 점수 두 장 연속(바로 반응).
 * 끄기 = 낮은 점수조차 GUARD_OFF_AFTER_MS 동안 없을 때(깜빡임 막기).
 */
export function stepGuard(prev: GuardState, score: number, now: number): GuardState {
  const s = Number.isFinite(score) ? score : 0
  if (prev.on) {
    if (s >= GUARD_KEEP_SCORE) return { on: true, streak: prev.streak + 1, lastSeen: now }
    if (now - prev.lastSeen > GUARD_OFF_AFTER_MS) return { on: false, streak: 0, lastSeen: prev.lastSeen }
    return { ...prev, streak: 0 }
  }
  if (s >= GUARD_ON_SCORE) return { on: true, streak: prev.streak + 1, lastSeen: now }
  if (s >= GUARD_ON_STREAK_SCORE) {
    const streak = prev.streak + 1
    return streak >= 2 ? { on: true, streak, lastSeen: now } : { on: false, streak, lastSeen: now }
  }
  return { on: false, streak: 0, lastSeen: prev.lastSeen }
}

/** '징징징' — 켜질 때마다 한 번 */
export const GUARD_BUZZ: readonly number[] = [150, 80, 150, 80, 150]

/* ───────── 화면 표지(몇 화면이 켜 달라고 했나) ───────── */

/** capture = 캡처 토스트 · camera = 카메라 감지 · glance = 한눈보기 · chat = 두 보호 기능을 잠시 끄는 채팅 화면 */
export type ScreenMark = 'capture' | 'camera' | 'glance' | 'chat'

const counts: Record<ScreenMark, number> = { capture: 0, camera: 0, glance: 0, chat: 0 }
const listeners = new Set<() => void>()

/** 화면이 붙어 있는 동안 켠다 — 돌려받은 함수로 끈다(여러 화면이 겹쳐도 수를 센다) */
export function markScreen(kind: ScreenMark): () => void {
  counts[kind] += 1
  listeners.forEach((l) => l())
  let done = false
  return () => {
    if (done) return
    done = true
    counts[kind] = Math.max(0, counts[kind] - 1)
    listeners.forEach((l) => l())
  }
}

export const screenMarkCount = (kind: ScreenMark) => counts[kind]

export function subscribeScreenMarks(l: () => void): () => void {
  listeners.add(l)
  return () => { listeners.delete(l) }
}
