'use client'

/**
 * useNativeGlass — 화면이 "네이티브 유리 크롬으로 이렇게 그려 달라"고 앱에 알리는 훅. 계약 = ./contract.ts.
 *
 *   const glass = useNativeGlass(spec, onEvent)
 *   glass.active  → true 면 앱이 머리줄·입력창을 그리고 있다 → 웹은 자기 것을 숨기고 glass.top/bottom 만큼 비운다.
 *   glass.caps.tabs → 앱이 머리 밑 유리 탭 줄(top.tabs)을 그린다(새 앱) → 탭을 보낸 화면은 웹 탭 줄을 숨기고 glass.top(탭 알약 아래 끝)부터 쓴다.
 *   glass.head    → 머리줄 알약 아래 끝(탭 줄 빼고). glass.top 은 화면마다: 탭을 보낸 화면 = 탭 아래 끝 · 그 밖 = head(옛 앱·탭 없으면 둘이 같다).
 *
 * 여러 화면이 동시에 부르면(채팅방 위에 서랍) **나중에 켠 것**이 앱에 간다(쌓기). 내려가면 아래 것이 다시 간다.
 * 아이콘은 토스 mono 이름(TossIconName)으로 주면 여기서 PNG 로 구워 보낸다.
 *
 * opts.handoff(이름) — 같은 이름의 화면이 **한 커밋 안에서** 내려갔다 다시 올라오면(React key 로 다시 그림 — 가게 채팅 탭으로 방 바꿈) 넘겨받는다:
 *   내려간 판은 다음 마이크로태스크까지 앱에 그대로 두고(clear 안 보냄), 새 화면은 그 판을 이어 쥔 채 제 판이 구워지면 보낸다.
 *   새 화면은 첫 그림부터 active(앱이 지금 그 이름의 판을 그리고 있으면) — 웹 머리·입력창이 한 프레임 비치거나 앱 유리가 꺼졌다 켜지지 않게(261119).
 *   이름이 없으면 예전 그대로(사내 채팅 등).
 */
import { useEffect, useRef, useState, useSyncExternalStore } from 'react'
import { tossIconSvg, type TossIconName } from '@/office/components/employee/office-chat/TossIcon'
import { GLASS_PROTOCOL_VERSION, GLASS_TAB_DEFAULT_TINT, type GlassButton, type GlassEvent, type GlassMessage, type GlassSpec } from './contract'
import { EMPTY_GLASS_LAYOUT, glassTopFor, reduceAck, reduceLayout, type GlassLayout } from './layout'
import { normalizeGlassTabs } from './tabs'

/** iconScale = 그림을 칸(앱 24pt) 안에 이만큼만 작게 굽는다(0.3~1 · 카톡 입력창 +·# 처럼 작은 글리프 — 옛 앱도 그대로 작게 보인다) */
export type GlassButtonInput = Omit<GlassButton, 'icon'> & { icon?: TossIconName; iconColor?: string; iconScale?: number }
export interface GlassSpecInput extends Omit<GlassSpec, 'top' | 'composer' | 'floating'> {
  top?: (Omit<NonNullable<GlassSpec['top']>, 'leading' | 'trailing'> & { leading?: GlassButtonInput[]; trailing?: GlassButtonInput[] }) | null
  composer?: (Omit<NonNullable<GlassSpec['composer']>, 'leading' | 'trailing' | 'accessory'> & { leading?: GlassButtonInput; trailing: GlassButtonInput[]; accessory?: GlassButtonInput[] }) | null
  floating?: { center?: GlassButtonInput; trailing?: GlassButtonInput; pair?: GlassButtonInput[] } | null
}

type Handler = (e: GlassEvent) => void
interface Win { webkit?: { messageHandlers?: { onelineGlass?: { postMessage(m: unknown): void } } }; __onelineGlass?: { dispatch(id: string, e: GlassEvent): void } }

export function nativeGlassAvailable(): boolean {
  return typeof window !== 'undefined' && !!(window as unknown as Win).webkit?.messageHandlers?.onelineGlass
}

// ── 모듈 한 벌: 쌓기 · 문서 id · 판 번호 · 레이아웃 ─────────────────────────
const documentID = typeof window === 'undefined' ? 'ssr' : `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`
let revision = 0
let ackedRevision = 0
/**
 * 지금 '판 묶음'의 첫 spec 판 번호 — clear 뒤 처음 보낸(clear 아닌) spec. 앱이 이 번호 이상을 ack 해야 웹 머리·입력창을 숨긴다(active).
 * 방 A→B 바꿈에서 A 의 clear 에 대한(또는 그 전) 늦은 ack·layout 이 B 의 spec 을 앱이 아직 안 그렸는데 active 를 켜던 경쟁을 막는다.
 * '가장 최근 spec' 이 아니라 묶음 첫 번호인 까닭: 같은 화면에서 spec 이 바뀔 때마다(카테고리·답장 등) 새 판의 ack 전 layout 이 오면 active 가 꺼졌다 켜져 머리가 깜빡인다.
 * clear 를 보내면 Infinity — 다음 spec 전까지는 어떤 ack 로도 켜지지 않는다.
 */
let epochRevision = 1
interface Entry { key: number; spec: GlassMessage | null; onEvent: Handler; handoff?: string }
const stack: Entry[] = []
/** 방금 내려간 handoff 판(이름 → 판) — 같은 커밋에 올라오는 새 화면이 가져간다 · 아무도 안 가져가면 다음 마이크로태스크에 내린다 */
const handoffs = new Map<string, Entry>()
/** 앱이 알려 준 자리·능력(문서 한 벌 · caps 는 clear 에도 남는다) */
let layout: GlassLayout = EMPTY_GLASS_LAYOUT
const listeners = new Set<() => void>()
const emit = () => listeners.forEach((l) => l())
const subscribe = (l: () => void) => { listeners.add(l); return () => listeners.delete(l) }
const snapshot = () => layout
const serverSnapshot = () => layout

function post(message: GlassMessage) {
  try { (window as unknown as Win).webkit?.messageHandlers?.onelineGlass?.postMessage(message) } catch { /* 앱 통로 없음 */ }
}

/** 쌓기에서 spec 을 가진 맨 위 것(spec=null 인 화면은 빠진 것으로 본다 — 아래 화면이 다시 앱에 간다) */
const topWithSpec = (): Entry | undefined => {
  for (let i = stack.length - 1; i >= 0; i--) if (stack[i].spec) return stack[i]
  return undefined
}

function flush() {
  if (!nativeGlassAvailable()) return
  const top = topWithSpec()
  revision += 1
  if (!top?.spec) {
    post({ v: GLASS_PROTOCOL_VERSION, documentID, revision, dark: false, clear: true })
    epochRevision = Number.POSITIVE_INFINITY
    if (layout.active) { layout = { ...EMPTY_GLASS_LAYOUT, caps: layout.caps }; emit() }
    return
  }
  if (!Number.isFinite(epochRevision)) epochRevision = revision
  post({ ...top.spec, v: GLASS_PROTOCOL_VERSION, documentID, revision })
}

/** 앱이 지금 판 묶음을 그렸나 — spec 이 있고, 묶음 첫 번호 이상을 ack 했을 때만 */
const liveNow = () => stack.some((s) => s.spec) && ackedRevision >= epochRevision
/** 앱이 지금 이 handoff 이름의 판을 그리고 있다(맨 위 판 · ack 됨) — 다시 그려지는 새 화면이 첫 그림부터 앱 크롬을 믿어도 된다 */
const handoffLive = (name: string) => topWithSpec()?.handoff === name && liveNow()

function installReceiver() {
  const w = window as unknown as Win
  if (w.__onelineGlass) return
  w.__onelineGlass = {
    dispatch(id, e) {
      if (id !== documentID || !e || typeof e !== 'object') return
      if (e.type === 'ack') {
        ackedRevision = Math.max(ackedRevision, e.revision)
        // 켜기만(끄지 않음) + caps 기억(새 앱은 늘 싣는다 · 옛 앱은 없음 → 앞 값)
        const next = reduceAck(layout, e.caps, liveNow())
        if (next !== layout) { layout = next; emit() }
        return
      }
      if (e.type === 'layout') {
        // 맨 위 spec 이 그 칸을 안 그리는데(맨몸 덮개 = 머리 없음 · KPage·덮개 = 입력창·떠 있는 단추 없음) 앱이 0 을 보내면 앞 값 그대로(head 도 같이) —
        // 밑에 깔린 방 목록이 0 으로 들썩였다가 닫힌 뒤 한 왕복 늦게 튀던 것(2차 14·3차 9). 앱이 0 아닌 값을 보내면 그 값을 믿는다:
        // 입력 중 연 덮개에서 키보드 올라온 높이를 얼려 닫힌 뒤 300px 튀던 것(3차 8). 채팅방 판은 평소 spec + hidden 이라(W1) 앱이 진짜 값을 보낸다.
        // 이 값을 바로 쓰는 화면: KPage 는 아래 여백에 glass.bottom 을 안 쓴다(앱이 아무것도 안 그림). 규칙 = ./layout.ts reduceLayout.
        const next = reduceLayout(layout, e, topWithSpec()?.spec, liveNow())
        if (next !== layout) { layout = next; emit() }
        return
      }
      topWithSpec()?.onEvent(e)
    },
  }
  // 앱이 다시 그려 달라고 할 때(앞으로 돌아옴 등) 대비 — 같은 판을 다시 보낸다.
  document.addEventListener('visibilitychange', () => { if (!document.hidden) flush() })
  window.addEventListener('pageshow', () => flush())
}

// ── 아이콘 굽기(이름+색 → PNG data URL, 캐시) ───────────────────────────────
const iconCache = new Map<string, Promise<string>>()
export function rasterize(name: TossIconName, color: string, scale = 1): Promise<string> {
  return rasterizeSvg(tossIconSvg(name, color), scale)
}

/** Rasterize our own inline SVG, retaining the supplied artwork on native controls. */
export function rasterizeSvg(svg: string, scale = 1): Promise<string> {
  const k = Math.min(1, Math.max(0.3, Number.isFinite(scale) ? scale : 1))
  const key = k === 1 ? svg : `${k}|${svg}`
  const hit = iconCache.get(key)
  if (hit) return hit
  const job = new Promise<string>((resolve) => {
    const img = new Image()
    img.onload = () => {
      try {
        const c = document.createElement('canvas')
        c.width = c.height = 72
        const size = 72 * k, at = (72 - size) / 2
        c.getContext('2d')!.drawImage(img, at, at, size, size)
        resolve(c.toDataURL('image/png'))
      } catch { resolve('') }
    }
    img.onerror = () => resolve('')
    img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg)
  })
  iconCache.set(key, job)
  return job
}

async function bake(input: GlassButtonInput | undefined, dark: boolean): Promise<GlassButton | undefined> {
  if (!input) return undefined
  const { icon, iconColor, iconScale, ...rest } = input
  if (!icon) return rest
  const color = iconColor ?? input.foreground ?? (dark ? '#FFFFFF' : '#191F28')
  return { ...rest, icon: await rasterize(icon, color, iconScale ?? 1) }
}
const bakeAll = (list: GlassButtonInput[] | undefined, dark: boolean) => list ? Promise.all(list.map((b) => bake(b, dark))).then((r) => r.filter(Boolean) as GlassButton[]) : Promise.resolve(undefined)

/**
 * 쩜오 가게(직원앱 뿌리 data-emp-store="jjemo")는 유리 탭 줄 고른 칸을 검정으로(261204 사장 "탭 전체적으로 파란색이 아닌 검은색 · 네이티브만").
 * 화면이 색을 따로 안 정했거나 기본 파랑일 때만 바꾼다 — 다른 가게·웹 탭 줄은 그대로.
 */
export const JJEMO_GLASS_TAB_TINT = '#111111'
export function storeGlassTabs<T extends { tint?: string } | null | undefined>(tabs: T, jjemo: boolean): T {
  if (!tabs || !jjemo) return tabs
  if (tabs.tint && tabs.tint.trim().toLowerCase() !== GLASS_TAB_DEFAULT_TINT.toLowerCase()) return tabs
  return { ...tabs, tint: JJEMO_GLASS_TAB_TINT }
}
// 쩜오식 머리 가게(쩜오·퍼블릭 — 261207, 뿌리 data-emp-jjhead · 마스터 제외)
const jjemoDocument = () => typeof document !== 'undefined' && !!document.querySelector('[data-emp-jjhead]')

async function bakeSpec(s: GlassSpecInput): Promise<GlassMessage> {
  const d = s.dark
  // top.tabs 는 굽지 않고 그대로 간다(글·색만 — 쩜오는 고른 칸 검정)
  const top = s.top ? {
    ...s.top,
    ...(s.top.tabs ? { tabs: storeGlassTabs(s.top.tabs, jjemoDocument()) } : {}),
    leading: await bakeAll(s.top.leading, d), trailing: await bakeAll(s.top.trailing, d),
  } : s.top
  const composer = s.composer ? {
    ...s.composer,
    leading: await bake(s.composer.leading, d),
    trailing: (await bakeAll(s.composer.trailing, d)) ?? [],
    accessory: await bakeAll(s.composer.accessory, d),
  } : s.composer
  const floating = s.floating ? { center: await bake(s.floating.center, d), trailing: await bake(s.floating.trailing, d), pair: await bakeAll(s.floating.pair, d) } : s.floating
  return { ...s, top, composer, floating, v: GLASS_PROTOCOL_VERSION, documentID, revision: 0 }
}

let keySeq = 0

/** 지금 앱이 유리 크롬을 그리는 중인가(문서 한 벌) — 판을 직접 안 보내는 조각이 같은 단추를 웹에서 뺄지 고를 때(마스터 업장현황 머리 밑 줄 · 261204) */
export function useNativeGlassActive(): boolean {
  const l = useSyncExternalStore(subscribe, snapshot, serverSnapshot)
  return l.active && nativeGlassAvailable()
}

/**
 * spec = null 이면 이 화면은 유리 크롬을 쓰지 않음(쌓기에서 빠짐).
 * onEvent 는 매번 새 함수여도 된다(마지막 것을 쓴다).
 */
export function useNativeGlass(spec: GlassSpecInput | null, onEvent: Handler, opts?: { handoff?: string }) {
  const keyRef = useRef(0)
  const handlerRef = useRef(onEvent)
  handlerRef.current = onEvent
  /** 넘겨받기 이름 — 처음 그릴 때 것 그대로(바뀌어도 이 화면은 같은 이름) */
  const handoffRef = useRef(opts?.handoff)
  const [available, setAvailable] = useState(() => { const h = handoffRef.current; return !!h && nativeGlassAvailable() && handoffLive(h) })
  const json = spec ? JSON.stringify(spec) : ''
  /** 이 화면이 탭 줄을 보냈나(정리 뒤 1칸 이상 — 앱도 같은 기준으로 그린다) */
  const ownTabs = !!normalizeGlassTabs(spec?.top?.tabs)

  useEffect(() => {
    if (!nativeGlassAvailable()) return
    setAvailable(true)
    installReceiver()
    keyRef.current = ++keySeq
    const handoff = handoffRef.current
    const entry: Entry = { key: keyRef.current, spec: null, onEvent: (e) => handlerRef.current(e), handoff }
    // 같은 커밋에 내려간 같은 이름 판 — 앱은 아직 그 판을 그리고 있다. 이 화면 판이 구워질 때까지 그대로 쥔다(clear 없음)
    const prev = handoff ? handoffs.get(handoff) : undefined
    if (handoff && prev) { handoffs.delete(handoff); entry.spec = prev.spec }
    stack.push(entry)
    return () => {
      const wasTop = topWithSpec() === entry
      const i = stack.findIndex((s) => s.key === entry.key)
      if (i >= 0) stack.splice(i, 1)
      if (handoff && wasTop && entry.spec) {
        // 다시 그려지는 중일 수 있다 — 한 마이크로태스크 기다렸다가 아무도 안 가져갔으면 그때 내린다(같은 커밋의 새 화면 효과가 먼저 돈다)
        handoffs.set(handoff, entry)
        queueMicrotask(() => { if (handoffs.get(handoff) === entry) { handoffs.delete(handoff); flush() } })
        return
      }
      flush()
    }
  }, [])

  useEffect(() => {
    if (!available) return
    let alive = true
    const entry = stack.find((s) => s.key === keyRef.current)
    if (!entry) return
    if (!json) { entry.spec = null; flush(); return }
    void bakeSpec(JSON.parse(json) as GlassSpecInput).then((baked) => {
      if (!alive) return
      entry.spec = baked
      flush()
    })
    return () => { alive = false }
  }, [available, json])

  const l = useSyncExternalStore(subscribe, snapshot, serverSnapshot)
  return { available, active: available && l.active, top: glassTopFor(l, ownTabs), head: l.head, bottom: l.bottom, keyboard: l.keyboard, caps: l.caps }
}
