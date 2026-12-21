/**
 * 워크스페이스 사진·영상 HTTP — GET /api/v1/office-chat/ws-media?i=<드라이브 파일 id>&v=f|d|t&e=&s=(서명 = workspace-media verifyMediaSig · JWT 아님).
 *  · f = 원본 그대로(사진 원본 · 영상 재생) — Range 를 Drive alt=media 에 그대로 넘기고 206 · Content-Range 를 그대로 돌려준다(iOS 사파리 영상).
 *  · d = 내려받기(attachment · 파일 이름 = Drive 이름).
 *  · t = 작은 그림 대리(구글 그림 서버 주소가 화면에서 안 뜰 때).
 *  · 사진·영상(image/* · video/*)만 — 그 밖은 415. 화면에 띄워도 되는 꼴(file-kind inlineSafeMime)이 아니면 octet-stream.
 *  · Cache-Control private(서명 남은 시간 · 최대 하루) + no-transform · CORS * · nosniff · 손님이 끊으면 Drive 쪽도 끊는다.
 */
import type { Request as ExpressRequest, Response as ExpressResponse } from 'express'
import { Readable } from 'node:stream'
import { pipeline } from 'node:stream/promises'
import type { ReadableStream as WebReadableStream } from 'node:stream/web'
import { getOfficeDb, pgCode, q } from './shims/db'
import { contentDisposition } from './file-server'
import { baseMime, inlineSafeMime } from './lib/file-kind'
import { BridgeError, type BridgeSettings } from './workspace-bridge'
import { driveError, driveFetch, driveJson, sizedThumb, verifyMediaSig } from './workspace-media'

const str = (v: unknown) => (typeof v === 'string' ? v : Array.isArray(v) && typeof v[0] === 'string' ? v[0] : '')

function sendJson(res: ExpressResponse, status: number, body: Record<string, unknown>) {
  if (res.headersSent) { res.destroy(); return }
  res.status(status)
  res.setHeader('Content-Type', 'application/json; charset=utf-8')
  res.setHeader('Cache-Control', 'no-store')
  res.end(JSON.stringify(body))
}

const statusOf = (e: BridgeError) => (e.code === 'NOT_FOUND' ? 404 : e.code === 'NO_ACCESS' ? 403 : e.code === 'DRIVE_BUSY' ? 429 : 502)

async function bridgeOfDb(): Promise<BridgeSettings | null> {
  const db = getOfficeDb()
  if (!db) return null
  const r = await q(db, `select bridge_url, bridge_secret from office.office_ws_settings where id = 1`)
  const x = r.rows[0]
  return x?.bridge_url ? { url: String(x.bridge_url), secret: String(x.bridge_secret) } : null
}

async function pipeBody(res: ExpressResponse, body: ReadableStream<Uint8Array> | null) {
  if (!body) { res.end(); return }
  try {
    await pipeline(Readable.fromWeb(body as unknown as WebReadableStream<Uint8Array>), res)
  } catch (e) {
    if ((e as Error)?.name !== 'AbortError' && (e as { code?: string })?.code !== 'ERR_STREAM_PREMATURE_CLOSE') console.warn('[office-ws] 사진·영상 보내기 끊김', (e as Error)?.name)
    if (!res.writableEnded) res.destroy()
  }
}

export async function handleWsMedia(req: ExpressRequest, res: ExpressResponse): Promise<void> {
  res.setHeader('Access-Control-Allow-Origin', '*')
  res.removeHeader('Access-Control-Allow-Credentials')
  res.setHeader('Access-Control-Expose-Headers', 'Content-Length, Content-Range, Accept-Ranges, Content-Disposition, Content-Type')
  const id = str(req.query.i)
  const v = str(req.query.v)
  const exp = Number(str(req.query.e))
  const sig = str(req.query.s)
  if (!/^[A-Za-z0-9_-]{20,100}$/.test(sig) || !verifyMediaSig(v, id, exp, sig)) return sendJson(res, 403, { ok: false, code: 'SIG', error: '주소가 끝났거나 틀렸어요' })
  let br: BridgeSettings | null
  try {
    br = await bridgeOfDb()
  } catch (e) {
    console.warn('[office-ws] 사진·영상 설정 읽기 실패', pgCode(e) || (e as Error)?.name)
    return sendJson(res, 503, { ok: false, code: 'DB', error: '잠시 뒤 다시' })
  }
  if (!br) return sendJson(res, 409, { ok: false, code: 'NOT_CONNECTED', error: '구글 드라이브가 연결되지 않았어요' })
  const ctl = new AbortController()
  res.on('close', () => ctl.abort())
  const left = Math.max(0, exp - Math.floor(Date.now() / 1000))
  try {
    if (v === 't') {
      const meta = await driveJson<{ thumbnailLink?: string }>(br, `/files/${id}?fields=thumbnailLink&supportsAllDrives=true`)
      const link = sizedThumb(meta.thumbnailLink, 400)
      if (!link) return sendJson(res, 404, { ok: false, code: 'NO_THUMB', error: '미리보기가 없어요' })
      let up = await fetch(link, { signal: ctl.signal })
      if (!up.ok) { await up.body?.cancel().catch(() => {}); up = await driveFetch(br, link, { signal: ctl.signal }) }
      const ct = baseMime(up.headers.get('content-type'))
      if (!up.ok || !/^image\/(jpeg|png|webp|gif)$/.test(ct)) { await up.body?.cancel().catch(() => {}); return sendJson(res, 502, { ok: false, code: 'THUMB', error: '미리보기를 받지 못했어요' }) }
      res.status(200)
      res.setHeader('Content-Type', ct)
      res.setHeader('X-Content-Type-Options', 'nosniff')
      res.setHeader('Cache-Control', `private, max-age=${Math.min(86_400, left)}, no-transform`)
      const len = up.headers.get('content-length')
      if (len) res.setHeader('Content-Length', len)
      if (req.method === 'HEAD') { await up.body?.cancel().catch(() => {}); res.end(); return }
      return await pipeBody(res, up.body)
    }

    let name = ''
    if (v === 'd') {
      const meta = await driveJson<{ name?: string }>(br, `/files/${id}?fields=name&supportsAllDrives=true`)
      name = String(meta.name ?? '').slice(0, 200) || 'file'
    }
    const range = str(req.headers.range)
    const headers: Record<string, string> = {}
    if (/^bytes=\d*-\d*$/.test(range)) headers.Range = range
    const up = await driveFetch(br, `/files/${id}?alt=media&supportsAllDrives=true`, { headers, signal: ctl.signal })
    if (up.status === 416) {
      await up.body?.cancel().catch(() => {})
      res.status(416)
      const cr = up.headers.get('content-range')
      if (cr) res.setHeader('Content-Range', cr)
      res.end()
      return
    }
    if (!up.ok) {
      const body = await up.json().catch(() => null)
      const e = driveError(up.status, body)
      return sendJson(res, statusOf(e), { ok: false, code: e.code, error: e.message })
    }
    const mime = baseMime(up.headers.get('content-type'))
    if (!/^(image|video)\//.test(mime)) { await up.body?.cancel().catch(() => {}); return sendJson(res, 415, { ok: false, code: 'NOT_MEDIA', error: '사진·영상이 아니에요' }) }
    res.status(up.status === 206 ? 206 : 200)
    res.removeHeader('Content-Security-Policy')
    res.removeHeader('X-Frame-Options')
    res.setHeader('Content-Type', inlineSafeMime(mime) ? mime : 'application/octet-stream')
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('Cache-Control', `private, max-age=${Math.min(86_400, left)}, no-transform`)
    res.setHeader('Accept-Ranges', 'bytes')
    for (const h of ['content-length', 'content-range', 'last-modified', 'etag']) {
      const val = up.headers.get(h)
      if (val) res.setHeader(h.replace(/(^|-)([a-z])/g, (_m, a: string, b: string) => a + b.toUpperCase()), val)
    }
    if (v === 'd') res.setHeader('Content-Disposition', contentDisposition(name))
    if (req.method === 'HEAD') { await up.body?.cancel().catch(() => {}); res.end(); return }
    await pipeBody(res, up.body)
  } catch (e) {
    if (ctl.signal.aborted) { if (!res.writableEnded) res.destroy(); return }
    if (e instanceof BridgeError) return sendJson(res, statusOf(e), { ok: false, code: e.code, error: e.message })
    console.warn('[office-ws] 사진·영상 실패', (e as Error)?.name)
    return sendJson(res, 502, { ok: false, code: 'DRIVE_ERROR', error: '사진·영상을 받지 못했어요' })
  }
}
