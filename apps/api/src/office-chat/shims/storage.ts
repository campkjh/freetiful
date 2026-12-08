/**
 * 사내 채팅 파일 저장소 — 원라인 storage.ts(Supabase 비공개 버킷 office-chat) 자리. 프리티풀은 DB(office.office_files, bytea)에 둔다.
 * 비공개 — 읽기·올리기 모두 **HMAC 서명 짧은 주소**로만(열쇠 = sha256('office-file:' + JWT_SECRET)).
 *  · signedUpload(path) → { token, signedUrl } — signedUrl = {ORIGIN}/api/v1/office-chat/upload?p=&e=&s= (PUT · 본문 = 파일 원본 · Content-Type = 파일 mime · 2시간)
 *  · signedUrls(paths, 초) / signedDownload(path, 초, 이름) → {ORIGIN}/api/v1/office-chat/file?p=&e=&s=(&d=이름 → attachment)
 *    끝 시각은 10분 칸으로 올림 — 같은 파일 주소가 폴마다 바뀌지 않아 브라우저 캐시가 먹는다(기간은 늘 요청한 초 이상).
 *  · download(path) → 바이트 + 저장된 mime(이미지 AI 분석) · objectMime(path) → 올릴 때 적힌 Content-Type · ensureBucket = 할 일 없음
 * ORIGIN = env OFFICE_PUBLIC_API_ORIGIN(기본 Railway 직접 도메인 — Vercel 다시 쓰기는 50MB 본문을 못 나른다).
 * HTTP 쪽(검사·Range·헤더) = ../file-server.ts.
 */
import { createHash, createHmac, timingSafeEqual } from 'node:crypto'
import { q, type DiDb } from './db'
import type { OfficeStorage } from '../lib/server'

export const OFFICE_DEFAULT_PUBLIC_ORIGIN = 'https://affectionate-smile-production-6535.up.railway.app'
/** 올리기 주소 기간 — Supabase 서명 업로드 주소와 같은 2시간 */
export const OFFICE_UPLOAD_URL_SECONDS = 2 * 3600
/** 읽기 주소 끝 시각 올림 칸(초) */
const EXP_BUCKET_SEC = 600

export type OfficeSigOp = 'u' | 'f'

export function officePublicOrigin(env: Record<string, string | undefined> = process.env): string {
  const raw = String(env.OFFICE_PUBLIC_API_ORIGIN ?? '').replace(/\\n/g, '').trim().replace(/\/+$/, '')
  return /^https?:\/\/[^\s/]+$/i.test(raw) ? raw : OFFICE_DEFAULT_PUBLIC_ORIGIN
}

function secretOf(env: Record<string, string | undefined>): Buffer | null {
  const jwt = String(env.JWT_SECRET ?? '').replace(/\\n/g, '').trim()
  return jwt ? createHash('sha256').update(`office-file:${jwt}`, 'utf8').digest() : null
}

function sigOf(secret: Buffer, op: OfficeSigOp, path: string, exp: number, name: string): string {
  return createHmac('sha256', secret).update(`${op}\n${path}\n${exp}\n${name}`, 'utf8').digest('base64url')
}

/** 서명 확인 — 맞고 안 끝났으면 true(시각 비교는 초) */
export function verifyOfficeSig(op: OfficeSigOp, path: string, exp: number, name: string, sig: string, env: Record<string, string | undefined> = process.env): boolean {
  const secret = secretOf(env)
  if (!secret || !path || !Number.isInteger(exp) || !sig) return false
  if (exp < Math.floor(Date.now() / 1000)) return false
  const want = Buffer.from(sigOf(secret, op, path, exp, name))
  const got = Buffer.from(sig)
  return want.length === got.length && timingSafeEqual(want, got)
}

function signedUrlOf(origin: string, secret: Buffer, op: OfficeSigOp, path: string, exp: number, name = ''): string {
  const route = op === 'u' ? 'upload' : 'file'
  const d = name ? `&d=${encodeURIComponent(name)}` : ''
  return `${origin}/api/v1/office-chat/${route}?p=${encodeURIComponent(path)}&e=${exp}&s=${sigOf(secret, op, path, exp, name)}${d}`
}

const readExp = (seconds: number) => {
  const want = Math.floor(Date.now() / 1000) + Math.max(1, Math.floor(seconds))
  return Math.ceil(want / EXP_BUCKET_SEC) * EXP_BUCKET_SEC
}

/** 저장소 — JWT_SECRET 이 없으면(서명 열쇠 없음) null = 파일 기능 꺼짐(원라인: Supabase env 없음과 같다) */
export function getOfficeStorage(db: DiDb | null, env: Record<string, string | undefined> = process.env): OfficeStorage | null {
  const secret = secretOf(env)
  if (!secret || !db) return null
  const origin = officePublicOrigin(env)
  return {
    async ensureBucket() { /* DB 표 — 만들 것 없음 */ },
    async signedUpload(path) {
      const exp = Math.floor(Date.now() / 1000) + OFFICE_UPLOAD_URL_SECONDS
      const signedUrl = signedUrlOf(origin, secret, 'u', path, exp)
      return { token: new URL(signedUrl).searchParams.get('s') ?? '', signedUrl }
    },
    async signedUrls(paths, seconds) {
      const exp = readExp(seconds)
      const out = new Map<string, string>()
      for (const p of paths) if (p) out.set(p, signedUrlOf(origin, secret, 'f', p, exp))
      return out
    },
    async signedDownload(path, seconds, name) {
      return signedUrlOf(origin, secret, 'f', path, readExp(seconds), String(name ?? '').slice(0, 200) || 'file')
    },
    async objectMime(path) {
      const r = await q(db, `select mime from office.office_files where path = $1`, [path])
      return r.rows[0] ? String(r.rows[0].mime) : null
    },
    async download(path) {
      const r = await q(db, `select mime, data from office.office_files where path = $1`, [path], 20_000)
      const x = r.rows[0]
      if (!x || !Buffer.isBuffer(x.data)) return null
      return { bytes: x.data, mime: String(x.mime || 'application/octet-stream') }
    },
  }
}
