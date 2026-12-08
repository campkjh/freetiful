/**
 * 채팅 링크 미리보기 카드(261205 사장 "링크를 공유했을 때 이렇게 나오게끔 · 클릭될 수 있게끔" — 카톡 단톡방 카드 그대로) — 순수 규칙.
 * 서버(link-preview-server · 프리티풀 = 사내 채팅 action link_preview)와 화면(LinkPreviewCard) 공용(원라인 src/lib/chat/link-preview.ts 그대로). 시험 = ./link-preview.test.ts.
 *
 *  · 대상 = 글의 첫 링크 하나(카톡처럼). http(s) · 기본 포트(80·443)만 · 아이디/비번 붙은 주소·내부 이름(localhost·.local·.internal …)·사설 IP 는 안 간다(SSRF).
 *  · 카드 = 그림(og:image, 2:1) · 제목(og:title → twitter:title → <title>) · 설명(og:description → description) · 아래 파란 주소 = **보낸 주소의 호스트**(naver.me — 끝 주소 아님).
 *  · 제목·설명·그림 중 아무것도 없으면 카드 없음(null).
 */
import { extractLinks } from './room-logic'

export type LinkPreview = {
  /** 보낸 주소(누르면 여기로) */
  url: string
  title: string
  description: string | null
  /** https 그림 주소(없으면 null — 글만 있는 카드) */
  image: string | null
  site: string | null
  /** 카드 아래 파란 글 — 보낸 주소의 호스트(www. 뺌) */
  host: string
}

export const LINK_PREVIEW_URL_MAX = 2000
export const LINK_PREVIEW_TITLE_MAX = 120
export const LINK_PREVIEW_DESC_MAX = 200
/** 읽는 HTML 상한(바이트) — 머리(meta)만 있으면 된다 */
export const LINK_PREVIEW_HTML_MAX = 600_000

const BLOCKED_HOST = /(^|\.)(localhost|local|internal|intranet|lan|home|corp|localdomain|home\.arpa)$/i

/** 보낸 주소 → 가져가도 되는 주소(아니면 null). 호스트 이름만 본다 — 실제 IP 는 서버가 연결할 때 다시 본다 */
export function cleanPreviewUrl(raw: unknown): URL | null {
  if (typeof raw !== 'string') return null
  const s = raw.trim()
  if (!s || s.length > LINK_PREVIEW_URL_MAX) return null
  let u: URL
  try { u = new URL(s) } catch { return null }
  if (u.protocol !== 'https:' && u.protocol !== 'http:') return null
  if (u.username || u.password) return null
  if (u.port && u.port !== '80' && u.port !== '443') return null
  const host = u.hostname.replace(/^\[|\]$/g, '').toLowerCase()
  if (!host || host.endsWith('.') || BLOCKED_HOST.test(host)) return null
  if (ipKind(host) && isBlockedIp(host)) return null
  // 점 없는 이름(사내 DNS 짧은 이름)은 안 간다 — IP 꼴은 위에서 봤다
  if (!ipKind(host) && !host.includes('.')) return null
  return u
}

/** 카드 아래 파란 글 — www. 뺀 호스트 */
export function previewHost(url: string): string {
  try { return new URL(url).hostname.replace(/^www\./i, '') } catch { return '' }
}

/** 글에서 카드로 만들 첫 링크(없으면 null) */
export function firstPreviewUrl(text: string | null | undefined): string | null {
  if (!text) return null
  for (const l of extractLinks(text)) if (cleanPreviewUrl(l)) return l
  return null
}

// ── IP ────────────────────────────────────────────────────────────────────────

function ipKind(s: string): 4 | 6 | 0 {
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(s)) return 4
  if (s.includes(':') && /^[0-9a-f:.]+$/i.test(s)) return 6
  return 0
}

function v4Num(ip: string): number | null {
  const p = ip.split('.').map(Number)
  if (p.length !== 4 || p.some((x) => !Number.isInteger(x) || x < 0 || x > 255)) return null
  return ((p[0] << 24) >>> 0) + (p[1] << 16) + (p[2] << 8) + p[3]
}

const V4_BLOCK: Array<[string, number]> = [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8], ['169.254.0.0', 16], ['172.16.0.0', 12],
  ['192.0.0.0', 24], ['192.0.2.0', 24], ['192.88.99.0', 24], ['192.168.0.0', 16], ['198.18.0.0', 15], ['198.51.100.0', 24],
  ['203.0.113.0', 24], ['224.0.0.0', 4], ['240.0.0.0', 4],
]

function v4Blocked(ip: string): boolean {
  const n = v4Num(ip)
  if (n === null) return true
  return V4_BLOCK.some(([base, bits]) => {
    const b = v4Num(base)!
    const mask = bits === 0 ? 0 : (0xFFFFFFFF << (32 - bits)) >>> 0
    return ((n & mask) >>> 0) === ((b & mask) >>> 0)
  })
}

/** IPv6 → 8칸 숫자(못 읽으면 null) — 끝이 '1.2.3.4' 꼴이면 두 칸으로 바꿔 읽는다(::ffff:1.2.3.4) */
function v6Parts(ip: string): number[] | null {
  let s = ip.toLowerCase().split('%')[0]
  const v4 = s.match(/(\d{1,3}(?:\.\d{1,3}){3})$/)
  if (v4) {
    const n = v4Num(v4[1])
    if (n === null) return null
    s = s.slice(0, -v4[1].length) + (n >>> 16).toString(16) + ':' + (n & 0xFFFF).toString(16)
  }
  const halves = s.split('::')
  if (halves.length > 2) return null
  const read = (h: string) => (h ? h.split(':').map((x) => (/^[0-9a-f]{1,4}$/.test(x) ? parseInt(x, 16) : NaN)) : [])
  const head = read(halves[0])
  const rest = halves.length === 2 ? read(halves[1]) : []
  if (head.some(Number.isNaN) || rest.some(Number.isNaN)) return null
  if (halves.length === 1) return head.length === 8 ? head : null
  const fill = 8 - head.length - rest.length
  return fill < 1 ? null : [...head, ...new Array(fill).fill(0), ...rest]
}

/** 가져가면 안 되는 IP(사설·루프백·링크로컬·멀티캐스트·문서용 …) — 못 읽는 꼴도 막는다 */
export function isBlockedIp(ip: string): boolean {
  const s = ip.replace(/^\[|\]$/g, '')
  const k = ipKind(s)
  if (k === 4) return v4Blocked(s)
  if (k !== 6) return true
  const p = v6Parts(s)
  if (!p) return true
  if (p.every((x) => x === 0)) return true // ::
  if (p.slice(0, 7).every((x) => x === 0) && p[7] === 1) return true // ::1
  // ::ffff:a.b.c.d · ::a.b.c.d · 64:ff9b::a.b.c.d → 안의 v4 로
  const v4of = (hi: number, lo: number) => `${hi >>> 8}.${hi & 255}.${lo >>> 8}.${lo & 255}`
  if (p.slice(0, 5).every((x) => x === 0) && (p[5] === 0xFFFF || p[5] === 0)) return v4Blocked(v4of(p[6], p[7]))
  if (p[0] === 0x64 && p[1] === 0xFF9B && p.slice(2, 6).every((x) => x === 0)) return v4Blocked(v4of(p[6], p[7]))
  if ((p[0] & 0xFE00) === 0xFC00) return true // fc00::/7
  if ((p[0] & 0xFFC0) === 0xFE80) return true // fe80::/10
  if ((p[0] & 0xFF00) === 0xFF00) return true // ff00::/8
  if (p[0] === 0x2001 && p[1] === 0x0DB8) return true // 2001:db8::/32
  if (p[0] === 0x2002) return v4Blocked(v4of(p[1], p[2])) // 6to4
  return false
}

// ── HTML 머리 읽기 ────────────────────────────────────────────────────────────

const ENT: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', '#39': "'" }
export function decodeEntities(s: string): string {
  return s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (m, e: string) => {
    const k = e.toLowerCase()
    if (k.startsWith('#x')) { const n = parseInt(k.slice(2), 16); return Number.isFinite(n) && n > 0 && n < 0x110000 ? String.fromCodePoint(n) : '' }
    if (k.startsWith('#')) { const n = parseInt(k.slice(1), 10); return Number.isFinite(n) && n > 0 && n < 0x110000 ? String.fromCodePoint(n) : '' }
    return ENT[k] ?? m
  })
}

const clean = (s: string | undefined | null, max: number): string | null => {
  if (!s) return null
  // 제어 문자 빼고 공백 하나로
  // eslint-disable-next-line no-control-regex
  const t = decodeEntities(s).replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim()
  if (!t) return null
  const a = Array.from(t)
  return a.length > max ? a.slice(0, max - 1).join('') + '…' : t
}

/** <meta …> 한 줄의 속성들 */
function attrsOf(tag: string): Record<string, string> {
  const out: Record<string, string> = {}
  for (const m of tag.matchAll(/([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*("([^"]*)"|'([^']*)'|([^\s"'>]+))/g)) {
    out[m[1].toLowerCase()] = m[3] ?? m[4] ?? m[5] ?? ''
  }
  return out
}

/** 응답 머리·HTML 앞부분 → 글자 인코딩(없으면 utf-8) */
export function charsetOf(contentType: string | null | undefined, headSnippet: string): string {
  const fromHeader = /charset\s*=\s*["']?([\w-]+)/i.exec(contentType ?? '')?.[1]
  const fromMeta = /<meta[^>]+charset\s*=\s*["']?([\w-]+)/i.exec(headSnippet)?.[1]
  const cs = (fromHeader || fromMeta || 'utf-8').toLowerCase()
  if (cs === 'ks_c_5601-1987' || cs === 'cp949' || cs === 'x-windows-949' || cs === 'ms949') return 'euc-kr'
  return cs
}

/** 그림 주소 — 페이지 주소 기준 절대 주소 · http 는 https 로(https 화면에서 섞인 내용으로 막히지 않게) · 그 밖 null */
export function previewImageUrl(raw: string | null | undefined, pageUrl: string): string | null {
  if (!raw) return null
  try {
    const u = new URL(decodeEntities(raw.trim()), pageUrl)
    if (u.protocol === 'http:') u.protocol = 'https:'
    if (u.protocol !== 'https:' || u.username || u.password) return null
    const s = u.href
    return s.length <= LINK_PREVIEW_URL_MAX ? s : null
  } catch { return null }
}

/**
 * HTML → 카드(없으면 null). pageUrl = 마지막으로 받은 주소(상대 그림 주소 풀기) · shownUrl = 보낸 주소(누름·호스트).
 * 머리(</head>)까지만 본다 — 없으면 앞 200KB.
 */
export function parseLinkPreview(html: string, pageUrl: string, shownUrl: string): LinkPreview | null {
  const headEnd = html.search(/<\/head\s*>/i)
  const head = headEnd > 0 ? html.slice(0, headEnd) : html.slice(0, 200_000)
  const meta: Record<string, string> = {}
  for (const m of head.matchAll(/<meta\b[^>]*>/gi)) {
    const a = attrsOf(m[0])
    const key = (a.property || a.name || a.itemprop || '').toLowerCase()
    const val = a.content
    if (!key || val === undefined || key in meta) continue
    meta[key] = val
  }
  const titleTag = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(head)?.[1]
  const title = clean(meta['og:title'] || meta['twitter:title'] || titleTag, LINK_PREVIEW_TITLE_MAX)
  const description = clean(meta['og:description'] || meta['twitter:description'] || meta.description, LINK_PREVIEW_DESC_MAX)
  const image = previewImageUrl(meta['og:image:secure_url'] || meta['og:image'] || meta['og:image:url'] || meta['twitter:image'] || meta['twitter:image:src'], pageUrl)
  const site = clean(meta['og:site_name'], 60)
  if (!title && !description && !image) return null
  const host = previewHost(shownUrl)
  return { url: shownUrl, title: title || site || host, description: description && description !== title ? description : null, image, site, host }
}
