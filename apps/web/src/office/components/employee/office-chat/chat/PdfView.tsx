'use client'

/**
 * PDF 미리보기 — pdf.js **legacy** 빌드(옛 iOS WebKit 도 돈다) · 이 기기 안에서만 그린다(바깥 뷰어 서비스 없음).
 *  · 일꾼·CMap(한국어)·wasm = public/pdfjs/<pdf.js 판>/ 사본(번들러와 상관없이 늘 같은 주소 — 판을 올리면 같이 복사, file-preview.test 가 지킨다)
 *  · isEvalSupported:false(문서 안 글로 함수를 만들지 않는다) · 처음 50쪽까지
 *  · 쪽은 화면 가까이 온 것만 canvas 로(폭 맞춤 × devicePixelRatio, 한 장 800만 화소 상한) · 멀어지면 canvas 를 비워 메모리를 돌려준다
 *  · 쪽 번호 알약 · 확대(− + 단추 · 두 번 톡 · 두 손가락 벌리기) — 확대하면 가로로도 굴린다
 *    기준점 = (쪽 번호, 쪽 안 비율) — 뒤쪽 쪽에서도 손가락 밑 지점이 그대로(pdf-layout, 리뷰 고침)
 * 이 파일은 FilePreview 가 lazy 로만 부른다(pdf.js 는 PDF 를 열 때만 받는다).
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { PDF_MAX_PAGES } from '@/office/lib/office-chat/file-kind'
import { pdfAnchorAt, pdfPointOf, pdfTops, type PdfAnchor, type PdfGeo } from '@/office/lib/office-chat/pdf-layout'
import { TossIcon } from './chatKit'

type PdfDoc = { numPages: number; getPage(n: number): Promise<PdfPage>; destroy(): Promise<void> }
type PdfPage = {
  getViewport(o: { scale: number }): { width: number; height: number }
  render(o: { canvas: HTMLCanvasElement; canvasContext: CanvasRenderingContext2D; viewport: { width: number; height: number } }): { promise: Promise<void>; cancel(): void }
  cleanup(): void
}

const GAP = 12
const SIDE = 12
const MAX_ZOOM = 4
const MAX_PIXELS = 8_000_000

export default function PdfView({ data, top, onFail }: { data: Uint8Array; top: string; onFail: (text: string) => void }) {
  const scRef = useRef<HTMLDivElement | null>(null)
  const innerRef = useRef<HTMLDivElement | null>(null)
  const docRef = useRef<PdfDoc | null>(null)
  const [sizes, setSizes] = useState<Array<{ w: number; h: number }> | null>(null)
  const [total, setTotal] = useState(0)
  const [zoom, setZoom] = useState(1)
  const [avail, setAvail] = useState(0)
  const [cur, setCur] = useState(1)
  const [padTop, setPadTop] = useState(0)
  const failRef = useRef(onFail)
  useEffect(() => { failRef.current = onFail })
  /** 지금 배율(손가락 손잡이·zoomTo 가 렌더 사이에도 같은 값을 보게) */
  const zoomRef = useRef(1)
  useEffect(() => { zoomRef.current = zoom })

  // ── 문서 열기 ──
  useEffect(() => {
    let alive = true
    let task: { promise: Promise<unknown>; destroy(): Promise<void> } | null = null
    void (async () => {
      try {
        const pdfjs = await import('pdfjs-dist/legacy/build/pdf.mjs')
        if (!alive) return
        const base = `${window.location.origin}/pdfjs/${pdfjs.version}/`
        pdfjs.GlobalWorkerOptions.workerSrc = `${base}pdf.worker.min.mjs`
        const t = pdfjs.getDocument({
          data: data.slice(),
          isEvalSupported: false,
          enableXfa: false,
          cMapUrl: `${base}cmaps/`,
          cMapPacked: true,
          wasmUrl: `${base}wasm/`,
          useSystemFonts: true,
          disableAutoFetch: true,
          stopAtErrors: false,
        })
        task = t
        const doc = (await t.promise) as unknown as PdfDoc
        if (!alive) { void doc.destroy(); return }
        docRef.current = doc
        const n = Math.min(doc.numPages, PDF_MAX_PAGES)
        const out: Array<{ w: number; h: number }> = []
        for (let i = 1; i <= n; i++) {
          const p = await doc.getPage(i)
          const vp = p.getViewport({ scale: 1 })
          out.push({ w: Math.max(1, vp.width), h: Math.max(1, vp.height) })
          if (!alive) return
        }
        setTotal(doc.numPages)
        setSizes(out)
      } catch (e) {
        if (!alive) return
        const name = e && typeof e === 'object' ? (e as { name?: string }).name : ''
        failRef.current(name === 'PasswordException' ? '암호가 걸린 PDF 는 미리보기를 만들 수 없어요' : '미리보기를 만들 수 없어요')
      }
    })()
    return () => {
      alive = false
      docRef.current = null
      if (task) void task.destroy().catch(() => {})
    }
  }, [data])

  // ── 폭(확대 1 = 폭 맞춤) · 머리 높이 ──
  useLayoutEffect(() => {
    const el = scRef.current
    if (!el) return
    const read = () => {
      setAvail(Math.max(160, Math.min(el.clientWidth, 980) - SIDE * 2))
      const probe = document.createElement('div')
      probe.style.cssText = `position:absolute;visibility:hidden;height:${top}`
      el.appendChild(probe)
      setPadTop(probe.getBoundingClientRect().height)
      probe.remove()
    }
    read()
    const ro = new ResizeObserver(read)
    ro.observe(el)
    return () => ro.disconnect()
  }, [top, sizes])

  // 쪽 자리(확대 반영) — 위치를 미리 알아 쪽 번호·확대 기준점을 계산한다
  const pageW = avail * zoom
  const { tops, heights } = pdfTops(sizes ?? [], pageW, padTop, GAP)
  const layout = heights.map((h) => ({ w: pageW, h }))
  const innerW = Math.max(avail + SIDE * 2, pageW + SIDE * 2)
  const innerH = (tops.length ? tops[tops.length - 1] + layout[layout.length - 1].h : padTop) + 90

  // ── 그리기(가까운 쪽만) ──
  const canvases = useRef<Array<HTMLCanvasElement | null>>([])
  const drawn = useRef<Map<number, number>>(new Map()) // 쪽 → 그린 폭(css px)
  const tasks = useRef<Map<number, { cancel(): void }>>(new Map())
  const geo = useRef({ tops, layout })
  // 레이아웃 효과로(아래 update() 를 부르는 레이아웃 효과보다 먼저 선언) — 그냥 효과면 첫 그리기 때 옛(빈) 자리를 읽어 스크롤 전까지 쪽이 하얗다
  useLayoutEffect(() => { geo.current = { tops, layout } })

  const renderPage = useCallback(async (i: number, cssW: number) => {
    const doc = docRef.current
    const canvas = canvases.current[i]
    if (!doc || !canvas || drawn.current.get(i) === cssW || tasks.current.has(i)) return
    try {
      const page = await doc.getPage(i + 1)
      const vp1 = page.getViewport({ scale: 1 })
      const cssH = (cssW * vp1.height) / vp1.width
      let ratio = Math.min(3, window.devicePixelRatio || 1)
      const area = cssW * ratio * cssH * ratio
      if (area > MAX_PIXELS) ratio *= Math.sqrt(MAX_PIXELS / area)
      const viewport = page.getViewport({ scale: (cssW / vp1.width) * ratio })
      // 다 그린 뒤에 바꿔 끼운다(그리는 동안 옛 그림이 늘어난 채 보이게 — 확대 때 깜빡임 없음)
      const off = document.createElement('canvas')
      off.width = Math.max(1, Math.floor(viewport.width))
      off.height = Math.max(1, Math.floor(viewport.height))
      const ctx = off.getContext('2d')
      if (!ctx) return
      ctx.fillStyle = '#FFFFFF'
      ctx.fillRect(0, 0, off.width, off.height)
      const task = page.render({ canvas: off, canvasContext: ctx, viewport })
      tasks.current.set(i, task)
      await task.promise
      tasks.current.delete(i)
      const target = canvases.current[i]
      if (!target || docRef.current !== doc) return
      target.width = off.width
      target.height = off.height
      target.getContext('2d')?.drawImage(off, 0, 0)
      off.width = 0
      off.height = 0
      drawn.current.set(i, cssW)
      // 그리는 동안 확대가 바뀌었으면 새 폭으로 한 번 더
      if (Math.round(geo.current.layout[i]?.w ?? cssW) !== cssW) window.requestAnimationFrame(() => updateRef.current())
    } catch {
      tasks.current.delete(i)
    }
  }, [])

  const update = useCallback(() => {
    const el = scRef.current
    if (!el || !sizes) return
    const { tops: T, layout: L } = geo.current
    const vh = el.clientHeight
    const y0 = el.scrollTop
    // 지금 쪽 = 화면 위 1/3 선을 지나는 쪽
    const line = y0 + vh / 3
    let c = 0
    for (let i = 0; i < T.length; i++) if (T[i] <= line) c = i
    setCur(c + 1)
    for (let i = 0; i < T.length; i++) {
      const a = T[i]
      const b = a + L[i].h
      const near = b > y0 - vh && a < y0 + vh * 2
      const far = b < y0 - vh * 3 || a > y0 + vh * 4
      if (near) void renderPage(i, Math.round(L[i].w))
      else if (far && drawn.current.has(i)) {
        tasks.current.get(i)?.cancel()
        tasks.current.delete(i)
        const cv = canvases.current[i]
        if (cv) { cv.width = 0; cv.height = 0 }
        drawn.current.delete(i)
      }
    }
  }, [sizes, renderPage])

  const updateRef = useRef(update)
  useLayoutEffect(() => { updateRef.current = update })

  // 지금 쪽 자리(굴림 판 기준) — 안쪽 판의 가운데 맞춤 여백(1배 = margin auto)까지
  const geoNow = (): PdfGeo => {
    const inner = innerRef.current
    const { tops: T, layout: L } = geo.current
    return { tops: T, heights: L.map((l) => l.h), width: L[0]?.w ?? 0, offLeft: inner?.offsetLeft ?? 0, offTop: inner?.offsetTop ?? 0, side: SIDE }
  }
  const geoNowRef = useRef(geoNow)
  useLayoutEffect(() => { geoNowRef.current = geoNow })

  // 확대가 바뀌면 기준점(손가락·가운데 밑의 쪽·쪽 안 비율)을 그대로 두고 굴림 위치를 맞춘 뒤 다시 그린다
  const anchor = useRef<{ x: number; y: number; a: PdfAnchor } | null>(null)
  useLayoutEffect(() => {
    const el = scRef.current
    const a = anchor.current
    if (el && a) {
      const p = pdfPointOf(geoNowRef.current(), a.a)
      el.scrollLeft = Math.max(0, p.x - a.x)
      el.scrollTop = Math.max(0, p.y - a.y)
      anchor.current = null
    }
    update()
  }, [zoom, avail, padTop, update])

  useEffect(() => {
    const ts = tasks.current
    return () => { ts.forEach((t) => t.cancel()); ts.clear() }
  }, [])

  const zoomTo = useCallback((next: number, clientX?: number, clientY?: number) => {
    const el = scRef.current
    const z1 = Math.min(MAX_ZOOM, Math.max(1, Math.round(next * 100) / 100))
    if (!el || z1 === zoomRef.current) return
    const r = el.getBoundingClientRect()
    const x = clientX != null ? clientX - r.left : el.clientWidth / 2
    const y = clientY != null ? clientY - r.top : el.clientHeight / 2
    const a = pdfAnchorAt(geoNowRef.current(), el.scrollLeft + x, el.scrollTop + y)
    anchor.current = a ? { x, y, a } : null
    zoomRef.current = z1
    setZoom(z1)
  }, [])

  // ── 손가락: 두 번 톡(1 ↔ 2배) · 두 손가락 벌리기(손을 떼면 그 배율로 다시 그림) ──
  const touchZoomAt = useRef(0)
  useEffect(() => {
    const el = scRef.current
    if (!el) return
    let pinch: { d0: number; cx: number; cy: number; ratio: number } | null = null
    let lastTap = { t: 0, x: 0, y: 0 }
    const dist = (t: TouchList) => Math.hypot(t[0].clientX - t[1].clientX, t[0].clientY - t[1].clientY)
    const start = (e: TouchEvent) => {
      if (e.touches.length === 2) {
        const r = el.getBoundingClientRect()
        pinch = { d0: dist(e.touches), cx: (e.touches[0].clientX + e.touches[1].clientX) / 2, cy: (e.touches[0].clientY + e.touches[1].clientY) / 2, ratio: 1 }
        const inner = innerRef.current
        if (inner) inner.style.transformOrigin = `${el.scrollLeft + pinch.cx - r.left}px ${el.scrollTop + pinch.cy - r.top}px`
      }
    }
    const move = (e: TouchEvent) => {
      if (!pinch || e.touches.length !== 2) return
      e.preventDefault()
      const z0 = zoomRef.current
      pinch.ratio = Math.min(MAX_ZOOM / z0, Math.max(1 / z0, dist(e.touches) / pinch.d0))
      const inner = innerRef.current
      if (inner) inner.style.transform = `scale(${pinch.ratio})`
    }
    const end = (e: TouchEvent) => {
      if (pinch && e.touches.length < 2) {
        const p = pinch
        pinch = null
        const inner = innerRef.current
        if (inner) { inner.style.transform = ''; inner.style.transformOrigin = '' }
        if (Math.abs(p.ratio - 1) > 0.02) zoomTo(zoomRef.current * p.ratio, p.cx, p.cy)
        return
      }
      if (e.changedTouches.length === 1 && e.touches.length === 0) {
        const t = e.changedTouches[0]
        const now = Date.now()
        if (now - lastTap.t < 300 && Math.hypot(t.clientX - lastTap.x, t.clientY - lastTap.y) < 30) {
          zoomTo(zoomRef.current > 1.05 ? 1 : 2, t.clientX, t.clientY)
          touchZoomAt.current = now
          lastTap = { t: 0, x: 0, y: 0 }
        } else lastTap = { t: now, x: t.clientX, y: t.clientY }
      }
    }
    el.addEventListener('touchstart', start, { passive: true })
    el.addEventListener('touchmove', move, { passive: false })
    el.addEventListener('touchend', end, { passive: true })
    el.addEventListener('touchcancel', end, { passive: true })
    return () => {
      el.removeEventListener('touchstart', start)
      el.removeEventListener('touchmove', move)
      el.removeEventListener('touchend', end)
      el.removeEventListener('touchcancel', end)
    }
  }, [zoomTo])

  const shown = sizes?.length ?? 0
  return (
    <div style={{ position: 'absolute', inset: 0 }}>
      <div ref={scRef} data-k-scroll onScroll={() => update()} onDoubleClick={(e) => { if (Date.now() - touchZoomAt.current > 600) zoomTo(zoom > 1.05 ? 1 : 2, e.clientX, e.clientY) }}
        style={{ position: 'absolute', inset: 0, overflow: 'auto', WebkitOverflowScrolling: 'touch', overscrollBehavior: 'contain', touchAction: 'pan-x pan-y' }}>
        <div ref={innerRef} style={{ position: 'relative', width: innerW, height: innerH, margin: zoom === 1 ? '0 auto' : undefined, maxWidth: zoom === 1 ? '100%' : undefined }}>
          {!sizes && (
            <div style={{ position: 'absolute', left: SIDE, right: SIDE, top: padTop + 8, height: Math.round(avail * 1.3), borderRadius: 6 }} className="k-skel" />
          )}
          {layout.map((l, i) => (
            <div key={i} data-pdf-page={i + 1} style={{ position: 'absolute', left: SIDE, top: tops[i], width: l.w, height: l.h, background: '#FFFFFF', borderRadius: 4,
              boxShadow: '0 1px 3px rgba(0,0,0,.14), 0 0 0 .5px rgba(0,0,0,.06)', overflow: 'hidden' }}>
              <canvas ref={(c) => { canvases.current[i] = c }} aria-label={`${i + 1}쪽`} style={{ display: 'block', width: '100%', height: '100%' }} />
            </div>
          ))}
          {sizes && total > shown && (
            <div style={{ position: 'absolute', left: SIDE, width: avail, top: innerH - 82, textAlign: 'center', fontSize: 12.5, color: 'var(--k-t3)', lineHeight: 1.5 }}>
              처음 {shown}쪽만 보여요(전체 {total}쪽) — 나머지는 원본에서
            </div>
          )}
        </div>
      </div>
      {sizes && (
        <>
          <div aria-live="polite" className="k-glass" style={{ position: 'absolute', left: '50%', bottom: 14, transform: 'translateX(-50%)', height: 32, padding: '0 13px', borderRadius: 16,
            display: 'flex', alignItems: 'center', fontSize: 13, fontWeight: 600, color: 'var(--k-t1)', letterSpacing: 0, pointerEvents: 'none', zIndex: 4 }}>
            {cur} / {total}
          </div>
          <div style={{ position: 'absolute', right: 12, bottom: 12, display: 'flex', flexDirection: 'column', gap: 8, zIndex: 4 }}>
            <button type="button" aria-label="크게" className="k-circle k-glass" onClick={() => zoomTo(zoom * 1.5)} disabled={zoom >= MAX_ZOOM} style={{ width: 40, height: 40, opacity: zoom >= MAX_ZOOM ? 0.4 : 1 }}><TossIcon name="plus" size={18} /></button>
            <button type="button" aria-label="작게" className="k-circle k-glass" onClick={() => zoomTo(zoom / 1.5)} disabled={zoom <= 1} style={{ width: 40, height: 40, opacity: zoom <= 1 ? 0.4 : 1 }}><TossIcon name="minus" size={18} /></button>
          </div>
        </>
      )}
    </div>
  )
}
