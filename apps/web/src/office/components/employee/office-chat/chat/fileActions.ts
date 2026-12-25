'use client'

/**
 * 파일 받기·열기 손잡이(261116 사장: "파일이 다운로드가 안되는데 (채팅에서)") — 미리보기(FilePreview)·사진 보기(ImageViewer)가 같이 쓴다.
 *
 * iOS 앱(OnelineApp WKWebView, 네이티브는 안 고친다)에서 알아낸 것:
 *  · location.href = 받기 주소(attachment)는 **조용히 아무 일도 안 한다**(옛 download() 가 이랬다) · a[download] 이동은 앱이 취소한다.
 *  · window.open(https 다른 호스트, '_blank') 은 앱이 **사파리로** 연다(사파리는 PDF·엑셀·PPT·워드를 바로 보여 주고 저장도 된다) —
 *    단 탭 안에서 **await 없이 바로** 불러야 한다. 그래서 주소는 판이 열릴 때 미리 받아 두고(서명 5분) 4분마다·화면 복귀 때 새로 받는다.
 *  · navigator.share({files}) 는 앱에서도 된다(saveTextFile 선례) — 역시 탭 안에서 바로. 그래서 파일 바이트도 미리 받아 둔다(30MB 까지).
 * 그래서 save()·openExternal() 은 **동기** — 탭 손잡이에서 바로 부른다(그 안에 await 없음).
 *
 * 안드 앱(OnelineApp WebView, 리뷰 고침): onCreateWindow 가 없어 window.open 이 null · navigator.share 도 없다 · 받기(DownloadListener)도 없다.
 *  → 받기·열기 모두 intent://…#Intent;scheme=https;…;end 로 location.href — 앱 shouldOverrideUrlLoading 이 기본 브라우저(크롬)로 넘긴다
 *    (크롬이 받기 주소는 한글 이름 그대로 내려받고, 바로 보기 주소는 보여 준다). 못 열면 앱이 'oneline:openExternal'{opened:false} 로 알려 준다.
 * 받기 주소는 서명 5분 — 4분 40초 넘은 것은 쓰지 않고 새로 받으며 '잠시 뒤 다시'(옛 주소로 사파리를 열면 InvalidJWT 오류 화면, 리뷰 고침).
 * 받은 바이트로 만드는 Blob·File 종류 = safeBlobType(래스터 그림은 앞머리로 · 위험한 꼴은 octet-stream) — 적힌 mime 을 그대로 쓰지 않는다(리뷰 고침).
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { appShell } from '@/office/lib/account-factory/xlsx'
import { officeCall } from '@/office/lib/office-chat/client'
import type { OfficeMessage } from '@/office/lib/office-chat/contract'
import { androidIntentUrl, externalUrlFor, PREVIEW_MAX_BYTES, safeBlobType, type AppShell } from '@/office/lib/office-chat/file-kind'
import { nativeGlassAvailable } from '@/office/lib/native-glass/useNativeGlass'
import { deskDownload, deskHost } from '@/lib/desk/env'

/** inlineOpen = 서버가 저장소에 적힌 종류를 보고 '바로 보기 주소를 화면에 띄워도 됨'(inline_safe)이라 한 것 */
export type FileLinks = { inline: string | null; download: string | null; inlineOpen: boolean; at: number }
export type BytesState = { state: 'idle' | 'loading' | 'done' | 'error' | 'skipped'; loaded: number; total: number; blob: Blob | null }

/** 받기 주소 5분 — 4분마다 새로 받는다(탭할 때 늘 살아 있게) */
const REFRESH_MS = 4 * 60_000
/** 이보다 오래된 주소는 새로 받기 시작 */
const STALE_MS = 4 * 60_000 + 40_000
/** 받기 주소(서명 300초) — 이보다 오래되면 쓰지 않는다(여는 사이 끊기지 않게 20초 여유) */
const DOWNLOAD_OK_MS = 280_000
/** 바로 보기 주소(서명 3600초) */
const INLINE_OK_MS = 3_540_000

/** 원라인 앱인가 — 네이티브 유리 통로(iOS 26.11+)가 있으면 iOS 앱, 아니면 앱 판정 선례(webkit.messageHandlers · window.Android) */
export function officeShell(): AppShell {
  if (typeof window === 'undefined') return 'browser'
  if (nativeGlassAvailable()) return 'ios-app'
  return appShell()
}

const isTouch = () => typeof window !== 'undefined' && typeof window.matchMedia === 'function' && window.matchMedia('(pointer: coarse)').matches

/** opts.staticUrl = 공개 주소(가게 채팅 사진 — 261118): 사내 file_url 을 부르지 않고 그 주소로 받기·바로 보기 */
export function useFileActions(employeeId: string, m: OfficeMessage, opts: { toast: (t: string) => void; fetchBytes?: boolean; staticUrl?: string }) {
  const att = m.attachment
  const name = att?.name || 'file'
  const mime = att?.mime || 'application/octet-stream'
  const size = att?.size ?? 0
  const [shell] = useState<AppShell>(() => officeShell())
  const [touch] = useState(() => isTouch())
  const [links, setLinks] = useState<FileLinks | null>(null)
  const [linkError, setLinkError] = useState<string | null>(null)
  const [bytes, setBytes] = useState<BytesState>({ state: 'idle', loaded: 0, total: size, blob: null })
  /** 바이트를 받을 주소 — 처음 받은 바로 보기 주소로 한 번만(4분마다 주소가 새로 와도 다시 받지 않는다) */
  const [bytesUrl, setBytesUrl] = useState<string | null>(null)
  const linksRef = useRef<FileLinks | null>(null)
  const loadingLinks = useRef(false)
  const toastRef = useRef(opts.toast)
  useEffect(() => { toastRef.current = opts.toast })

  const staticUrl = opts.staticUrl
  const loadLinks = useCallback(async () => {
    if (staticUrl) {
      const next: FileLinks = { inline: staticUrl, download: staticUrl, inlineOpen: true, at: Date.now() }
      linksRef.current = next
      setLinks(next)
      setBytesUrl((u) => u ?? staticUrl)
      setLinkError(null)
      return
    }
    if (loadingLinks.current) return
    loadingLinks.current = true
    try {
      const r = await officeCall<{ inline_url: string; download_url: string; inline_safe?: boolean }>(employeeId, 'file_url', { id: m.id, mode: 'preview' })
      if (r.data?.ok && (r.data.inline_url || r.data.download_url)) {
        const next: FileLinks = { inline: r.data.inline_url ?? null, download: r.data.download_url ?? null, inlineOpen: r.data.inline_safe === true, at: Date.now() }
        linksRef.current = next
        setLinks(next)
        setBytesUrl((u) => u ?? next.inline ?? next.download)
        setLinkError(null)
      } else if (!linksRef.current) setLinkError(r.data?.error ?? '파일 주소를 받지 못했어요')
    } finally {
      loadingLinks.current = false
    }
  }, [employeeId, m.id, staticUrl])

  // 열 때 한 번 + 4분마다 + 화면으로 돌아올 때(백그라운드에선 타이머가 늦게 돈다)
  useEffect(() => {
    if (!att || att.kind === 'gif') return
    void loadLinks()
    const t = window.setInterval(() => void loadLinks(), REFRESH_MS)
    const vis = () => { if (document.visibilityState === 'visible' && (!linksRef.current || Date.now() - linksRef.current.at > REFRESH_MS - 30_000)) void loadLinks() }
    document.addEventListener('visibilitychange', vis)
    return () => { window.clearInterval(t); document.removeEventListener('visibilitychange', vis) }
  }, [att, loadLinks])

  // 파일 바이트(공유 시트·미리보기) — 30MB 까지 · 닫으면 끊는다 · 크기를 속여도 상한에서 멈춘다
  const wantBytes = opts.fetchBytes !== false
  useEffect(() => {
    if (!wantBytes || !bytesUrl) return
    const ctrl = new AbortController()
    let alive = true
    void (async () => {
      await Promise.resolve()
      if (!alive) return
      if (size > PREVIEW_MAX_BYTES) { setBytes({ state: 'skipped', loaded: 0, total: size, blob: null }); return }
      setBytes({ state: 'loading', loaded: 0, total: size, blob: null })
      try {
        const res = await fetch(bytesUrl, { signal: ctrl.signal })
        if (!res.ok) throw new Error(String(res.status))
        const total = Number(res.headers.get('content-length')) || size
        if (total > PREVIEW_MAX_BYTES) { ctrl.abort(); if (alive) setBytes({ state: 'skipped', loaded: 0, total, blob: null }); return }
        const reader = res.body?.getReader()
        if (!reader) {
          const raw = await res.blob()
          // 응답 종류(저장소에 적힌 것)를 그대로 두지 않는다 — 앞머리로 다시 정한다
          const b = new Blob([raw], { type: safeBlobType(mime, new Uint8Array(await raw.slice(0, 32).arrayBuffer())) })
          if (alive) setBytes({ state: 'done', loaded: b.size, total: b.size, blob: b })
          return
        }
        const parts: Uint8Array[] = []
        let got = 0
        let last = 0
        for (;;) {
          const { done, value } = await reader.read()
          if (done) break
          parts.push(value)
          got += value.length
          if (got > PREVIEW_MAX_BYTES) { ctrl.abort(); if (alive) setBytes({ state: 'skipped', loaded: got, total, blob: null }); return }
          const now = Date.now()
          if (alive && now - last > 120) { last = now; setBytes({ state: 'loading', loaded: got, total: Math.max(total, got), blob: null }) }
        }
        const blob = new Blob(parts as BlobPart[], { type: safeBlobType(mime, headOf(parts, 32)) })
        if (alive) setBytes({ state: 'done', loaded: got, total: got, blob })
      } catch {
        if (alive && !ctrl.signal.aborted) setBytes((b) => ({ ...b, state: 'error', blob: null }))
      }
    })()
    return () => { alive = false; ctrl.abort() }
  }, [wantBytes, bytesUrl, size, mime])

  const file = useMemo(() => {
    if (!bytes.blob) return null
    try { return new File([bytes.blob], name, { type: bytes.blob.type || 'application/octet-stream' }) } catch { return null }
  }, [bytes.blob, name])

  /** 지금 써도 되는 주소만 — 오래된 받기 주소(5분 서명)는 빼고 새로 받기 시작. stale = 오래돼서 뺀 것이 있음 */
  const fresh = (): (FileLinks & { stale: boolean }) | null => {
    const l = linksRef.current
    if (!l) { void loadLinks(); toastRef.current('파일 주소를 받는 중이에요 — 잠시 뒤 다시 눌러 주세요'); return null }
    const age = Date.now() - l.at
    if (age > STALE_MS) void loadLinks()
    const download = age < DOWNLOAD_OK_MS ? l.download : null
    const inline = age < INLINE_OK_MS ? l.inline : null
    return { ...l, download, inline, stale: download !== l.download || inline !== l.inline }
  }
  const staleToast = () => toastRef.current('주소를 새로 받는 중이에요 — 잠시 뒤 다시 눌러 주세요')

  /** 다른 창(iOS 앱 = 사파리 · 안드 앱 = 기본 브라우저 · 브라우저 = 새 탭)으로 — 탭 안에서 바로 */
  const openUrl = (url: string): boolean => {
    if (shell === 'android-app') {
      const intent = androidIntentUrl(url)
      if (!intent) return false
      watchAndroidOpen(() => toastRef.current('브라우저를 열지 못했어요'))
      window.location.href = intent
      return true
    }
    const w = window.open(url, '_blank')
    if (w) { try { w.opener = null } catch { /* 다른 출처 */ } }
    return !!w || shell === 'ios-app' || !!deskHost() // PC 프로그램도 기본 브라우저로 넘기고 창은 안 돌려준다
  }

  /** [공유 · 저장] — 손가락 기기면 공유 시트(파일 그대로) · PC 면 내려받기 · 앱인데 공유가 안 되면 사파리로 */
  const save = () => {
    if (file && (shell !== 'browser' || touch)) {
      const nav = navigator as Navigator & { canShare?: (d: ShareData) => boolean }
      let can = false
      try { can = !!nav.share && !!nav.canShare?.({ files: [file] }) } catch { can = false }
      if (can) {
        nav.share({ files: [file], title: name }).catch((e: unknown) => {
          if (e instanceof Error && e.name === 'AbortError') return
          toastRef.current(shell === 'browser' ? '공유가 막혀 있어요' : '공유가 막혀 있어요 — [사파리에서 크게 보기]로 저장해 주세요')
        })
        return
      }
    }
    if (shell === 'browser') {
      // PC·폰 브라우저 — 이미 받은 바이트가 있으면 그걸로(한글 이름 그대로), 없으면 받기 주소(attachment)
      if (bytes.blob) {
        const url = URL.createObjectURL(bytes.blob)
        clickLink(url, name)
        window.setTimeout(() => URL.revokeObjectURL(url), 4000)
        return
      }
      const l = fresh()
      if (!l) return
      if (l.download) { if (!deskDownload(l.download)) clickLink(l.download) }
      else staleToast()
      return
    }
    // 앱 — 받기 주소를 바깥 브라우저로(iOS = 사파리 내려받기·바로 보기 · 안드 = 크롬 내려받기). location.href 받기는 앱에서 조용히 씹힌다
    const l = fresh()
    if (!l) return
    const url = l.download ?? (l.inlineOpen ? l.inline : null)
    if (url) {
      if (!openUrl(url)) toastRef.current('열지 못했어요')
      else if (shell === 'android-app') toastRef.current('브라우저에서 받아요')
    } else if (l.stale) staleToast()
    else if (bytes.state === 'loading') toastRef.current('파일을 받는 중이에요 — 잠시 뒤 다시 눌러 주세요')
    else toastRef.current('받을 수 있는 주소가 없어요')
  }

  /** [사파리에서 크게 보기] / [브라우저에서 열기] / [새 창에서 열기] */
  const openExternal = () => {
    const l = fresh()
    if (!l) return
    const url = externalUrlFor(name, mime, shell, l)
    if (!url) { if (l.stale) staleToast(); else toastRef.current('열 수 있는 주소가 없어요'); return }
    if (!openUrl(url)) toastRef.current(shell === 'browser' ? '새 창이 막혀 있어요 — 팝업을 허용해 주세요' : '열지 못했어요')
  }

  return {
    shell, touch, links, linkError, bytes, file, save, openExternal, reloadLinks: loadLinks,
    saveLabel: shell === 'browser' && !touch ? '저장' : '공유 · 저장',
    openLabel: shell === 'ios-app' ? '사파리에서 크게 보기' : shell === 'android-app' ? '브라우저에서 열기' : '새 창에서 열기',
  }
}

/** 받은 조각들의 앞머리 n 바이트(그림 종류 알아내기용) */
function headOf(parts: Uint8Array[], n: number): Uint8Array {
  const out = new Uint8Array(n)
  let o = 0
  for (const p of parts) {
    if (o >= n) break
    const take = Math.min(n - o, p.length)
    out.set(p.subarray(0, take), o)
    o += take
  }
  return out.subarray(0, o)
}

/** 안드 앱이 intent 를 못 열면(브라우저 없음 등) 'oneline:openExternal'{via:'navigation', opened:false} 를 보낸다 — 3초만 듣는다 */
function watchAndroidOpen(onFail: () => void) {
  const on = (e: Event) => {
    const d = (e as CustomEvent<{ via?: string; opened?: boolean; url?: string }>).detail
    if (d?.via !== 'navigation' || !String(d.url ?? '').startsWith('intent://')) return
    window.removeEventListener('oneline:openExternal', on)
    if (d.opened === false) onFail()
  }
  window.addEventListener('oneline:openExternal', on)
  window.setTimeout(() => window.removeEventListener('oneline:openExternal', on), 3000)
}

function clickLink(href: string, download?: string) {
  const a = document.createElement('a')
  a.href = href
  if (download) a.download = download
  a.rel = 'noopener'
  a.style.display = 'none'
  document.body.appendChild(a)
  a.click()
  a.remove()
}
