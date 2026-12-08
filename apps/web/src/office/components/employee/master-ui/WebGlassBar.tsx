'use client'

/**
 * 웹 유리 머리(261204 사장 "지금 ios랑 안드로이드랑 맞춰줘 디자인" · "헤더 디자인 최대한 ios에 맞춰서").
 * 원라인 iOS 앱이 그리는 네이티브 유리 머리(NativeGlassChrome · NativeGlassViews)와 같은 배치·크기를 앱 다리가 없는 곳(안드 앱·브라우저)에서 웹으로 그린다.
 * 모양은 평평한 단색(사장 "안드로이드는 글래스가 없잖아 그냥 글래스처럼 하지 말아줘 · 평면 느낌으로") — 흐림·반투명·광택 없음(CSS = (employee)/employee-web-glass.css).
 * useMasterGlassHead 가 webGlass 일 때 이 줄을 머리 빈칸(headStyle = sticky) 안에 넣는다 — 화면은 iOS 와 같은 배치 갈래를 그대로 탄다.
 *
 * 앱 수치(같아야 함): 머리줄 44 · 좌우 여백 16(폭 414↑ 20) · 제목 = titleSize(기본 17 · 20↑ 굵게) 왼쪽(뒤로 있으면 가운데) · 부제 같은 크기 보통·회색 ·
 *   제목 그림 높이 ≤30 · 단추 묶음 = 한 알약(아이콘만 하나면 44 동그라미 · 셋 이상이면 칸 42.5) · 아이콘 24 · 글 단추 17 semibold ·
 *   검색칸 = 왼쪽~오른쪽 단추 사이 44 알약 · 탭 줄 = 머리 아래 10 · 칩 36 · 안 여백 14 · 칸 사이 8 · 글 15(고른 칸 semibold) · 숫자 12 ·
 *   스크롤 띠(edge+fade) = 그라데이션 블러(흐림 + 바탕색, 아래 28px 에서 사라짐 — 앱 그늘과 같음 · 사장 "헤더에 그라데이션 블러" 같은 날).
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from 'react'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import type { GlassEvent, GlassSearch, GlassTabs } from '@/office/lib/native-glass/contract'
import type { GlassButtonInput } from '@/office/lib/native-glass/useNativeGlass'

export interface WebGlassBarSpec {
  dark: boolean
  leading?: GlassButtonInput[]
  trailing?: GlassButtonInput[]
  title?: string
  subtitle?: string
  titleId?: string
  titleChevron?: boolean
  titleImage?: string
  titleSize?: number
  align?: 'leading' | 'center'
  search?: GlassSearch | null
  tabs?: GlassTabs | null
  /** 화면 끝까지(본문이 머리 밑으로 지나감) — 위 안전영역부터 그린다 */
  edge?: boolean
  /** 그늘 켜기(edge + 스크롤) */
  fade?: boolean
  /** 그늘 바탕색(rgb(…)) — 없으면 검정/흰색 */
  fadeTint?: string
}

const ROW = 44

function rgbParts(c: string | undefined, dark: boolean): [number, number, number] {
  const m = c?.match(/rgba?\(\s*(\d+)[,\s]+(\d+)[,\s]+(\d+)/)
  if (m) return [Number(m[1]), Number(m[2]), Number(m[3])]
  return dark ? [0, 0, 0] : [255, 255, 255]
}

function GlassGroup({ items, dark, onTap }: { items: GlassButtonInput[]; dark: boolean; onTap: (id: string) => void }) {
  if (!items.length) return null
  const solo = items.length === 1 && !!items[0].icon && !items[0].text
  const single = items.length === 1
  const fg = dark ? '#FFFFFF' : '#191F28'
  return (
    <div className={`wg-pill${solo ? ' wg-solo' : ''}`} style={single && items[0].tint ? { background: items[0].tint } : undefined}>
      {items.map((b) => {
        const iconOnly = !!b.icon && !b.text
        const color = b.foreground ?? (b.tint ? '#FFFFFF' : fg)
        return (
          <button key={b.id} type="button" aria-label={b.label} disabled={b.enabled === false} aria-pressed={b.selected || undefined}
            className={`wg-btn${iconOnly ? ' wg-icon' : ''}${items.length >= 3 && iconOnly ? ' wg-narrow' : ''}`}
            style={{ color, ...(!single && b.tint ? { background: b.tint } : null) }}
            onClick={() => onTap(b.id)}>
            {b.icon && <TossIcon name={b.icon} size={Math.round(24 * (b.iconScale ?? 1))} color={b.iconColor ?? color} />}
            {b.text && <span className="wg-btn-text">{b.text}</span>}
            {b.badge && <span className="wg-badge">{b.badge}</span>}
          </button>
        )
      })}
    </div>
  )
}

function TitleImage({ src }: { src: string }) {
  const [h, setH] = useState<number | null>(null)
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img src={src} alt="" draggable={false} className="wg-title-img" style={{ height: h ?? 24 }}
      onLoad={(e) => { const nh = e.currentTarget.naturalHeight; if (nh > 0) setH(Math.min(30, nh / 3)) }} />
  )
}

function SearchField({ search, dark, emit }: { search: GlassSearch; dark: boolean; emit: (e: GlassEvent) => void }) {
  const ref = useRef<HTMLInputElement | null>(null)
  const [text, setText] = useState('')
  const setTok = search.setText?.token
  const focusTok = search.focus?.token
  useEffect(() => {
    if (search.setText) setText(search.setText.text)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [setTok])
  useEffect(() => {
    if (!search.focus) return
    if (search.focus.on) ref.current?.focus({ preventScroll: true })
    else ref.current?.blur()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [focusTok])
  return (
    <div className="wg-pill wg-search">
      <span className="wg-search-icon"><TossIcon name="search" size={20} color={dark ? 'rgba(255,255,255,0.5)' : 'rgba(25,31,40,0.45)'} /></span>
      <input ref={ref} value={text} placeholder={search.placeholder ?? '검색'} aria-label={search.placeholder ?? '검색'} enterKeyHint="search"
        data-search-plain=""
        onChange={(e) => { setText(e.target.value); emit({ type: 'searchText', id: search.id, text: e.target.value } as GlassEvent) }}
        onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); emit({ type: 'searchSubmit', id: search.id, text } as GlassEvent); ref.current?.blur() } }} />
    </div>
  )
}

/** 머리 빈칸 안에 들어가는 웹 유리 머리 — 칸은 pointer-events:none, 단추·칩·글칸만 눌린다 */
export function WebGlassBar({ spec, emit }: { spec: WebGlassBarSpec; emit: (e: GlassEvent) => void }) {
  const tap = (id: string) => emit({ type: 'tap', id } as GlassEvent)
  const { dark, leading = [], trailing = [], tabs } = spec
  const center = (spec.align ?? (leading.length ? 'center' : 'leading')) === 'center'
  const titleSize = spec.titleSize ?? 17
  const hasTabs = !!tabs && tabs.items.length > 0
  const [r, g, b] = rgbParts(spec.fadeTint, dark)
  const fadeStyle: CSSProperties = {
    // 그라데이션 블러 띠(261204 사장 "헤더에 그라데이션 블러") — 앱 그늘과 같은 높이: 머리 + 28(칩 줄 있으면 + 10 + 36 + 8)
    height: hasTabs ? 'calc(100% + 82px)' : 'calc(100% + 28px)',
    ['--wg-t-top' as string]: `rgba(${r},${g},${b},${dark ? 0.9 : 0.86})`,
    ['--wg-t-mid' as string]: `rgba(${r},${g},${b},${dark ? 0.72 : 0.66})`,
    ['--wg-t-end' as string]: `rgba(${r},${g},${b},0)`,
  }
  const titleNode = spec.search ? null : (spec.title || spec.subtitle || spec.titleImage) ? (
    <button type="button" className={`wg-title${center ? ' wg-center' : ''}`} disabled={!spec.titleId}
      onClick={() => { if (spec.titleId) tap(spec.titleId) }}>
      {spec.titleImage ? <TitleImage src={spec.titleImage} /> : (
        <span className="wg-title-main" style={{ fontSize: titleSize, fontWeight: titleSize >= 20 ? 700 : 600 }}>{spec.title}</span>
      )}
      {spec.subtitle && <span className="wg-title-sub" style={{ fontSize: titleSize }}>{spec.subtitle}</span>}
      {spec.titleChevron && <span className="wg-title-chev" aria-hidden><TossIcon name="arrowDown" size={16} color={dark ? '#FFFFFF' : '#191F28'} /></span>}
    </button>
  ) : null
  // 화면 끝까지 펴기 — 머리 칸이 좌우 여백 있는 스크롤 칸 안에 있으면(프리랜서 px-2 등) 막대가 그만큼 안쪽에 갇혀
  // 좌우 여백이 8+16 으로 커지고 칩이 화면 끝 8px 앞에서 칼같이 잘렸다(261207 쩜오 사장 "칩 영역의 좌우 마진값이 너무 오버 · 짤려있는 듯함").
  // 가장 가까운 스크롤 칸(없으면 화면) 안쪽 끝까지 막대를 편다 — 스크롤 칸 밖으로는 안 나가서 가로 굴림이 생기지 않는다
  const barRef = useRef<HTMLDivElement | null>(null)
  const [bleed, setBleed] = useState<{ l: number; r: number }>({ l: 0, r: 0 })
  useLayoutEffect(() => {
    const bar = barRef.current
    const box = bar?.parentElement
    if (!bar || !box) return
    let sc: HTMLElement | null = null
    for (let n = box.parentElement; n && n !== document.body && n !== document.documentElement; n = n.parentElement) {
      const ox = getComputedStyle(n).overflowX
      if (ox === 'auto' || ox === 'scroll' || ox === 'hidden' || ox === 'clip') { sc = n; break }
    }
    const read = () => {
      const r = box.getBoundingClientRect()
      let left = 0
      let right = document.documentElement.clientWidth
      if (sc) { const s = sc.getBoundingClientRect(); left = s.left + sc.clientLeft; right = left + sc.clientWidth }
      const l = Math.max(0, Math.round(r.left - left))
      const rr = Math.max(0, Math.round(right - r.right))
      setBleed((p) => (p.l === l && p.r === rr ? p : { l, r: rr }))
    }
    read()
    const ro = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(read)
    ro?.observe(box)
    if (sc) ro?.observe(sc)
    window.addEventListener('resize', read)
    return () => { ro?.disconnect(); window.removeEventListener('resize', read) }
  }, [])
  // 칩 줄 양끝 흐림 — 채팅 칩 줄(ChatFolderChips)과 같은 규칙: 그쪽으로 더 밀 칩이 있을 때만 그 끝을 흐리게
  const tabsRef = useRef<HTMLDivElement | null>(null)
  const [chipEdge, setChipEdge] = useState<{ l: boolean; r: boolean }>({ l: false, r: false })
  const readChipEdge = useCallback(() => {
    const el = tabsRef.current
    if (!el) return
    const l = el.scrollLeft > 2
    const r = el.scrollLeft + el.clientWidth < el.scrollWidth - 2
    setChipEdge((cur) => (cur.l === l && cur.r === r ? cur : { l, r }))
  }, [])
  useEffect(readChipEdge)
  useEffect(() => {
    const el = tabsRef.current
    if (!el) return
    el.addEventListener('scroll', readChipEdge, { passive: true })
    const ro = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(readChipEdge)
    ro?.observe(el)
    return () => { el.removeEventListener('scroll', readChipEdge); ro?.disconnect() }
  }, [readChipEdge, hasTabs])
  const chipMask = chipEdge.l || chipEdge.r
    ? `linear-gradient(to right, ${chipEdge.l ? 'transparent 0, #000 28px' : '#000 0'}, ${chipEdge.r ? '#000 calc(100% - 40px), transparent 100%' : '#000 100%'})`
    : undefined
  return (
    <div ref={barRef} className={`wg-bar ${dark ? 'wg-dark' : 'wg-light'}`} data-web-glass-bar="" style={bleed.l || bleed.r ? { left: -bleed.l, right: -bleed.r } : undefined}>
      <div aria-hidden className={`wg-fade${spec.edge && spec.fade ? ' wg-on' : ''}`} style={fadeStyle} />
      <div className="wg-row" style={{ height: ROW }}>
        {leading.length > 0 && <GlassGroup items={leading} dark={dark} onTap={tap} />}
        {spec.search ? <SearchField search={spec.search} dark={dark} emit={emit} /> : titleNode}
        {trailing.length > 0 && <div className="wg-trailing"><GlassGroup items={trailing} dark={dark} onTap={tap} /></div>}
      </div>
      {hasTabs && (
        <div ref={tabsRef} className="wg-tabs" data-no-tab-swipe="" data-fade-l={chipEdge.l ? '' : undefined} data-fade-r={chipEdge.r ? '' : undefined}
          style={chipMask ? { maskImage: chipMask, WebkitMaskImage: chipMask } : undefined}>
          {tabs!.items.map((t) => {
            const on = tabs!.selected === t.id
            return (
              <button key={t.id} type="button" aria-pressed={on} className={`wg-chip${on ? ' wg-on' : ''}`}
                onClick={() => tap(t.id)}>
                {t.dot && <span className="wg-dot" style={{ background: t.dot }} />}
                <span>{t.text}</span>
                {t.count && <span className="wg-count">{t.count}</span>}
              </button>
            )
          })}
        </div>
      )}
    </div>
  )
}
