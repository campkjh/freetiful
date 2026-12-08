'use client'

/**
 * 바퀴 고르개(iOS 날짜 바퀴) — 녹화 실측: 줄 32pt · 한 칸 20° 원통(가운데 ±1 은 31pt, ±2 는 27pt, ±3 은 20pt 간격으로 눌림) ·
 * 가운데 띠 #29292B(좌우 9pt · r16) · 가운데 글자 흰색, 나머지 회색 + 멀수록 흐림.
 * 손가락 끌기 → 놓으면 속도 이어받아 굴러가다(감속) 칸에 딱 맞춤 · 칸이 바뀔 때마다 '틱'(햅틱) · 짧게 누르면 그 칸으로 · 마우스 휠.
 * 값 = 늘 '지금 가운데 칸' — 칸이 바뀌는 순간마다 onChange(굴러가는 중·휠 직후에 '확인'을 눌러도 보이는 값 그대로 저장).
 * 보조기기 = 열마다 role=spinbutton · 위/아래 화살표(PageUp/Down 5칸 · Home/End).
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { triggerHaptic } from '@/office/lib/utils/haptics'
import { useLatest, Velocity } from './motion'

const ITEM = 32
const STEP_DEG = 20
const R = ITEM / ((STEP_DEG * Math.PI) / 180) // 91.7 — 가운데 간격이 ITEM 이 되게

export type WheelColumn = { key: string; items: string[]; index: number; onChange: (i: number) => void; width: number; align?: 'left' | 'center' | 'right'; inset?: number
  /** 끝없이 돌기(달·날·시·분 — iOS 와 같게) */
  loop?: boolean
  /** 보조기기 이름(연도 · 월 · 일 · 시 …) */
  label?: string
}

export function Wheel({ columns, height = 216 }: { columns: WheelColumn[]; height?: number }) {
  return (
    <div className="cal-wheel" style={{ height }}>
      <div className="cal-wheel-band" />
      {columns.map((c) => <WheelCol key={c.key} col={c} />)}
    </div>
  )
}

function WheelCol({ col }: { col: WheelColumn }) {
  const n = col.items.length
  const loop = !!col.loop && n > 2
  const wrap = useCallback((i: number) => (loop ? ((i % n) + n) % n : Math.max(0, Math.min(n - 1, i))), [loop, n])
  const [pos, setPos] = useState(col.index)
  const posRef = useRef(col.index)
  const anim = useRef(0)
  const drag = useRef<{ y0: number; p0: number; moved: boolean; t0: number; id: number } | null>(null)
  const vel = useRef(new Velocity())
  const lastTick = useRef(Math.round(col.index))
  const wheelT = useRef<number | null>(null)
  const elRef = useRef<HTMLDivElement | null>(null)
  const onChangeRef = useLatest(col.onChange)
  const indexRef = useLatest(col.index)

  const apply = useCallback((p: number) => {
    posRef.current = p
    setPos(p)
    const r = wrap(Math.round(p))
    if (r !== lastTick.current) {
      lastTick.current = r
      triggerHaptic('selection')
      onChangeRef.current(r) // 가운데 칸이 바뀌는 순간 바로 알린다
    }
  }, [wrap, onChangeRef])

  const settle = useCallback((target: number, ms?: number) => {
    cancelAnimationFrame(anim.current)
    const from = posRef.current
    const to = loop ? Math.round(target) : wrap(Math.round(target))
    const dist = Math.abs(to - from)
    const dur = ms ?? Math.min(900, 220 + dist * 55)
    const t0 = performance.now()
    const step = (now: number) => {
      const k = Math.min(1, (now - t0) / dur)
      const e = 1 - Math.pow(1 - k, 3)
      apply(from + (to - from) * e)
      if (k < 1) anim.current = requestAnimationFrame(step)
      else if (wrap(to) !== indexRef.current) onChangeRef.current(wrap(to))
    }
    anim.current = requestAnimationFrame(step)
  }, [apply, loop, wrap, onChangeRef, indexRef])

  // 바깥에서 index 가 바뀌면(달 바뀌어 날 수가 줄었다 등) — 손대는 중이 아니면 따라간다.
  // 지금 가운데 칸과 같으면(우리가 방금 알린 값이 돌아온 것) 굴러가는 중이어도 건드리지 않는다.
  useEffect(() => {
    if (drag.current) return
    if (wrap(Math.round(posRef.current)) === col.index) return
    // 돌기 바퀴는 지금 자리에서 가장 가까운 같은 칸으로
    const target = loop ? col.index + n * Math.round((posRef.current - col.index) / n) : col.index
    cancelAnimationFrame(anim.current)
    lastTick.current = col.index
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 바깥 index 로 바퀴 위치 맞춤
    apply(target)
  }, [col.index, n, loop, wrap, apply])
  useEffect(() => () => cancelAnimationFrame(anim.current), [])

  // 마우스 휠(데스크톱)
  useEffect(() => {
    const el = elRef.current
    if (!el) return
    const onWheel = (e: WheelEvent) => {
      e.preventDefault()
      cancelAnimationFrame(anim.current)
      const p = posRef.current + e.deltaY / ITEM / 1.6
      apply(loop ? p : Math.max(-0.4, Math.min(n - 0.6, p)))
      if (wheelT.current) window.clearTimeout(wheelT.current)
      wheelT.current = window.setTimeout(() => settle(posRef.current, 200), 110)
    }
    el.addEventListener('wheel', onWheel, { passive: false })
    return () => el.removeEventListener('wheel', onWheel)
  }, [apply, settle, n, loop])

  const rubber = (p: number) => (loop ? p : p < 0 ? -Math.pow(-p, 0.7) * 0.6 : p > n - 1 ? n - 1 + Math.pow(p - (n - 1), 0.7) * 0.6 : p)

  const items: Array<{ i: number; d: number }> = []
  const c = Math.round(pos)
  const cur = wrap(c)
  for (let i = loop ? c - 5 : Math.max(0, c - 5); i <= (loop ? c + 5 : Math.min(n - 1, c + 5)); i++) items.push({ i, d: i - pos })

  return (
    <div ref={elRef} className="cal-wcol" style={{ width: col.width }}
      role="spinbutton" tabIndex={0} aria-label={col.label} aria-valuemin={0} aria-valuemax={n - 1} aria-valuenow={cur} aria-valuetext={col.items[cur]}
      onKeyDown={(e) => {
        const at = Math.round(posRef.current)
        const step = e.key === 'ArrowUp' ? -1 : e.key === 'ArrowDown' ? 1 : e.key === 'PageUp' ? -5 : e.key === 'PageDown' ? 5 : 0
        if (step) { e.preventDefault(); settle(at + step, 180); return }
        if (!loop && (e.key === 'Home' || e.key === 'End')) { e.preventDefault(); settle(e.key === 'Home' ? 0 : n - 1, 220) }
      }}
      onPointerDown={(e) => {
        cancelAnimationFrame(anim.current)
        e.currentTarget.setPointerCapture(e.pointerId)
        drag.current = { y0: e.clientY, p0: posRef.current, moved: false, t0: performance.now(), id: e.pointerId }
        vel.current.reset()
        vel.current.push(e.clientY)
      }}
      onPointerMove={(e) => {
        const d = drag.current
        if (!d || d.id !== e.pointerId) return
        const dy = e.clientY - d.y0
        if (Math.abs(dy) > 3) d.moved = true
        vel.current.push(e.clientY)
        apply(rubber(d.p0 - dy / ITEM))
      }}
      onPointerUp={(e) => {
        const d = drag.current
        drag.current = null
        if (!d) return
        if (!d.moved && performance.now() - d.t0 < 350) {
          // 누른 칸으로(가운데에서의 거리 → 원통 각도 → 칸)
          const rect = e.currentTarget.getBoundingClientRect()
          const y = e.clientY - (rect.top + rect.height / 2)
          const ang = Math.asin(Math.max(-0.99, Math.min(0.99, y / R))) * (180 / Math.PI)
          settle(posRef.current + ang / STEP_DEG, 300)
          return
        }
        const v = -vel.current.get() / ITEM * 1000 // 칸/초
        settle(posRef.current + v * 0.22)
      }}
      onPointerCancel={() => { drag.current = null; settle(posRef.current, 200) }}>
      {items.map(({ i, d }) => {
        const ang = d * STEP_DEG
        if (Math.abs(ang) >= 88) return null
        const rad = (ang * Math.PI) / 180
        const y = R * Math.sin(rad)
        const cos = Math.cos(rad)
        const center = Math.abs(d) < 0.5
        // 띠 안은 돋보기처럼 조금 크게(녹화: 가운데 글자 ≈ 1.1배)
        const mag = 1 + 0.1 * Math.max(0, 1 - Math.abs(d))
        const origin = col.align === 'left' ? 'left' : col.align === 'right' ? 'right' : 'center'
        return (
          <div key={i} className={`cal-witem${center ? ' c' : ''}`}
            style={{
              transform: `translateY(${y.toFixed(2)}px) scale(${mag.toFixed(3)}, ${(cos * mag).toFixed(3)})`, transformOrigin: origin,
              opacity: center ? 1 : Math.max(0, 0.15 + 0.85 * Math.pow(cos, 2.2)), justifyContent: col.align === 'left' ? 'flex-start' : col.align === 'right' ? 'flex-end' : 'center',
              paddingLeft: col.align === 'left' ? col.inset : undefined, paddingRight: col.align === 'right' ? col.inset : undefined,
            }}>
            {col.items[wrap(i)]}
          </div>
        )
      })}
    </div>
  )
}
