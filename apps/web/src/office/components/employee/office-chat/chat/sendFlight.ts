'use client'

/**
 * iMessage 식 보내기 비행(261128 사장 영상 'ScreenRecording 16-02-47' 프레임 실측 — 골든타워 톡방).
 *  0ms      입력칸 글이 그대로 말풍선 색 알약이 된다(입력칸 자리·크기)
 *  0→170ms  왼쪽부터 줄어들며(오른쪽 끝 고정) 입력칸 바로 위로 뜬다 — 최종 크기의 0.78배, 글도 같이 작아짐
 *  170→500ms 제자리(실제 말풍선)로 올라가며 1배까지 커진다(감속, 튐 없음)
 *  400→500ms 꼬리가 나타난다 → 500ms 진짜 말풍선과 바꿔치기
 * 서버 응답 전이라 진짜 말풍선이 아직 없을 수 있다 → 추정 자리(지금 마지막 말풍선 바닥)로 가다가,
 * MessageRow 가 붙는 순간(consumeSendFlight) 그 말풍선을 숨기고 매 프레임 그 자리를 따라간다(목록 스크롤 중에도).
 * 3초 안에 안 붙으면(보내기 실패) 조용히 사라진다.
 */

type Rect = { left: number; top: number; width: number; height: number }
type Flight = { text: string; born: number; land: (line: HTMLElement, bubble: HTMLElement | null) => void }

const P1 = 170
const TOTAL = 500
const TAIL_AT = 400
const SHRINK = 0.78
const pending: Flight[] = []

/** 꼬리 모양(영상 확대 프레임 윤곽을 pt 로 잰 값) — 말풍선 오른쪽 아래 모서리를 채우고 아래로 6px 걸린다 */
export const BUBBLE_TAIL_PATH = 'M2 8C4.5 9.5 7.5 12.6 12.8 13.6C12.1 11.8 11 9.8 10.6 8C10.8 6.8 11.3 6 11.9 5.5C13.4 4.4 14.8 3.2 16 2L2 2Z'
export const BUBBLE_TAIL_W = 20
export const BUBBLE_TAIL_H = 14
/** 꼬리 달린 말풍선 모서리 — 꼬리가 이 반지름에 맞춰 떠 있다(18 이면 여러 줄 말풍선에서 이음매가 턱짐) */
export const BUBBLE_RADIUS = 17

export function consumeSendFlight(text: string | null | undefined): Flight | null {
  const key = (text || '').trim()
  if (!key) return null
  const now = Date.now()
  for (let i = pending.length - 1; i >= 0; i--) if (now - pending[i].born > 5000) pending.splice(i, 1)
  const at = pending.findIndex((f) => f.text === key)
  return at < 0 ? null : pending.splice(at, 1)[0]
}

const easeInOut = (t: number) => (t < 0.5 ? 2 * t * t : 1 - (-2 * t + 2) ** 2 / 2)
const easeOut = (t: number) => 1 - (1 - t) ** 3
const lerp = (a: number, b: number, t: number) => a + (b - a) * t
const lerpRect = (a: Rect, b: Rect, t: number): Rect => ({ left: lerp(a.left, b.left, t), top: lerp(a.top, b.top, t), width: lerp(a.width, b.width, t), height: lerp(a.height, b.height, t) })
const rectOf = (r: DOMRect): Rect => ({ left: r.left, top: r.top, width: r.width, height: r.height })

export function launchSendFlight({ text: raw, input, list }: { text: string; input: HTMLElement | null; list: HTMLElement | null }) {
  if (typeof window === 'undefined' || !list) return
  const text = raw.trim()
  if (!text) return
  try { if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return } catch { /* 그냥 재생 */ }

  // 크기·색 재기 — 목록 안에서(채팅 맞춤 설정의 글꼴·크기·말풍선 색 변수가 먹는 자리)
  const probe = document.createElement('div')
  probe.style.cssText = 'position:absolute;left:0;top:0;visibility:hidden;pointer-events:none;display:inline-block;box-sizing:border-box;'
    + 'max-width:min(var(--k-bubble-max, 286px), calc(100vw - 132px));padding:7px 11px;font-size:calc(15px * var(--k-msg-scale, 1));line-height:calc(20px * var(--k-msg-scale, 1));'
    + 'font-family:var(--k-msg-font);white-space:pre-wrap;word-break:break-word;overflow-wrap:anywhere;background:var(--k-mine);color:var(--k-on-mine)'
  probe.textContent = text
  list.appendChild(probe)
  const size = { w: probe.offsetWidth, h: probe.offsetHeight }
  const cs = getComputedStyle(probe)
  const bg = cs.backgroundColor
  const fg = cs.color
  const font = `${cs.fontSize}/${cs.lineHeight} ${cs.fontFamily}`
  probe.remove()
  if (!size.w || !size.h) return

  const listRect = list.getBoundingClientRect()
  const vw = window.innerWidth, vh = window.innerHeight
  // 출발 = 입력칸. 앱 유리 입력창(웹 칸 숨김)이면 화면 아래 알약 자리
  const ir = input?.getBoundingClientRect()
  const from: Rect = ir && ir.width > 40 && ir.height > 10 && ir.top < vh
    ? { left: ir.left, top: ir.top, width: ir.width, height: Math.max(ir.height, 36) }
    : { left: 60, top: vh - 92, width: Math.max(120, vw - 120), height: 40 }
  const inputFont = input ? parseFloat(getComputedStyle(input).fontSize) || 16 : 16
  const right = Math.min(listRect.right, vw) - 12
  // 추정 도착 = 지금 마지막 말풍선 바닥(새 글이 붙으면 목록이 그만큼 올라가 그 자리에 앉는다)
  const bubbles = list.querySelectorAll<HTMLElement>('[data-k-bubble]')
  const lastBottom = bubbles.length ? bubbles[bubbles.length - 1].getBoundingClientRect().bottom : from.top - 16
  const guessBottom = Math.min(Math.max(lastBottom, listRect.top + size.h + 8), from.top - 12)
  const guess: Rect = { left: right - size.w, top: guessBottom - size.h, width: size.w, height: size.h }
  const lift: Rect = { width: size.w * SHRINK, height: size.h * SHRINK, left: right - size.w * SHRINK, top: from.top - 6 - size.h * SHRINK }

  const ghost = document.createElement('div')
  ghost.setAttribute('data-send-flight', '')
  ghost.setAttribute('aria-hidden', 'true')
  ghost.style.cssText = 'position:fixed;left:0;top:0;z-index:60;pointer-events:none;contain:layout style;will-change:left,top,width,height'
  const body = document.createElement('div')
  body.style.cssText = `position:absolute;inset:0;overflow:hidden;background:${bg};border-radius:${BUBBLE_RADIUS}px`
  const words = document.createElement('div')
  words.style.cssText = `position:absolute;left:0;top:0;box-sizing:border-box;width:${size.w}px;padding:7px 11px;font:${font};color:${fg};white-space:pre-wrap;word-break:break-word;overflow-wrap:anywhere;transform-origin:0 0`
  words.textContent = text
  body.appendChild(words)
  const svgNs = 'http://www.w3.org/2000/svg'
  const tail = document.createElementNS(svgNs, 'svg')
  tail.setAttribute('width', String(BUBBLE_TAIL_W)); tail.setAttribute('height', String(BUBBLE_TAIL_H)); tail.setAttribute('viewBox', `0 0 ${BUBBLE_TAIL_W} ${BUBBLE_TAIL_H}`)
  tail.style.cssText = `position:absolute;right:0;bottom:${-(BUBBLE_TAIL_H - 8)}px;opacity:0;transform-origin:70% 60%;overflow:visible`
  const path = document.createElementNS(svgNs, 'path')
  path.setAttribute('d', BUBBLE_TAIL_PATH); path.setAttribute('fill', bg)
  tail.appendChild(path)
  ghost.appendChild(body); ghost.appendChild(tail)
  document.body.appendChild(ghost)

  let line: HTMLElement | null = null
  let bubble: HTMLElement | null = null
  let landedAt = 0
  let done = false
  const start = performance.now()
  const paint = (r: Rect, textScale: number, tx: number, ty: number, tailP: number) => {
    ghost.style.left = `${r.left}px`; ghost.style.top = `${r.top}px`; ghost.style.width = `${r.width}px`; ghost.style.height = `${r.height}px`
    body.style.borderRadius = `${Math.min(BUBBLE_RADIUS, r.height / 2)}px`
    words.style.transform = `translate(${tx}px, ${ty}px) scale(${textScale})`
    tail.style.opacity = String(tailP)
    tail.style.transform = `scale(${0.6 + 0.4 * tailP})`
  }
  const finish = (ok: boolean) => {
    if (done) return
    done = true
    const i = pending.indexOf(flight)
    if (i >= 0) pending.splice(i, 1)
    if (line) line.style.visibility = ''
    if (ok) { ghost.remove(); return }
    ghost.style.transition = 'opacity .16s ease'
    ghost.style.opacity = '0'
    window.setTimeout(() => ghost.remove(), 180)
  }
  // 입력 글꼴(16) → 말풍선 글꼴, 입력칸 안쪽 여백 자리에서 시작
  const s0 = inputFont / (parseFloat(cs.fontSize) || 15)
  const tx0 = 4, ty0 = (from.height - size.h * s0) / 2
  const frame = (now: number) => {
    if (done) return
    const t = now - start
    if (t < P1) {
      const u = easeInOut(t / P1)
      paint(lerpRect(from, lift, u), lerp(s0, SHRINK, u), lerp(tx0, 0, u), lerp(ty0, 0, u), 0)
    } else {
      const u = Math.min(1, (t - P1) / (TOTAL - P1))
      const e = easeOut(u)
      const onGuess = lerpRect(lift, guess, e)
      // 진짜 말풍선이 붙으면 그 자리(스크롤 중에도 매 프레임)로 갈아탄다 — 늦게 붙었으면 150ms 에 걸쳐 부드럽게
      const real = bubble?.isConnected ? lerpRect(lift, rectOf(bubble.getBoundingClientRect()), e) : null
      const blend = !real ? 0 : landedAt <= start + P1 ? 1 : easeOut(Math.min(1, (now - landedAt) / 150))
      paint(real ? lerpRect(onGuess, real, blend) : onGuess, lerp(SHRINK, 1, e), 0, 0, Math.min(1, Math.max(0, (t - TAIL_AT) / (TOTAL - TAIL_AT))))
      if (u >= 1 && real && blend >= 1) { finish(true); return }
      if (t > 3000 && !real) { finish(false); return }
    }
    requestAnimationFrame(frame)
  }
  const flight: Flight = {
    text, born: Date.now(),
    land: (l, b) => {
      if (done) return
      line = l; bubble = b; landedAt = performance.now()
      l.style.visibility = 'hidden'
      // 꼬리 판단은 진짜 말풍선 기준 — 진짜에 꼬리가 없으면(같은 사람 글이 바로 뒤에 붙음) 비행 꼬리도 없음
      if (b && !b.parentElement?.querySelector('[data-k-tail]')) tail.style.display = 'none'
    },
  }
  pending.push(flight)
  paint(from, s0, tx0, ty0, 0)
  requestAnimationFrame(frame)
}
