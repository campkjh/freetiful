'use client'

/**
 * 입력칸 숫자·종목 '꾹 눌러 위아래로'(261128 사장 "인풋에 수치 꾹 누르고 위아래로 스피너처럼 · 셔< 퍼 하 도 스피너로").
 * 입력칸 위에 같은 글꼴·폭으로 글을 한 벌 더 깔고(글자는 투명) 숫자·종목 칸만 옅은 파랑으로 표시해 누를 수 있게 한다.
 * · 짧게 누름 = 그 칸 뒤에 커서를 두고 입력칸으로(키보드) — 다른 글자는 표시 층을 그대로 지나 입력칸이 받는다.
 * · 꾹(260ms) = medium 진동 + 칸 위에 북(위·지금·아래 값) → 위로 끌면 +, 아래로 끌면 − (18px 마다 한 칸 · selection 진동).
 *   숫자는 끝에서 멈추고(인원 1 · 빵 0 아래로 안 감) 종목은 셔→퍼→하 로 돈다. 놓으면 light 진동.
 * 입력칸에 커서가 있는 동안(타자 중)은 표시 층을 걷는다 — 글 고르기·커서 옮기기와 다투지 않게.
 * 앱(iOS 유리 입력창)은 이모지 판이 열려 있는 동안만 웹 입력칸이 보이므로 그때 쓴다(판에서 말을 고르면 판은 그대로 열려 있다).
 */
import { Fragment, useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type RefObject } from 'react'
import { createPortal } from 'react-dom'
import { spinApply, spinNeighbors, spinTokens, type SpinToken } from '@/office/lib/chat/chat-phrases'
import { triggerHaptic } from '@/office/lib/utils/haptics'

const HOLD = 260
const STEP = 18
const SLOP = 10
const COPY = ['fontFamily', 'fontSize', 'fontWeight', 'letterSpacing', 'lineHeight', 'paddingTop', 'paddingRight', 'paddingBottom', 'paddingLeft', 'wordBreak', 'overflowWrap', 'whiteSpace', 'textIndent', 'boxSizing'] as const

type Press = {
  id: number; x0: number; y0: number; timer: number
  armed: boolean; moved: boolean; steps: number
  baseText: string; base: SpinToken
}

export function TokenSpin({ taRef, text, setText }: { taRef: RefObject<HTMLTextAreaElement | null>; text: string; setText: (v: string) => void }) {
  const [focused, setFocused] = useState(false)
  const [box, setBox] = useState<CSSProperties | null>(null)
  const [scroll, setScroll] = useState(0)
  /** 돌리는 중인 칸(시작 자리 — 앞 글은 안 바뀌니 자리가 그대로다) */
  const [spinning, setSpinning] = useState<number | null>(null)
  const press = useRef<Press | null>(null)
  const layer = useRef<HTMLDivElement>(null)
  const textRef = useRef(text)
  useLayoutEffect(() => { textRef.current = text }, [text])
  const tokens = useMemo(() => spinTokens(text), [text])

  useEffect(() => {
    const ta = taRef.current
    if (!ta) return
    const on = () => setFocused(true)
    const off = () => setFocused(false)
    const sc = () => setScroll(ta.scrollTop)
    setFocused(document.activeElement === ta)
    ta.addEventListener('focus', on)
    ta.addEventListener('blur', off)
    ta.addEventListener('scroll', sc)
    return () => { ta.removeEventListener('focus', on); ta.removeEventListener('blur', off); ta.removeEventListener('scroll', sc) }
  }, [taRef])

  // 입력칸 높이·글꼴이 바뀐 뒤(Composer 의 높이 맞춤 다음) 같은 틀로
  useLayoutEffect(() => {
    const ta = taRef.current
    if (!ta) return
    const cs = getComputedStyle(ta)
    const s: Record<string, string | number> = { width: ta.offsetWidth, height: ta.offsetHeight, left: ta.offsetLeft, top: ta.offsetTop }
    for (const k of COPY) s[k] = cs[k]
    setBox(s as CSSProperties)
    setScroll(ta.scrollTop)
  }, [text, taRef])

  // 돌리는 동안 화면이 같이 끌려가지 않게(iOS 웹뷰는 touch-action 만으로 모자랄 때가 있다)
  useEffect(() => {
    const el = layer.current
    if (!el) return
    const stop = (e: TouchEvent) => { if (press.current?.armed) e.preventDefault() }
    el.addEventListener('touchmove', stop, { passive: false })
    return () => el.removeEventListener('touchmove', stop)
  }, [box, focused, tokens.length])

  useEffect(() => () => { if (press.current) window.clearTimeout(press.current.timer) }, [])

  const end = () => {
    const p = press.current
    press.current = null
    if (p) window.clearTimeout(p.timer)
    setSpinning(null)
    return p
  }

  if (focused || !box || !tokens.length) return null

  const parts: Array<{ s: string; tok?: SpinToken }> = []
  let at = 0
  for (const t of tokens) {
    if (t.start > at) parts.push({ s: text.slice(at, t.start) })
    parts.push({ s: t.text, tok: t })
    at = t.end
  }
  if (at < text.length) parts.push({ s: text.slice(at) })

  return (
    <div ref={layer} aria-hidden onContextMenu={(e) => e.preventDefault()}
      style={{ ...box, position: 'absolute', margin: 0, border: 0, overflow: 'hidden', pointerEvents: 'none', color: 'transparent', userSelect: 'none', WebkitUserSelect: 'none', WebkitTouchCallout: 'none' } as CSSProperties}>
      {/* 누를 자리 넓히기 — 글자 한 칸(10px 남짓)은 손가락에 작다. 둘레만 넓혀 글 자리는 그대로 */}
      <style>{'.k-spin-tok{position:relative}.k-spin-tok::after{content:"";position:absolute;inset:-10px -5px}'}</style>
      <div style={{ transform: scroll ? `translateY(${-scroll}px)` : undefined }}>
        {parts.map((p, i) => !p.tok ? <Fragment key={`t${i}`}>{p.s}</Fragment> : (
          <span key={`k${p.tok.start}`} data-spin-start={p.tok.start} className="k-spin-tok"
            style={{
              pointerEvents: 'auto', touchAction: 'none', cursor: 'ns-resize', borderRadius: 5,
              background: spinning === p.tok.start ? 'rgba(49,130,246,.30)' : 'rgba(49,130,246,.13)',
              boxShadow: `0 0 0 2px ${spinning === p.tok.start ? 'rgba(49,130,246,.30)' : 'rgba(49,130,246,.13)'}`,
              transition: 'background .15s ease, box-shadow .15s ease',
            }}
            onPointerDown={(e) => {
              if (!e.isPrimary || e.button > 0 || !p.tok) return
              e.preventDefault()
              end()
              const tok = p.tok
              const el = e.currentTarget
              try { el.setPointerCapture(e.pointerId) } catch { /* 이미 놓음 */ }
              const pr: Press = { id: e.pointerId, x0: e.clientX, y0: e.clientY, armed: false, moved: false, steps: 0, baseText: textRef.current, base: tok, timer: 0 }
              pr.timer = window.setTimeout(() => {
                if (press.current !== pr || pr.moved) return
                pr.armed = true
                setSpinning(tok.start)
                triggerHaptic('medium')
              }, HOLD)
              press.current = pr
            }}
            onPointerMove={(e) => {
              const pr = press.current
              if (!pr || pr.id !== e.pointerId) return
              if (!pr.armed) {
                if (Math.abs(e.clientX - pr.x0) > SLOP || Math.abs(e.clientY - pr.y0) > SLOP) { pr.moved = true; window.clearTimeout(pr.timer) }
                return
              }
              const steps = Math.round((pr.y0 - e.clientY) / STEP)
              if (steps === pr.steps) return
              const next = spinApply(pr.baseText, pr.base, steps).text
              const changed = next !== spinApply(pr.baseText, pr.base, pr.steps).text
              pr.steps = steps
              if (!changed) return
              setText(next)
              triggerHaptic('selection')
            }}
            onPointerUp={(e) => {
              const pr = press.current
              if (!pr || pr.id !== e.pointerId) return
              end()
              if (pr.armed) { triggerHaptic('light'); return }
              if (pr.moved) return
              // 짧게 누름 = 그 칸 뒤에 커서(입력칸이 원래 받았을 누름)
              const ta = taRef.current
              if (!ta) return
              const pos = spinApply(pr.baseText, pr.base, 0).token.end
              ta.focus()
              try { ta.setSelectionRange(pos, pos) } catch { /* 옛 웹뷰 */ }
            }}
            onPointerCancel={() => { end() }}>
            {p.s}
          </span>
        ))}
        {'​'}
      </div>
      {spinning !== null && <SpinDrum layer={layer} start={spinning} text={text} tokens={tokens} />}
    </div>
  )
}

/** 꾹 누른 칸 위에 뜨는 북 — 위(끌어올리면 될 값) · 지금 · 아래 */
function SpinDrum({ layer, start, text, tokens }: { layer: RefObject<HTMLDivElement | null>; start: number; text: string; tokens: SpinToken[] }) {
  const ref = useRef<HTMLDivElement>(null)
  const tok = tokens.find((t) => t.start === start)
  useLayoutEffect(() => {
    const el = ref.current
    const span = layer.current?.querySelector<HTMLElement>(`[data-spin-start="${start}"]`)
    if (!el || !span) return
    const r = span.getBoundingClientRect()
    el.style.left = `${Math.round(r.left + r.width / 2)}px`
    el.style.top = `${Math.round(r.top - 10)}px`
  })
  if (!tok || typeof document === 'undefined') return null
  const { up, down } = spinNeighbors(text, tok)
  const side: CSSProperties = { fontSize: 13, color: 'var(--k-t3)', height: 18, lineHeight: '18px' }
  return createPortal(
    <div ref={ref} role="status" aria-live="polite"
      style={{ position: 'fixed', left: -999, top: -999, transform: 'translate(-50%, -100%)', zIndex: 600, pointerEvents: 'none',
        minWidth: 52, padding: '6px 14px', borderRadius: 16, background: 'var(--k-card, #FFFFFF)', boxShadow: '0 10px 30px rgba(0,0,0,.18), 0 0 0 .5px rgba(0,0,0,.08)',
        display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 2, animation: 'kSpinPop .18s cubic-bezier(.2,.9,.3,1.3) both' }}>
      <style>{'@keyframes kSpinPop{from{opacity:0;transform:translate(-50%,-90%) scale(.85)}to{opacity:1;transform:translate(-50%,-100%) scale(1)}}'}</style>
      <span style={side}>{up ?? ' '}</span>
      <span style={{ fontSize: 20, fontWeight: 700, color: 'var(--k-blue, #3182F6)', height: 26, lineHeight: '26px' }}>{tok.text}</span>
      <span style={side}>{down ?? ' '}</span>
    </div>,
    document.body,
  )
}
