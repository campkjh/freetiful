'use client'

/**
 * 달 넘기기(앞·지금·뒤 세 장) — 녹화 실측(440pt):
 *   달 전체: 줄 높이 = 남은 높이 ÷ 주 수 · 날짜 12pt(지름 24 동그라미) 칸 위 14pt · 막대 16pt(칸 좌우 3) 칸 위 26pt부터 18pt 간격 · 칸 줄 #141414
 *   접힌 달: 줄 54pt · 날짜 17pt(지름 32) 칸 위 27pt · 점 4pt(칸 위 45)
 *   두 모양 사이는 뿌리 --pc(0~1)로 이어진다(크기는 scale, 막대·점은 투명도) — 손가락이 시트를 끄는 동안에도 그대로 따라온다.
 * 좌우로 밀면 손가락을 따라 옆 달이 들어오고, 놓으면 속도·거리로 넘김/제자리. 다른 방법(바퀴·오늘)으로 달이 바뀌면 옆으로 미끄러져 들어온다.
 */
import { memo, useEffect, useLayoutEffect, useMemo, useRef } from 'react'
import { isDesk } from '@/lib/desk/env'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import { addMonths, dowOf, layoutWeek, monthWeeks } from '@/office/lib/office-chat/calendar'
import { hatch, type CalItem } from './items'
import { Velocity } from './motion'

export const ROW_COMPACT = 54

/**
 * 손 뗄 때 넘길 방향(1 = 다음 달 · -1 = 이전 달 · 0 = 제자리). 빨리 튕겼으면 속도 방향이 이긴다 —
 * 끈 쪽과 반대로 튕기면(끌었다 되돌림) 제자리. 천천히 놓으면 22% 넘게 끌었을 때만 끈 쪽으로.
 */
export function flickDir(dx: number, v: number, w: number): 1 | -1 | 0 {
  if (Math.abs(v) > 0.45) {
    if (Math.abs(dx) > 4 && Math.sign(dx) !== Math.sign(v)) return 0
    return v < 0 ? 1 : -1
  }
  if (Math.abs(dx) > w * 0.22) return dx < 0 ? 1 : -1
  return 0
}
const BAR_TOP = 26
const LANE = 18

type Props = {
  month: string
  weekStart: 0 | 1
  items: CalItem[]
  holidays: Set<string>
  today: string
  selected: string
  gridH: number
  onPick: (d: string) => void
  onSwipe: (dir: 1 | -1) => void
  dayLabel?: (day: string) => string
}

export default function MonthPager({ month, weekStart, items, holidays, today, selected, gridH, onPick, onSwipe, dayLabel }: Props) {
  const trackRef = useRef<HTMLDivElement | null>(null)
  const midRef = useRef<HTMLDivElement | null>(null)
  const drag = useRef<{ x0: number; y0: number; id: number; axis: 0 | 1 | 2; w: number } | null>(null)
  const vel = useRef(new Velocity())
  const swiped = useRef(false)
  const suppressClick = useRef(false)
  const prevMonth = useRef(month)
  const busy = useRef(false)

  const months = useMemo(() => [addMonths(month, -1), month, addMonths(month, 1)], [month])

  // 달이 바뀐 뒤 — 밀어서 넘겼으면 판만 제자리로, 다른 길로 바뀌었으면 옆에서 미끄러져 들어온다
  useLayoutEffect(() => {
    const t = trackRef.current
    if (t) { t.style.transition = 'none'; t.style.transform = 'translateX(-33.3333%)' }
    if (prevMonth.current !== month && !swiped.current && midRef.current?.animate) {
      const dir = month > prevMonth.current ? 1 : -1
      midRef.current.animate([{ transform: `translateX(${dir * 26}%)`, opacity: 0.15 }, { transform: 'none', opacity: 1 }], { duration: 360, easing: 'cubic-bezier(.2,.9,.25,1)' })
    }
    swiped.current = false
    busy.current = false
    prevMonth.current = month
  }, [month])

  const setX = (px: number, anim: boolean) => {
    const t = trackRef.current
    if (!t) return
    t.style.transition = anim ? 'transform .34s cubic-bezier(.2,.9,.25,1)' : 'none'
    t.style.transform = `translateX(calc(-33.3333% + ${px}px))`
  }

  const commit = (dir: 1 | -1, w: number) => {
    busy.current = true
    swiped.current = true
    setX(-dir * w, true)
    let done = false
    const fin = () => { if (done) return; done = true; onSwipe(dir) }
    trackRef.current?.addEventListener('transitionend', fin, { once: true })
    window.setTimeout(fin, 380)
  }

  // PC 프로그램(/desk) — 휠·트랙패드로 한 번 굴릴 때 한 달, ←/→ 로도 넘긴다. 폰·앱·보통 웹에서는 아무것도 안 건다
  const rootRef = useRef<HTMLDivElement | null>(null)
  const commitRef = useRef(commit)
  useLayoutEffect(() => { commitRef.current = commit })
  useEffect(() => {
    const el = rootRef.current
    if (!el || !isDesk()) return
    let sum = 0
    let lastAt = 0
    let held = false // 한 번 넘긴 뒤 관성으로 따라오는 굴림은 버린다
    const wheel = (e: WheelEvent) => {
      if (e.ctrlKey || e.metaKey) return
      e.preventDefault()
      const now = performance.now()
      if (now - lastAt > 160) { sum = 0; held = false }
      lastAt = now
      if (held || busy.current) return
      sum += Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY
      if (Math.abs(sum) < 40) return
      held = true
      commitRef.current(sum > 0 ? 1 : -1, el.clientWidth)
      sum = 0
    }
    const key = (e: KeyboardEvent) => {
      if ((e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') || e.metaKey || e.ctrlKey || e.altKey || e.shiftKey || busy.current) return
      if (document.querySelector('.cal-layer') || (e.target as HTMLElement | null)?.closest?.('input, textarea, [contenteditable="true"]')) return
      e.preventDefault()
      commitRef.current(e.key === 'ArrowRight' ? 1 : -1, el.clientWidth)
    }
    el.addEventListener('wheel', wheel, { passive: false })
    window.addEventListener('keydown', key)
    return () => { el.removeEventListener('wheel', wheel); window.removeEventListener('keydown', key) }
  }, [])

  return (
    <div ref={rootRef} className="cal-pager" style={{ height: gridH }}
      onPointerDown={(e) => {
        if (busy.current || (e.pointerType === 'mouse' && e.button !== 0)) return
        drag.current = { x0: e.clientX, y0: e.clientY, id: e.pointerId, axis: 0, w: e.currentTarget.clientWidth }
        vel.current.reset()
        vel.current.push(e.clientX)
        suppressClick.current = false
      }}
      onPointerMove={(e) => {
        const d = drag.current
        if (!d || d.id !== e.pointerId) return
        const dx = e.clientX - d.x0, dy = e.clientY - d.y0
        if (d.axis === 0) {
          if (Math.abs(dx) > 8 && Math.abs(dx) > Math.abs(dy) * 1.1) { d.axis = 1; e.currentTarget.setPointerCapture(e.pointerId); suppressClick.current = true }
          else if (Math.abs(dy) > 10) d.axis = 2
          else return
        }
        if (d.axis !== 1) return
        vel.current.push(e.clientX)
        setX(dx, false)
      }}
      onPointerUp={(e) => {
        const d = drag.current
        drag.current = null
        if (!d || d.axis !== 1) return
        const dx = e.clientX - d.x0
        const v = vel.current.get()
        const dir = flickDir(dx, v, d.w)
        if (dir) commit(dir, d.w)
        else setX(0, true)
      }}
      onPointerCancel={() => { if (drag.current?.axis === 1) setX(0, true); drag.current = null }}
      onClickCapture={(e) => { if (suppressClick.current) { e.stopPropagation(); e.preventDefault(); suppressClick.current = false } }}>
      <div ref={trackRef} className="cal-track" style={{ transform: 'translateX(-33.3333%)' }}>
        {months.map((m, i) => (
          <div key={m} ref={i === 1 ? midRef : undefined} className="cal-month" aria-hidden={i !== 1} {...((i !== 1 ? { inert: '' } : {}) as object)}>
            <MonthPanel month={m} weekStart={weekStart} items={items} holidays={holidays} today={today} selected={selected} gridH={gridH} onPick={onPick} dayLabel={dayLabel} />
          </div>
        ))}
      </div>
    </div>
  )
}

const MonthPanel = memo(function MonthPanel({ month, weekStart, items, holidays, today, selected, gridH, onPick, dayLabel }: Omit<Props, 'onSwipe'>) {
  const weeks = useMemo(() => monthWeeks(month, weekStart), [month, weekStart])
  const rowF = gridH / weeks.length
  const maxLanes = Math.max(1, Math.floor((rowF - BAR_TOP - 2) / LANE))
  const laid = useMemo(() => weeks.map((days) => layoutWeek(days, items, maxLanes)), [weeks, items, maxLanes])
  const firstColor = useMemo(() => {
    const m = new Map<string, string>()
    for (const it of items) {
      if (it.kind === 'holiday') continue
      for (let d = it.start; d <= it.end; d = nextDay(d)) if (!m.has(d)) m.set(d, it.done ? 'var(--c-t4)' : it.color)
    }
    return m
  }, [items])
  return (
    <div style={{ height: '100%', ['--rowF' as string]: `${rowF}px`, ['--rowC' as string]: `${ROW_COMPACT}px` }}>
      {weeks.map((days, wi) => {
        const { segs, more } = laid[wi]
        return (
          <div key={days[0]} className="cal-week">
            <div className="cal-days">
              {days.map((d) => {
                const out = d.slice(0, 7) !== month
                const red = dowOf(d) === 0 || holidays.has(d)
                const dot = firstColor.get(d)
                return (
                  <button key={d} type="button" className="cal-day" data-day={d} aria-pressed={d === selected} aria-label={dayLabel?.(d) || `${Number(d.slice(5, 7))}월 ${Number(d.slice(8))}일`} onClick={() => onPick(d)}>
                    <span className={`cal-num${red ? ' sun' : ''}${out ? ' out' : ''}${d === selected ? ' sel' : ''}${d === today ? ' today' : ''}`}>{Number(d.slice(8))}</span>
                    {dot && <span className="cal-dot" style={{ background: dot, ...(out ? { opacity: 'calc((var(--pc) * 3 - 2) * .35)' } : null) }} />}
                  </button>
                )
              })}
            </div>
            <div className="cal-bars">
              {segs.map((s) => {
                const it = s.item
                const inset = (c: boolean) => (c ? 0 : 3)
                const hol = it.kind === 'holiday'
                return (
                  <div key={`${it.key}-${s.c0}`} className={`cal-bar${s.contL ? ' cl' : ''}${s.contR ? ' cr' : ''}${hol ? ' hol' : ''}${it.done ? ' done' : ''}`}
                    style={{
                      top: s.lane * LANE,
                      left: `calc(${s.c0} * 100% / 7 + ${inset(s.contL)}px)`,
                      width: `calc(${s.c1 - s.c0 + 1} * 100% / 7 - ${inset(s.contL) + inset(s.contR)}px)`,
                      background: hol ? undefined : it.approximate ? hatch(it.color) : it.color,
                    }}>
                    {!hol && it.icon && <TossIcon name={it.kind === 'todo' && it.done ? 'checkCircle' : it.icon} size={11} color="#FFFFFF" />}
                    <span className="t">{it.title}</span>
                  </div>
                )
              })}
              {more.map((n, c) => n > 0 && (
                <div key={`more-${c}`} className="cal-more" style={{ top: (maxLanes - 1) * LANE, left: `calc(${c} * 100% / 7)`, width: 'calc(100% / 7)' }}>+{n}</div>
              ))}
            </div>
          </div>
        )
      })}
    </div>
  )
})

function nextDay(d: string): string {
  const t = new Date(`${d}T00:00:00Z`)
  t.setUTCDate(t.getUTCDate() + 1)
  return t.toISOString().slice(0, 10)
}
