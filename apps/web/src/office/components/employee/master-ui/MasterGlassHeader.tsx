'use client'

/**
 * 마스터(master@aa.aa·사내 계정) 화면 머리 = 원라인 iOS 앱 네이티브 유리 머리(2026-12-04 사장 "master@aa.aa 사내계정 ui 네이티브처럼 상단에 헤더나
 * 세이프티에어리어 영역만큼 웹뷰 만들어주고 버튼들 네이티브 리퀴드글래스 다 적용해줘").
 *
 *  · 앱(유리 통로 onelineGlass · 계약 lib/native-glass/contract.ts)이 있으면 상태바 바로 아래 44 줄에 앱이 진짜 UIGlassEffect 로
 *    뒤로(동그라미)·제목·오른쪽 단추(알약)를 그린다. 웹은 자기 머리 글·단추를 빼고 그 자리(웹뷰 위 끝 ~ 앱 머리 아래 끝 = 상태바 + 44)만 바탕색으로 비운다
 *    — 본문은 그 밑에서 시작한다. 높이 = 앱이 알려 준 glass.top − 안전영역 위(이 머리는 늘 안전영역 바로 밑에서 시작한다: 떠 있는 판은 iOS 뿌리 패딩,
 *    탭 판·마스터 홈은 레이아웃 뿌리 패딩). 재지 않고 CSS 로 빼서 판 등장 애니메이션(이동) 중에도 틀리지 않는다.
 *  · 앱이 없으면(안드·브라우저·옛 앱) children(종전 웹 머리) 그대로 — 모양 무변경.
 *  · 덮개: 머리 자리를 다른 판(시트 딤·전체 화면 판)이 덮으면 앱 머리를 숨긴다(hidden). 앱 유리는 웹뷰 위층이라 두면 시트 위에 떠 보이고 눌린다.
 *    판정 = 머리 자리 세 점의 맨 위 요소가 이 머리 안인가(토스트·누름 없는 장식은 무시) — DOM 이 바뀔 때마다 한 프레임에 한 번.
 *  · 여러 머리가 같이 있으면 나중에 붙은 것이 앱에 간다(useNativeGlass 쌓기).
 */
import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { nativeGlassAvailable, useNativeGlass, type GlassButtonInput, type GlassSpecInput } from '@/office/lib/native-glass/useNativeGlass'
import type { GlassEvent, GlassSearch, GlassTabs } from '@/office/lib/native-glass/contract'
import { WebGlassBar } from './WebGlassBar'

const BACK_ID = 'mus.back'
const TITLE_ID = 'mus.title'
/** 앱 머리 줄 높이(계약: 알약 줄 44) — layout 이 오기 전 한 왕복 동안 버티는 값 */
const GLASS_ROW = 44
/** 안드(웹 유리) 머리 위 여백 — 안드 웹뷰는 상태바 밑에서 시작해 env(safe-area-inset-top)=0 이라 단추가 상태바에 붙어 보였다
 *  (261207 쩜오 사장 "안드로이드는 헤더가 너무 협소해서 검색버튼 같은게 세이프티에어리어에 너무 닿고 · 메세지 같은 느낌으로 넉넉하게") — 메세지 머리(12 + --emp-and-top)와 같은 느낌 */
const ANDROID_HEAD_TOP = 12
function isAndroidUa(): boolean {
  return typeof navigator !== 'undefined' && /Android/i.test(navigator.userAgent || '')
}
/** 덮개 판정에서 건너뛸 것 — 토스트(맨 위에 잠깐 뜸) */
const COVER_IGNORE = '[data-sonner-toaster], [data-sonner-toast], [data-glass-ignore-cover]'

export type MasterGlassButton = GlassButtonInput

export interface MasterGlassHeadOptions {
  /** 앱 머리 제목(글자만) */
  title: string
  /** 제목 옆 회색 글(개수 등 짧게) */
  subtitle?: string
  /** 있으면 왼쪽 뒤로 동그라미 + 가운데 제목, 없으면(탭 첫 화면) 제목이 왼쪽 */
  back?: { label: string; onClick: () => void; icon?: GlassButtonInput['icon'] }
  /** 오른쪽 유리 단추들(누름 = onTap(id)) — 웹 머리 오른쪽 단추와 같은 일을 할 것 */
  trailing?: MasterGlassButton[]
  onTap?: (id: string) => void
  night: boolean
  /** false = 앱에 아무것도 안 보내고 웹 머리 그대로(마스터가 아닌 세션이 같은 화면을 쓸 때) */
  enabled?: boolean
  /** 제목 자리 — 기본: 뒤로 있으면 가운데, 없으면 왼쪽. 오른쪽 단추가 넓으면 'leading' */
  align?: 'leading' | 'center'
  /** 화면 아래 떠 있는 유리 단추(누름 = onTap(id)) — 같은 판에 실어 보낸다(판은 화면당 하나 · 쩜오 홈 '+' 예약) */
  floating?: GlassSpecInput['floating']
  /** true = 웹 팝업이 떠 있다(딤) — 앱 머리·떠 있는 단추를 숨긴다(덮개 판정이 못 잡는 팝업까지 · 261204 쩜오 "딤 위로 요소가 올라옴") */
  covered?: boolean
  /** 제목을 누를 수 있으면(라운지 카테고리 서랍) — 앱 제목 누름 = 이 함수 */
  titleTap?: () => void
  /** 제목 뒤 ⌄ */
  titleChevron?: boolean
  /**
   * 화면 끝까지(261204 쩜오 "위에서부터 아래까지 그라데이션 블러느낌으로 헤더") — 본문이 상태바·앱 머리 밑으로 지나간다.
   * 웹은 머리 자리를 화면 맨 위부터(뿌리 위 패딩 없이 — 빈칸에 data-emp-edge-top) head 높이만 비우고, 앱이 그늘(fade = 흐림 + 바탕색 그라데이션)을 그린다.
   * 빈칸은 sticky 가 아니다(본문과 같이 밀려 올라간다). 그늘 바탕색 = 빈칸 조상 바탕색(새 앱 49+).
   */
  edge?: boolean
  /** 앱 머리 그늘 켜기(edge 화면에서 스크롤했을 때 등) — 기본 꺼짐 */
  fade?: boolean
  /** 제목 자리 그림(data URL · 새 앱 49+) — title 은 옛 앱용으로 같이 */
  titleImage?: string
  /** 머리 밑 유리 탭 줄(새 앱 caps.tabs) — 누름 = onTap(칸 id) */
  tabs?: GlassTabs | null
  /** 제목 글자 크기 pt(새 앱 50+ · 옛 앱은 17) */
  titleSize?: number
  /** 머리 검색칸(새 앱 51+ caps.search) — 있으면 앱이 제목 자리를 유리 글칸으로. 옛 앱은 버림 → capsSearch 로 웹 글칸을 그릴지 정한다 */
  search?: GlassSearch | null
  /** 머리 검색칸 글 바뀜(submit = 키보드 '검색') */
  onSearch?: (text: string, submit: boolean) => void
  /**
   * 앱 다리가 없을 때(안드 앱·브라우저) 웹이 iOS 유리 머리를 흉내 내 그린다(261204 쩜오 사장 "ios랑 안드로이드랑 맞춰줘 · 헤더 최대한 ios 에 맞춰서").
   * 켜지면 native=true 처럼 굴어(화면은 iOS 와 같은 배치 갈래) head 칸(headStyle = sticky) 안에 webHead(WebGlassBar)를 넣는다 · 탭·검색칸도 웹이 그린다.
   * iOS 앱(다리 있음)에선 아무 일도 안 한다.
   */
  webGlass?: boolean
}

/** 위 안전영역(px) — env() 를 재 본다(안드 웹뷰는 보통 0) */
function readSafeTop(): number {
  if (typeof document === 'undefined') return 0
  const d = document.createElement('div')
  d.style.cssText = 'position:fixed;top:0;left:0;width:0;height:env(safe-area-inset-top,0px);visibility:hidden;pointer-events:none'
  document.body.appendChild(d)
  const h = d.getBoundingClientRect().height
  d.remove()
  return Number.isFinite(h) ? h : 0
}

/** 머리 상태 — native = 앱이 머리를 그리는 중(웹 머리 글·단추는 빼고 headStyle 높이만 비운다) */
export function useMasterGlassHead({ title, subtitle, back, trailing, onTap, night, enabled = true, align, floating, covered: coveredProp = false, titleTap, titleChevron, edge = false, fade = false, titleImage, tabs, titleSize, search, onSearch, webGlass = false }: MasterGlassHeadOptions) {
  // 머리 요소 = 상태(콜백 ref) — 렌더 중 ref 를 읽지 않게(React Compiler 규칙) · 붙고 떨어질 때 덮개 판정을 다시 건다
  const [el, setEl] = useState<HTMLElement | null>(null)
  const [covered, setCovered] = useState(false)
  /** edge 화면 그늘 바탕색 = 빈칸 조상 바탕색(테마 바뀌면 다시) */
  const [fadeTint, setFadeTint] = useState<string | undefined>(undefined)
  const spec: GlassSpecInput | null = !enabled ? null : covered || coveredProp ? { dark: night, hidden: true } : {
    dark: night,
    top: {
      leading: back ? [{ id: BACK_ID, label: back.label, icon: back.icon ?? 'back' }] : [],
      title,
      ...(subtitle ? { subtitle } : {}),
      ...(titleTap ? { titleId: TITLE_ID } : {}),
      ...(titleChevron ? { titleChevron: true } : {}),
      ...(titleImage ? { titleImage } : {}),
      ...(titleSize ? { titleSize } : {}),
      ...(search ? { search } : {}),
      align: align ?? (back ? 'center' : 'leading'),
      trailing: trailing && trailing.length > 0 ? trailing : undefined,
      // 본문이 머리 밑에서 시작하는 화면은 그늘이 필요 없다 — edge 화면만 부른 쪽이 켠다(스크롤했을 때)
      fade: edge && fade,
      ...(edge && fadeTint ? { fadeTint } : {}),
      ...(tabs && tabs.items.length > 0 ? { tabs } : {}),
    },
    ...(floating ? { floating } : {}),
  }
  const onGlassEvent = (e: GlassEvent) => {
    if (e.type === 'searchText' || e.type === 'searchSubmit') { onSearch?.(e.text, e.type === 'searchSubmit'); return }
    if (e.type !== 'tap') return
    if (e.id === BACK_ID) back?.onClick()
    else if (e.id === TITLE_ID) titleTap?.()
    else onTap?.(e.id)
  }
  const glass = useNativeGlass(spec, onGlassEvent)
  // 웹 유리(앱 다리 없음) — 붙은 뒤 그리기 전에 판정(iOS 는 다리가 있어 늘 false · 첫 그림은 종전 웹 머리와 같다)
  const [noBridge, setNoBridge] = useState(false)
  const [safeTop, setSafeTop] = useState(0)
  const [andTop, setAndTop] = useState(0)
  useLayoutEffect(() => {
    if (!webGlass || nativeGlassAvailable()) return
    setNoBridge(true)
    setSafeTop(readSafeTop())
    setAndTop(isAndroidUa() ? ANDROID_HEAD_TOP : 0)
  }, [webGlass])
  const webOn = enabled && webGlass && noBridge
  const native = enabled && (glass.active || webOn)
  // 덮개 판정이 머리 높이를 읽는 곳(효과를 다시 걸지 않게 ref)
  const headRef = useRef(0)
  useEffect(() => { headRef.current = glass.head }, [glass.head])

  // 덮개 판정 — 앱이 있을 때만(웹 머리면 웹 판끼리 알아서 겹친다)
  useEffect(() => {
    if (!enabled || !glass.available || !el) return
    let frame = 0
    /** edge 화면 — 빈칸은 본문과 같이 밀려 올라가 머리 자리엔 본문이 지나간다. 덮개 = 머리 자리 맨 위 요소가 고정(fixed) 판 안일 때만 */
    const inFixed = (n: Element | null) => {
      for (let e = n; e && e !== document.body; e = e.parentElement) if (getComputedStyle(e).position === 'fixed') return true
      return false
    }
    const check = () => {
      frame = 0
      if (edge) {
        const y = Math.max(1, (headRef.current > 0 ? headRef.current : 64) - 22)
        const hidden = [0.2, 0.5, 0.8].some((fx) => {
          const hit = document.elementFromPoint(window.innerWidth * fx, y)
          if (!hit || el.contains(hit) || hit.closest(COVER_IGNORE)) return false
          return inFixed(hit)
        })
        setCovered((prev) => (prev === hidden ? prev : hidden))
        return
      }
      const r = el.getBoundingClientRect()
      if (r.width < 1 || r.height < 1) return
      const y = Math.min(window.innerHeight - 1, Math.max(0, r.top + r.height / 2))
      const hidden = [0.2, 0.5, 0.8].some((fx) => {
        const hit = document.elementFromPoint(r.left + r.width * fx, y)
        if (!hit || el.contains(hit)) return false
        return !hit.closest(COVER_IGNORE)
      })
      setCovered((prev) => (prev === hidden ? prev : hidden))
    }
    const schedule = () => { if (!frame) frame = requestAnimationFrame(check) }
    schedule()
    const mo = new MutationObserver(schedule)
    mo.observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'style', 'hidden', 'aria-hidden', 'open'] })
    window.addEventListener('resize', schedule)
    document.addEventListener('transitionend', schedule, true)
    document.addEventListener('animationend', schedule, true)
    return () => {
      cancelAnimationFrame(frame)
      mo.disconnect()
      window.removeEventListener('resize', schedule)
      document.removeEventListener('transitionend', schedule, true)
      document.removeEventListener('animationend', schedule, true)
    }
  }, [enabled, glass.available, el, edge])

  // edge 그늘 바탕색 — 빈칸 위로 처음 만나는 칠한 바탕(rgb(…)) · 테마(emp-theme-change)·밤낮 바뀌면 다시
  useEffect(() => {
    if (!native || !edge || !el) return
    const read = () => {
      for (let n: HTMLElement | null = el.parentElement; n; n = n.parentElement) {
        const bg = getComputedStyle(n).backgroundColor
        if (bg && bg !== 'transparent' && !/rgba\([^)]*,\s*0\)$/.test(bg)) { setFadeTint((p) => (p === bg ? p : bg)); return }
      }
    }
    read()
    const t = window.setTimeout(read, 400) // 테마 CSS 가 늦게 붙는 첫 그림
    window.addEventListener('emp-theme-change', read)
    return () => { window.clearTimeout(t); window.removeEventListener('emp-theme-change', read) }
  }, [native, edge, el, night])

  const row = glass.top > 0 ? glass.top : 0
  const webHeadPx = (edge ? safeTop : 0) + andTop + GLASS_ROW
  const headStyle: CSSProperties | undefined = !native ? undefined : webOn ? {
    // 웹 유리 = 머리 칸이 그대로 sticky 머리(앱 유리처럼 본문이 밑으로 지나간다) · 칸 자체는 눌림 통과, 단추만 눌린다
    position: 'sticky', top: 0, zIndex: 75, pointerEvents: 'none',
    height: edge ? `calc(env(safe-area-inset-top, 0px) + ${GLASS_ROW + andTop}px)` : `${GLASS_ROW + andTop}px`,
    minHeight: 0, paddingTop: 0, paddingBottom: 0, flexShrink: 0,
  } : edge ? {
    // 화면 맨 위(뿌리 위 패딩 없음)부터 앱 머리 아래 끝까지 — 탭을 보내도 탭 줄은 빼고(탭 자리는 부른 쪽 sticky 줄이 맡는다)
    height: glass.head > 0 ? `${glass.head}px` : `calc(env(safe-area-inset-top, 0px) + ${GLASS_ROW}px)`,
    minHeight: 0, paddingTop: 0, paddingBottom: 0, flexShrink: 0,
  } : {
    height: row > 0 ? `max(0px, calc(${row}px - env(safe-area-inset-top, 0px)))` : `${GLASS_ROW}px`,
    minHeight: 0, paddingTop: 0, paddingBottom: 0,
  }
  /** 앱이 떠 있는 단추도 그리는 중 — 웹 단추를 숨긴다(덮개로 숨긴 동안도 웹 단추는 그대로 숨김 — 팝업 밑에서 깜빡이지 않게) · 웹 유리는 웹 단추 그대로 */
  const floatingNative = native && !webOn && !!floating
  /** 화면 위에서 앱 머리줄 아래 끝까지(px · 모르면 0) — edge 화면의 sticky 줄 top */
  const head = webOn ? webHeadPx : native ? glass.head : 0
  /** 앱이 머리 밑 유리 탭 줄을 그릴 수 있다(웹 유리는 웹이 그린다) */
  const capsTabs = webOn || (native && !!glass.caps?.tabs)
  const capsSearch = webOn || (native && !!glass.caps?.search)
  /** 웹 유리 머리 — 머리 칸(headStyle) 안에 넣는다 · 덮개면 숨김 */
  const webHead: ReactNode = webOn && spec?.top && !spec.hidden ? (
    <WebGlassBar emit={onGlassEvent} spec={{
      dark: night,
      leading: spec.top.leading ?? [],
      trailing: spec.top.trailing ?? [],
      title: spec.top.title,
      subtitle: spec.top.subtitle,
      titleId: spec.top.titleId,
      titleChevron: spec.top.titleChevron,
      titleImage: spec.top.titleImage,
      titleSize: spec.top.titleSize,
      align: spec.top.align,
      search: spec.top.search ?? null,
      tabs: spec.top.tabs ?? null,
      edge,
      fade: edge && fade,
      fadeTint,
    }} />
  ) : null
  return { setRef: setEl, native, headStyle, floatingNative, head, capsTabs, capsSearch, webHead, web: webOn }
}

/** 머리 한 줄 — 앱이면 빈 칸(높이만), 아니면 children(종전 웹 머리) */
export function MasterGlassHeader({ className, style, children, testId, ...opts }: MasterGlassHeadOptions & {
  /** 웹 머리(<header>) 클래스 — 앱일 때도 바탕색은 이 클래스가 칠한다 */
  className?: string
  style?: CSSProperties
  /** 종전 웹 머리 안쪽(앱이면 안 그림) */
  children: ReactNode
  testId?: string
}) {
  const head = useMasterGlassHead(opts)
  return <GlassHeadBox {...head} className={className} style={style} testId={testId}>{children}</GlassHeadBox>
}

/** useMasterGlassHead 결과를 펼쳐 받아 <header> 를 그린다(훅을 직접 쓰는 껍데기용 — <GlassHeadBox {...head} …>) */
export function GlassHeadBox({ setRef, native, headStyle, className, style, children, testId, webHead }: Pick<ReturnType<typeof useMasterGlassHead>, 'setRef' | 'native' | 'headStyle'> & { floatingNative?: boolean; head?: number; capsTabs?: boolean; webHead?: ReactNode; web?: boolean; capsSearch?: boolean } & {
  className?: string; style?: CSSProperties; children: ReactNode; testId?: string
}) {
  return (
    <header
      ref={setRef}
      className={className}
      data-testid={testId}
      data-master-glass-head={native ? 'native' : 'web'}
      style={native ? { ...style, ...headStyle } : style}
    >
      {native ? (webHead ?? null) : children}
    </header>
  )
}
