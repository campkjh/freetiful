/**
 * 워크스페이스 사진·영상(261221 사장 "이미지나 영상 같은 거 폴더도 워크스페이스에 등록하고 볼 수 있게").
 *  · 직함에 드라이브 폴더를 '사진첩'(office_ws_sources.kind = 'media')으로 넣으면 안의 사진·영상을 앱에서 본다(시트 찾기·캘린더와는 따로).
 *  · 구글 = 다리(Apps Script)의 'token' — 다리 계정(업무용)의 OAuth 토큰(drive.readonly)으로 서버가 Drive REST v3 를 바로 부른다.
 *    토큰은 서버 메모리에만(45분) · 로그·화면·주소에 안 싣는다 · 401 이면 한 번 새로 받는다.
 *  · 목록 = files.list(폴더 바로 아래 · 폴더·사진·영상·폴더 바로가기만 · 폴더 먼저 · 이름 자연순 · 120개씩 · 다음 쪽 = Drive pageToken) — 60초 메모리 보관.
 *  · 작은 그림 = Drive thumbnailLink(구글 그림 서버 · 크기 =sN)를 화면이 바로 · 안 되면 서버 대리(v=t).
 *  · 원본·영상 = 서명 주소 GET /api/v1/office-chat/ws-media?i=&v=f|d|t&e=&s= — 서버가 alt=media 를 Range 그대로 흘린다(workspace-media-http.ts).
 *    서명 열쇠 = sha256('office-ws-media:' + JWT_SECRET) · 끝 시각 = 하루 칸(같은 날엔 같은 주소 → 브라우저 캐시).
 *  · 하위 폴더 = 폴더 열쇠(HMAC(source_id · folder_id)) — 화면이 사진첩 밖 폴더를 마음대로 못 연다.
 */
import { createHash, createHmac, timingSafeEqual } from 'node:crypto'
import { callBridge, BridgeError, type BridgeSettings } from './workspace-bridge'
import { officePublicOrigin } from './shims/storage'

const API = 'https://www.googleapis.com/drive/v3'
const FOLDER = 'application/vnd.google-apps.folder'
const SHORTCUT = 'application/vnd.google-apps.shortcut'
export const DRIVE_ID_RX = /^[A-Za-z0-9_-]{10,200}$/

// ── 토큰(서버 메모리만) ───────────────────────────────────────────────────────

const TOKEN_MS = 45 * 60_000
const tokens = new Map<string, { v: string; until: number }>()
const tokenWait = new Map<string, Promise<string>>()

async function driveToken(br: BridgeSettings, fresh = false): Promise<string> {
  const have = tokens.get(br.url)
  if (!fresh && have && have.until > Date.now()) return have.v
  const wait = tokenWait.get(br.url)
  if (wait) return wait
  const p = callBridge<{ token?: unknown }>(br, 'token', {}, 30_000)
    .then((r) => {
      const v = typeof r.token === 'string' ? r.token : ''
      if (v.length < 20) throw new BridgeError('BRIDGE_OLD', '구글 다리를 새 버전으로 배포해 주세요(사진·영상)')
      tokens.set(br.url, { v, until: Date.now() + TOKEN_MS })
      return v
    })
    .catch((e) => {
      if (e instanceof BridgeError && /UNKNOWN_OP/i.test(`${e.code} ${e.message}`)) throw new BridgeError('BRIDGE_OLD', '구글 다리를 새 버전으로 배포해 주세요(사진·영상)')
      throw e
    })
    .finally(() => tokenWait.delete(br.url))
  tokenWait.set(br.url, p)
  return p
}

/** Drive 부르기 — 토큰을 붙이고, 401 이면 토큰을 새로 받아 한 번 더 */
export async function driveFetch(br: BridgeSettings, pathOrUrl: string, init: { headers?: Record<string, string>; signal?: AbortSignal } = {}): Promise<Response> {
  const url = pathOrUrl.startsWith('https://') ? pathOrUrl : `${API}${pathOrUrl}`
  const go = async (fresh: boolean) => fetch(url, { headers: { ...init.headers, Authorization: `Bearer ${await driveToken(br, fresh)}` }, signal: init.signal, redirect: 'follow' })
  let res = await go(false)
  if (res.status === 401) {
    await res.body?.cancel().catch(() => {})
    res = await go(true)
  }
  return res
}

export function driveError(status: number, body: unknown): BridgeError {
  const err = (body as { error?: { message?: unknown; errors?: Array<{ reason?: unknown }> } } | null)?.error
  const reason = `${String(err?.errors?.[0]?.reason ?? '')} ${String(err?.message ?? '')}`
  if (status === 404) return new BridgeError('NOT_FOUND', '드라이브에서 찾지 못했어요 — 지워졌거나 옮겨졌을 수 있어요')
  if (status === 403 && /accessNotConfigured|SERVICE_DISABLED|has not been used/i.test(reason)) return new BridgeError('DRIVE_API', '구글 드라이브 API 가 꺼져 있어요 — 다리 프로젝트에서 켜 주세요')
  if (status === 403 && /rateLimit|userRateLimit|quota/i.test(reason)) return new BridgeError('DRIVE_BUSY', '구글 드라이브가 잠깐 바빠요 — 잠시 뒤 다시')
  if (status === 403) return new BridgeError('NO_ACCESS', '이 폴더를 볼 권한이 없어요')
  if (status === 429) return new BridgeError('DRIVE_BUSY', '구글 드라이브가 잠깐 바빠요 — 잠시 뒤 다시')
  return new BridgeError('DRIVE_ERROR', `구글 드라이브 오류(${status})`)
}

export async function driveJson<T>(br: BridgeSettings, path: string, ms = 25_000): Promise<T> {
  const ctl = new AbortController()
  const timer = setTimeout(() => ctl.abort(), ms)
  try {
    const res = await driveFetch(br, path, { signal: ctl.signal })
    const body = await res.json().catch(() => null)
    if (!res.ok) throw driveError(res.status, body)
    return body as T
  } catch (e) {
    if ((e as Error)?.name === 'AbortError') throw new BridgeError('DRIVE_SLOW', '구글 드라이브가 늦어요 — 잠시 뒤 다시')
    throw e
  } finally {
    clearTimeout(timer)
  }
}

// ── 서명(원본·영상 주소 · 폴더 열쇠) ─────────────────────────────────────────

export type MediaVariant = 'f' | 'd' | 't'
const DAY = 86_400

function keyOf(env: Record<string, string | undefined> = process.env): Buffer | null {
  const jwt = String(env.JWT_SECRET ?? '').replace(/\\n/g, '').trim()
  return jwt ? createHash('sha256').update(`office-ws-media:${jwt}`, 'utf8').digest() : null
}
const sigOf = (key: Buffer, v: MediaVariant, id: string, exp: number) => createHmac('sha256', key).update(`wsm\n${v}\n${id}\n${exp}`, 'utf8').digest('base64url')
const sameStr = (a: string, b: string) => {
  const x = Buffer.from(a)
  const y = Buffer.from(b)
  return x.length === y.length && timingSafeEqual(x, y)
}

/** 원본·영상·대리 그림 주소 — 끝 시각은 하루 칸으로 올림(늘 6시간 이상 남는다) · 열쇠가 없으면 '' */
export function mediaUrl(v: MediaVariant, id: string): string {
  const key = keyOf()
  if (!key || !DRIVE_ID_RX.test(id)) return ''
  const exp = Math.ceil((Math.floor(Date.now() / 1000) + 6 * 3600) / DAY) * DAY
  return `${officePublicOrigin()}/api/v1/office-chat/ws-media?i=${id}&v=${v}&e=${exp}&s=${sigOf(key, v, id, exp)}`
}

export function verifyMediaSig(v: string, id: string, exp: number, sig: string): v is MediaVariant {
  const key = keyOf()
  if (!key || (v !== 'f' && v !== 'd' && v !== 't') || !DRIVE_ID_RX.test(id) || !Number.isInteger(exp) || !sig) return false
  if (exp < Math.floor(Date.now() / 1000) || exp > Math.floor(Date.now() / 1000) + 3 * DAY) return false
  return sameStr(sigOf(key, v, id, exp), sig)
}

/** 사진첩 안 하위 폴더 열쇠 — 그 사진첩(source)에서 받은 폴더만 열린다 */
export function folderToken(sourceId: string, folderId: string): string {
  const key = keyOf()
  return key ? createHmac('sha256', key).update(`wsf\n${sourceId}\n${folderId}`, 'utf8').digest('base64url').slice(0, 32) : ''
}
export function verifyFolderToken(sourceId: string, folderId: string, token: string): boolean {
  const want = folderToken(sourceId, folderId)
  return !!want && !!token && sameStr(want, token)
}

// ── 목록 ─────────────────────────────────────────────────────────────────────

type DriveFile = {
  id: string; name?: string; mimeType?: string; size?: string; thumbnailLink?: string; createdTime?: string
  imageMediaMetadata?: { time?: string }
  videoMediaMetadata?: { durationMillis?: string }
  shortcutDetails?: { targetId?: string; targetMimeType?: string }
}
export type MediaItem = {
  id: string; name: string; kind: 'image' | 'video'; mime: string; size: number; at: string | null
  /** 영상 길이(초) */
  dur: number | null
  /** 구글 그림 서버 작은 그림(격자 · 없으면 null) */
  thumb: string | null
  /** 크게 보기 그림(사진 = 구글 그림 서버 큰 크기 · 없으면 원본 대리) */
  view: string | null
  /** 원본(영상 재생 · Range) */
  src: string
  /** 내려받기(attachment) */
  dl: string
  /** 작은 그림 대리(구글 그림이 안 뜰 때) */
  tp: string
}
export type MediaFolder = { id: string; name: string; ft: string }
export type MediaPage = { folders: MediaFolder[]; items: MediaItem[]; next: string | null }

/** thumbnailLink 크기 바꾸기 — '…=s220' · '…&sz=s220' 꼴 */
export function sizedThumb(link: string | undefined | null, px: number): string | null {
  if (!link || !/^https:\/\//.test(link)) return null
  if (/=s\d+(-[a-z0-9-]+)?$/i.test(link)) return link.replace(/=s\d+(-[a-z0-9-]+)?$/i, `=s${px}`)
  if (/([?&])sz=s\d+/.test(link)) return link.replace(/([?&])sz=s\d+/, `$1sz=s${px}`)
  return link
}

const mediaKind = (mime: string): 'image' | 'video' | null => (mime.startsWith('image/') ? 'image' : mime.startsWith('video/') ? 'video' : null)
const inParents = (folderId: string) =>
  encodeURIComponent(`'${folderId}' in parents and trashed = false and (mimeType = '${FOLDER}' or mimeType = '${SHORTCUT}' or mimeType contains 'image/' or mimeType contains 'video/')`)

function itemOf(f: DriveFile): MediaItem | null {
  const mime = String(f.mimeType ?? '')
  const kind = mediaKind(mime)
  if (!kind || !DRIVE_ID_RX.test(f.id)) return null
  const dur = Number(f.videoMediaMetadata?.durationMillis)
  const thumb = sizedThumb(f.thumbnailLink, 400)
  return {
    id: f.id,
    name: String(f.name ?? '').slice(0, 300),
    kind,
    mime,
    size: Number(f.size) || 0,
    at: f.imageMediaMetadata?.time ? String(f.imageMediaMetadata.time) : f.createdTime ?? null,
    dur: Number.isFinite(dur) && dur > 0 ? Math.round(dur / 1000) : null,
    thumb,
    view: kind === 'image' ? sizedThumb(f.thumbnailLink, 2048) ?? mediaUrl('f', f.id) : thumb ? sizedThumb(f.thumbnailLink, 1280) : null,
    src: mediaUrl('f', f.id),
    dl: mediaUrl('d', f.id),
    tp: mediaUrl('t', f.id),
  }
}
function folderOf(sourceId: string, f: DriveFile): MediaFolder | null {
  const id = f.mimeType === FOLDER ? f.id : f.mimeType === SHORTCUT && f.shortcutDetails?.targetMimeType === FOLDER ? String(f.shortcutDetails.targetId ?? '') : ''
  return id && DRIVE_ID_RX.test(id) ? { id, name: String(f.name ?? '').slice(0, 300), ft: folderToken(sourceId, id) } : null
}

const LIST_MS = 60_000
const listCache = new Map<string, { at: number; v: Promise<MediaPage> }>()
function remember<T>(map: Map<string, { at: number; v: Promise<T> }>, key: string, ttl: number, max: number, make: () => Promise<T>): Promise<T> {
  const have = map.get(key)
  if (have && Date.now() - have.at < ttl) return have.v
  const v = make()
  map.set(key, { at: Date.now(), v })
  v.catch(() => { if (map.get(key)?.v === v) map.delete(key) })
  if (map.size > max) for (const [k, x] of map) { if (Date.now() - x.at >= ttl || map.size > max) map.delete(k); if (map.size <= max * 0.8) break }
  return v
}

const LIST_FIELDS = encodeURIComponent('nextPageToken,files(id,name,mimeType,size,thumbnailLink,createdTime,imageMediaMetadata(time),videoMediaMetadata(durationMillis),shortcutDetails(targetId,targetMimeType))')

/** 폴더 바로 아래 — 폴더 먼저 · 이름 자연순 · 120개씩 */
export function mediaPage(br: BridgeSettings, sourceId: string, folderId: string, cursor: string | null): Promise<MediaPage> {
  return remember(listCache, `${folderId}|${cursor ?? ''}|${sourceId}`, LIST_MS, 400, async () => {
    const page = cursor ? `&pageToken=${encodeURIComponent(cursor)}` : ''
    const r = await driveJson<{ files?: DriveFile[]; nextPageToken?: string }>(br,
      `/files?q=${inParents(folderId)}&orderBy=${encodeURIComponent('folder,name_natural')}&pageSize=120&fields=${LIST_FIELDS}&supportsAllDrives=true&includeItemsFromAllDrives=true${page}`)
    const folders: MediaFolder[] = []
    const items: MediaItem[] = []
    for (const f of r.files ?? []) {
      const fo = folderOf(sourceId, f)
      if (fo) { folders.push(fo); continue }
      const it = itemOf(f)
      if (it) items.push(it)
    }
    return { folders, items, next: r.nextPageToken ? String(r.nextPageToken) : null }
  })
}

// ── 사진첩 요약(직함 홈 줄) ────────────────────────────────────────────────

export type MediaAlbum = { source_id: string; images: number; videos: number; folders: number; covers: string[]; more: boolean; error: string | null }
const ALBUM_MS = 5 * 60_000
const albumCache = new Map<string, { at: number; v: Promise<Omit<MediaAlbum, 'source_id' | 'error'>> }>()

async function countIn(br: BridgeSettings, folderId: string, maxPages: number) {
  let images = 0, videos = 0, folders = 0, more = false
  const covers: string[] = []
  const subs: string[] = []
  let cursor = ''
  for (let i = 0; i < maxPages; i++) {
    const r = await driveJson<{ files?: DriveFile[]; nextPageToken?: string }>(br,
      `/files?q=${inParents(folderId)}&pageSize=1000&fields=${encodeURIComponent('nextPageToken,files(id,mimeType,thumbnailLink,shortcutDetails(targetId,targetMimeType))')}&orderBy=${encodeURIComponent('folder,name_natural')}&supportsAllDrives=true&includeItemsFromAllDrives=true${cursor ? `&pageToken=${encodeURIComponent(cursor)}` : ''}`)
    for (const f of r.files ?? []) {
      const mime = String(f.mimeType ?? '')
      if (mime === FOLDER || (mime === SHORTCUT && f.shortcutDetails?.targetMimeType === FOLDER)) { folders++; if (subs.length < 3) subs.push(mime === FOLDER ? f.id : String(f.shortcutDetails?.targetId ?? '')); continue }
      const k = mediaKind(mime)
      if (k === 'image') images++
      else if (k === 'video') videos++
      if (k && covers.length < 4) { const t = sizedThumb(f.thumbnailLink, 300); if (t) covers.push(t) }
    }
    cursor = r.nextPageToken ? String(r.nextPageToken) : ''
    if (!cursor) break
    if (i === maxPages - 1) more = true
  }
  return { images, videos, folders, covers, more, subs }
}

export async function mediaAlbums(br: BridgeSettings, sources: Array<{ id: string; drive_id: string }>): Promise<MediaAlbum[]> {
  return Promise.all(sources.map(async (s) => {
    try {
      const v = await remember(albumCache, s.drive_id, ALBUM_MS, 200, async () => {
        const top = await countIn(br, s.drive_id, 5)
        // 바로 아래에 사진이 없고 폴더만 있으면 — 첫 하위 폴더들에서 표지를 빌린다
        for (const sub of top.subs) {
          if (top.covers.length >= 4) break
          if (!DRIVE_ID_RX.test(sub)) continue
          const inner = await countIn(br, sub, 1).catch(() => null)
          for (const c of inner?.covers ?? []) if (top.covers.length < 4) top.covers.push(c)
        }
        return { images: top.images, videos: top.videos, folders: top.folders, covers: top.covers, more: top.more }
      })
      return { source_id: s.id, ...v, error: null }
    } catch (e) {
      return { source_id: s.id, images: 0, videos: 0, folders: 0, covers: [], more: false, error: e instanceof BridgeError ? e.message : '드라이브를 읽지 못했어요' }
    }
  }))
}

/** 폴더 이름(바로가기로 하위 폴더를 바로 열 때 머리 제목) — 30분 보관 */
const titleCache = new Map<string, { at: number; v: Promise<string> }>()
export function folderTitle(br: BridgeSettings, folderId: string): Promise<string> {
  return remember(titleCache, folderId, 30 * 60_000, 500, async () => String((await driveJson<{ name?: string }>(br, `/files/${folderId}?fields=name&supportsAllDrives=true`, 15_000)).name ?? ''))
}

/** 사진첩을 빼거나 새로 넣을 때 요약 보관본 비우기 */
export function forgetAlbum(driveId: string) {
  albumCache.delete(driveId)
}
