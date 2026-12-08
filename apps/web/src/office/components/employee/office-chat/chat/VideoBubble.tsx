'use client'

/**
 * 사내 채팅 **동영상**(261116 사장: "지금 영상 같은 경우는 파일처럼 나오는데 영상이 나오게끔 해줘") — 말풍선 · 목록 썸네일 · 전체 화면 보기.
 *
 * 판정·상자·길이 글자 = lib/office-chat/video.ts(순수). 저장 꼴은 첨부 kind 'file' 그대로라 옛 글도 동영상으로 그린다.
 *  · VideoBubble — 첫 장면(<video preload=metadata src=…#t=0.1 muted> — iOS·데스크톱이 재생 전에 첫 장면을 그린다) + 가운데 유리 재생 단추 + 오른쪽 아래 길이.
 *      상자 = 올릴 때 잰 w·h(사진과 같은 규칙) · 모르면 16:9 그대로(검은 띠 contain) — 메타데이터가 와도 상자가 안 바뀐다(목록 안 밀림).
 *      첫 장면을 못 그리면(디코더 없음 · 실패) 어두운 카드 + 필름 아이콘.
 *      첫 장면 <video> 는 스크롤 칸 기준 300px 안에 오면 붙이고 900px 밖으로 나가면 내린다(플레이어도 바로 놓음) · 화면 전체 동시 상한(안드로이드 24)(리뷰 2·3).
 *      누르면: iPhone·iPad = 기기 전체 화면 플레이어(playsinline 없음 + webkitEnterFullscreen) · 그 밖 = onOpen(검은 전체 화면 보기, 컨트롤).
 *      주소가 재생 길이만큼 안 남았으면 iOS 도 보기 화면으로(보기 화면이 새 주소를 받아 튼다) — 화면 근처 말풍선은 모자라지기 전에 새 주소를 받아 둔다(리뷰 1).
 *      길게 누르기(메뉴)는 말풍선(MessageRow)이 그대로 받는다 — 길게 누른 뒤 손을 뗄 때 오는 click 은 재생하지 않는다.
 *  · VideoThumb — 서랍 줄·모아 보기 격자·정리 '파일' 칸·사내 파일함의 작은 첫 장면 + 재생 표지 + 길이.
 *  · VideoViewer — 검은 전체 화면 + 컨트롤(데스크톱·안드로이드 · iOS 는 재생을 누르면 기기 플레이어) · 실패하면 새 주소로 한 번 더 · 그래도 못 틀면 '받기'.
 * 캡처(html-to-image)는 복제본에서 <video> 를 뺀다(dropVideos) — 캡처에는 어두운 카드 + 재생 단추 + 길이로 남는다.
 */
import { useCallback, useEffect, useReducer, useRef, useState, type CSSProperties } from 'react'
import { createPortal } from 'react-dom'
import type { OfficeAttachment, OfficeMessage } from '@/office/lib/office-chat/contract'
import { kstTime, officeCall } from '@/office/lib/office-chat/client'
import { monthDay } from '@/office/lib/office-chat/room-logic'
import {
  durLabel, OFFICE_VIDEO_REFRESH_GAP_MS, OFFICE_VIDEO_SIGN_MIN_MS, posterSlotCap, posterSrc, prefersNativeVideoPlayer, rankSlots, rectDistance, signNeedMs,
  SignedUrlBook, videoBox, type SignedPick, type SlotRank,
} from '@/office/lib/office-chat/video'
import { useNativeGlass } from '@/office/lib/native-glass/useNativeGlass'
import { ChatStyles, GlassCircle, Spinner, TossIcon, useBackHandler, useChatTheme, useLeave } from './chatKit'

type WebkitVideo = HTMLVideoElement & { webkitEnterFullscreen?: () => void; webkitDisplayingFullscreen?: boolean }

// ── 서명 주소(리뷰 1) ──────────────────────────────────────────────────────────
/**
 * 경로별 서명 주소 장부 — 목록·폴마다 서버가 새로 서명해 주소가 바뀌면 <video> 가 처음부터 다시 받으며 첫 장면이 깜빡이므로 한 주소를 오래 쓰되,
 * 끝나는 시각(토큰 exp · 처음 본 시각+55분)을 알아 모자라면 바꾼다. 말풍선은 화면 근처에서 모자라면 file_url{inline} 으로 새 주소를 받는다.
 */
const BOOK = new SignedUrlBook()

/** 재생용 새 주소(1시간 · 받기 이름 없음) — 목록 attachment_url 과 같은 서명 */
function inlineFetcher(employeeId: string, id: string) {
  return async () => {
    const r = await officeCall<{ url: string }>(employeeId, 'file_url', { id, inline: true })
    return r.data?.ok && typeof r.data.url === 'string' && r.data.url ? r.data.url : null
  }
}

/**
 * 이 경로의 지금 쓸 주소. employeeId·id 를 주면(화면 근처 말풍선) 남은 시간이 need 보다 모자라지기 전에 새 주소를 받는다 — 끝나기 need 전에 타이머로 깬다.
 * 다른 곳(서랍·보기)이 새 주소를 받아도 같은 경로면 같이 바뀐다(subscribe).
 */
function useSignedSrc(path: string, raw: string | null, need: number, employeeId: string | null, id: string | null): SignedPick | null {
  const [, bump] = useReducer((x: number) => x + 1, 0)
  const [tick, setTick] = useState(0)
  useEffect(() => BOOK.subscribe(path, bump), [path])
  const pick = raw ? BOOK.pick(path, raw, need) : null
  const url = pick?.url ?? null
  const exp = pick?.exp ?? 0
  useEffect(() => {
    if (!url || !employeeId || !id) return
    let alive = true
    let t = 0
    const wait = exp - need - Date.now()
    if (wait > 0) t = window.setTimeout(() => setTick((x) => x + 1), Math.min(wait + 250, 0x7fffffff))
    else {
      void BOOK.refresh(path, inlineFetcher(employeeId, id)).then((got) => {
        // 못 받았으면(1분 간격 · 실패) 1분 뒤 다시 본다 — 받았으면 subscribe 가 다시 그린다
        if (alive && !got) t = window.setTimeout(() => setTick((x) => x + 1), OFFICE_VIDEO_REFRESH_GAP_MS + 500)
      })
    }
    return () => { alive = false; window.clearTimeout(t) }
  }, [path, url, exp, need, employeeId, id, tick])
  return pick
}

/** 이 화면에서 첫 장면을 한 번 그린 주소 — 다시 그려질 때(캡처 들어가고 나오기 등) 나타나는 움직임 없이 */
const SEEN = new Set<string>()
function rememberSeen(src: string) {
  SEEN.delete(src)
  SEEN.add(src)
  while (SEEN.size > 2000) SEEN.delete(SEEN.values().next().value as string)
}

// ── 화면 근처(리뷰 2·3) ────────────────────────────────────────────────────────
/** 가장 가까운 스크롤 칸 — IntersectionObserver 의 root. 기본(화면) root 는 스크롤 칸이 잘라낸 곳에 rootMargin 이 안 먹어 미리 받기가 안 됐다(리뷰 3) */
function scrollRootOf(el: Element): Element | null {
  for (let p = el.parentElement; p && p !== document.body && p !== document.documentElement; p = p.parentElement) {
    const st = getComputedStyle(p)
    if (/(auto|scroll|overlay)/.test(`${st.overflowY} ${st.overflowX}`)) return p
  }
  return null
}

/** 스크롤 칸 기준 300px 안에 오면 near · 900px 밖으로 나가면 다시 false(그 사이는 그대로 — 경계에서 붙였다 떼기를 되풀이하지 않게) */
const NEAR_IN = '300px'
const NEAR_OUT = '900px'
function useNear(initial: () => boolean): [(el: HTMLElement | null) => void, boolean, HTMLElement | null] {
  const [el, setEl] = useState<HTMLElement | null>(null)
  const [near, setNear] = useState(() => (typeof window !== 'undefined' && typeof IntersectionObserver === 'undefined') || initial())
  useEffect(() => {
    if (!el || typeof IntersectionObserver === 'undefined') return
    const root = scrollRootOf(el)
    const enter = new IntersectionObserver((es) => { if (es.some((x) => x.isIntersecting)) setNear(true) }, { root, rootMargin: NEAR_IN })
    const leave = new IntersectionObserver((es) => { const x = es[es.length - 1]; if (x && !x.isIntersecting) setNear(false) }, { root, rootMargin: NEAR_OUT })
    enter.observe(el)
    leave.observe(el)
    return () => { enter.disconnect(); leave.disconnect() }
  }, [el])
  return [setEl, near, el]
}

// ── 첫 장면 플레이어 자리(리뷰 2) ──────────────────────────────────────────────
/**
 * 화면 전체에서 동시에 붙어 있는 첫 장면 <video> 수 상한(안드로이드 24 · 그 밖 48) — 채팅방·서랍·모아 보기·정리가 함께 쓴다.
 * 넘으면 재생 중 → 보이는 칸에 가까운 것 → 최근에 온 것 순으로 자리를 주고, 못 받은 것은 어두운 카드(재생 단추·길이는 그대로)로 둔다.
 * 자리를 기다리는 것이 있으면 스크롤할 때마다(0.16초에 한 번) 다시 나눈다.
 */
type Slot = SlotRank & { el: HTMLElement; root: Element | null; on: boolean | null; set: (on: boolean) => void; pin: { current: boolean } }
const SLOTS = new Set<Slot>()
const SLOT_CAP = posterSlotCap()
let slotTick = 0
/** 다음 나누기 전까지 처음 그릴 때 미리 준 자리 수 — 다시 들어온 방(첫 장면을 본 적 있어 바로 붙는 것)이 한꺼번에 상한을 넘지 않게 */
let slotOptimistic = 0
let slotQueued = false
let slotWatching = false
let slotTimer = 0
function queueSlots() {
  if (slotQueued) return
  slotQueued = true
  queueMicrotask(() => { slotQueued = false; rebalanceSlots() })
}
function onSlotMove() {
  if (slotTimer) return
  slotTimer = window.setTimeout(() => { slotTimer = 0; rebalanceSlots() }, 160)
}
function watchSlots(on: boolean) {
  if (on === slotWatching) return
  slotWatching = on
  if (on) {
    document.addEventListener('scroll', onSlotMove, { capture: true, passive: true })
    window.addEventListener('resize', onSlotMove)
  } else {
    document.removeEventListener('scroll', onSlotMove, { capture: true })
    window.removeEventListener('resize', onSlotMove)
  }
}
function rebalanceSlots() {
  const views = new Map<Element | null, { top: number; bottom: number; left: number; right: number }>()
  const viewOf = (root: Element | null) => {
    const hit = views.get(root)
    if (hit) return hit
    const v = { top: 0, left: 0, bottom: window.innerHeight, right: window.innerWidth }
    if (root) {
      const r = root.getBoundingClientRect()
      v.top = Math.max(v.top, r.top); v.left = Math.max(v.left, r.left); v.bottom = Math.min(v.bottom, r.bottom); v.right = Math.min(v.right, r.right)
    }
    views.set(root, v)
    return v
  }
  for (const s of SLOTS) {
    s.pinned = s.pin.current
    const r = s.el.isConnected ? s.el.getBoundingClientRect() : null
    s.dist = !r || (!r.width && !r.height) ? Infinity : rectDistance(r, viewOf(s.root))
  }
  slotOptimistic = 0
  const on = rankSlots([...SLOTS], SLOT_CAP)
  let waiting = false
  for (const s of SLOTS) {
    const v = on.has(s)
    if (!v) waiting = true
    if (s.on !== v) { s.on = v; s.set(v) }
  }
  watchSlots(waiting)
}
/** 첫 장면 <video> 를 붙여도 되나 — want(화면 근처 · 재생 중)일 때만 자리를 청한다. pinned = 재생 중(자리를 빼앗기지 않음) */
function useVideoSlot(el: HTMLElement | null, want: boolean, pinned: boolean): boolean {
  // 처음 그릴 때 — 남은 자리 안에서만 바로 붙인다(나머지는 나누기 뒤에). 바로 붙여야 다시 그려질 때 어두운 카드가 깜빡이지 않는다
  const [on, setOn] = useState(() => {
    if (!want || SLOTS.size + slotOptimistic >= SLOT_CAP) return false
    slotOptimistic++
    return true
  })
  const pin = useRef(pinned)
  useEffect(() => { pin.current = pinned; queueSlots() }, [pinned])
  useEffect(() => {
    if (!el || !want) return
    const s: Slot = { el, root: scrollRootOf(el), at: ++slotTick, dist: 0, pinned: pin.current, pin, on: null, set: setOn }
    SLOTS.add(s)
    queueSlots()
    return () => { SLOTS.delete(s); queueSlots() }
  }, [el, want])
  return want && on
}

/**
 * 첫 장면 <video> — 장면이 생기면(loadeddata·seeked·canplay …) 스르르. 메타데이터만 오고 장면 소식이 없으면 1.2초 뒤 보인다(그려 둔 장면을 가리지 않게).
 * 길이는 메타데이터에서(저장된 값이 없을 때). 못 받으면 onBroken. 내려갈 때 플레이어를 바로 놓는다(src 비우고 load — 리뷰 2).
 * onStop = 기기 전체 화면에서 나옴 · 전체 화면 밖에서 멈춤/끝남(말풍선이 재생 고정을 푼다).
 */
function PosterVideo({ src, fit, instant, videoRef, onDur, onBroken, onStop }: {
  src: string; fit: 'cover' | 'contain'; instant: boolean; videoRef?: React.MutableRefObject<WebkitVideo | null>
  onDur: (d: number) => void; onBroken: () => void; onStop?: () => void
}) {
  const [inst] = useState(instant)
  const [frame, setFrame] = useState(instant)
  const late = useRef<number | null>(null)
  const own = useRef<WebkitVideo | null>(null)
  const stopRef = useRef(onStop)
  useEffect(() => { stopRef.current = onStop })
  useEffect(() => {
    const v = own.current
    const end = () => stopRef.current?.()
    v?.addEventListener('webkitendfullscreen', end)
    return () => {
      if (late.current) window.clearTimeout(late.current)
      if (!v) return
      v.removeEventListener('webkitendfullscreen', end)
      try { v.pause(); v.removeAttribute('src'); v.load() } catch { /* 이미 놓음 */ }
    }
  }, [])
  const setRef = useCallback((n: WebkitVideo | null) => { own.current = n; if (videoRef) videoRef.current = n }, [videoRef])
  const shown = () => { if (late.current) { window.clearTimeout(late.current); late.current = null } rememberSeen(src); setFrame(true) }
  const stopUnlessFull = (e: React.SyntheticEvent<HTMLVideoElement>) => { if (!(e.currentTarget as WebkitVideo).webkitDisplayingFullscreen) stopRef.current?.() }
  return (
    <video ref={setRef} src={posterSrc(src)} preload="metadata" muted disablePictureInPicture aria-hidden tabIndex={-1}
      onLoadedMetadata={(e) => {
        const v = e.currentTarget
        if (Number.isFinite(v.duration) && v.duration > 0) onDur(v.duration)
        if (v.readyState >= 2) shown()
        else if (!late.current) late.current = window.setTimeout(shown, 1200)
      }}
      onLoadedData={shown} onSeeked={shown} onCanPlay={shown} onPlaying={shown}
      onPause={stopUnlessFull} onEnded={stopUnlessFull}
      onError={onBroken}
      style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', objectFit: fit, display: 'block', pointerEvents: 'none', background: fit === 'contain' ? '#000' : undefined,
        opacity: frame ? 1 : 0, transition: inst ? undefined : 'opacity .32s ease' }} />
  )
}

/** 캡처용 복제본에서 <video> 를 뺀다 — 복제된 <video> 도 src 가 있으면 플레이어를 만들어 받기 시작한다(같은 작업 안에서 src 를 지우면 시작하지 않는다). 캡처엔 어두운 카드 + 재생 단추 + 길이로 남는다 */
export function dropVideos(root: ParentNode) {
  root.querySelectorAll('video').forEach((v) => { v.removeAttribute('src'); v.remove() })
}

/** 어두운 카드(못 그릴 때 · 받기 전) — 필름 아이콘 왼쪽 위 */
function DarkCard({ icon = 18, broken = false }: { icon?: number; broken?: boolean }) {
  return (
    <span aria-hidden style={{ position: 'absolute', inset: 0, display: 'block', background: 'linear-gradient(155deg, #2A323E 0%, #161B23 100%)' }}>
      <span style={{ position: 'absolute', left: icon >= 16 ? 10 : 5, top: icon >= 16 ? 9 : 5, display: 'flex', color: broken ? 'rgba(255,255,255,.62)' : 'rgba(255,255,255,.38)' }}>
        <TossIcon name="video" size={icon} />
      </span>
    </span>
  )
}

function DurBadge({ sec, small = false }: { sec: number | null; small?: boolean }) {
  const t = durLabel(sec)
  if (!t) return null
  return (
    <span style={{ position: 'absolute', right: small ? 4 : 7, bottom: small ? 4 : 7, height: small ? 15 : 20, padding: small ? '0 4px' : '0 7px', borderRadius: small ? 8 : 10,
      background: 'rgba(0,0,0,.52)', color: '#FFFFFF', fontSize: small ? 9.5 : 11.5, fontWeight: 600, lineHeight: small ? '15px' : '20px', letterSpacing: 0,
      fontVariantNumeric: 'tabular-nums', pointerEvents: 'none' }}>{t}</span>
  )
}

/** 가운데 유리 재생 단추 */
function PlayGlass({ size = 48 }: { size?: number }) {
  return (
    <span aria-hidden style={{ position: 'absolute', left: '50%', top: '50%', width: size, height: size, marginLeft: -size / 2, marginTop: -size / 2, borderRadius: size / 2,
      background: 'rgba(20,24,31,.38)', WebkitBackdropFilter: 'blur(14px) saturate(160%)', backdropFilter: 'blur(14px) saturate(160%)',
      boxShadow: 'inset 0 0 0 .5px rgba(255,255,255,.42), 0 4px 16px rgba(0,0,0,.22)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', pointerEvents: 'none' }}>
      <TossIcon name="play" size={Math.round(size * 0.42)} style={{ marginLeft: Math.round(size * 0.05) }} />
    </span>
  )
}

/**
 * 말풍선 동영상. url 이 없으면(올리는 중) 같은 상자의 자리 무늬 — 주소가 와도 상자 그대로.
 * radius = 말풍선 모서리(동영상만 있는 글 = 바탕 없이 그 모서리) · 0 = 답장 칸 아래 등 말풍선 안.
 * id·employeeId = 주소가 모자랄 때 새로 받기(file_url{inline}) — 없으면(올리는 중) 받지 않는다.
 */
export function VideoBubble({ att, url: raw, radius, onOpen, id, employeeId }: {
  att: OfficeAttachment; url: string | null; radius: string | number; onOpen: () => void; id?: string; employeeId?: string
}) {
  const vw = typeof window === 'undefined' ? 390 : window.innerWidth
  const box = videoBox(att.w, att.h, vw)
  const [dur, setDur] = useState<number | null>(att.dur ?? null)
  /** 재생 중인 주소 — 재생하는 동안은 주소·자리를 고정한다(새 주소로 바꾸면 기기 플레이어가 닫힌다) */
  const [playingSrc, setPlayingSrc] = useState<string | null>(null)
  /** 실패한 주소 — 새 주소가 오면 다시 해 본다 */
  const [brokenSrc, setBrokenSrc] = useState<string | null>(null)
  const retried = useRef(false)
  const need = signNeedMs(dur)
  const [setEl, near, el] = useNear(() => !!raw && SEEN.has(BOOK.pick(att.path, raw, need).url))
  const canFetch = near && !playingSrc && !!id && !!employeeId
  const live = useSignedSrc(att.path, raw, need, canFetch ? employeeId! : null, canFetch ? id! : null)
  const src = playingSrc ?? live?.url ?? null
  const broken = !!src && brokenSrc === src
  const playing = !!playingSrc
  const slotOn = useVideoSlot(el, !!src && !broken && (near || playing), playing)
  const mounted = !!src && !broken && (playing || (near && slotOn))
  const vref = useRef<WebkitVideo | null>(null)
  const touchAt = useRef(0)
  if (!src) return <span className="k-skel" style={{ display: 'block', width: box.w, height: box.h, borderRadius: radius }} />

  // 기기 전체 화면에서 나옴 · 멈춤 — 소리 끄고 첫 장면으로(말풍선은 다시 포스터), 주소·자리 고정 풀기
  const stop = () => {
    const v = vref.current
    if (v) { try { v.pause(); v.muted = true; v.currentTime = 0.1 } catch { /* 무시 */ } }
    setPlayingSrc(null)
  }
  const onBroken = () => {
    const wasPlaying = playing
    setBrokenSrc(src)
    setPlayingSrc(null)
    // 주소가 끝났을 수 있다(기기 시계 · 오래 켜 둔 화면) — 새 주소를 한 번만 받아 본다(오면 brokenSrc 와 달라져 다시 그린다)
    if (!retried.current && id && employeeId) { retried.current = true; void BOOK.refresh(att.path, inlineFetcher(employeeId, id), true) }
    // 재생 중이었으면 기기 플레이어가 닫혔다 — 보기 화면이 새 주소로 다시 튼다
    if (wasPlaying) onOpen()
  }
  const tap = (e: React.MouseEvent) => {
    e.stopPropagation()
    // 길게 눌러 메뉴가 뜬 뒤 손을 뗄 때 오는 click — 재생하지 않는다(메뉴만)
    const held = touchAt.current ? Date.now() - touchAt.current : 0
    touchAt.current = 0
    if (held > 420) return
    const v = vref.current
    const native = prefersNativeVideoPlayer()
    // iPad 처럼 말풍선 안에서 재생 중이면 멈춤
    if (native && v && playing && !v.paused && !v.webkitDisplayingFullscreen) { v.pause(); return }
    // 그 밖(데스크톱·안드로이드) · 첫 장면이 없음 · 주소가 재생 길이만큼 안 남음(보기 화면이 새 주소를 받아 튼다) = 보기 화면
    const enough = !!live && live.url === src && live.exp - Date.now() > need
    if (!native || !v || !mounted || !enough) { onOpen(); return }
    // iPhone·iPad — playsinline 이 없어 재생 = 기기 플레이어. 받은 메타데이터가 있으면 바로 전체 화면으로(iPad 는 이게 있어야 전체 화면)
    try { v.muted = false } catch { /* 무시 */ }
    try { if (v.ended || v.currentTime > 0.5) v.currentTime = 0 } catch { /* 무시 */ }
    setPlayingSrc(src)
    let entered = false
    if (typeof v.webkitEnterFullscreen === 'function' && v.readyState >= 1) {
      try { v.webkitEnterFullscreen(); entered = true } catch { /* 아직 못 들어감 — play 가 데려간다 */ }
    }
    const p = v.play()
    if (p && typeof p.catch === 'function') p.catch(() => { if (!entered) { stop(); onOpen() } })
  }
  return (
    <button type="button" ref={setEl} aria-label={`동영상 재생${dur ? ` (${durLabel(dur)})` : ''}`} onClick={tap}
      onTouchStart={() => { touchAt.current = Date.now() }}
      style={{ position: 'relative', display: 'block', width: box.w, height: box.h, border: 0, padding: 0, borderRadius: radius, overflow: 'hidden', cursor: 'pointer',
        background: '#11151B', lineHeight: 0, WebkitTapHighlightColor: 'transparent', isolation: 'isolate' }}>
      <DarkCard broken={broken} />
      {mounted && (
        <PosterVideo key={src} src={src} fit={box.known ? 'cover' : 'contain'} instant={SEEN.has(src)} videoRef={vref}
          onDur={(d) => { if (att.dur == null) setDur(d) }} onBroken={onBroken} onStop={stop} />
      )}
      <PlayGlass size={box.w < 150 || box.h < 110 ? 40 : 48} />
      <DurBadge sec={dur} />
    </button>
  )
}

/**
 * 목록용 작은 첫 장면(부모 칸을 채운다 — 부모가 크기·모서리·overflow hidden) + 가운데 재생 표지 + 길이.
 * small = 64px 이하 칸(서랍 줄·사내 파일함 줄). 주소는 말풍선과 같은 장부(새 주소는 말풍선·보기 화면이 받은 것을 같이 쓴다).
 */
export function VideoThumb({ url, path, dur, small = false, style }: { url: string | null; path: string; dur?: number; small?: boolean; style?: CSSProperties }) {
  const [setEl, near, el] = useNear(() => !!url && SEEN.has(BOOK.pick(path, url).url))
  const pick = useSignedSrc(path, url, OFFICE_VIDEO_SIGN_MIN_MS, null, null)
  const src = pick?.url ?? null
  const [brokenSrc, setBrokenSrc] = useState<string | null>(null)
  const broken = !!src && brokenSrc === src
  const slotOn = useVideoSlot(el, !!src && near && !broken, false)
  const [d, setD] = useState<number | null>(dur ?? null)
  return (
    <span ref={setEl} style={{ position: 'relative', display: 'block', width: '100%', height: '100%', overflow: 'hidden', lineHeight: 0, ...style }}>
      <DarkCard icon={small ? 12 : 16} broken={broken} />
      {src && near && slotOn && !broken && <PosterVideo key={src} src={src} fit="cover" instant={SEEN.has(src)} onDur={(x) => { if (dur == null) setD(x) }} onBroken={() => setBrokenSrc(src)} />}
      <PlayGlass size={small ? 22 : 32} />
      <DurBadge sec={d} small={small} />
    </span>
  )
}

type ViewerMsg = Pick<OfficeMessage, 'sender_name' | 'created_at' | 'attachment' | 'attachment_url'> & { id?: string }
const noGlassEvent = () => {}

/**
 * 검은 전체 화면 동영상 보기(데스크톱·안드로이드 · 서랍/정리에서 누를 때 iOS 도) — 컨트롤 · 열리면 재생(막히면 컨트롤로) · 닫기 · 받기.
 * iOS 는 playsinline 이 없어 재생을 누르면 기기 플레이어로 간다.
 * 주소(리뷰 1): 재생 길이만큼 안 남았으면 새 주소부터 받고(employeeId·id 가 있을 때) · 재생이 실패하면 새 주소로 한 번 더(보던 자리부터) — 그래도 못 틀면 '받기'.
 */
export function VideoViewer({ m, employeeId, onClose, onDownload, ownGlass = true }: { m: ViewerMsg; employeeId?: string; onClose: () => void; onDownload: () => void; ownGlass?: boolean }) {
  const { cls, dark } = useChatTheme()
  const [out, leave] = useLeave(onClose, 220)
  const [err, setErr] = useState(false)
  const [vel, setVel] = useState<HTMLVideoElement | null>(null)
  const [native] = useState(() => prefersNativeVideoPlayer())
  const path = m.attachment?.path ?? ''
  const raw = m.attachment_url
  const need = signNeedMs(m.attachment?.dur)
  const canFetch = !!employeeId && !!m.id && !!path
  const [src, setSrc] = useState<string | null>(() => {
    if (!raw || !path) return raw ?? null
    const p = BOOK.pick(path, raw, need)
    return p.exp - Date.now() > need || !canFetch ? p.url : null
  })
  const retried = useRef(false)
  const resumeAt = useRef(0)
  const alive = useRef(true)
  useEffect(() => { alive.current = true; return () => { alive.current = false } }, [])
  useBackHandler(!out, leave)
  // 화면 전체 — 네이티브 유리(방 머리·입력창)를 숨긴다(사진 보기와 같은 이유: 닫기 자리를 앱 '뒤로'가 받지 않게)
  useNativeGlass(ownGlass ? { dark, hidden: true } : null, noGlassEvent)
  // 주소가 모자라 비워 뒀으면 새로 받는다 — 못 받으면(1분 간격 · 실패) 가진 주소로 그냥 해 본다
  useEffect(() => {
    if (src || !raw || !path || !employeeId || !m.id) return
    void BOOK.refresh(path, inlineFetcher(employeeId, m.id)).then((got) => {
      if (alive.current) setSrc(got?.url ?? BOOK.get(path)?.url ?? raw)
    })
  }, [src, raw, path, employeeId, m.id])
  // 주소가 정해지면(처음 · 새 주소로 다시) 재생 — 자동 재생이 막히면 컨트롤의 재생으로
  useEffect(() => {
    if (!vel || !src) return
    try { const p = vel.play(); if (p && typeof p.catch === 'function') p.catch(() => { /* 막힘 */ }) } catch { /* 무시 */ }
  }, [vel, src])
  // 닫힐 때 멈추고 플레이어를 놓는다
  useEffect(() => {
    if (!vel) return
    return () => { try { vel.pause(); vel.removeAttribute('src'); vel.load() } catch { /* 이미 놓음 */ } }
  }, [vel])
  useEffect(() => { if (out) { try { vel?.pause() } catch { /* 무시 */ } } }, [out, vel])
  const onError = (e: React.SyntheticEvent<HTMLVideoElement>) => {
    const t = e.currentTarget.currentTime
    // 주소가 끝났을 수 있다 — 새 주소로 한 번 더(보던 자리부터). 새 주소를 못 받거나 같은 주소면 '재생할 수 없음'
    if (!retried.current && employeeId && m.id && path) {
      retried.current = true
      resumeAt.current = Number.isFinite(t) ? t : 0
      const cur = src
      void BOOK.refresh(path, inlineFetcher(employeeId, m.id), true).then((got) => {
        if (!alive.current) return
        const next = got?.url ?? BOOK.get(path)?.url ?? null
        if (next && next !== cur) setSrc(next)
        else setErr(true)
      })
      return
    }
    setErr(true)
  }
  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={cls} role="dialog" aria-modal="true" aria-label="동영상 보기" data-pull-refresh-ignore data-native-nav-blocked="true" data-office-video-viewer
      style={{ position: 'fixed', inset: 0, zIndex: 170, background: '#000', display: 'flex', flexDirection: 'column', animation: out ? 'kFadeOut .22s ease forwards' : 'kFade .22s ease both' }}>
      <ChatStyles />
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: 'max(var(--k-st), 8px) 16px 8px', color: '#FFFFFF', position: 'relative', zIndex: 1 }}>
        <GlassCircle native={false} icon="close" label="닫기" onClick={leave} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} />
        <div style={{ flex: 1, minWidth: 0, textAlign: 'center' }}>
          <div style={{ fontSize: 15, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.sender_name}</div>
          <div style={{ fontSize: 12, opacity: 0.7, marginTop: 1 }}>{monthDay(m.created_at)} {kstTime(m.created_at)}</div>
        </div>
        <GlassCircle native={false} icon="download" label="받기" onClick={onDownload} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} />
      </div>
      <div onClick={leave} style={{ flex: 1, minHeight: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '4px 0 calc(12px + var(--k-sb))' }}>
        {err || !raw ? (
          <div onClick={(e) => e.stopPropagation()} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 12, color: 'rgba(255,255,255,.86)', textAlign: 'center', padding: '0 32px' }}>
            <span style={{ display: 'flex', color: 'rgba(255,255,255,.5)' }}><TossIcon name="video" size={40} /></span>
            <div style={{ fontSize: 15, fontWeight: 700 }}>이 기기에서 재생할 수 없는 동영상이에요</div>
            <div style={{ fontSize: 13, opacity: 0.62, lineHeight: 1.5 }}>받아서 기기의 플레이어로 열어 주세요</div>
            <button type="button" className="k-press" onClick={onDownload}
              style={{ marginTop: 6, height: 44, padding: '0 22px', borderRadius: 14, border: 0, background: '#FFFFFF', color: '#111111', fontSize: 15, fontWeight: 700, display: 'flex', alignItems: 'center', gap: 6 }}>
              <TossIcon name="download" size={17} />받기
            </button>
          </div>
        ) : !src ? (
          <span role="status" aria-label="동영상을 불러오는 중" style={{ display: 'flex' }}><Spinner size={26} color="rgba(255,255,255,.72)" /></span>
        ) : (
          <video ref={setVel} src={src} controls preload="auto" playsInline={!native} controlsList="nodownload" disablePictureInPicture
            onClick={(e) => e.stopPropagation()} onError={onError}
            onLoadedMetadata={(e) => { const at = resumeAt.current; resumeAt.current = 0; if (at > 0.5) { try { e.currentTarget.currentTime = at } catch { /* 무시 */ } } }}
            style={{ display: 'block', width: '100%', height: '100%', maxHeight: '100%', objectFit: 'contain', background: '#000', animation: 'ocZoom .32s cubic-bezier(.16,1,.3,1) both' }} />
        )}
      </div>
    </div>,
    document.body,
  )
}
