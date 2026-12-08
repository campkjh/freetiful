/**
 * 사내 채팅 사진·GIF 화면 계산(순수 함수 · 브라우저/노드 둘 다) — 말풍선 상자 · 첫 서명 주소 고정 · GIF 대체 주소 · GIPHY 격자 열.
 * 시험: media.test.ts
 *
 *  · imageBox — 예전 CSS(max-width min(230px, 60vw) · max-height 300 · min-width 120)를 '바뀌는 요소' 규칙 그대로 수로:
 *    비율을 지키며 줄이고, 아주 가는 그림만 폭 120 에 맞춰 위아래를 자른다(사장 폰 캡처가 위아래 40% 잘리던 것 — c3594462 회귀, 261116).
 *  · stableSrc — 경로별 첫 서명 주소를 아직 2분 넘게 유효하면 다시 쓴다(새 서명마다 다시 받아 '뚝' 나타나던 것).
 *    유효 기한 = 주소 token(JWT)의 exp(없으면 처음 본 때 + 55분). 이미 기억한 주소의 기한은 늘리지 않는다 — 낡은 주소를 붙잡고
 *    새 주소를 무시하면 만료된 주소가 그려졌다(리뷰). 새 서명 주소가 오면 더 오래 가는 쪽으로 바꾼다.
 *  · gifSources — GIF 를 그릴 주소 차례: 가벼운 200w.webp → 200w.gif → 원래 주소(보통 2MB 대 원본은 맨 끝).
 *  · gifViewerWidth — 크게 보기 GIF 상자 폭: 화면에 맞추되 긴 변 480(원본 크기 안팎)까지만.
 *  · gifColumnCount / masonry — GIPHY 판 열 수 = 판 폭/170 (2~6) · 가장 낮은 열부터 채우는 벽돌 쌓기.
 */
import { giphySibling } from './contract'

// ── 말풍선 사진 상자 ─────────────────────────────────────────────────────────

export const IMAGE_MAX_W = 230
export const IMAGE_MAX_H = 300
export const IMAGE_MIN_W = 120

/** 말풍선 사진 상자(px) — vw = 화면 폭(60vw 상한). 비율 유지 · 가는 그림만 폭 120 으로 넓혀 위아래를 자름(cover) */
export function imageBox(w: number, h: number, vw: number): { w: number; h: number } {
  const maxW = Math.min(IMAGE_MAX_W, vw * 0.6)
  const maxH = IMAGE_MAX_H
  const minW = Math.min(IMAGE_MIN_W, maxW)
  if (!(w > 0) || !(h > 0)) return { w: Math.round(Math.min(200, maxW)), h: 150 }
  const s = Math.min(1, maxW / w, maxH / h)
  let W = w * s
  let H = h * s
  if (W < minW) {
    W = minW
    H = Math.min(maxH, (minW * h) / w)
  }
  return { w: Math.round(W), h: Math.max(1, Math.round(H)) }
}

// ── 첫 서명 주소 고정 ────────────────────────────────────────────────────────

/** 서명 주소 기한을 모를 때(token 없음) — 처음 본 때부터 이만큼 */
export const SIGN_TTL_MS = 55 * 60_000
/** 이만큼도 안 남았으면 낡은 주소로 본다 */
export const SIGN_MARGIN_MS = 120_000
const SIGN_CAP = 3000

/** 주소의 token=<JWT> 에서 exp(ms) — 없거나 못 읽으면 null */
export function jwtExpMs(url: string): number | null {
  try {
    const q = url.indexOf('?')
    if (q < 0) return null
    const token = new URLSearchParams(url.slice(q + 1)).get('token')
    if (!token) return null
    const part = token.split('.')[1]
    if (!part) return null
    const b64 = part.replace(/-/g, '+').replace(/_/g, '/')
    const json = typeof atob === 'function' ? atob(b64 + '='.repeat((4 - (b64.length % 4)) % 4)) : ''
    const exp = (JSON.parse(json) as { exp?: unknown }).exp
    return typeof exp === 'number' && Number.isFinite(exp) && exp > 0 ? exp * 1000 : null
  } catch {
    return null
  }
}

const SIGNED = new Map<string, { url: string; until: number }>()

/** 시험용 */
export function resetStableSrc(): void {
  SIGNED.clear()
}

/**
 * 경로 → 그릴 주소. 기억한 주소가 아직 2분 넘게 유효하면 그것(브라우저 캐시가 맞는다).
 * 낡았으면: 같은 주소면 기한을 늘리지 않고 그대로 · 다른(새) 주소면 기한이 더 긴 쪽을 기억하고 그린다.
 */
export function stableSrc(path: string, url: string, now: number = Date.now()): string {
  if (!path || !url) return url
  const hit = SIGNED.get(path)
  if (hit && hit.until > now + SIGN_MARGIN_MS) return hit.url
  if (hit && hit.url === url) return url
  const until = jwtExpMs(url) ?? now + SIGN_TTL_MS
  if (hit && hit.until >= until) return hit.url
  SIGNED.delete(path)
  SIGNED.set(path, { url, until })
  while (SIGNED.size > SIGN_CAP) SIGNED.delete(SIGNED.keys().next().value as string)
  return url
}

// ── GIF ──────────────────────────────────────────────────────────────────────

/** GIF 를 그릴 주소 차례(겹침 없음) — 200w.webp → 200w.gif → 원래 주소 */
export function gifSources(url: string | null | undefined): string[] {
  if (!url) return []
  const out: string[] = []
  for (const u of [giphySibling(url, '200w.webp'), giphySibling(url, '200w.gif'), url]) if (u && !out.includes(u)) out.push(u)
  return out
}

/** 크게 보기 — 처음 = 말풍선이 받아 둔 200w.webp(바로 뜸) · 미리 받아 바꿀 큰 것 = giphy.webp → 원래 주소 */
export function gifViewerSources(url: string | null | undefined): { first: string; upgrades: string[] } {
  if (!url) return { first: '', upgrades: [] }
  const first = giphySibling(url, '200w.webp') ?? url
  const upgrades: string[] = []
  for (const u of [giphySibling(url, 'giphy.webp'), url]) if (u && u !== first && !upgrades.includes(u)) upgrades.push(u)
  return { first, upgrades }
}

/** 크게 보기 GIF 긴 변 상한(px) — GIPHY 원본은 보통 긴 변 480 안팎 */
export const GIF_VIEW_MAX = 480

/**
 * 크게 보기 GIF 폭(CSS) — 작은 200w 로 시작해 큰 것으로 바꿔 끼우므로 그림 크기와 상관없이 같은 상자(비율 = 저장한 w×h)에 그린다(바꿀 때 안 들썩임).
 * 상자 = 화면(100cqw × 100cqh)에 맞추되 긴 변은 max(480, 저장한 긴 변)까지 — 화면 가득 늘리면 PC 에서 200w 가 6배 · 원본도 2.6배로 뭉개졌다(리뷰).
 * 저장한 w×h 는 GIPHY 격자(fixed_width = 폭 200) 크기라 원본보다 작다 → 480 까지는 키운다. 크기가 이상하면 null(그림 제 크기 · max 100%).
 */
export function gifViewerWidth(w: number | null | undefined, h: number | null | undefined): string | null {
  if (!(typeof w === 'number' && w > 0 && typeof h === 'number' && h > 0)) return null
  const long = Math.max(GIF_VIEW_MAX, w, h)
  const capW = Math.max(1, Math.round((long * w) / Math.max(w, h)))
  return `min(100cqw, calc(100cqh * ${w} / ${h}), ${capW}px)`
}

/** GIPHY 판 열 수 — 칸 하나 170px 안팎(2~6열) */
export function gifColumnCount(width: number): number {
  if (!(width > 0)) return 2
  return Math.max(2, Math.min(6, Math.floor(width / 170)))
}

/** 벽돌 쌓기 — 차례대로 가장 낮은 열에(같으면 왼쪽). ratio = 세로/가로 · gap = 칸 사이(가로 1 기준 비율) */
export function masonry<T>(items: readonly T[], n: number, ratio: (x: T) => number, gap = 0.04): T[][] {
  const cols = Math.max(1, Math.floor(n))
  const out: T[][] = Array.from({ length: cols }, () => [])
  const hs = new Array<number>(cols).fill(0)
  for (const it of items) {
    let k = 0
    for (let i = 1; i < cols; i++) if (hs[i] < hs[k]) k = i
    out[k].push(it)
    hs[k] += ratio(it) + gap
  }
  return out
}
