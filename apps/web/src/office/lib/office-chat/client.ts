/**
 * 사내 채팅·캘린더 — 화면 쪽 호출 도우미(브라우저 전용).
 * 프리티풀 이식(261208): 신원 = 프리티풀 로그인 접속 토큰(apiClient 가 Authorization 을 싣고 401 이면 토큰을 새로 받아 다시 보낸다).
 *  API = POST /api/v1/office-chat { action, … } (서버는 본문 employee_id·session_token 을 안 믿는다 — 안 보낸다).
 *  파일 = upload_url 이 준 서명 주소(signedUrl)에 PUT(Railway 직결 — 50MB 가 Vercel 을 못 지나간다).
 */
import axios from 'axios'
import { apiClient } from '@/lib/api/client'
import { getStoredPlayerId } from '@/office/lib/utils/onesignal'
import { OFFICE_FILE_MAX_BYTES, type OfficeAttachment } from './contract'
import { LEGACY_RECENT_KEY, recentFilesKey } from './recent-files'
import { isVideoFile, readVideoMeta } from './video'

export type OfficeCallResult<T> = { status: number; data: (T & { ok?: boolean; error?: string; code?: string }) | null }

/**
 * 보내기(send)에 이 기기 OneSignal id 를 싣는다 — 서버가 새 글·멘션 폰 알림에서 **이 기기 1대만** 뺀다(device_onesignal_id → exclude_onesignal_ids, 261119).
 * 종전엔 멘션 글만 실었다(MentionChip.mentionSendExtras). 이미 실려 있거나 id 가 없으면(웹·앱 브리지 전) 그대로.
 */
export function withSendDevice(action: string, params: Record<string, unknown>): Record<string, unknown> {
  if (action !== 'send' || typeof params.device_onesignal_id === 'string') return params
  let device: string | null = null
  try { device = getStoredPlayerId() } catch { /* 없어도 그만 */ }
  return device ? { ...params, device_onesignal_id: device } : params
}

export async function officeCall<T = Record<string, unknown>>(
  _employeeId: string,
  action: string,
  params: Record<string, unknown> = {},
  timeoutMs = 15_000,
): Promise<OfficeCallResult<T>> {
  try {
    const res = await apiClient.post('/api/v1/office-chat', { ...withSendDevice(action, params), action }, { timeout: timeoutMs })
    return { status: res.status, data: (res.data ?? null) as OfficeCallResult<T>['data'] }
  } catch (e) {
    if (axios.isAxiosError(e) && e.response) return { status: e.response.status, data: (e.response.data ?? null) as OfficeCallResult<T>['data'] }
    return { status: 0, data: null }
  }
}

/** 파일 올리기 — 서버가 준 서명 업로드 토큰으로 저장소에 바로(50MB 까지). 성공하면 send 에 넣을 첨부 꼴. */
export async function uploadOfficeFile(employeeId: string, file: File): Promise<OfficeAttachment> {
  if (file.size > OFFICE_FILE_MAX_BYTES) throw new Error(`${Math.round(OFFICE_FILE_MAX_BYTES / 1024 / 1024)}MB 까지 올릴 수 있어요`)
  // 동영상은 크기·길이 읽기를 올리기와 같이 시작한다(상한 4초 — 느린 디코더가 보내기를 막지 않게, 261116)
  const videoMeta = isVideoFile(file) ? readVideoMeta(file).catch(() => null) : null
  const r = await officeCall<{ path: string; token: string; signedUrl?: string }>(employeeId, 'upload_url', { name: file.name, size: file.size, mime: file.type })
  if (!r.data?.ok || !r.data.path || !r.data.signedUrl) throw new Error(r.data?.error ?? '업로드 주소를 못 받았어요')
  const put = await fetch(r.data.signedUrl, { method: 'PUT', body: file, headers: { 'Content-Type': file.type || 'application/octet-stream' } }).catch(() => null)
  if (!put || !put.ok) throw new Error('파일을 올리지 못했어요')
  const mime = file.type || 'application/octet-stream'
  const kind = mime.startsWith('image/') ? 'image' : 'file'
  const dims = kind === 'image' ? await imageDims(file) : videoMeta ? await videoMeta : null
  return { path: r.data.path, name: file.name || 'file', size: file.size, mime, kind, ...(dims ?? {}) }
}

/** 사진 픽셀 크기(방향 반영) — 못 읽으면(HEIC 를 못 그리는 브라우저 등) null. 3초 넘으면 포기 */
export function imageDims(file: Blob): Promise<{ w: number; h: number } | null> {
  if (typeof window === 'undefined' || typeof Image === 'undefined') return Promise.resolve(null)
  return new Promise((resolve) => {
    const url = URL.createObjectURL(file)
    const img = new Image()
    let settled = false
    const end = (v: { w: number; h: number } | null) => { if (settled) return; settled = true; URL.revokeObjectURL(url); resolve(v) }
    const t = window.setTimeout(() => end(null), 3000)
    img.onload = () => { window.clearTimeout(t); const w = img.naturalWidth, h = img.naturalHeight; end(w > 0 && h > 0 ? { w, h } : null) }
    img.onerror = () => { window.clearTimeout(t); end(null) }
    img.src = url
  })
}

export function fileSizeLabel(n: number): string {
  if (n < 1024) return `${n}B`
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(0)}KB`
  return `${(n / 1024 / 1024).toFixed(1)}MB`
}

/** 오전/오후 h:mm (KST) */
export function kstTime(isoText: string): string {
  const d = new Date(new Date(isoText).getTime() + 9 * 3600_000)
  const h = d.getUTCHours()
  const h12 = h % 12 === 0 ? 12 : h % 12
  return `${h < 12 ? '오전' : '오후'} ${h12}:${String(d.getUTCMinutes()).padStart(2, '0')}`
}

/** YYYY-MM-DD (KST) */
export function kstYmd(isoText: string | Date = new Date()): string {
  const t = (isoText instanceof Date ? isoText : new Date(isoText)).getTime()
  return new Date(t + 9 * 3600_000).toISOString().slice(0, 10)
}

const DOW = ['일', '월', '화', '수', '목', '금', '토']
/** 11월 15일 (일) */
export function ymdLabel(ymd: string): string {
  const d = new Date(`${ymd}T00:00:00Z`)
  return `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일 (${DOW[d.getUTCDay()]})`
}

export function newClientId(): string {
  try { return crypto.randomUUID() } catch { return `c-${Date.now()}-${Math.random().toString(36).slice(2, 10)}` }
}

// ── 2단계(00369 카톡형 채팅방) 화면 도우미 ─────────────────────────────────────────

/** 이 기기에서 최근에 보낸 파일(파일 시트 '최근에 보낸 파일') — 서버가 아니라 기기 기록(카톡처럼). 읽기·쓰기 실패해도 화면은 돈다. */
export type OfficeRecentFile = { name: string; size: number; mime: string; at: string; path: string; kind: 'image' | 'file'; w?: number; h?: number }
/** 계정마다 따로 — 열쇠·청소는 recent-files.ts(로그아웃도 같은 것을 부른다) */
const recentKey = recentFilesKey
const dropLegacyRecent = () => { try { window.localStorage.removeItem(LEGACY_RECENT_KEY) } catch { /* 무시 */ } }

export function readRecentFiles(employeeId: string): OfficeRecentFile[] {
  dropLegacyRecent()
  if (!employeeId) return []
  try {
    const raw = JSON.parse(window.localStorage.getItem(recentKey(employeeId)) ?? '[]') as unknown
    return Array.isArray(raw) ? (raw.filter((x) => x && typeof x === 'object' && typeof (x as OfficeRecentFile).name === 'string') as OfficeRecentFile[]).slice(0, 30) : []
  } catch { return [] }
}

export function rememberSentFile(employeeId: string, a: OfficeAttachment): void {
  // GIF(GIPHY)는 파일이 아니다 — 최근 파일·다시 보내기 목록에 넣지 않는다
  if (!employeeId || a.kind === 'gif') return
  try {
    const list = readRecentFiles(employeeId).filter((x) => x.path !== a.path)
    // 사진 크기도 같이 — '최근에 보낸 파일'에서 다시 보낼 때 크기가 빠지면 그 글은 받기 전까지 200×150 자리라 모두의 화면에서 들썩였다(리뷰)
    const dims = a.kind === 'image' && recentDim(a.w) && recentDim(a.h) ? { w: a.w, h: a.h } : {}
    list.unshift({ name: a.name, size: a.size, mime: a.mime, at: new Date().toISOString(), path: a.path, kind: a.kind === 'image' ? 'image' : 'file', ...dims })
    window.localStorage.setItem(recentKey(employeeId), JSON.stringify(list.slice(0, 30)))
  } catch { /* 저장 공간 없음 — 기록만 못 남긴다 */ }
}

const recentDim = (v: unknown): v is number => typeof v === 'number' && Number.isInteger(v) && v >= 1 && v <= 20000

/** 최근 파일 → 다시 보낼 첨부(사진이면 기억해 둔 크기까지) */
export function recentFileAttachment(f: OfficeRecentFile): OfficeAttachment {
  const dims = f.kind === 'image' && recentDim(f.w) && recentDim(f.h) ? { w: f.w, h: f.h } : {}
  return { path: f.path, name: f.name, size: f.size, mime: f.mime, kind: f.kind, ...dims }
}

export function clearRecentFiles(employeeId: string): void {
  try { window.localStorage.removeItem(recentKey(employeeId)) } catch { /* 무시 */ }
  dropLegacyRecent()
}

/** 글 파일(.txt) 내려받기 — 공유 시트가 있으면(앱 WebView) 그걸로, 없으면 a[download] */
export async function saveTextFile(name: string, text: string): Promise<'shared' | 'downloaded' | 'failed'> {
  const blob = new Blob([text], { type: 'text/plain;charset=utf-8' })
  try {
    const file = new File([blob], name, { type: 'text/plain' })
    const nav = navigator as Navigator & { canShare?: (d: ShareData) => boolean }
    if (nav.share && nav.canShare?.({ files: [file] })) { await nav.share({ files: [file], title: name }); return 'shared' }
  } catch (e) {
    if (e instanceof Error && e.name === 'AbortError') return 'failed'
  }
  try {
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = name
    document.body.appendChild(a)
    a.click()
    a.remove()
    window.setTimeout(() => URL.revokeObjectURL(url), 4000)
    return 'downloaded'
  } catch { return 'failed' }
}

/** 이미지(data URL) 공유·저장 — 캡처 */
export async function shareImage(dataUrl: string, name: string): Promise<'shared' | 'downloaded' | 'failed'> {
  try {
    const blob = await (await fetch(dataUrl)).blob()
    const file = new File([blob], name, { type: blob.type || 'image/png' })
    const nav = navigator as Navigator & { canShare?: (d: ShareData) => boolean }
    if (nav.share && nav.canShare?.({ files: [file] })) { await nav.share({ files: [file] }); return 'shared' }
  } catch (e) {
    if (e instanceof Error && e.name === 'AbortError') return 'failed'
  }
  try {
    const a = document.createElement('a')
    a.href = dataUrl
    a.download = name
    document.body.appendChild(a)
    a.click()
    a.remove()
    return 'downloaded'
  } catch { return 'failed' }
}

/** 글 복사 — 클립보드가 막힌 WebView 면 false */
export async function copyToClipboard(text: string): Promise<boolean> {
  try { await navigator.clipboard.writeText(text); return true } catch {
    try {
      const ta = document.createElement('textarea')
      ta.value = text
      ta.setAttribute('readonly', '')
      ta.style.cssText = 'position:fixed;left:-9999px;top:0;opacity:0'
      document.body.appendChild(ta)
      ta.select()
      const ok = document.execCommand('copy')
      ta.remove()
      return ok
    } catch { return false }
  }
}
