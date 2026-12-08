'use client'

/**
 * 플랫폼 마스터 서브화면 공통 껍데기 — 프리티풀 라이트(2026-10-20 사장 "master@aa.aa여기 ui를 프리티풀처럼 디자인해줘").
 * 기준(읽기만 해서 값을 옮김): freetiful apps/web
 *  · 머리 = 탭 머리(chat/page.tsx 901-908 — 제목 20/700 · 자간 -0.02em) + 상세 키트 뒤로 버튼(.qd-header/.qd-back — 56 · 40 원 · 누르면 #F2F4F6 ·
 *    BackIcon 26 = quick-match back.svg 를 #191F28 마스크로) — "‹ + 제목" 한 줄.
 *  · 바탕 흰색(상세 화면) · 줄 카드 = QdRow(.qd-card 1.5px #E5E8EB r16 · 아이콘 칸 44 r12 #F2F4F6 · 제목 17/600 #333D4B · 힌트 13 #8B95A1 · 꺾쇠 18 #B0B8C1).
 *  · 등장 = 판은 종전 floatIn 그대로(직원앱 풀스크린 공통) + 제목 아래→위 페이드(qdFadeUp .5s) + 본문 칸 차례 등장(QdBody — 0.3s + i×0.07s, 오른쪽→왼쪽).
 *    본문은 화면마다 모양이 달라(종전 그림 그대로) 클래스로 못 건다 → 처음 그릴 때 화면 안에 보이는 칸에만 인라인 애니메이션을 한 번 걸고 끝나면 지운다.
 *    열고 0.7초 안에 도착한 목록 칸은 차례를 이어 받는다(아니면 목록이 먼저 '뚝' 뜨고 위 칸이 나중에 들어온다). 그 뒤 새로 그린 칸(새로고침)은 안 건다
 *    — 새로고침마다 0.3s 늦게 뜨면 굼뜨다. 자체 차례 등장(.mus-a-item)이 있는 화면은 건너뛴다.
 *  · 누름 칸 44(명세) — 뒤로·머리 아이콘은 보이는 원 40 을 44 버튼 안에 둔다(눌림 색은 원에만).
 *  · 뿌리 key=screen — 같은 껍데기끼리 화면이 바뀌어도(관리 › → 백과사전, 지원함 → 대화) 판·제목·본문 등장이 새로 돈다.
 *
 * 안쪽 표·폼은 종전 그림을 두고 **색 토큰만** 맞춘다 — 뿌리의 .mu-tone 아래에서 다크 디자인 유틸(text-white · bg-[#2C2C2C] · border-white/10 …)을
 *   프리티풀 회색 사다리·강조색으로 다시 칠한다((employee)/employee-master-ui.css). 이 파일 자체는 다시 매핑되지 않는 hex 만 쓴다(master-ui.test.ts 가 지킴).
 * 나이트판(2026-10-20 사장 "그리고 master@aa.aa뷰도 나이트 버전도 추가해줘") — 마스터가 나이트를 고르면(useMasterUiNight) 뿌리에 .mu-tone 대신
 *   .mu-night 을 단다 → 안쪽 다크 유틸과 이 파일의 프리티풀 hex 를 (employee)/employee-master-night.css 가 나이트 사다리로 칠한다(둘이 같이 붙지 않는다).
 *   뿌리·머리 바탕(자기 자신이라 자손 규칙이 못 닿음)만 여기서 나이트 무대 #0B0F15 · 글자 #E7EAF1 로 바꿔 단다. 구조·모션은 그대로.
 *
 * ⚠ 뿌리 클래스 `fixed inset-0 z-[100] flex flex-col` 는 지울 수 없다 — globals.css 의 하단 네비 숨김(:has(.fixed.inset-0.flex.flex-col.z-[100]))과
 *   iOS 안전영역 자동 패딩(.fixed.inset-0.flex.flex-col)이 이 조합에 걸려 있다. 안드 하드웨어 뒤로가기는 마이페이지의 서브화면 공통 핸들러가 받는다(여기선 화면만).
 * ⚠ 그 CSS 는 **웹** 하단 네비만 숨긴다 — 앱 네이티브 탭바는 레이아웃의 data-native-nav-blocked(modalCount)만 보므로 껍데기가 떠 있는 동안 pushModal 을 든다
 *   (2026-11-09 사장 "마스터에 워크키퍼 가입자 화면에 네이티브바가 보이는데 이거 여기선 보이면 안됨").
 */
import { useEffect, useLayoutEffect, useRef, type CSSProperties, type ReactNode } from 'react'
import { useEmployeeUiStore } from '@/office/stores/employeeUiStore'
import { useMasterUiNight } from './useMasterUiNight'
import { GlassHeadBox, useMasterGlassHead, type MasterGlassButton } from './MasterGlassHeader'

/** 퀵매칭 뒤로 화살표(freetiful public/quick-match/icons/back.svg 원본 경로) — 마스크로 글자색을 칠한다. 원본처럼 꺾쇠가 칸 오른쪽으로 치우친 그림 */
const BACK_MASK = `url("data:image/svg+xml,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M20.8 20.6996C20.5 20.6996 20.2 20.5996 20 20.2996L12.5 12.7996C12 12.2996 12 11.5996 12.5 11.0996L20 3.59961C20.5 3.09961 21.2 3.09961 21.7 3.59961C22.2 4.09961 22.2 4.79961 21.7 5.29961L14.9 11.9996L21.6 18.6996C22.1 19.1996 22.1 19.8996 21.6 20.3996C21.4 20.5996 21.1 20.6996 20.8 20.6996Z" fill="#000"/></svg>',
)}")`

export function MusBackIcon() {
  return (
    <i
      aria-hidden="true"
      className="block h-[26px] w-[26px] bg-[#191F28]"
      style={{
        WebkitMaskImage: BACK_MASK, maskImage: BACK_MASK,
        WebkitMaskSize: 'contain', maskSize: 'contain',
        WebkitMaskRepeat: 'no-repeat', maskRepeat: 'no-repeat',
        WebkitMaskPosition: 'center', maskPosition: 'center',
      }}
    />
  )
}

/** 머리 오른쪽 글자 버튼(프리티풀 이름 줄 '설정 | 로그아웃' 글자 링크 어법 — 14/500 #8B95A1 · 누르면 #4E5968 · 누름 높이 44) */
export function MusHeadText({ onClick, disabled, children }: { onClick: () => void; disabled?: boolean; children: ReactNode }) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className="flex h-[44px] shrink-0 items-center gap-1 px-2 text-[14px] font-medium text-[#8B95A1] transition-colors active:text-[#4E5968] disabled:opacity-40"
    >
      {children}
    </button>
  )
}

/** 머리 오른쪽 둥근 아이콘 버튼(보이는 원 40 · 누르면 #F2F4F6 — .qd-back 과 같은 판 · 누름 칸 44) */
export function MusHeadIcon({ onClick, label, children }: { onClick: () => void; label: string; children: ReactNode }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      className="group flex h-[44px] w-[44px] shrink-0 items-center justify-center text-[#333D4B]"
    >
      <span className="flex h-[40px] w-[40px] items-center justify-center rounded-full transition-colors group-active:bg-[#F2F4F6]">{children}</span>
    </button>
  )
}

/** 본문 차례 등장(프리티풀 QdBody 값 — musSlideIn .46s · 0.3s + i×0.07s · 8칸째부터는 8칸째 지연) */
const MUS_BODY_STEP = 0.07
const MUS_BODY_MAX = 8
/** 열린 뒤 이 시간 안에 도착한 칸(불러온 목록 등)도 차례에 이어 붙인다 — 그 뒤 새로 그린 칸(새로고침)은 안 건다 */
const MUS_LATE_WINDOW = 0.7

const musSlot = (i: number) => 0.3 + Math.min(i, MUS_BODY_MAX - 1) * MUS_BODY_STEP

/** 차례 칸이 될 수 있나 — 떠 있는 판(시트·토스트)·안 보이는 칸·자기 애니메이션이 도는 칸(스피너·뼈대)·화면 밖 칸은 건드리지 않는다 */
function musEligible(el: Node): el is HTMLElement {
  if (!(el instanceof HTMLElement)) return false
  if (el.tagName === 'HEADER' || el.tagName === 'STYLE' || el.tagName === 'SCRIPT' || /\bmus-a-/.test(el.className)) return false
  const cs = getComputedStyle(el)
  // musSlideIn = 이미 이 함수가 건 것(개발 모드 StrictMode 는 이펙트를 두 번 돈다 — 두 번째도 같은 칸·같은 순번을 세게)
  if (cs.position === 'fixed' || cs.position === 'absolute' || cs.display === 'none' || (cs.animationName !== 'none' && cs.animationName !== 'musSlideIn')) return false
  const rect = el.getBoundingClientRect()
  return rect.height > 0 && rect.top < window.innerHeight
}

/** 세로 스크롤 칸인가(가로로 넘기는 칩 줄 overflow-x-auto 는 한 덩어리로 둔다) */
function musVScroller(el: HTMLElement, cs: CSSStyleDeclaration): boolean {
  return (cs.overflowY === 'auto' || cs.overflowY === 'scroll') && !/\boverflow-x-(auto|scroll)\b/.test(el.className)
}

/** 첫 페인트 때의 본문 칸들 + 칸이 새로 붙을 수 있는 그릇들 — 뿌리 직계(머리·떠 있는 판 제외), 세로 스크롤 칸이면 그 안의 칸들(감싸개 하나면 한 겹 더) */
function musBodyBlocks(root: HTMLElement): { blocks: HTMLElement[]; containers: Set<Node> } {
  const blocks: HTMLElement[] = []
  const containers = new Set<Node>([root])
  for (const child of Array.from(root.children)) {
    if (!(child instanceof HTMLElement) || child.tagName === 'HEADER') continue
    const cs = getComputedStyle(child)
    if (cs.position === 'fixed' || cs.position === 'absolute' || cs.display === 'none') continue
    if (musVScroller(child, cs)) {
      let inner: Element = child
      if (inner.children.length === 1 && inner.firstElementChild && inner.firstElementChild.children.length > 1) inner = inner.firstElementChild
      containers.add(inner)
      for (const block of Array.from(inner.children)) if (musEligible(block)) blocks.push(block)
    } else if (musEligible(child)) {
      blocks.push(child)
    }
  }
  return { blocks, containers }
}

function musAnimate(el: HTMLElement, delay: number) {
  if (/musSlideIn/.test(el.style.animation)) return // 이미 걸려 도는 중(위 StrictMode) — 다시 걸면 처음부터 돈다
  el.style.animation = `musSlideIn .46s cubic-bezier(.22, .61, .36, 1) ${delay.toFixed(2)}s backwards`
  const done = (e: AnimationEvent) => {
    if (e.target !== el) return
    el.style.animation = ''
    el.removeEventListener('animationend', done)
    el.removeEventListener('animationcancel', done)
  }
  el.addEventListener('animationend', done)
  el.addEventListener('animationcancel', done)
}

/** 본문 차례 등장을 건다 — 돌려준 함수로 늦은 칸 관찰을 끝낸다 */
function staggerMusBody(root: HTMLElement): () => void {
  if (typeof window === 'undefined' || window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return () => {}
  if (root.querySelector('.mus-a-item')) return () => {} // 자체 차례 등장이 있는 화면(관리 ›)
  const { blocks, containers } = musBodyBlocks(root)
  let order = 0
  for (const el of blocks) musAnimate(el, musSlot(order++))
  // 열자마자 도착한 목록(불러오기 끝) — 차례를 이어 받되 이미 지난 시간만큼 당긴다(0 아래로는 안 감). 관찰자는 리액트 커밋 직후·페인트 전에 돈다
  if (typeof MutationObserver === 'undefined') return () => {}
  const t0 = performance.now()
  const obs = new MutationObserver((records) => {
    const elapsed = (performance.now() - t0) / 1000
    if (elapsed > MUS_LATE_WINDOW) { obs.disconnect(); return }
    for (const r of records) {
      if (!containers.has(r.target)) continue
      for (const n of Array.from(r.addedNodes)) if (musEligible(n)) musAnimate(n, Math.max(0, musSlot(order++) - elapsed))
    }
  })
  obs.observe(root, { childList: true, subtree: true })
  const timer = window.setTimeout(() => obs.disconnect(), MUS_LATE_WINDOW * 1000)
  return () => { obs.disconnect(); window.clearTimeout(timer) }
}

/** 제목 옆 빨간 수 알약(안 읽음) */
export function MusCount({ n }: { n: number }) {
  if (!n || n <= 0) return null
  return (
    <span className="inline-flex h-[20px] min-w-[20px] shrink-0 items-center justify-center rounded-full bg-[#F04452] px-[6px] text-[11.5px] font-bold leading-none text-[#FFFFFF]">
      {n > 99 ? '99+' : n}
    </span>
  )
}

export function MasterSubShell({
  screen, title, titleAddon, sub, right, onBack, backLabel = '뒤로가기', className = '', style, stagger = true, tab = false,
  glassTitle, glassSubtitle, glassRight, onGlassTap, children,
}: {
  /** data-master-sub — 하네스·시험이 화면을 집는 표지 */
  screen: string
  title: ReactNode
  /** 제목 바로 옆(안 읽음 알약 등) */
  titleAddon?: ReactNode
  /** 머리 아래 회색 한 줄(13 #8B95A1) */
  sub?: ReactNode
  right?: ReactNode
  onBack: () => void
  backLabel?: string
  /** 뿌리에 더할 클래스(색 말고 — 색은 토큰 CSS 가 맡는다) */
  className?: string
  style?: CSSProperties
  /** 본문 차례 등장(기본 켬) — 대화처럼 아래에서부터 보는 화면은 끈다 */
  stagger?: boolean
  /** 하단 탭 화면으로(2026-11-15 마스터 5탭 — 워크키퍼) — 떠 있는 판이 아니라 레이아웃 main 안에 깔린다:
   *  fixed·z-100·pushModal 없음(웹·앱 하단 탭이 그대로 보인다) · 뒤로 단추 없음(제목만 왼쪽 20) ·
   *  뿌리에 data-emp-fill — 본문 스크롤 칸은 끝 여백에 var(--oneline-native-nav-h, 0px) 를 더할 것(앱 떠 있는 탭바 밑으로 안 깔리게) */
  tab?: boolean
  /** 앱 유리 머리 제목 — 없으면 title 이 글자일 때 그 글자(2026-12-04 네이티브 유리 머리 · ./MasterGlassHeader) */
  glassTitle?: string
  /** 앱 유리 머리 제목 옆 회색 글(개수) — titleAddon 의 네이티브 꼴 */
  glassSubtitle?: string
  /** right 의 네이티브 꼴(유리 단추) — right 가 있으면 반드시 같이 줄 것(앱이면 웹 머리째 빠진다) */
  glassRight?: MasterGlassButton[]
  onGlassTap?: (id: string) => void
  children: ReactNode
}) {
  const rootRef = useRef<HTMLDivElement>(null)
  const night = useMasterUiNight()
  const head = useMasterGlassHead({
    title: glassTitle ?? (typeof title === 'string' ? title : ''),
    subtitle: glassSubtitle,
    back: tab ? undefined : { label: backLabel, onClick: onBack },
    trailing: glassRight,
    onTap: onGlassTap,
    night,
  })
  // 떠 있는 동안 네이티브 탭바도 숨김(머리 주석 ⚠) — 마운트/언마운트 대칭이라 카운트가 굳지 않는다
  useEffect(() => {
    if (tab) return
    const ui = useEmployeeUiStore.getState()
    ui.pushModal()
    return () => ui.popModal()
  }, [tab])
  // 첫 페인트 전에 건다(안 그러면 한 프레임 다 보였다가 사라졌다 들어온다)
  useLayoutEffect(() => {
    if (!stagger || !rootRef.current) return
    return staggerMusBody(rootRef.current)
  }, [screen, stagger])
  return (
    <div
      key={screen}
      ref={rootRef}
      data-master-sub={screen}
      data-master-tab={tab ? '' : undefined}
      // 탭 판 = main 을 꽉 채우는 뿌리(스크롤은 본문 칸 하나) — 원라인 iOS 앱 떠 있는 탭바일 때 main 대신 본문 칸 끝을 막대 몫만큼 비운다
      // ((employee)/employee-native-nav.css — 앱의 main::after 때문에 main 도 같이 스크롤되던 이중 스크롤, 2026-11-16). 본문 칸이 var(--oneline-native-nav-h, 0px) 를 더한다
      data-emp-fill={tab ? '' : undefined}
      className={`${night ? 'mu-night' : 'mu-tone'} ${tab ? 'relative h-full' : 'fixed inset-0 z-[100]'} flex flex-col ${night ? 'bg-[#0B0F15] text-[#E7EAF1]' : 'bg-[#FFFFFF] text-[#191F28]'} animate-[floatIn_0.3s_cubic-bezier(0.2,0.8,0.2,1)] ${className}`}
      style={{ letterSpacing: '-0.02em', ...style }}
    >
      {/* 안쪽 6 + 뒤로 44(보이는 원 40 = 8~48) + 간격 2 → 제목 52(종전 8 + 40 + 4 와 같은 자리) */}
      <GlassHeadBox {...head} className={`flex h-[56px] shrink-0 items-center gap-0.5 ${night ? 'bg-[#0B0F15]' : 'bg-[#FFFFFF]'} ${tab ? 'pl-5 pr-[6px]' : 'px-[6px]'}`}>
        {!tab && <button
          type="button"
          onClick={onBack}
          aria-label={backLabel}
          className="group flex h-[44px] w-[44px] shrink-0 items-center justify-center"
        >
          <span className="flex h-[40px] w-[40px] items-center justify-center rounded-full transition-colors group-active:bg-[#F2F4F6]"><MusBackIcon /></span>
        </button>}
        <div className="mus-a-title flex min-w-0 flex-1 items-center gap-1.5">
          <h1 className="min-w-0 truncate text-[20px] font-bold leading-[28px] tracking-[-0.02em] text-[#191F28]">{title}</h1>
          {titleAddon}
        </div>
        {right && <div className="flex shrink-0 items-center">{right}</div>}
      </GlassHeadBox>
      {/* 제목 글자 시작(머리 안쪽 8 + 뒤로 40 + 간격 4 = 52)에 맞춘다 */}
      {/* 앱 유리 머리면 제목이 가운데라 아래 줄도 가운데(탭 판은 제목이 왼쪽 그대로) */}
      {sub && <div className={`mus-a-sub shrink-0 truncate pb-2 ${head.native ? (tab ? 'pl-5 pr-4' : 'px-4 text-center') : `-mt-1.5 ${tab ? 'pl-5' : 'pl-[52px]'} pr-4`} text-[13px] font-medium text-[#8B95A1]`}>{sub}</div>}
      {children}
    </div>
  )
}

function MusChevron() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true" className="shrink-0">
      <path d="M9 6l6 6-6 6" stroke="#B0B8C1" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  )
}

/** 프리티풀 QdRow — 테 카드 한 줄(아이콘 칸 44 r12 #F2F4F6 · 제목 17/600 #333D4B · 힌트 13 #8B95A1 · 꺾쇠) */
export function MusRow({ k, icon, title, hint, onClick, style }: { k: string; icon?: ReactNode; title: ReactNode; hint?: ReactNode; onClick: () => void; style?: CSSProperties }) {
  return (
    <button
      type="button"
      onClick={onClick}
      data-mus-row={k}
      className="mus-a-item flex min-h-[60px] w-full items-center gap-3.5 rounded-[16px] border-[1.5px] border-solid border-[#E5E8EB] bg-[#FFFFFF] px-[18px] py-3.5 text-left transition-colors active:bg-[#F8F9FA]"
      style={style}
    >
      {icon && <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-[12px] bg-[#F2F4F6]">{icon}</span>}
      <span className="flex min-w-0 flex-1 flex-col gap-[3px]">
        <span className="truncate text-[17px] font-semibold text-[#333D4B]">{title}</span>
        {hint && <span className="truncate text-[13px] text-[#8B95A1]">{hint}</span>}
      </span>
      <MusChevron />
    </button>
  )
}
