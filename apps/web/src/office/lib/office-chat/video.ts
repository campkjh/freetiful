/**
 * 사내 채팅 **동영상**(261116 사장: "지금 영상 같은 경우는 파일처럼 나오는데 영상이 나오게끔 해줘") — 서버·화면이 같이 쓰는 순수 TS.
 *
 * 저장 꼴은 바꾸지 않는다: 동영상도 첨부 kind 'file' 그대로(옛 글·옛 화면·서버 판정 그대로). 화면이 아래 판정으로 '동영상 말풍선'을 그린다.
 *   판정 = kind 'file' 이고 (mime 이 video/* 이거나, mime 을 모를 때(빈 값·octet-stream)만 이름 끝이 .mp4 .mov .m4v .webm .3gp) — 옛 글(크기·길이 칸 없음)에도 그대로 맞는다.
 *   audio/webm(브라우저 녹음)·audio/3gpp(안드로이드 음성 메모)·audio/mp4 처럼 구체적인 다른 타입이면 이름 끝이 같아도 동영상이 아니다(리뷰 4).
 * 올릴 때 화면이 잰 크기(w·h — 사진과 같은 1~20000 정수, 서버 dimsOf)와 길이(dur 초 — 0 초과 24시간 이하, 서버 videoDurOf)를 같이 보낸다.
 *   말풍선이 받기 전부터 제 비율 상자에 자리를 잡는다(사진과 같은 상자 규칙 · 모르면 16:9 그대로 — 받은 뒤에도 상자가 안 바뀐다 = 목록이 안 밀린다).
 * readVideoMeta 만 브라우저 전용(document 가 없으면 null) — 서버가 이 파일을 불러도 부르지만 않으면 안전하다.
 */

/** 동영상 이름 끝(대소문자 무시) — 서랍 SQL(videoSql)과 같은 목록 */
export const OFFICE_VIDEO_EXTS = ['mp4', 'mov', 'm4v', 'webm', '3gp'] as const
export const OFFICE_VIDEO_EXT_RX = new RegExp(`\\.(${OFFICE_VIDEO_EXTS.join('|')})$`, 'i')
/** 길이 상한(초) — 24시간 */
export const OFFICE_VIDEO_DUR_MAX = 86_400
/** 올리기 전 크기·길이 읽기 상한 — 느린 디코더가 보내기를 막지 않게(올리기와 같이 돈다) */
export const OFFICE_VIDEO_META_TIMEOUT_MS = 4_000

type VideoLike = { kind?: string; mime?: string; name?: string } | null | undefined

/** '모르는' mime — 이때만 이름 끝으로 판정한다(올리기가 file.type 이 빈 파일을 octet-stream 으로 보낸다). videoSql 과 같은 목록 */
export const OFFICE_VIDEO_GENERIC_MIMES = ['', 'application/octet-stream', 'binary/octet-stream'] as const

/** 동영상 첨부인가 — 사진·GIF 는 아니다(kind 'file' 만). mime video/* · 또는 mime 을 모를 때만 이름 끝(audio/webm .webm 같은 건 아님) */
export function isVideoAttachment(a: VideoLike): boolean {
  if (!a || a.kind !== 'file') return false
  const mime = String(a.mime ?? '')
  if (/^video\//i.test(mime)) return true
  const bare = mime.split(';')[0].trim().toLowerCase()
  return (OFFICE_VIDEO_GENERIC_MIMES as readonly string[]).includes(bare) && OFFICE_VIDEO_EXT_RX.test(String(a.name ?? ''))
}

/** 고른 파일이 동영상인가(올리기 전 — 아직 kind 가 없다) */
export function isVideoFile(f: { type?: string; name?: string }): boolean {
  return isVideoAttachment({ kind: 'file', mime: f.type, name: f.name })
}

/**
 * 같은 판정의 SQL — jsonb 칸(기본 attachment). 서랍 '사진/동영상' 칸에 넣고 '파일' 칸에서 뺄 때.
 * 늘 참/거짓(coalesce — null 이 끼어 not(...) 이 null 이 되지 않게). 이름 정규식은 OFFICE_VIDEO_EXTS 와 같다.
 */
export function videoSql(col = 'attachment'): string {
  const generic = OFFICE_VIDEO_GENERIC_MIMES.map((m) => `'${m}'`).join(', ')
  return `(coalesce(${col} ->> 'kind', '') = 'file' and (coalesce(${col} ->> 'mime', '') ilike 'video/%'`
    + ` or (lower(btrim(split_part(coalesce(${col} ->> 'mime', ''), ';', 1))) in (${generic}) and coalesce(${col} ->> 'name', '') ~* '\\.(${OFFICE_VIDEO_EXTS.join('|')})$')))`
}

/** 동영상 길이(초) — 유한한 수 · 0 초과 · 24시간 이하만(소수 한 자리로). 글자 수도 받는다. 아니면 null */
export function videoDur(v: unknown): number | null {
  const n = typeof v === 'string' && /^\d+(\.\d+)?$/.test(v.trim()) ? Number(v) : v
  if (typeof n !== 'number' || !Number.isFinite(n) || n <= 0 || n > OFFICE_VIDEO_DUR_MAX) return null
  return Math.max(0.1, Math.round(n * 10) / 10)
}

/** 첨부 칸 → { dur } 또는 빈 것(서버 보내기·읽기 둘 다) */
export function videoDurOf(a: Record<string, unknown>): { dur: number } | Record<string, never> {
  const d = videoDur(a.dur)
  return d == null ? {} : { dur: d }
}

/** 길이 글자 — 59 → '0:59' · 754 → '12:34' · 3725 → '1:02:05' */
export function durLabel(sec: number | null | undefined): string {
  if (sec == null || !Number.isFinite(sec) || sec < 0) return ''
  const s = Math.max(0, Math.round(sec))
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const r = String(s % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${r}` : `${m}:${r}`
}

/**
 * 말풍선 동영상 상자 — 사진과 같은 규칙(폭 120~min(230, 60vw) · 높이 최대 300 · 넘치면 cover 로 자름).
 * 크기를 모르면(옛 글 · 못 읽음) 16:9 — known=false 면 화면은 contain(검은 띠)으로 그려 받은 뒤에도 상자를 바꾸지 않는다.
 */
export function videoBox(w: number | undefined, h: number | undefined, vw = 390): { w: number; h: number; known: boolean } {
  const maxW = Math.min(230, vw * 0.6)
  if (!(w && h && w > 0 && h > 0)) return { w: Math.round(maxW), h: Math.round((maxW * 9) / 16), known: false }
  const W = Math.max(Math.min(120, maxW), Math.min(maxW, w))
  return { w: Math.round(W), h: Math.max(1, Math.round(Math.min(300, (W * h) / w))), known: true }
}

/** 첫 장면 주소 — 미디어 조각 #t=0.1 이 있어야 iOS 가 재생 전에도 첫 장면을 그린다(데스크톱·안드로이드도 같은 주소) */
export function posterSrc(url: string): string {
  return `${url.replace(/#.*$/, '')}#t=0.1`
}

/**
 * 누르면 기기 전체 화면 플레이어로 갈 기기인가 — iPhone·iPad(데스크톱 꼴 UA 의 iPad 포함).
 * 그 밖(데스크톱·안드로이드)은 화면이 그리는 검은 전체 화면 보기(컨트롤 있음)로.
 */
export function prefersNativeVideoPlayer(nav: { userAgent?: string; maxTouchPoints?: number } | undefined = typeof navigator === 'undefined' ? undefined : navigator): boolean {
  if (!nav) return false
  const ua = nav.userAgent ?? ''
  return /iPad|iPhone|iPod/.test(ua) || (/Macintosh/.test(ua) && (nav.maxTouchPoints ?? 0) > 1)
}

export type VideoMeta = { w?: number; h?: number; dur?: number }

/**
 * 고른 동영상의 픽셀 크기(회전 반영)·길이 — 브라우저에서 메타데이터만 읽는다. 못 읽으면(디코더 없음 · 시간 넘김) null.
 * 보내기를 막지 않게 상한(기본 4초) — 올리기와 같이 시작해 올리기가 끝날 때 결과를 쓴다.
 */
export function readVideoMeta(file: Blob, timeoutMs = OFFICE_VIDEO_META_TIMEOUT_MS): Promise<VideoMeta | null> {
  if (typeof window === 'undefined' || typeof document === 'undefined' || typeof URL === 'undefined' || !URL.createObjectURL) return Promise.resolve(null)
  return new Promise((resolve) => {
    let url = ''
    try { url = URL.createObjectURL(file) } catch { resolve(null); return }
    const v = document.createElement('video')
    let settled = false
    const end = (meta: VideoMeta | null) => {
      if (settled) return
      settled = true
      window.clearTimeout(t)
      v.onloadedmetadata = null
      v.onerror = null
      try { v.removeAttribute('src'); v.load() } catch { /* 이미 놓음 */ }
      try { URL.revokeObjectURL(url) } catch { /* 무시 */ }
      resolve(meta)
    }
    const t = window.setTimeout(() => end(null), timeoutMs)
    v.onloadedmetadata = () => {
      const w = Math.round(v.videoWidth)
      const h = Math.round(v.videoHeight)
      const dur = videoDur(v.duration)
      const meta: VideoMeta = { ...(w > 0 && h > 0 && w <= 20000 && h <= 20000 ? { w, h } : {}), ...(dur != null ? { dur } : {}) }
      end(Object.keys(meta).length ? meta : null)
    }
    v.onerror = () => end(null)
    v.muted = true
    v.preload = 'metadata'
    v.setAttribute('playsinline', 'true')
    v.src = url
  })
}

// ── 서명 주소 수명(리뷰 1) ──────────────────────────────────────────────────────
// 목록의 attachment_url 은 첫 목록 때 한 번 서명된다(1시간). 폴은 이미 받은 글을 다시 서명하지 않아, 방을 오래 켜 두면 동영상 주소가 끝난다.
// 사진은 한 번 받으면 끝이지만 동영상은 재생할 때마다 저장소에 범위 요청을 다시 하므로 끝난 주소로는 못 튼다.
// → 주소마다 끝나는 시각을 알고(서명 토큰 exp · 못 읽으면 처음 본 시각+55분, 둘 중 이른 쪽) 모자라면 file_url{inline} 으로 새 주소를 받는다.

/** 서버 서명 3600초 — 처음 본 시각이 서명보다 늦을 수 있어 5분 덜 믿는다 */
export const OFFICE_VIDEO_SIGN_FALLBACK_MS = 55 * 60_000
/** 이만큼은 남아 있어야 그 주소를 계속 쓴다(재생에 필요한 최소) */
export const OFFICE_VIDEO_SIGN_MIN_MS = 10 * 60_000
/** 새 주소 받기 — 같은 경로는 1분에 한 번까지(실패·옛 서버·기기 시계 틀림에도 폭주하지 않게) */
export const OFFICE_VIDEO_REFRESH_GAP_MS = 60_000

function b64urlText(s: string): string {
  const b = s.replace(/-/g, '+').replace(/_/g, '/')
  const pad = b + '='.repeat((4 - (b.length % 4)) % 4)
  return typeof atob === 'function' ? atob(pad) : Buffer.from(pad, 'base64').toString('binary')
}

/** 서명 주소의 끝 시각(ms) — Supabase 서명 주소 ?token=<JWT> 의 exp(서버 시계). 못 읽으면 null */
export function signedUrlExpiry(url: string): number | null {
  try {
    const tok = new URL(url, 'http://local.invalid/').searchParams.get('token')
    const part = tok?.split('.')[1]
    if (!part) return null
    const m = /"exp"\s*:\s*(\d{9,12})(?!\d)/.exec(b64urlText(part))
    return m ? Number(m[1]) * 1000 : null
  } catch {
    return null
  }
}

/** 재생에 필요한 남은 서명 시간 — 길이 + 5분, 최소 10분, 최대 45분(1시간 서명으로 늘 채울 수 있게) */
export function signNeedMs(dur?: number | null): number {
  const d = typeof dur === 'number' && Number.isFinite(dur) && dur > 0 ? dur * 1000 : 0
  return Math.min(45 * 60_000, Math.max(OFFICE_VIDEO_SIGN_MIN_MS, d + 5 * 60_000))
}

export type SignedPick = { url: string; exp: number }

/**
 * 경로별 서명 주소 장부(화면 전역 하나) — 같은 경로는 한 주소를 오래 써서 첫 장면이 깜빡이지 않게 하되, 모자라면 더 오래 가는 주소로 바꾼다.
 *  · expiryOf: 토큰 exp 와 '처음 본 시각+55분' 중 이른 쪽 — 같은 옛 주소가 다시 와도 늘지 않는다(리뷰 1: 예전엔 다시 올 때마다 +55분).
 *    기기 시계가 늦어도(토큰 exp 가 멀어 보여도) 처음 본 시각 쪽이 막는다.
 *  · pick: 가진 주소가 need 넘게 남았으면 그대로 · 아니면 들어온 주소와 가진 주소 중 더 늦게 끝나는 쪽.
 *  · refresh: 새 주소 받기(같은 경로 한 번에 하나 · 1분에 한 번 · force = 재생 실패 뒤 한 번 더).
 */
export class SignedUrlBook {
  private first = new Map<string, number>()
  private best = new Map<string, SignedPick>()
  private inflight = new Map<string, Promise<SignedPick | null>>()
  private lastTry = new Map<string, number>()
  private subs = new Map<string, Set<() => void>>()

  constructor(private clock: () => number = () => Date.now(), private cap = 2000) {}

  private trim<K, V>(m: Map<K, V>) {
    while (m.size > this.cap) m.delete(m.keys().next().value as K)
  }

  expiryOf(url: string): number {
    let seen = this.first.get(url)
    if (seen == null) {
      seen = this.clock()
      this.first.set(url, seen)
      this.trim(this.first)
    }
    const fallback = seen + OFFICE_VIDEO_SIGN_FALLBACK_MS
    const jwt = signedUrlExpiry(url)
    return jwt == null ? fallback : Math.min(jwt, fallback)
  }

  get(path: string): SignedPick | undefined {
    return this.best.get(path)
  }

  /** 남은 시간(ms) — 모르는 경로면 0 */
  left(path: string): number {
    const hit = this.best.get(path)
    return hit ? hit.exp - this.clock() : 0
  }

  pick(path: string, url: string, need = OFFICE_VIDEO_SIGN_MIN_MS): SignedPick {
    const exp = this.expiryOf(url)
    const hit = this.best.get(path)
    if (hit && (hit.url === url || hit.exp - this.clock() > need || hit.exp >= exp)) return hit
    return this.set(path, { url, exp })
  }

  /** 서버가 새로 서명한 주소 — 가진 것보다 늦게 끝날 때만 바꾼다 */
  put(path: string, url: string): SignedPick {
    const exp = this.expiryOf(url)
    const hit = this.best.get(path)
    return hit && hit.exp >= exp ? hit : this.set(path, { url, exp })
  }

  private set(path: string, next: SignedPick): SignedPick {
    this.best.delete(path)
    this.best.set(path, next)
    this.trim(this.best)
    for (const fn of this.subs.get(path) ?? []) fn()
    return next
  }

  subscribe(path: string, fn: () => void): () => void {
    const set = this.subs.get(path) ?? new Set()
    set.add(fn)
    this.subs.set(path, set)
    return () => {
      set.delete(fn)
      if (!set.size) this.subs.delete(path)
    }
  }

  refresh(path: string, fetchUrl: () => Promise<string | null>, force = false): Promise<SignedPick | null> {
    const busy = this.inflight.get(path)
    if (busy) return busy
    const now = this.clock()
    const last = this.lastTry.get(path)
    if (last != null && now - last < (force ? OFFICE_VIDEO_REFRESH_GAP_MS / 4 : OFFICE_VIDEO_REFRESH_GAP_MS)) return Promise.resolve(null)
    this.lastTry.set(path, now)
    this.trim(this.lastTry)
    const p = Promise.resolve()
      .then(fetchUrl)
      .then((url) => (url ? this.put(path, url) : null))
      .catch(() => null)
      .finally(() => this.inflight.delete(path))
    this.inflight.set(path, p)
    return p
  }
}

// ── 첫 장면 플레이어 자리(리뷰 2) ──────────────────────────────────────────────
// 안드로이드 Chromium 은 한 화면(프레임)에 미디어 플레이어를 75개까지만 만든다 — 넘으면 새 <video> 가 바로 실패한다(보기 화면까지).
// 첫 장면 <video> 는 화면에서 멀어지면 내리고, 동시에 붙어 있는 수에 상한을 둔다. 상한을 넘으면 아래 순서로 자리를 준다.

/** 동시에 붙여 둘 첫 장면 <video> 수 — 안드로이드 24(75 상한에 보기 화면·크기 읽기 여유) · 그 밖 48(메모리) */
export function posterSlotCap(ua = typeof navigator === 'undefined' ? '' : navigator.userAgent): number {
  return /Android/i.test(ua) ? 24 : 48
}

export type SlotRank = { dist: number; pinned: boolean; at: number }

/** 자리 나누기 — 재생 중(pinned) 먼저 · 화면에 가까운 순(dist, 화면 안 = 0) · 같으면 최근에 온 것. 화면에 없는 것(dist Infinity)은 안 준다 */
export function rankSlots<T extends SlotRank>(list: readonly T[], cap: number): Set<T> {
  const sorted = [...list].sort((a, b) => Number(b.pinned) - Number(a.pinned) || a.dist - b.dist || b.at - a.at)
  return new Set(sorted.slice(0, Math.max(0, cap)).filter((x) => x.pinned || Number.isFinite(x.dist)))
}

/** 요소와 보이는 칸(스크롤 칸 ∩ 화면) 사이 거리(px) — 겹치면 0 */
export function rectDistance(r: { top: number; bottom: number; left: number; right: number }, view: { top: number; bottom: number; left: number; right: number }): number {
  return Math.max(0, view.top - r.bottom, r.top - view.bottom, view.left - r.right, r.left - view.right)
}
