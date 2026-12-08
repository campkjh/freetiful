/**
 * 사내 채팅 **GIPHY 움짤**(261116 사장: "이모티콘 부분 누르면 이모지 말고 GIPHY 가 뜨게 · 키는 바방에 있는 키" → 사장 선택 = 바방 서버를 거쳐 쓰기).
 * 서버 전용. GIPHY 키는 이 프로젝트에 없다 — 바방 공개 API(GET {BABANG_GIF_BASE}/api/editor/gifs, 인증 없음 · rating g)를 서버가 대신 부른다.
 *
 *  · action gifs{kind?, q?, offset?} — 검사(q ≤ 50자 · offset 0~4999 정수 · kind gifs|stickers) → 위 서버(6초 상한) → 항목마다 다시 검사
 *    (id 영숫자·_- 1~100 · preview/url = https · 계정정보 없음 · 호스트 *.giphy.com · 크기 1~4096 정수, 아니면 버림) → 인스턴스 메모리 5분 캐시.
 *    위 서버가 키 없이 돌면 구글 Noto 이모지(fonts.gstatic.com · provider ≠ GIPHY)를 준다 — 빈 목록이 아니라 위 서버 실패로 본다(502 · 캐시 안 함 → 화면 '다시 시도').
 *    위 서버 실패 = 502 · 위 서버 본문은 내보내지 않는다. 항목이 하나도 없는 쪽은 캐시하지 않는다(잠깐 빈 응답이 5분 동안 'GIF 가 없어요'로 굳지 않게).
 *    q 에 짝 없는 대리 문자(깨진 글자)가 있으면 400 — 주소 만들기에서 터져 503 'DB' 로 잘못 알리던 것(리뷰). 주소 만들기도 try 안(뜻밖의 오류 = 502).
 *  · 보내기 첨부 {kind:'gif', path:'giphy:<id>', url, w, h} — 같은 규칙으로 다시 본다(gifAttachmentFromInput). 읽을 때도(attachmentOf) 다시 본다.
 * 시험: deps.gifFetch 로 위 서버를 가짜로(office-chat-rooms.test ⑩).
 */
import {
  gifDim,
  isGiphyMediaUrl,
  OFFICE_GIF_ID_RX,
  OFFICE_GIF_KINDS,
  OFFICE_GIF_OFFSET_MAX,
  OFFICE_GIF_PATH_PREFIX,
  OFFICE_GIF_Q_MAX,
  type OfficeAttachment,
  type OfficeGif,
} from './contract'
import { json, noNul } from './server-util'

export type GifFetch = (url: string, init: { method: 'GET'; headers: Record<string, string>; signal: AbortSignal }) => Promise<{ ok: boolean; status: number; text: () => Promise<string> }>
export type GifDeps = { env?: Record<string, string | undefined>; gifFetch?: GifFetch }

export const BABANG_GIF_DEFAULT = 'https://babang-server-production.up.railway.app'
const GIF_PATH = '/api/editor/gifs'
/** 한 번에 받는 수(2열 격자 4~5줄씩) */
export const GIF_PAGE = 24
const TIMEOUT_MS = 6000
const CACHE_TTL_MS = 5 * 60_000
const CACHE_MAX = 200

type Page = { items: OfficeGif[]; next: number | null }
const cache = new Map<string, { at: number; page: Page }>()
const inflight = new Map<string, Promise<Page | null>>()

/** 시험용 — 캐시 비우기 */
export function resetGifCache(): void {
  cache.clear()
  inflight.clear()
}

/** 위 서버 주소 — BABANG_GIF_BASE(바방 서버 뿌리 · 끝에 /api/editor/gifs 를 붙여도 됨). https 만(로컬 개발 http://localhost 는 허용) */
export function gifBase(env: Record<string, string | undefined> | undefined): string {
  const raw = String(env?.BABANG_GIF_BASE ?? '').trim()
  if (raw) {
    try {
      const u = new URL(raw)
      const local = u.protocol === 'http:' && (u.hostname === 'localhost' || u.hostname === '127.0.0.1')
      if ((u.protocol === 'https:' || local) && !u.username && !u.password) {
        const root = `${u.origin}${u.pathname}`.replace(/\/+$/, '')
        return root.endsWith(GIF_PATH) ? root : `${root}${GIF_PATH}`
      }
    } catch { /* 이상한 값 = 기본 */ }
  }
  return `${BABANG_GIF_DEFAULT}${GIF_PATH}`
}

/** 위 서버 항목 하나 → 검사한 꼴(아니면 null) */
export function gifItem(x: unknown): OfficeGif | null {
  if (!x || typeof x !== 'object') return null
  const o = x as Record<string, unknown>
  const id = typeof o.id === 'string' ? o.id : ''
  const width = gifDim(o.width)
  const height = gifDim(o.height)
  if (!OFFICE_GIF_ID_RX.test(id) || !isGiphyMediaUrl(o.preview) || !isGiphyMediaUrl(o.url) || !width || !height) return null
  return { id, preview: new URL(o.preview).href, url: new URL(o.url).href, width, height }
}

/**
 * 위 서버 응답({ok, data:{items, next, provider}}) → 검사한 한 쪽. provider 가 GIPHY 가 아니면(키 없는 바방 = 'Google Noto') null = 위 서버 실패.
 * 살아남은 항목이 없으면 다음 쪽도 없음(이상한 쪽에서 끝없이 넘기지 않게).
 */
export function sanitizeGifPage(raw: unknown, offset: number): Page | null {
  const top = raw && typeof raw === 'object' ? (raw as Record<string, unknown>) : {}
  const data = top.data && typeof top.data === 'object' ? (top.data as Record<string, unknown>) : top
  if (data.provider !== 'GIPHY') return null
  const items: OfficeGif[] = []
  const seen = new Set<string>()
  for (const x of Array.isArray(data.items) ? data.items.slice(0, 50) : []) {
    const it = gifItem(x)
    if (it && !seen.has(it.id)) { seen.add(it.id); items.push(it) }
  }
  const nx = typeof data.next === 'number' ? data.next : NaN
  const next = items.length && Number.isInteger(nx) && nx > offset && nx <= OFFICE_GIF_OFFSET_MAX ? nx : null
  return { items, next }
}

async function fetchPage(deps: GifDeps, kind: string, q: string, offset: number): Promise<Page | null> {
  const doFetch: GifFetch = deps.gifFetch ?? (fetch as unknown as GifFetch)
  const ctrl = new AbortController()
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS)
  try {
    // 주소 만들기도 try 안 — 뜻밖의 오류는 null(502)로. 밖에서 터지면 handleOffice 가 503 'DB' 로 알렸다(리뷰)
    const url = `${gifBase(deps.env ?? process.env)}?kind=${kind}&q=${encodeURIComponent(q)}&offset=${offset}&limit=${GIF_PAGE}`
    const res = await doFetch(url, { method: 'GET', headers: { accept: 'application/json' }, signal: ctrl.signal })
    if (!res.ok) { console.warn('[office-chat] GIF 위 서버 응답', res.status); return null }
    const text = await res.text()
    if (text.length > 2_000_000) return null
    const j = JSON.parse(text) as Record<string, unknown> | null
    if (!j || typeof j !== 'object' || j.ok === false) return null
    return sanitizeGifPage(j, offset)
  } catch (e) {
    console.warn('[office-chat] GIF 위 서버 실패', (e as Error)?.name) // 본문·주소는 안 찍는다
    return null
  } finally {
    clearTimeout(timer)
  }
}

/** 5분 캐시 + 같은 요청 겹치면 한 번만 */
function cachedPage(deps: GifDeps, kind: string, q: string, offset: number): Promise<Page | null> {
  const key = `${kind}\n${q}\n${offset}`
  const hit = cache.get(key)
  if (hit && Date.now() - hit.at < CACHE_TTL_MS) return Promise.resolve(hit.page)
  if (hit) cache.delete(key)
  const running = inflight.get(key)
  if (running) return running
  const p = fetchPage(deps, kind, q, offset)
    .then((page) => {
      // 빈 쪽은 캐시하지 않는다 — 잠깐 빈 응답이 5분 동안 굳지 않게
      if (page && page.items.length) {
        cache.set(key, { at: Date.now(), page })
        while (cache.size > CACHE_MAX) cache.delete(cache.keys().next().value as string)
      }
      return page
    })
    .finally(() => inflight.delete(key))
  inflight.set(key, p)
  return p
}

/** 짝 없는 대리 문자(깨진 UTF-16) — encodeURIComponent 가 URIError 를 던진다 */
const LONE_SURROGATE = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/

/** action gifs — 인증은 handleOffice 가 먼저 본다(사내 채팅 권한) */
export async function actGifs(deps: GifDeps, body: Record<string, unknown>): Promise<Response> {
  const kind = body.kind == null || body.kind === '' ? 'gifs' : String(body.kind)
  if (!(OFFICE_GIF_KINDS as readonly string[]).includes(kind)) return json(400, { ok: false, code: 'BAD', error: 'GIF 종류가 이상해요' })
  if (body.q != null && typeof body.q !== 'string') return json(400, { ok: false, code: 'BAD', error: '검색어가 이상해요' })
  if (typeof body.q === 'string' && LONE_SURROGATE.test(body.q)) return json(400, { ok: false, code: 'BAD', error: '검색어가 이상해요' })
  const q = noNul(String(body.q ?? '')).replace(/\s+/g, ' ').trim()
  if (q.length > OFFICE_GIF_Q_MAX) return json(400, { ok: false, code: 'TOO_LONG', error: `검색어는 ${OFFICE_GIF_Q_MAX}자까지` })
  const offset = body.offset == null || body.offset === '' ? 0 : Number(body.offset)
  if (!Number.isInteger(offset) || offset < 0 || offset > OFFICE_GIF_OFFSET_MAX) return json(400, { ok: false, code: 'BAD', error: '더 불러올 수 없어요' })
  const page = await cachedPage(deps, kind, q, offset)
  if (!page) return json(502, { ok: false, code: 'GIF_UPSTREAM', error: 'GIF 를 잠깐 불러오지 못했어요 — 잠시 뒤 다시 해 주세요' })
  return json(200, { ok: true, items: page.items, next: page.next, provider: 'GIPHY' })
}

/** GIF 첨부 — id · GIPHY 주소 · 크기 1~4096 이 맞을 때만(저장 꼴 그대로). 경로는 늘 'giphy:<id>'(저장소 경로가 될 수 없다) */
export function gifAttachment(id: unknown, url: unknown, w: unknown, h: unknown): OfficeAttachment | null {
  const W = gifDim(w)
  const H = gifDim(h)
  if (typeof id !== 'string' || !OFFICE_GIF_ID_RX.test(id) || !isGiphyMediaUrl(url) || !W || !H) return null
  return { kind: 'gif', path: `${OFFICE_GIF_PATH_PREFIX}${id}`, name: 'GIF', size: 0, mime: 'image/gif', url: new URL(url).href, w: W, h: H }
}

/** send 로 온 GIF 첨부 — id 또는 path('giphy:<id>'). 둘 다 왔는데 다르면 거절 */
export function gifAttachmentFromInput(a: Record<string, unknown>): OfficeAttachment | null {
  const path = typeof a.path === 'string' ? a.path : ''
  const fromPath = path.startsWith(OFFICE_GIF_PATH_PREFIX) ? path.slice(OFFICE_GIF_PATH_PREFIX.length) : null
  if (path && fromPath == null) return null
  const id = typeof a.id === 'string' && a.id ? a.id : fromPath ?? ''
  if (fromPath != null && fromPath !== id) return null
  return gifAttachment(id, a.url, a.w, a.h)
}

/** DB 행의 GIF 첨부 — 다시 검사(GIPHY 가 아닌 주소면 null) */
export function gifAttachmentOfRow(a: Record<string, unknown>): OfficeAttachment | null {
  const path = String(a.path ?? '')
  if (!path.startsWith(OFFICE_GIF_PATH_PREFIX)) return null
  return gifAttachment(path.slice(OFFICE_GIF_PATH_PREFIX.length), a.url, a.w, a.h)
}
