'use client'

/**
 * 사내 화면 제자리 네이티브 유리(261208 사장 "ios 같은 경우는 버튼들 전부 네이티브 글래스로") — 원라인 GoltaInlineGlass 이식.
 *
 *  · iOS 앱(다리 webkit.messageHandlers.onelineInlineGlass — 앱 FreetifulGlassGlue.swift)이면 화면의 button[data-native-glass]
 *    (GlassCircle 기본 · 스케줄 머리·오늘·+) 와 input[data-native-glass="search"](ChatSearchField) 자리에 앱이 진짜 유리 단추를 그린다.
 *    앱이 ack 한 단추만 웹 단추를 투명하게(data-native-glass-ready) — 옛 앱·안드·브라우저는 웹 단추 그대로.
 *  · 자리는 웹이 정한다: 스크롤·애니메이션·키보드마다 다시 재서 보낸다. 시트(role=dialog)·덮개(data-native-nav-blocked)가 뜨면
 *    그 안 [data-native-glass-surface] 것만 — 다섯 점이 가려진 단추는 빼서 시트 위로 유리가 뜨지 않게.
 *  · 붙는 곳 = 루트 layout 의 NativeInlineGlassMount(261219 사장 "인풋이나 버튼 등등을 전부" — 예전엔 사내 칸 OfficeTabView 만).
 *    iOS 앱(다리 있음)일 때만 이 모듈을 불러온다. 주소가 바뀌면 items:[] 로 앱 유리를 전부 거두고 새로 잰다.
 *  · 아이콘 = 단추 안 <svg> · <img src> · CSS 마스크(mask-image url) 중 먼저 있는 것 — 그림·마스크는 한 색 실루엣으로 굽는다.
 *  · 글칸(261219 · 앱 compose 능력 · 원라인 빌드 160 이식): input[data-native-glass="field"](일반 한 줄 글칸 · 보내기 없음 · 리턴=완료)
 *    · input[data-native-glass="compose"](오른쪽 파랑 ↑ 보내기 · 글이 있으면 튀어나옴 · 리턴=보내기). 보이는 칸 = 가장 가까운 [data-native-search-shell].
 *    앱 글칸에 커서가 있는 동안 키보드 높이를 html 의 --native-kb 로 알린다(KSheet 가 그만큼 올라간다).
 *  · 유리 밝기 = html[data-native-glass-theme](있으면) → 사내 나이트판 html[data-mu-theme="night"] → 그 밖 라이트(프리티풀은 라이트).
 *  · 원라인과 다른 점: 머리 통유리 판(data-native-glass-panel · 유앤미 전용)은 뺐다.
 * 계약 = 앱 NativeInlineGlass.swift / NativeInlineGlassModel.swift 머리.
 */
import { useEffect } from 'react'
import { usePathname } from 'next/navigation'
import { rasterize, rasterizeSvg } from '@/office/lib/native-glass/useNativeGlass'
import { MASTER_UI_THEME_APPLIED_EVENT } from '@/office/lib/employee/master-ui'

type InlineEvent = { type: 'ack' | 'tap' | 'scroll' | 'reset' | 'input' | 'focus' | 'blur' | 'submit' | 'keyboard' | 'chip' | 'filter'; revision?: number; ids?: string[]; capabilities?: string[]; id?: string; dy?: number; value?: string }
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

/**
 * 단추 안 '지금 보이는' svg — 돋보기↔X 처럼 svg 두 개를 투명도·display 로 바꿔 보이는 단추(채팅 목록·웨딩숲 검색 열기)가 있어
 * 첫 svg 만 읽으면 닫힌 쪽 그림이 그려진다. 단추 자신은 유리가 덮은 뒤 투명(data-native-glass-ready)이라 단추 아래만 본다.
 */
function visibleSvg(button: HTMLElement): SVGElement | undefined {
  const all = Array.from(button.querySelectorAll('svg')).filter((svg) => !svg.parentElement?.closest('svg'))
  const shown = all.find((svg) => {
    for (let node: Element | null = svg; node && node !== button; node = node.parentElement) {
      const style = getComputedStyle(node)
      if (style.display === 'none' || style.visibility === 'hidden' || Number(style.opacity) < 0.5) return false
    }
    return true
  })
  return shown || all[0]
}

/** 그림·마스크 아이콘(같은 출처 svg/png) → 한 색 실루엣 PNG(72px) — 캔버스 source-in 으로 칠한다. 못 그리면 '' */
const tintCache = new Map<string, Promise<string>>()
function rasterizeTinted(url: string, color: string): Promise<string> {
  const key = `${color}|${url}`
  const hit = tintCache.get(key)
  if (hit) return hit
  const job = new Promise<string>((resolve) => {
    const img = new Image()
    img.onload = () => {
      try {
        const c = document.createElement('canvas')
        c.width = c.height = 72
        const g = c.getContext('2d')!
        const w = img.naturalWidth || 72, h = img.naturalHeight || 72, k = 72 / Math.max(w, h)
        g.drawImage(img, (72 - w * k) / 2, (72 - h * k) / 2, w * k, h * k)
        g.globalCompositeOperation = 'source-in'
        g.fillStyle = color
        g.fillRect(0, 0, 72, 72)
        resolve(c.toDataURL('image/png'))
      } catch { resolve('') }
    }
    img.onerror = () => resolve('')
    img.src = url
  })
  tintCache.set(key, job)
  return job
}

/** 단추 안 그림·마스크 아이콘 주소 — <img src> 먼저, 없으면 mask-image: url(…) 을 단 칸 */
function iconUrlOf(button: HTMLElement): string | null {
  const img = button.querySelector('img')
  if (img && (img.currentSrc || img.src)) return img.currentSrc || img.src
  for (const el of [button, ...button.querySelectorAll<HTMLElement>('*')]) {
    const cs = getComputedStyle(el)
    const mask = cs.getPropertyValue('mask-image') || cs.getPropertyValue('-webkit-mask-image')
    const m = mask && /url\(["']?([^"')]+)["']?\)/.exec(mask)
    if (m) return new URL(m[1], location.href).href
  }
  return null
}

const FIELD_SELECTOR = 'input[data-native-glass="search"], input[data-native-glass="field"], input[data-native-glass="compose"]'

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
    // 'compose' = 앱이 일반 글칸·보내기 글칸을 그린다(프리티풀 2.2.4(26)+ · 원라인 160+)
    let supportsCompose = false
    const glassKind = (element: HTMLElement) => element.dataset.nativeGlass
    const fieldSupported = (element: HTMLElement) => {
      const k = glassKind(element)
      return k === 'search' ? supportsSearch : (k === 'field' || k === 'compose') ? supportsSearch && supportsCompose : true
    }
    const root = document.documentElement
    const setKeyboard = (dy: number) => {
      const v = Math.max(0, Math.round(dy))
      if (v) root.style.setProperty('--native-kb', `${v}px`); else root.style.removeProperty('--native-kb')
      window.dispatchEvent(new CustomEvent('native-glass-keyboard', { detail: { dy: v } }))
    }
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
      const elements = [...document.querySelectorAll<HTMLButtonElement | HTMLInputElement>(`button[data-native-glass], ${FIELD_SELECTOR}`)]
      const items = await Promise.all(elements.map(async (element) => {
        const search = element instanceof HTMLInputElement
        if (search && !fieldSupported(element)) return null
        if (!element.dataset.nativeGlassId) element.dataset.nativeGlassId = `${documentID}-${++nextID}`
        const id = element.dataset.nativeGlassId
        controls.set(id, element)
        if (search) {
          const wantsFocus = focused.has(id) || document.activeElement === element || (element.dataset.nativeSearchAutofocus === 'true' && !focusRequested.has(id))
          const k = glassKind(element)
          // 일반 글칸(field) = 보내기 없는 보내기 글칸 · 보내기 글칸(compose) = 글이 있으면 파랑 ↑
          const compose = k === 'field' ? { sendable: false, returnKey: element.enterKeyHint === 'next' || element.enterKeyHint === 'send' ? element.enterKeyHint : 'done' }
            : k === 'compose' ? { sendable: element.dataset.nativeSendable ? element.dataset.nativeSendable === 'true' : !!element.value.trim(),
              tint: element.dataset.nativeSendTint || '#3182F6', ink: element.dataset.nativeSendInk || '#FFFFFF', returnKey: 'send' }
            : undefined
          return { id, kind: 'search', label: element.getAttribute('aria-label') || element.placeholder, value: element.value,
            placeholder: element.placeholder, focused: wantsFocus, enabled: !element.disabled && !element.readOnly, maxLength: element.maxLength > 0 ? element.maxLength : 500,
            ...(compose ? { compose } : {}) }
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
          const svg = visibleSvg(element)?.cloneNode(true) as SVGElement | undefined
          if (svg) {
            svg.setAttribute('xmlns', 'http://www.w3.org/2000/svg')
            icon = await rasterizeSvg(new XMLSerializer().serializeToString(svg).replaceAll('currentColor', foreground))
          } else {
            // 그림(<img>)·CSS 마스크 아이콘(프리티풀 qd-back·Ic 등) — 한 색 실루엣으로
            const url = iconUrlOf(element)
            if (url) icon = (await rasterizeTinted(url, foreground)) || undefined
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
        const newComposeSupport = event.capabilities?.includes('compose') === true
        if (newSearchSupport !== supportsSearch || newComposeSupport !== supportsCompose) { supportsSearch = newSearchSupport; supportsCompose = newComposeSupport; previous = ''; dirty = true; schedule() }
        const active = new Set(event.ids)
        const context = visibilityContext()
        const nextHidden = new Set<HTMLElement>()
        // 자리 읽기를 먼저 끝내고 보임을 바꾼다 — 그대로 있는 단추는 앱 유리를 계속 쥔다
        controls.forEach((element, key) => {
          if (!active.has(key) || !available(element, context) || (element instanceof HTMLInputElement && !fieldSupported(element))) return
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
      // 앱 글칸에 커서가 있는 동안 키보드 높이(웹 px) — 시트가 그만큼 올라간다
      if (event.type === 'keyboard') { setKeyboard(Number(event.dy) || 0); return }
      const control = event.id ? controls.get(event.id) : null
      if (!control || (control instanceof HTMLButtonElement && control.disabled) || !available(control)) return
      if (control instanceof HTMLInputElement) {
        // 리턴(submit)·커서 빠짐(blur)에도 앱이 그때 값을 싣는다 — 웹 칸이 아직 옛 값이면 먼저 맞춘다(Enter 처리가 새 값을 보게)
        if ((event.type === 'input' || ((event.type === 'submit' || event.type === 'blur') && event.value !== control.value)) && typeof event.value === 'string') {
          const value = event.value.slice(0, control.maxLength > 0 ? control.maxLength : 500)
          Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')?.set?.call(control, value)
          control.dispatchEvent(new Event('input', { bubbles: true }))
        }
        if (event.type === 'focus') { focused.add(event.id!); focusRequested.add(event.id!); control.blur() }
        // 보내기 글칸(compose)은 보낸 뒤에도 커서 그대로(톡처럼 이어 넣기) · 검색·일반 글칸은 리턴이면 키보드를 내린다
        const keep = glassKind(control) === 'compose'
        if (event.type === 'blur' || (event.type === 'submit' && !keep)) { focused.delete(event.id!); focusRequested.add(event.id!) }
        if (event.type === 'submit') {
          // 한 박자 뒤에 — 앱은 '마지막 글자(input)'와 '리턴(submit)'을 한 번에 보낸다. 바로 Enter 를 쏘면 React 가 새 값을 그리기 전이라
          // onKeyDown 이 옛 값(빈 칸)을 본다(261219 시뮬레이터: 방 이름 글칸 리턴이 빈 이름으로 처리)
          window.setTimeout(() => {
            if (disposed || !control.isConnected) return
            const enter = new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true })
            control.dispatchEvent(enter)
            // 일반 글칸이 폼 안이고 아무도 Enter 를 안 받았으면 폼을 보낸다(웹 키보드의 리턴과 같게)
            if (!enter.defaultPrevented && glassKind(control) === 'field' && control.form) control.form.requestSubmit()
          }, 0)
        }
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
    observer.observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['class', 'style', 'disabled', 'readonly', 'aria-pressed', 'aria-selected', 'data-native-glass-theme', 'data-native-nav-blocked', 'value', 'data-native-glass', 'data-native-glass-soft', 'data-native-sendable', 'data-leaving', 'hidden', 'placeholder', 'src'] })
    // 테마 표지는 html 에 붙는다(body 아래만 보는 위 관찰자에 안 잡힘)
    const rootObserver = new MutationObserver(schedule)
    rootObserver.observe(document.documentElement, { attributes: true, attributeFilter: ['data-native-glass-theme', 'data-mu-theme'] })
    const motionEvents = ['animationstart', 'animationend', 'animationcancel', 'transitionrun', 'transitionend', 'transitioncancel']
    // 유리 단추 안 그림이 투명도로 바뀌면(돋보기↔X) 끝난 뒤 다시 읽는다 — 바뀌는 중엔 옛 그림이 아직 보이는 값이라
    const iconSwap = (event: Event) => { if (event.target instanceof Element && event.target.closest('button[data-native-glass]')) schedule() }
    document.addEventListener('transitionend', iconSwap, true)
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
      disposed = true; cancelAnimationFrame(frame); clearTimeout(timeout); observer.disconnect(); rootObserver.disconnect(); restore(); setKeyboard(0)
      motionEvents.forEach((event) => document.removeEventListener(event, updatePosition, true))
      document.removeEventListener('transitionend', iconSwap, true)
      window.removeEventListener('scroll', updatePosition, true); window.removeEventListener('resize', schedule)
      document.removeEventListener('input', schedule); document.removeEventListener('focusin', schedule)
      window.visualViewport?.removeEventListener('resize', schedule)
      window.visualViewport?.removeEventListener('scroll', updatePosition)
      window.removeEventListener(MASTER_UI_THEME_APPLIED_EVENT, schedule); document.removeEventListener('visibilitychange', schedule)
      // 화면을 떠남 — 앱 유리를 전부 거둔다(제일 흔한 버그: 다른 화면에 유리 조각이 남음)
      bridge.postMessage({ documentID, revision: ++revision, width: innerWidth, dark: false, items: [] })
      delete win.__onelineInlineGlass
    }
  }, [pathname])
  return <style>{`[data-native-glass-ready="true"]{opacity:0!important}`}</style>
}
