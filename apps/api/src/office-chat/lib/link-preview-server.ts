/**
 * 링크 미리보기 — 서버가 남의 페이지 머리를 읽는다(규칙 = ./link-preview.ts). 프리티풀: 사내 채팅 action link_preview(../staff-server.ts)만 부른다(원라인 그대로 · default import 만 CommonJS 꼴로).
 *
 * SSRF 막기: 주소 모양(cleanPreviewUrl) → **연결할 때 실제 IP 확인**(lookup 갈고리 — 이름이 사설 IP 로 풀리면 연결 자체를 안 한다 ·
 * DNS 를 두 번 묻는 사이 바뀌는 수법도 같은 자리에서 막힌다) · 넘겨주기(3xx)는 4번까지 매번 같은 확인 · 6초 · HTML 600KB · html 만.
 * 머리 = 페이스북 수집기 UA — 네이버 지도처럼 보통 UA 엔 og 를 안 주는 곳이 이 UA 에는 카톡 카드와 같은 값을 준다(261205 실측).
 */
import { lookup as dnsLookup, type LookupAddress } from 'node:dns'
import * as http from 'node:http'
import * as https from 'node:https'
import * as zlib from 'node:zlib'
import { cleanPreviewUrl, charsetOf, isBlockedIp, LINK_PREVIEW_HTML_MAX, parseLinkPreview, type LinkPreview } from './link-preview'

const UA = 'facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)'
const TIMEOUT_MS = 6000
const MAX_HOPS = 4

type LookupCb = (err: NodeJS.ErrnoException | null, address: string | LookupAddress[], family?: number) => void

/** 연결 직전 이름 풀기 — 풀린 주소 중 하나라도 막힌 IP 면 연결하지 않는다 */
function safeLookup(hostname: string, options: { all?: boolean } | number | undefined, cb: LookupCb) {
  dnsLookup(hostname, { all: true }, (err, addrs) => {
    if (err) { cb(err, ''); return }
    const list = addrs as LookupAddress[]
    if (!list.length || list.some((a) => isBlockedIp(a.address))) {
      const e = new Error('blocked address') as NodeJS.ErrnoException
      e.code = 'EBLOCKED'
      cb(e, '')
      return
    }
    if (typeof options === 'object' && options?.all) cb(null, list)
    else cb(null, list[0].address, list[0].family)
  })
}

type Got = { status: number; location: string | null; contentType: string; body: Buffer | null }

function getOnce(u: URL, deadline: number): Promise<Got> {
  return new Promise((resolve, reject) => {
    const left = deadline - Date.now()
    if (left <= 0) { reject(new Error('timeout')); return }
    const mod = u.protocol === 'https:' ? https : http
    const req = mod.request(u, {
      method: 'GET',
      lookup: safeLookup as unknown as typeof dnsLookup,
      headers: { 'user-agent': UA, accept: 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.5', 'accept-language': 'ko-KR,ko;q=0.9,en;q=0.6', 'accept-encoding': 'gzip, deflate, br' },
      timeout: left,
    }, (res) => {
      const status = res.statusCode ?? 0
      const location = typeof res.headers.location === 'string' ? res.headers.location : null
      const contentType = String(res.headers['content-type'] ?? '')
      if (status >= 300 && status < 400) { res.resume(); resolve({ status, location, contentType, body: null }); return }
      if (status !== 200 || !/text\/html|application\/xhtml\+xml/i.test(contentType)) { res.resume(); resolve({ status, location: null, contentType, body: null }); return }
      const enc = String(res.headers['content-encoding'] ?? '').toLowerCase()
      const stream = enc === 'gzip' ? res.pipe(zlib.createGunzip()) : enc === 'deflate' ? res.pipe(zlib.createInflate()) : enc === 'br' ? res.pipe(zlib.createBrotliDecompress()) : res
      const chunks: Buffer[] = []
      let size = 0
      let done = false
      const finish = () => { if (done) return; done = true; resolve({ status, location: null, contentType, body: Buffer.concat(chunks) }) }
      stream.on('data', (c: Buffer) => {
        if (done) return
        chunks.push(c)
        size += c.length
        // 머리만 있으면 된다 — 다 찼거나 </head> 를 지났으면 끊는다
        if (size >= LINK_PREVIEW_HTML_MAX || /<\/head\s*>/i.test(c.toString('latin1'))) { finish(); req.destroy() }
      })
      stream.on('end', finish)
      stream.on('error', () => (chunks.length ? finish() : reject(new Error('decode'))))
    })
    req.on('timeout', () => req.destroy(new Error('timeout')))
    req.on('error', reject)
    req.end()
  })
}

/** 보낸 주소 → 카드(못 만들면 null). 던지지 않는다 */
export async function fetchLinkPreview(raw: string): Promise<LinkPreview | null> {
  const first = cleanPreviewUrl(raw)
  if (!first) return null
  const shown = first.href
  const deadline = Date.now() + TIMEOUT_MS
  let u = first
  try {
    for (let hop = 0; hop <= MAX_HOPS; hop++) {
      const got = await getOnce(u, deadline)
      if (got.status >= 300 && got.status < 400) {
        if (!got.location) return null
        const next = cleanPreviewUrl(new URL(got.location, u).href)
        if (!next) return null
        u = next
        continue
      }
      if (!got.body) return null
      const cs = charsetOf(got.contentType, got.body.subarray(0, 4096).toString('latin1'))
      let html: string
      try { html = new TextDecoder(cs, { fatal: false }).decode(got.body) } catch { html = got.body.toString('utf8') }
      return parseLinkPreview(html, u.href, shown)
    }
  } catch {
    return null
  }
  return null
}
