'use client'

/**
 * 사진 크게 보기 확대(261207 워라벨 "사진방에 사진 올라오면 확대 가능하게") — 두 손가락 벌리기 · 두 번 톡 · (PC) 휠.
 * 확대한 동안 한 손가락 = 사진 옮기기(밀어 닫기·옆 사진 넘기기는 1배일 때만 — ImageViewer 가 busy() 를 물어본다).
 *
 * 좌표 = 사진 칸 가운데 기준. 그림 = translate(x,y) scale(s)(가운데 축) — 칸 가운데에 놓인 그림의 점 p 는 화면에서 (x,y) + s·p.
 */
import { useCallback, useEffect, useRef, useState, type PointerEvent as ReactPointerEvent, type WheelEvent as ReactWheelEvent, type MouseEvent as ReactMouseEvent } from 'react'

export type Zoom = { s: number; x: number; y: number }
type P = { x: number; y: number }
type Size = { w: number; h: number }

export const ZOOM_1: Zoom = { s: 1, x: 0, y: 0 }
export const ZOOM_MAX = 5
/** 두 번 톡 = 이만큼 */
export const ZOOM_TAP = 2.5

const clampS = (s: number) => Math.min(ZOOM_MAX, Math.max(1, s))

/** 1배면 제자리 · 그 밖엔 그림 끝이 칸 끝 안쪽으로 들어오지 않게 옮김 한도 */
export function clampZoom(z: Zoom, box: Size, img: Size): Zoom {
  const s = clampS(z.s)
  if (s <= 1.001) return ZOOM_1
  const mx = Math.max(0, (img.w * s - box.w) / 2)
  const my = Math.max(0, (img.h * s - box.h) / 2)
  return { s, x: Math.min(mx, Math.max(-mx, z.x)), y: Math.min(my, Math.max(-my, z.y)) }
}

/** 두 손가락 — 시작 때 가운데 점(m0) 밑에 있던 그림 자리가 지금 가운데 점(m)을 따라온다 */
export function pinchZoom(z0: Zoom, m0: P, d0: number, m: P, d: number): Zoom {
  const s = clampS(z0.s * (d / Math.max(1, d0)))
  const k = s / z0.s
  return { s, x: m.x - (m0.x - z0.x) * k, y: m.y - (m0.y - z0.y) * k }
}

/** 두 번 톡 — 1배면 그 자리를 2.5배로 · 확대돼 있으면 1배로 */
export function tapZoom(z: Zoom, q: P): Zoom {
  if (z.s > 1.001) return ZOOM_1
  return { s: ZOOM_TAP, x: q.x * (1 - ZOOM_TAP), y: q.y * (1 - ZOOM_TAP) }
}

/** 휠(PC) — 마우스 자리를 축으로 */
export function wheelZoom(z: Zoom, q: P, deltaY: number): Zoom {
  const s = clampS(z.s * Math.exp(-deltaY / 300))
  const k = s / z.s
  return { s, x: q.x - (q.x - z.x) * k, y: q.y - (q.y - z.y) * k }
}

const rel = (el: HTMLElement, p: { clientX: number; clientY: number } | P): P => {
  const r = el.getBoundingClientRect()
  const x = 'clientX' in p ? p.clientX : p.x
  const y = 'clientY' in p ? p.clientY : p.y
  return { x: x - (r.left + r.width / 2), y: y - (r.top + r.height / 2) }
}
const sizes = (el: HTMLElement) => {
  const img = el.querySelector('img')
  return { box: { w: el.clientWidth, h: el.clientHeight }, img: { w: img?.offsetWidth || el.clientWidth, h: img?.offsetHeight || el.clientHeight } }
}

/**
 * 사진 칸 하나에 붙인다(bind 를 칸 div 에 펼침 · style 은 그 칸 안 img 에).
 * resetKey 가 바뀌면(옆 사진으로 넘김) 1배로.
 */
export function useViewerZoom(resetKey: unknown) {
  const [z, setZState] = useState<Zoom>(ZOOM_1)
  /** 손가락이 움직이는 중 = 따라가기(애니메이션 없음) */
  const [live, setLive] = useState(false)
  const zRef = useRef<Zoom>(ZOOM_1)
  const setZ = useCallback((v: Zoom) => { zRef.current = v; setZState(v) }, [])
  const pts = useRef(new Map<number, P>())
  const gest = useRef<{ z0: Zoom; m0: P; d0: number } | null>(null)
  const down = useRef<{ x: number; y: number; moved: boolean } | null>(null)
  const lastTap = useRef<{ t: number; x: number; y: number } | null>(null)
  /** 옮기기·벌리기 끝에 오는 click 이 바깥(닫기)으로 번지지 않게 */
  const eatClick = useRef(false)
  useEffect(() => { setZ(ZOOM_1); pts.current.clear(); gest.current = null; setLive(false) }, [resetKey, setZ])

  const begin = (el: HTMLElement) => {
    const list = [...pts.current.values()]
    if (list.length >= 2) {
      const [a, b] = list
      gest.current = { z0: zRef.current, m0: rel(el, { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }), d0: Math.hypot(a.x - b.x, a.y - b.y) }
    } else if (list.length === 1) {
      gest.current = { z0: zRef.current, m0: rel(el, list[0]), d0: 0 }
    } else gest.current = null
  }

  const bind = {
    onPointerDown: (e: ReactPointerEvent<HTMLElement>) => {
      if (e.pointerType === 'mouse' && e.button !== 0) return
      // setPointerCapture 는 쓰지 않는다 — 잡으면 click 대상이 칸으로 바뀌어 사진 누름이 '바깥 누름(닫기)'이 됐다. 손가락은 원래 누른 요소에 묶인다
      pts.current.set(e.pointerId, { x: e.clientX, y: e.clientY })
      down.current = pts.current.size === 1 ? { x: e.clientX, y: e.clientY, moved: false } : null
      begin(e.currentTarget)
      if (pts.current.size > 1 || zRef.current.s > 1.001) setLive(true)
    },
    onPointerMove: (e: ReactPointerEvent<HTMLElement>) => {
      if (!pts.current.has(e.pointerId)) return
      pts.current.set(e.pointerId, { x: e.clientX, y: e.clientY })
      const d = down.current
      if (d && Math.hypot(e.clientX - d.x, e.clientY - d.y) > 10) d.moved = true
      const g = gest.current
      if (!g) return
      const el = e.currentTarget
      const list = [...pts.current.values()]
      if (list.length >= 2 && g.d0 > 0) {
        const [a, b] = list
        const { box, img } = sizes(el)
        setZ(clampZoom(pinchZoom(g.z0, g.m0, g.d0, rel(el, { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }), Math.hypot(a.x - b.x, a.y - b.y)), box, img))
      } else if (list.length === 1 && g.z0.s > 1.001) {
        const p = rel(el, list[0])
        const { box, img } = sizes(el)
        setZ(clampZoom({ s: g.z0.s, x: g.z0.x + p.x - g.m0.x, y: g.z0.y + p.y - g.m0.y }, box, img))
      }
    },
    onPointerUp: (e: ReactPointerEvent<HTMLElement>) => end(e, true),
    onPointerCancel: (e: ReactPointerEvent<HTMLElement>) => end(e, false),
    onWheel: (e: ReactWheelEvent<HTMLElement>) => {
      const el = e.currentTarget
      const { box, img } = sizes(el)
      setZ(clampZoom(wheelZoom(zRef.current, rel(el, e), e.deltaY), box, img))
    },
    onClickCapture: (e: ReactMouseEvent<HTMLElement>) => {
      if (eatClick.current || zRef.current.s > 1.001) { e.stopPropagation(); eatClick.current = false }
    },
  }

  function end(e: ReactPointerEvent<HTMLElement>, up: boolean) {
    if (!pts.current.has(e.pointerId)) return
    const was = pts.current.size
    pts.current.delete(e.pointerId)
    const el = e.currentTarget
    begin(el) // 남은 손가락으로 이어서(벌리기 → 옮기기)
    if (pts.current.size > 0) return
    setLive(false)
    const d = down.current
    down.current = null
    if (was > 1 || d?.moved) { eatClick.current = true; lastTap.current = null; return }
    if (!up || !d) return
    const now = performance.now()
    const lt = lastTap.current
    if (lt && now - lt.t < 320 && Math.hypot(e.clientX - lt.x, e.clientY - lt.y) < 40) {
      lastTap.current = null
      eatClick.current = true
      const { box, img } = sizes(el)
      setZ(clampZoom(tapZoom(zRef.current, rel(el, e)), box, img))
    } else lastTap.current = { t: now, x: e.clientX, y: e.clientY }
  }

  /** 밀어 닫기·옆 넘기기가 물어본다 — 확대됐거나 두 손가락이면 바깥은 손 뗀다 */
  const busy = useCallback(() => zRef.current.s > 1.001 || pts.current.size > 1, [])
  return { z, live, bind, busy, zoomed: z.s > 1.001 }
}
