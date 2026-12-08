'use client'

/**
 * 프로필 꾸미기 판(스티커 · 글 · 디데이) — 보기에선 그림만, 편집에선 손으로 옮기기.
 *  · 한 손가락 = 옮기기 · 두 손가락 = 크기·회전(꼬집기) · 살짝 누름 = 글/디데이 고치기
 *  · 끌어서 위 가운데 휴지통에 놓으면 지움(끄는 동안 isOverTrash 로 묻는다)
 *  · 자리는 화면 비율(0~1) — 폰 크기가 달라도 같은 자리
 * 끄는 동안의 값은 이 판 안에만 두고(부모 다시 그리기 없이) 손을 떼면 onCommit 한 번.
 */
import { useRef, useState, type CSSProperties, type PointerEvent as RPointerEvent } from 'react'
import { ddayLabel, dotDate, type Deco, type DecoText } from '@/office/lib/chat/chat-profile'
import { DdayArt } from './profileArt'

const SERIF = "'Noto Serif KR', 'Nanum Myeongjo', 'AppleMyungjo', 'Batang', serif"

/** 밝은 색 위엔 검은 글 · 어두운 색 위엔 흰 글(글 바탕 채움) */
export function inkOn(hex: string): string {
  const n = parseInt(hex.slice(1), 16)
  const r = (n >> 16) & 255
  const g = (n >> 8) & 255
  const b = n & 255
  return 0.299 * r + 0.587 * g + 0.114 * b > 168 ? '#111111' : '#FFFFFF'
}

export function textDecoStyle(d: Pick<DecoText, 'color' | 'fill' | 'align' | 'font'>, size = 26): CSSProperties {
  const font: CSSProperties = d.font === 'serif' ? { fontFamily: SERIF, fontWeight: 500 }
    : { fontWeight: d.font === 'thin' ? 300 : d.font === 'bold' ? 700 : 500 }
  const fill: CSSProperties = d.fill === 1 ? { background: d.color, color: inkOn(d.color), padding: '.18em .42em', borderRadius: '.3em' }
    : d.fill === 2 ? { background: 'rgba(0,0,0,.42)', color: d.color, padding: '.18em .42em', borderRadius: '.3em' }
      : { color: d.color, textShadow: '0 1px 3px rgba(0,0,0,.18)' }
  return { fontSize: size, lineHeight: 1.3, letterSpacing: 0, whiteSpace: 'pre-wrap', wordBreak: 'keep-all', overflowWrap: 'anywhere', textAlign: d.align, ...font, ...fill,
    WebkitBoxDecorationBreak: 'clone', boxDecorationBreak: 'clone' }
}

export function DecoView({ d, today }: { d: Deco; today?: Date }) {
  if (d.kind === 'sticker') return <span style={{ fontSize: 64, lineHeight: 1, display: 'block', userSelect: 'none' }}>{d.v}</span>
  if (d.kind === 'text') return <div style={{ ...textDecoStyle(d), maxWidth: 300, width: 'max-content' }}>{d.text}</div>
  return <DdayArt style={d.style} label={ddayLabel(d.date, today)} date={dotDate(d.date)} scale={1.6} />
}

type Live = { id: string; x: number; y: number; s: number; r: number }
type Gesture = {
  id: string
  pts: Map<number, { x: number; y: number }>
  base: { x: number; y: number; s: number; r: number }
  p0: Map<number, { x: number; y: number }>
  w: number
  h: number
  t: number
  moved: boolean
  last: { x: number; y: number }
}

const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v))
const normDeg = (a: number) => { let v = a % 360; if (v > 180) v -= 360; if (v < -180) v += 360; return v }

export function DecoLayer({ deco, editing, onCommit, onDelete, onTap, onDrag, isOverTrash }: {
  deco: Deco[]
  editing: boolean
  onCommit?: (id: string, patch: { x: number; y: number; s: number; r: number }) => void
  onDelete?: (id: string) => void
  onTap?: (d: Deco) => void
  /** 끄는 중(한 손가락) · 휴지통 위인가 — 위 줄 휴지통을 빨갛게 */
  onDrag?: (state: { active: boolean; over: boolean }) => void
  isOverTrash?: (x: number, y: number) => boolean
}) {
  const layer = useRef<HTMLDivElement | null>(null)
  const g = useRef<Gesture | null>(null)
  const [live, setLive] = useState<Live | null>(null)
  const [over, setOver] = useState(false)

  const rebase = (cur: Gesture, l: Live | null) => {
    const d = deco.find((x) => x.id === cur.id)
    const src = l && l.id === cur.id ? l : d
    if (!src) return
    cur.base = { x: src.x, y: src.y, s: src.s, r: src.r }
    cur.p0 = new Map([...cur.pts].map(([k, v]) => [k, { ...v }]))
  }

  const down = (e: RPointerEvent<HTMLDivElement>) => {
    if (!editing) return
    const el = layer.current
    if (!el) return
    const cur = g.current
    if (!cur) {
      const hit = (e.target as HTMLElement).closest<HTMLElement>('[data-deco-id]')
      const id = hit?.dataset.decoId
      if (!id) return
      const rect = el.getBoundingClientRect()
      const ng: Gesture = { id, pts: new Map([[e.pointerId, { x: e.clientX, y: e.clientY }]]), base: { x: 0, y: 0, s: 1, r: 0 }, p0: new Map(), w: rect.width, h: rect.height, t: performance.now(), moved: false, last: { x: e.clientX, y: e.clientY } }
      g.current = ng
      rebase(ng, null)
    } else {
      if (cur.pts.size >= 2) return
      cur.pts.set(e.pointerId, { x: e.clientX, y: e.clientY })
      cur.moved = true
      rebase(cur, live)
    }
    try { el.setPointerCapture(e.pointerId) } catch { /* 이미 끝난 손가락 */ }
    e.preventDefault()
  }

  const move = (e: RPointerEvent<HTMLDivElement>) => {
    const cur = g.current
    if (!cur || !cur.pts.has(e.pointerId)) return
    cur.pts.set(e.pointerId, { x: e.clientX, y: e.clientY })
    cur.last = { x: e.clientX, y: e.clientY }
    const ids = [...cur.pts.keys()]
    let next: Live
    if (ids.length >= 2) {
      const [a, b] = ids
      const a0 = cur.p0.get(a)
      const b0 = cur.p0.get(b)
      const a1 = cur.pts.get(a)
      const b1 = cur.pts.get(b)
      if (!a0 || !b0 || !a1 || !b1) return
      const d0 = Math.hypot(b0.x - a0.x, b0.y - a0.y) || 1
      const d1 = Math.hypot(b1.x - a1.x, b1.y - a1.y) || 1
      const ang0 = Math.atan2(b0.y - a0.y, b0.x - a0.x)
      const ang1 = Math.atan2(b1.y - a1.y, b1.x - a1.x)
      const cx = ((a1.x + b1.x) - (a0.x + b0.x)) / 2
      const cy = ((a1.y + b1.y) - (a0.y + b0.y)) / 2
      next = { id: cur.id, x: clamp(cur.base.x + cx / cur.w, 0, 1), y: clamp(cur.base.y + cy / cur.h, 0, 1), s: clamp(cur.base.s * (d1 / d0), 0.3, 4), r: normDeg(cur.base.r + ((ang1 - ang0) * 180) / Math.PI) }
    } else {
      const p0 = cur.p0.get(e.pointerId)
      if (!p0) return
      const dx = e.clientX - p0.x
      const dy = e.clientY - p0.y
      if (!cur.moved && Math.hypot(dx, dy) < 6) return
      if (!cur.moved) { cur.moved = true; onDrag?.({ active: true, over: false }) }
      next = { id: cur.id, x: clamp(cur.base.x + dx / cur.w, 0, 1), y: clamp(cur.base.y + dy / cur.h, 0, 1), s: cur.base.s, r: cur.base.r }
      const o = !!isOverTrash?.(e.clientX, e.clientY)
      if (o !== over) { setOver(o); onDrag?.({ active: true, over: o }) }
    }
    setLive(next)
  }

  const up = (e: RPointerEvent<HTMLDivElement>, cancel = false) => {
    const cur = g.current
    if (!cur || !cur.pts.has(e.pointerId)) return
    cur.pts.delete(e.pointerId)
    if (cur.pts.size > 0) { rebase(cur, live); return }
    g.current = null
    const l = live && live.id === cur.id ? live : null
    const wasOver = over
    setLive(null)
    setOver(false)
    if (cur.moved) onDrag?.({ active: false, over: false })
    if (cancel) return
    if (cur.moved && wasOver) { onDelete?.(cur.id); return }
    if (cur.moved && l) { onCommit?.(cur.id, { x: l.x, y: l.y, s: l.s, r: l.r }); return }
    if (!cur.moved && performance.now() - cur.t < 450) {
      const d = deco.find((x) => x.id === cur.id)
      if (d) onTap?.(d)
    }
  }

  return (
    <div ref={layer} data-pf-deco-layer onPointerDown={down} onPointerMove={move} onPointerUp={(e) => up(e)} onPointerCancel={(e) => up(e, true)}
      style={{ position: 'absolute', inset: 0, pointerEvents: editing ? 'auto' : 'none', touchAction: editing ? 'none' : undefined, overflow: 'hidden' }}>
      {deco.map((d) => {
        const v = live && live.id === d.id ? live : d
        const dragging = live?.id === d.id
        return (
          <div key={d.id} data-deco-id={d.id} role={editing ? 'button' : undefined} aria-label={editing ? (d.kind === 'text' ? `글 ${d.text}` : d.kind === 'dday' ? '디데이' : '스티커') : undefined}
            style={{ position: 'absolute', left: `${v.x * 100}%`, top: `${v.y * 100}%`, transform: `translate(-50%, -50%) rotate(${v.r}deg) scale(${v.s})`,
              transformOrigin: 'center', cursor: editing ? 'grab' : undefined, touchAction: 'none', WebkitUserSelect: 'none', userSelect: 'none', zIndex: dragging ? 2 : 1 }}>
            {/* 휴지통 위 = 작아지고 흐려짐(옮김은 바깥 칸이 바로 따라가고 이 줄임만 부드럽게) */}
            <div style={{ transform: dragging && over ? 'scale(.6)' : 'none', opacity: dragging && over ? 0.55 : 1, transition: 'transform .14s ease, opacity .14s ease' }}>
              <DecoView d={d} />
            </div>
          </div>
        )
      })}
    </div>
  )
}
