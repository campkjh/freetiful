/**
 * 사내 채팅 파일 HTTP — 서명 주소만으로 들어온다(JWT 아님 · 서명 = shims/storage verifyOfficeSig).
 *
 *  PUT /api/v1/office-chat/upload?p=&e=&s=   본문 = 파일 원본(main.ts 가 이 길에만 express.raw 50MB 를 json 파서보다 먼저 건다) · Content-Type = 파일 mime
 *     → 경로 꼴(server.ts PATH_RX)·서명·기간·크기(OFFICE_FILE_MAX_BYTES) 확인 → office.office_files 에 넣기(이미 있는 경로면 409 — 덮어쓰기 없음)
 *  GET /api/v1/office-chat/file?p=&e=&s=(&d=이름)
 *     → Range(206 · Accept-Ranges · Content-Range — iOS 사파리 동영상) · 큰 파일은 substring 으로 4MB 씩 나눠 읽어 흘린다(통째로 안 올린다)
 *     · Content-Type = 저장된 mime 이 화면에 띄워도 되는 꼴(file-kind inlineSafeMime — html·svg·xml·js 아님)일 때만 그대로, 아니면 octet-stream
 *     · d 가 있으면 attachment(RFC 5987 filename*) · Cache-Control private(서명 남은 시간, 최대 1시간) + no-transform(압축 미들웨어가 Range 를 건드리지 않게)
 *     · Access-Control-Allow-Origin * · X-Content-Type-Options nosniff · 헬멧 CSP·X-Frame-Options 는 뗀다(활성 문서는 애초에 inline 으로 안 준다 — PDF 보기가 막히지 않게)
 */
import type { Request as ExpressRequest, Response as ExpressResponse } from 'express'
import { getOfficeDb, pgCode, q, type DiDb } from './shims/db'
import { verifyOfficeSig } from './shims/storage'
import { OFFICE_FILE_MAX_BYTES } from './lib/contract'
import { baseMime, inlineSafeMime } from './lib/file-kind'
import { PATH_RX } from './lib/server'

const CHUNK = 4 * 1024 * 1024

function sendJson(res: ExpressResponse, status: number, body: Record<string, unknown>) {
  res.status(status)
  res.setHeader('Content-Type', 'application/json; charset=utf-8')
  res.setHeader('Cache-Control', 'no-store')
  res.end(JSON.stringify(body))
}

function corsOpen(res: ExpressResponse) {
  res.setHeader('Access-Control-Allow-Origin', '*')
  res.removeHeader('Access-Control-Allow-Credentials')
  res.setHeader('Access-Control-Expose-Headers', 'Content-Length, Content-Range, Accept-Ranges, Content-Disposition, Content-Type')
}

const str = (v: unknown) => (typeof v === 'string' ? v : Array.isArray(v) && typeof v[0] === 'string' ? v[0] : '')

/** 쿼리 → { path, exp, sig, name } (꼴이 틀리면 null) */
function signedQuery(req: ExpressRequest): { path: string; exp: number; sig: string; name: string } | null {
  const path = str(req.query.p)
  const exp = Number(str(req.query.e))
  const sig = str(req.query.s)
  const name = str(req.query.d)
  if (!PATH_RX.test(path) || !Number.isInteger(exp) || !/^[A-Za-z0-9_-]{20,100}$/.test(sig) || name.length > 200) return null
  return { path, exp, sig, name }
}

/** 올린 사람이 적은 Content-Type — 꼴만 본다(그대로 저장 · 줄 때는 inlineSafeMime 으로 다시 거른다) */
function uploadMime(v: unknown): string {
  const m = baseMime(String(v ?? ''))
  return /^[a-z0-9][\w.+-]*\/[\w.+-]+$/i.test(m) && m.length <= 120 ? m : 'application/octet-stream'
}

export async function handleOfficeUpload(req: ExpressRequest, res: ExpressResponse): Promise<void> {
  corsOpen(res)
  const sq = signedQuery(req)
  if (!sq || sq.name) return sendJson(res, 400, { ok: false, code: 'BAD', error: '주소가 이상해요' })
  if (!verifyOfficeSig('u', sq.path, sq.exp, '', sq.sig)) return sendJson(res, 403, { ok: false, code: 'SIG', error: '올리기 주소가 끝났거나 틀렸어요' })
  const body = req.body as unknown
  if (!Buffer.isBuffer(body) || body.length === 0) return sendJson(res, 400, { ok: false, code: 'EMPTY', error: '빈 파일이에요' })
  if (body.length > OFFICE_FILE_MAX_BYTES) return sendJson(res, 413, { ok: false, code: 'TOO_LARGE', error: `${Math.round(OFFICE_FILE_MAX_BYTES / 1024 / 1024)}MB 까지 올릴 수 있어요` })
  const db = getOfficeDb()
  if (!db) return sendJson(res, 503, { ok: false, code: 'DB', error: 'DB 설정이 없어요' })
  try {
    const r = await q(db, `insert into office.office_files (path, mime, size, data) values ($1, $2, $3, $4) on conflict (path) do nothing returning path`,
      [sq.path, uploadMime(req.headers['content-type']), body.length, body], 60_000)
    if (!r.rows[0]) return sendJson(res, 409, { ok: false, code: 'EXISTS', error: '이미 올린 파일이에요' })
    return sendJson(res, 200, { ok: true, path: sq.path, Key: `office-chat/${sq.path}` })
  } catch (e) {
    console.warn('[office-chat] 파일 저장 실패', pgCode(e) || (e as Error)?.name)
    return sendJson(res, 503, { ok: false, code: 'DB', error: '파일을 저장하지 못했어요' })
  }
}

/** 'bytes=a-b' 하나만(여러 구간은 무시 = 전체). 못 맞추면 'bad' */
export function parseRange(h: string | undefined, size: number): { start: number; end: number } | null | 'bad' {
  if (!h) return null
  const m = /^bytes=(\d*)-(\d*)$/.exec(h.trim())
  if (!m || (!m[1] && !m[2])) return null
  let start: number
  let end: number
  if (!m[1]) {
    const n = Number(m[2])
    if (!n) return 'bad'
    start = Math.max(0, size - n)
    end = size - 1
  } else {
    start = Number(m[1])
    end = m[2] ? Math.min(Number(m[2]), size - 1) : size - 1
  }
  if (!Number.isFinite(start) || !Number.isFinite(end) || start >= size || end < start) return 'bad'
  return { start, end }
}

/** RFC 5987 — ASCII 대체 이름 + filename*=UTF-8'' */
export function contentDisposition(name: string): string {
  const clean = name.replace(/[\r\n"\\]/g, '_').trim() || 'file'
  const ascii = clean.replace(/[^\x20-\x7e]/g, '_')
  const enc = encodeURIComponent(clean).replace(/['()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`)
  return `attachment; filename="${ascii}"; filename*=UTF-8''${enc}`
}

async function streamSlice(db: DiDb, res: ExpressResponse, path: string, start: number, end: number): Promise<void> {
  for (let off = start; off <= end; off += CHUNK) {
    if (res.destroyed || res.writableEnded) return
    const len = Math.min(CHUNK, end - off + 1)
    const r = await q(db, `select substring(data from $2 for $3) as part from office.office_files where path = $1`, [path, off + 1, len], 20_000)
    const part = r.rows[0]?.part
    if (!Buffer.isBuffer(part)) throw new Error('slice')
    const ok = res.write(part)
    if (!ok && !res.destroyed) await new Promise<void>((resolve) => { res.once('drain', resolve); res.once('close', resolve) })
  }
}

export async function handleOfficeFile(req: ExpressRequest, res: ExpressResponse): Promise<void> {
  corsOpen(res)
  const sq = signedQuery(req)
  if (!sq) return sendJson(res, 400, { ok: false, code: 'BAD', error: '주소가 이상해요' })
  if (!verifyOfficeSig('f', sq.path, sq.exp, sq.name, sq.sig)) return sendJson(res, 403, { ok: false, code: 'SIG', error: '주소가 끝났거나 틀렸어요' })
  const db = getOfficeDb()
  if (!db) return sendJson(res, 503, { ok: false, code: 'DB', error: 'DB 설정이 없어요' })
  let meta: { mime: string; size: number; created: Date | null }
  try {
    const r = await q(db, `select mime, octet_length(data)::bigint as size, created_at from office.office_files where path = $1`, [sq.path])
    if (!r.rows[0]) return sendJson(res, 404, { ok: false, code: 'NOT_FOUND', error: '파일이 없어요' })
    meta = { mime: String(r.rows[0].mime ?? ''), size: Number(r.rows[0].size), created: r.rows[0].created_at instanceof Date ? r.rows[0].created_at : null }
  } catch (e) {
    console.warn('[office-chat] 파일 읽기 실패', pgCode(e) || (e as Error)?.name)
    return sendJson(res, 503, { ok: false, code: 'DB', error: '파일을 읽지 못했어요' })
  }
  const left = Math.max(0, sq.exp - Math.floor(Date.now() / 1000))
  res.removeHeader('Content-Security-Policy')
  res.removeHeader('X-Frame-Options')
  res.setHeader('Content-Type', inlineSafeMime(meta.mime) ? baseMime(meta.mime) : 'application/octet-stream')
  res.setHeader('X-Content-Type-Options', 'nosniff')
  res.setHeader('Cache-Control', `private, max-age=${Math.min(3600, left)}, no-transform`)
  res.setHeader('Accept-Ranges', 'bytes')
  if (meta.created) res.setHeader('Last-Modified', meta.created.toUTCString())
  if (sq.name) res.setHeader('Content-Disposition', contentDisposition(sq.name))
  const range = parseRange(str(req.headers.range) || undefined, meta.size)
  if (range === 'bad') {
    res.status(416)
    res.setHeader('Content-Range', `bytes */${meta.size}`)
    res.end()
    return
  }
  const start = range ? range.start : 0
  const end = range ? range.end : meta.size - 1
  res.status(range ? 206 : 200)
  if (range) res.setHeader('Content-Range', `bytes ${start}-${end}/${meta.size}`)
  res.setHeader('Content-Length', String(meta.size === 0 ? 0 : end - start + 1))
  if (req.method === 'HEAD' || meta.size === 0) { res.end(); return }
  try {
    await streamSlice(db, res, sq.path, start, end)
    if (!res.writableEnded) res.end()
  } catch (e) {
    console.warn('[office-chat] 파일 보내기 끊김', pgCode(e) || (e as Error)?.name)
    res.destroy()
  }
}
