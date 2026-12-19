'use client'

/**
 * 사내 화면 제자리 네이티브 유리(261208 사장 "ios 같은 경우는 버튼들 전부 네이티브 글래스로") — 원라인 GoltaInlineGlass 이식.
 *
 *  · iOS 앱(다리 webkit.messageHandlers.onelineInlineGlass — 앱 FreetifulGlassGlue.swift)이면 화면의 button[data-native-glass]
 *    (GlassCircle 기본 · 스케줄 머리·오늘·+) 와 input[data-native-glass="search"](ChatSearchField) 자리에 앱이 진짜 유리 단추를 그린다.
 *    앱이 ack 한 단추만 웹 단추를 투명하게(data-native-glass-ready) — 옛 앱·안드·브라우저는 웹 단추 그대로.
 *  · 자리는 웹이 정한다: 스크롤·애니메이션·키보드마다 다시 재서 보낸다. 시트(role=dialog)·덮개(data-native-nav-blocked)가 뜨면
 *    그 안 [data-native-glass-surface] 것만 — 다섯 점이 가려진 단추는 빼서 시트 위로 유리가 뜨지 않게.
 *  · 붙는 곳 = OfficeTabView(채팅 탭 사내 칸) 하나 — 프리티풀 일반 화면엔 이 스캐너가 없다. 사내 칸을 떠나면(언마운트) items:[] 로 앱 유리를 전부 거둔다.
 *  · 유리 밝기 = html[data-native-glass-theme](있으면) → 사내 나이트판 html[data-mu-theme="night"] → 그 밖 라이트(프리티풀은 라이트).
 *  · 원라인과 다른 점: 머리 통유리 판(data-native-glass-panel · 유앤미 전용)은 뺐다.
 * 계약 = 앱 NativeInlineGlass.swift / NativeInlineGlassModel.swift 머리.
 */
import { useEffect } from 'react'
import { usePathname } from 'next/navigation'
import { rasterize, rasterizeSvg } from '@/office/lib/native-glass/useNativeGlass'
import { MASTER_UI_THEME_APPLIED_EVENT } from '@/office/lib/employee/master-ui'

type InlineEvent = { type: 'ack' | 'tap' | 'scroll' | 'reset' | 'input' | 'focus' | 'blur' | 'submit'; revision?: number; ids?: string[]; capabilities?: string[]; id?: string; dy?: number; value?: string }
type BridgeWindow = Window & {
  webkit?: { messageHandlers?: { onelineInlineGlass?: { postMessage: (value: unknown) => void } } }
  __onelineInlineGlass?: { dispatch: (documentID: string, event: InlineEvent) => void }
}

/** 유리 밝기 — 화면이 html[data-native-glass-theme] 로 정하면 그것 · 없으면 사내 나이트판(data-mu-theme) · 그 밖 라이트 */
function glassDark(): boolean {
  const root = document.documentElement
  const own = root.dataset.nativeGlassTheme
  if (own === 'dark' || own === 'light') return own === 'dark'
  return root.dataset.muTheme === 'night'
}

export function InlineGlass() {
  const pathname = usePathname()
  useEffect(() => {
    const win = window as BridgeWindow
    const bridge = win.webkit?.messageHandlers?.onelineInlineGlass
    if (!bridge) return
    const documentID = crypto.randomUUID()
    const controls = new Map<string, HTMLElement>()
    let models = new Map<HTMLElement, Record<string, unknown>>()
    const hidden = new Map<HTMLElement, string | null>()
    const focused = new Set<string>()
    const focusRequested = new Set<string>()
    let supportsSearch = false
    let revision = 0, generation = 0, nextID = 0, frame = 0, disposed = false, previous = '', dirty = true
    let timeout: ReturnType<typeof setTimeout> | undefined
    const reveal = (element: HTMLElement, aria: string | null) => {
      delete element.dataset.nativeGlassReady
      if (aria === null) element.removeAttribute('aria-hidden'); else element.setAttribute('aria-hidden', aria)
      hidden.delete(element)
    }
    const restore = () => hidden.forEach((aria, element) => reveal(element, aria))
    const surface = (element: HTMLElement) => element instanceof HTMLInputElement ? element.closest<HTMLElement>('[data-native-search-shell]') || element : element
    const visibilityContext = () => ({
      dialogs: [...document.querySelectorAll<HTMLElement>('[role="dialog"]:not([aria-hidden="true"]), [role="alertdialog"]:not([aria-hidden="true"])')].filter((dialog) => dialog.getClientRects().length && getComputedStyle(dialog).visibility !== 'hidden'),
      blocked: !!document.querySelector('[data-native-nav-blocked="true"]'),
    })
    const available = (element: HTMLElement, context = visibilityContext(), bounds?: DOMRect) => {
      if (!element.isConnected || document.visibilityState === 'hidden' || element.closest('[inert], [aria-hidden="true"]:not([data-native-glass-ready])')) return false
      const { dialogs, blocked } = context
      if (element instanceof HTMLInputElement) {
        const owner = element.closest('[role="dialog"]')
        if (owner && !owner.hasAttribute('data-native-search-surface')) return false
        // 판 밖 검색칸은 판이 떠 있으면 안 그린다. 판 안 검색칸(시트 · 261219)은 그 아래 다른 판(채팅방)이 있어도 그린다 —
        // 위에 무엇이 덮였는지는 아래 다섯 점 검사가 본다(채팅방 위 공감 시트 검색이 웹으로 남던 것)
        if (!owner && dialogs.length) return false
      } else if (dialogs.length || blocked) {
        const owner = element.closest('[data-native-glass-surface]')
        if (!owner || dialogs.some((dialog) => !dialog.contains(element))) return false
      }
      const host = surface(element), rect = bounds || host.getBoundingClientRect()
      if (rect.width < 1 || rect.height < 1 || rect.top < 0 || rect.bottom > innerHeight || rect.left < 0 || rect.right > innerWidth || getComputedStyle(host).visibility === 'hidden') return false
      // 다섯 점이 모두 이 단추여야 — 딤·시트가 덮은 단추 위로 앱 유리가 남지 않게
      return [[.5, .5], [.15, .5], [.85, .5], [.5, .15], [.5, .85]].every(([x, y]) => {
        const top = document.elementFromPoint(rect.x + rect.width * x, rect.y + rect.height * y)
        return !!top && host.contains(top)
      })
    }
    // 스크롤 프레임은 자리만 잰다 — SVG 굽기·단추 구성은 scan 에서만
    const publish = () => {
      if (disposed) return
      const dark = glassDark()
      const context = visibilityContext()
      const visible: Record<string, unknown>[] = []
      models.forEach((model, element) => {
        const rect = surface(element).getBoundingClientRect()
        if (!available(element, context, rect)) return
        visible.push({ ...model, x: rect.x, y: rect.y, width: rect.width, height: rect.height })
      })
      const moving = models.size > 0 && document.getAnimations().some((animation) => {
        const target = (animation.effect as KeyframeEffect | null)?.target
        return animation.playState === 'running' && animation.effect?.getComputedTiming().iterations !== Infinity
          && target instanceof Element && [...models.keys()].some((element) => target.contains(element))
      })
      if (moving) schedulePosition()
      const payload = JSON.stringify({ dark, width: innerWidth, items: visible })
      if (payload === previous) return
      previous = payload
      clearTimeout(timeout)
      // 1.2초 안에 ack 가 없으면(앱이 못 받음) 웹 단추를 되살리고 앱 유리도 비운다
      timeout = setTimeout(() => { restore(); previous = ''; bridge.postMessage({ documentID, revision: ++revision, width: innerWidth, dark, items: [] }) }, 1200)
      bridge.postMessage({ documentID, revision: ++revision, requestCapabilities: true, dark, width: innerWidth, items: visible })
    }
    const scan = async () => {
      const token = ++generation
      const dark = glassDark()
      controls.forEach((element, id) => { if (!element.isConnected) { controls.delete(id); focused.delete(id); focusRequested.delete(id) } })
      const elements = [...document.querySelectorAll<HTMLButtonElement | HTMLInputElement>('button[data-native-glass], input[data-native-glass="search"]')]
      const items = await Promise.all(elements.map(async (element) => {
        const search = element instanceof HTMLInputElement
        if (search && !supportsSearch) return null
        if (!element.dataset.nativeGlassId) element.dataset.nativeGlassId = `${documentID}-${++nextID}`
        const id = element.dataset.nativeGlassId
        controls.set(id, element)
        if (search) {
          const wantsFocus = focused.has(id) || document.activeElement === element || (element.dataset.nativeSearchAutofocus === 'true' && !focusRequested.has(id))
          return { id, kind: 'search', label: element.getAttribute('aria-label') || element.placeholder, value: element.value,
            placeholder: element.placeholder, focused: wantsFocus, enabled: !element.disabled, maxLength: element.maxLength > 0 ? element.maxLength : 500 }
        }
        const kind = element.dataset.nativeGlass
        const text = kind === 'text' || kind === 'shield' ? element.textContent?.trim() || '' : undefined
        // 고름 = aria-pressed · 연한 고름 칩(data-native-glass-soft)은 탭 역할(role=tab)이라 aria-selected 도 본다
        const softChip = element.hasAttribute('data-native-glass-soft')
        const selected = element.getAttribute('aria-pressed') === 'true' || (softChip && element.getAttribute('aria-selected') === 'true')
        // 연한 고름: 앱은 selected 면 진한 파랑을 강제하므로 고름 표지를 빼고 연한 파랑 틴트 + 파란 글로 보낸다
        const soft = selected && softChip
        const foreground = soft ? (dark ? '#8db4f7' : '#3182f6') : selected ? '#ffffff' : dark ? '#f1f2f4' : '#191f28'
        let icon = kind === 'chat' || kind === 'document' || kind === 'close' ? await rasterize(kind, foreground) : undefined
        if (kind === 'shield' || kind === 'icon') {
          const svg = element.querySelector('svg')?.cloneNode(true) as SVGElement | undefined
          if (svg) {
            svg.setAttribute('xmlns', 'http://www.w3.org/2000/svg')
            icon = await rasterizeSvg(new XMLSerializer().serializeToString(svg).replaceAll('currentColor', foreground))
          }
        }
        // 모서리 — 숫자가 있으면 그 반지름, 없으면 앱 기본(알약) · 아이콘 크기(pt) — 없으면 앱 기본 23
        const radius = Number(element.dataset.nativeGlassRadius)
        const iconSize = Number(element.dataset.nativeGlassIconSize)
        return { id, kind: 'button', iconKind: kind === 'shield' ? 'shield' : undefined, label: element.getAttribute('aria-label') || text || '', text, icon, selected: selected && !soft, enabled: !element.disabled,
          tint: soft ? (dark ? 'rgba(72,128,236,0.38)' : 'rgba(220,232,253,0.96)') : selected ? '#629EF8' : undefined, foreground, ...(Number.isFinite(radius) && radius > 0 ? { radius } : {}), ...(Number.isFinite(iconSize) && iconSize > 0 ? { iconSize } : {}) }
      }))
      if (disposed || token !== generation) return
      models = new Map()
      items.forEach((item, index) => { if (item) models.set(elements[index], item) })
      publish()
    }
    const schedulePosition = () => {
      if (!frame && !disposed) frame = requestAnimationFrame(() => {
        frame = 0
        if (dirty) { dirty = false; void scan() } else publish()
      })
    }
    const schedule = () => { dirty = true; schedulePosition() }
    const updatePosition = () => { publish(); if (dirty) schedulePosition() }
    win.__onelineInlineGlass = { dispatch: (id, event) => {
      if (id !== documentID || disposed) return
      if (event.type === 'reset') { restore(); previous = ''; schedule(); return }
      if (event.type === 'ack') {
        if (event.revision !== revision) return
        clearTimeout(timeout)
        const newSearchSupport = event.capabilities?.includes('search') === true
        if (newSearchSupport !== supportsSearch) { supportsSearch = newSearchSupport; previous = ''; schedule() }
        const active = new Set(event.ids)
        const context = visibilityContext()
        const nextHidden = new Set<HTMLElement>()
        // 자리 읽기를 먼저 끝내고 보임을 바꾼다 — 그대로 있는 단추는 앱 유리를 계속 쥔다
        controls.forEach((element, key) => {
          if (!active.has(key) || !available(element, context) || (element instanceof HTMLInputElement && !supportsSearch)) return
          nextHidden.add(surface(element))
        })
        hidden.forEach((aria, element) => { if (!nextHidden.has(element)) reveal(element, aria) })
        nextHidden.forEach((host) => {
          if (hidden.has(host)) return
          hidden.set(host, host.getAttribute('aria-hidden'))
          host.dataset.nativeGlassReady = 'true'
          host.setAttribute('aria-hidden', 'true')
        })
        return
      }
      const control = event.id ? controls.get(event.id) : null
      if (!control || (control instanceof HTMLButtonElement && control.disabled) || !available(control)) return
      if (control instanceof HTMLInputElement) {
        if (event.type === 'input' && typeof event.value === 'string') {
          const value = event.value.slice(0, control.maxLength > 0 ? control.maxLength : 500)
          Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')?.set?.call(control, value)
          control.dispatchEvent(new Event('input', { bubbles: true }))
        }
        if (event.type === 'focus') { focused.add(event.id!); focusRequested.add(event.id!); control.blur() }
        if (event.type === 'blur' || event.type === 'submit') { focused.delete(event.id!); focusRequested.add(event.id!) }
        if (event.type === 'submit') control.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true }))
        schedule(); return
      }
      if (event.type === 'tap') { if (control instanceof HTMLButtonElement) control.click(); schedule() }
      if (event.type === 'scroll' && Number.isFinite(event.dy)) {
        let parent: HTMLElement | null = control.parentElement
        while (parent && !(parent.scrollHeight > parent.clientHeight && /auto|scroll/.test(getComputedStyle(parent).overflowY))) parent = parent.parentElement
        ;(parent || document.scrollingElement)?.scrollBy({ top: event.dy, behavior: 'instant' })
      }
    } }
    const observer = new MutationObserver(schedule)
    observer.observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['class', 'style', 'disabled', 'aria-pressed', 'aria-selected', 'data-native-glass-theme', 'data-native-nav-blocked', 'value', 'data-native-glass', 'data-native-glass-soft', 'data-leaving', 'hidden'] })
    // 테마 표지는 html 에 붙는다(body 아래만 보는 위 관찰자에 안 잡힘)
    const rootObserver = new MutationObserver(schedule)
    rootObserver.observe(document.documentElement, { attributes: true, attributeFilter: ['data-native-glass-theme', 'data-mu-theme'] })
    const motionEvents = ['animationstart', 'animationend', 'animationcancel', 'transitionrun', 'transitionend', 'transitioncancel']
    motionEvents.forEach((event) => document.addEventListener(event, updatePosition, true))
    window.addEventListener('scroll', updatePosition, { capture: true, passive: true })
    document.addEventListener('input', schedule)
    document.addEventListener('focusin', schedule)
    window.visualViewport?.addEventListener('resize', schedule)
    window.visualViewport?.addEventListener('scroll', updatePosition)
    window.addEventListener('resize', schedule)
    window.addEventListener(MASTER_UI_THEME_APPLIED_EVENT, schedule)
    document.addEventListener('visibilitychange', schedule)
    schedule()
    return () => {
      disposed = true; cancelAnimationFrame(frame); clearTimeout(timeout); observer.disconnect(); rootObserver.disconnect(); restore()
      motionEvents.forEach((event) => document.removeEventListener(event, updatePosition, true))
      window.removeEventListener('scroll', updatePosition, true); window.removeEventListener('resize', schedule)
      document.removeEventListener('input', schedule); document.removeEventListener('focusin', schedule)
      window.visualViewport?.removeEventListener('resize', schedule)
      window.visualViewport?.removeEventListener('scroll', updatePosition)
      window.removeEventListener(MASTER_UI_THEME_APPLIED_EVENT, schedule); document.removeEventListener('visibilitychange', schedule)
      // 사내 칸을 떠남 — 앱 유리를 전부 거둔다(제일 흔한 버그: 다른 화면에 유리 조각이 남음)
      bridge.postMessage({ documentID, revision: ++revision, width: innerWidth, dark: false, items: [] })
      delete win.__onelineInlineGlass
    }
  }, [pathname])
  return <style>{`[data-native-glass-ready="true"]{opacity:0!important}`}</style>
}
