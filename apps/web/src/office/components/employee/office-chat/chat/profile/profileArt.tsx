'use client'

/**
 * 채팅 내 프로필 그림들 — 일러스트 배경 20장 · 디데이 12가지 · 배경효과(반짝반짝·눈·하트·비눗방울).
 * 카톡 화면녹화(261204)의 자리·크기·색감만 따르고 그림은 전부 우리가 새로 그린 것(카톡 일러스트·캐릭터를 베끼지 않는다).
 * 배경효과는 캔버스 한 장(입자 수십 개를 한 장에 그림 — 화면 전체 겹을 여러 장 만들지 않는다) · 줄이기 모션 설정이면 멈춘 그림 한 장.
 */
import { useEffect, useId, useRef, type CSSProperties, type ReactNode } from 'react'
import type { IllustId, ProfileBg, ProfileEffect } from '@/office/lib/chat/chat-profile'

/** 카톡 기본 프로필 배경(사진·색 없음) */
export const PROFILE_BASE_BG = '#788490'

/** 같은 씨앗 = 같은 무작위(그림이 열 때마다 바뀌지 않게) */
export function seeded(seed: number) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6D2B79F5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

// ── 일러스트 배경 ───────────────────────────────────────────────────────────
const W = 440
const H = 956
type Stops = ReadonlyArray<readonly [number, string]>
const lin = (id: string, stops: Stops, x2 = 0, y2 = 1) => (
  <linearGradient id={id} x1="0" y1="0" x2={x2} y2={y2}>{stops.map(([o, c], i) => <stop key={i} offset={o} stopColor={c} />)}</linearGradient>
)
const sky = (u: string, stops: Stops) => <>{<defs>{lin(`${u}s`, stops)}</defs>}<rect width={W} height={H} fill={`url(#${u}s)`} /></>
const cloud = (x: number, y: number, k: number, fill = '#fff', op = 0.95) => (
  <g transform={`translate(${x} ${y}) scale(${k})`} fill={fill} opacity={op}>
    <ellipse cx="0" cy="0" rx="46" ry="24" /><circle cx="-18" cy="-14" r="22" /><circle cx="14" cy="-22" r="28" /><circle cx="40" cy="-6" r="20" />
  </g>
)
const flower = (x: number, y: number, r: number, petal: string, core: string, rot = 0) => (
  <g transform={`translate(${x} ${y}) rotate(${rot})`}>
    {[0, 72, 144, 216, 288].map((a) => <ellipse key={a} cx="0" cy={-r * 0.62} rx={r * 0.42} ry={r * 0.6} fill={petal} transform={`rotate(${a})`} />)}
    <circle r={r * 0.3} fill={core} />
  </g>
)
const dots = (seed: number, n: number, fill: string, y0 = 0, y1 = H, rMin = 0.8, rMax = 2.2, op = 0.9) => {
  const r = seeded(seed)
  return Array.from({ length: n }, (_, i) => <circle key={i} cx={r() * W} cy={y0 + r() * (y1 - y0)} r={rMin + r() * (rMax - rMin)} fill={fill} opacity={op * (0.45 + r() * 0.55)} />)
}

const ART: Record<IllustId, (u: string) => ReactNode> = {
  plane: (u) => <>
    {sky(u, [[0, '#2E68B4'], [1, '#86BCEB']])}
    {cloud(70, 760, 1.4, '#fff', 0.35)}{cloud(360, 840, 1.8, '#fff', 0.3)}
    <path d="M222 900 C 220 720 226 560 222 420" stroke="#fff" strokeWidth="2" strokeDasharray="2 9" strokeLinecap="round" fill="none" opacity=".75" />
    <g transform="translate(222 392)" fill="#fff">
      <path d="M0 -26 C 3 -26 4 -20 4 -14 L4 -4 L26 8 L26 13 L4 6 L4 18 L11 24 L11 27 L0 24 L-11 27 L-11 24 L-4 18 L-4 6 L-26 13 L-26 8 L-4 -4 L-4 -14 C -4 -20 -3 -26 0 -26 Z" />
    </g>
  </>,
  moon: (u) => <>
    {sky(u, [[0, '#4E4A78'], [0.55, '#A98AB0'], [1, '#E2B7BF']])}
    <defs><mask id={`${u}m`}><circle cx="236" cy="318" r="34" fill="#fff" /><circle cx="252" cy="306" r="30" fill="#000" /></mask></defs>
    <circle cx="236" cy="318" r="34" fill="#FFF1D2" mask={`url(#${u}m)`} />
    {dots(11, 26, '#fff', 40, 560, 0.7, 1.8)}
  </>,
  cloud: (u) => <>
    {sky(u, [[0, '#5E97D3'], [1, '#CFE4F6']])}
    {cloud(330, 620, 2.6)}{cloud(120, 700, 2.2)}{cloud(400, 760, 2.4)}{cloud(60, 840, 2.8)}{cloud(260, 880, 3)}
    {cloud(110, 260, 1, '#fff', 0.55)}
  </>,
  aurora: (u) => <>
    {sky(u, [[0, '#0B1A29'], [1, '#183745']])}
    <defs>
      <filter id={`${u}b`} x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="16" /></filter>
      {lin(`${u}g`, [[0, 'rgba(110,240,190,0)'], [0.5, 'rgba(110,240,190,.75)'], [1, 'rgba(90,200,220,0)']], 1, 0)}
    </defs>
    {dots(21, 40, '#fff', 0, 700, 0.5, 1.4, 0.8)}
    <g filter={`url(#${u}b)`}>
      <path d="M-40 380 C 80 300 180 420 280 330 S 460 300 500 260 L500 330 C 400 380 320 420 240 430 S 60 470 -40 460 Z" fill={`url(#${u}g)`} />
      <path d="M-40 520 C 120 450 220 540 340 470 S 480 430 500 420 L500 470 C 380 520 260 560 140 560 S -20 580 -40 580 Z" fill={`url(#${u}g)`} opacity=".55" />
    </g>
    <path d="M0 860 L70 800 L130 840 L210 770 L290 830 L360 790 L440 840 L440 956 L0 956 Z" fill="#081219" />
  </>,
  sea: (u) => <>
    <defs>{lin(`${u}a`, [[0, '#9CCFF0'], [1, '#E6F4FB']])}{lin(`${u}b`, [[0, '#3C97CC'], [1, '#0F4F85']])}</defs>
    <rect width={W} height="470" fill={`url(#${u}a)`} />
    <rect y="470" width={W} height="486" fill={`url(#${u}b)`} />
    {[520, 580, 650, 730, 820, 910].map((y, i) => <path key={y} d={`M0 ${y} q 55 -10 110 0 t 110 0 t 110 0 t 110 0`} stroke="#fff" strokeWidth={1.2 + i * 0.3} fill="none" opacity={0.18 + i * 0.04} />)}
    {cloud(320, 380, 1.3, '#fff', 0.85)}
  </>,
  mint: (u) => <>
    {sky(u, [[0, '#B9E6D6'], [1, '#EEF9F4']])}
    <circle cx="80" cy="220" r="120" fill="#9ADCC4" opacity=".35" /><circle cx="380" cy="520" r="150" fill="#A9E3D0" opacity=".35" /><circle cx="140" cy="820" r="170" fill="#8FD6BC" opacity=".28" />
  </>,
  lagoon: (u) => <>
    {sky(u, [[0, '#0E9FB0'], [1, '#69D0CF']])}
    {[[110, 280, 70], [300, 430, 54], [180, 640, 90], [350, 800, 60]].map(([x, y, r]) => (
      <g key={x} fill="none" stroke="#fff" opacity=".22"><ellipse cx={x} cy={y} rx={r} ry={r * 0.32} strokeWidth="1.6" /><ellipse cx={x} cy={y} rx={r * 0.6} ry={r * 0.2} strokeWidth="1.2" /></g>
    ))}
    <path d="M206 462 q 8 -16 20 -4" stroke="#1D3B44" strokeWidth="3" fill="none" strokeLinecap="round" opacity=".7" />
  </>,
  snowfield: (u) => <>
    {sky(u, [[0, '#BFD5E8'], [1, '#F3F7FB']])}
    <path d="M0 640 C 110 590 220 650 440 600 L440 956 L0 956 Z" fill="#fff" opacity=".85" />
    <path d="M0 760 C 140 720 280 790 440 740 L440 956 L0 956 Z" fill="#E7EFF7" />
    {dots(31, 60, '#fff', 0, 956, 1, 2.6, 1)}
  </>,
  grass: (u) => <>
    {sky(u, [[0, '#BDE2F2'], [1, '#EAF6EE']])}
    <path d="M0 560 C 120 500 260 560 440 510 L440 956 L0 956 Z" fill="#9BCF7E" />
    <path d="M0 670 C 160 610 300 690 440 640 L440 956 L0 956 Z" fill="#7BBD62" />
    <path d="M0 800 C 120 760 300 820 440 780 L440 956 L0 956 Z" fill="#5CA24E" />
  </>,
  leaf: (u) => <>
    {sky(u, [[0, '#2D6B45'], [1, '#3F8455']])}
    {[[90, 180, -30, 1.3], [360, 360, 40, 1.6], [120, 620, 20, 1.8], [380, 830, -25, 1.4]].map(([x, y, a, k]) => (
      <g key={`${x}${y}`} transform={`translate(${x} ${y}) rotate(${a}) scale(${k})`}>
        <path d="M0 -90 C 60 -50 60 50 0 90 C -60 50 -60 -50 0 -90 Z" fill="#5FAE6E" opacity=".75" />
        <path d="M0 -84 L0 84" stroke="#2C6A40" strokeWidth="2" opacity=".6" />
      </g>
    ))}
  </>,
  blossom: (u) => {
    const r = seeded(41)
    return <>
      {sky(u, [[0, '#5E8FC8'], [1, '#9EC0E6']])}
      <path d="M-10 250 C 80 280 160 260 230 330 M120 268 C 140 230 170 210 200 200 M60 262 C 70 300 60 340 40 380" stroke="#5B4038" strokeWidth="5" fill="none" strokeLinecap="round" />
      {Array.from({ length: 22 }, () => flower(20 + r() * 220, 190 + r() * 200, 9 + r() * 6, '#F7C6D4', '#E58AA7', r() * 70)).map((f, i) => <g key={i}>{f}</g>)}
      {Array.from({ length: 14 }, (_, i) => { const x = r() * W; const y = 400 + r() * 520; return <ellipse key={`p${i}`} cx={x} cy={y} rx="4" ry="2.6" fill="#F9D3DE" transform={`rotate(${r() * 180} ${x} ${y})`} opacity=".9" /> })}
    </>
  },
  pinkhill: (u) => <>
    {sky(u, [[0, '#FBE3EC'], [1, '#F5C4D4']])}
    <path d="M0 620 C 100 560 200 600 300 560 S 420 560 440 550 L440 956 L0 956 Z" fill="#F0A9C0" />
    <path d="M0 740 C 120 690 260 760 440 700 L440 956 L0 956 Z" fill="#E58FAC" />
    <circle cx="300" cy="300" r="40" fill="#fff" opacity=".55" />
  </>,
  yellowflower: (u) => {
    const r = seeded(51)
    return <>
      {sky(u, [[0, '#FFF6D6'], [1, '#FBE7A1']])}
      <path d="M0 600 C 140 560 300 620 440 580 L440 956 L0 956 Z" fill="#F4CF55" />
      {Array.from({ length: 30 }, (_, i) => <g key={i}>{flower(r() * W, 620 + r() * 330, 7 + r() * 9, i % 3 ? '#FFF3C2' : '#FFE07A', '#F39C34', r() * 70)}</g>)}
    </>
  },
  flowers: (u) => {
    const r = seeded(61)
    const c = ['#F6A6B6', '#FFD27A', '#A9D6F2', '#C9B8F0', '#F7B98F']
    return <>
      {sky(u, [[0, '#FFF9F1'], [1, '#FDEFE4']])}
      {Array.from({ length: 26 }, (_, i) => <g key={i}>{flower(20 + r() * 400, 30 + r() * 900, 10 + r() * 10, c[i % c.length], '#FFF6E0', r() * 70)}</g>)}
    </>
  },
  sunset: (u) => <>
    {sky(u, [[0, '#2E2B5E'], [0.45, '#B4587E'], [0.7, '#F29A5C'], [1, '#FFD08A']])}
    <circle cx="220" cy="690" r="70" fill="#FFE3A6" opacity=".95" />
    <rect y="700" width={W} height="256" fill="#2D2447" opacity=".9" />
    {[730, 770, 820, 880].map((y, i) => <rect key={y} x={170 + i * 8} y={y} width={100 - i * 16} height="3" rx="1.5" fill="#FFD08A" opacity={0.6 - i * 0.1} />)}
  </>,
  night: (u) => <>
    {sky(u, [[0, '#0C1230'], [1, '#2A3366']])}
    {dots(71, 90, '#fff', 0, 956, 0.5, 1.6, 0.9)}
    <defs><radialGradient id={`${u}r`}><stop offset="0" stopColor="#FFF6D8" stopOpacity=".55" /><stop offset="1" stopColor="#FFF6D8" stopOpacity="0" /></radialGradient></defs>
    <circle cx="320" cy="240" r="90" fill={`url(#${u}r)`} /><circle cx="320" cy="240" r="34" fill="#F7F1DA" />
  </>,
  peach: (u) => <>
    {sky(u, [[0, '#FFD5B8'], [1, '#FFB0BE']])}
    <circle cx="340" cy="200" r="140" fill="#fff" opacity=".18" /><circle cx="90" cy="700" r="180" fill="#fff" opacity=".16" />
  </>,
  lavender: (u) => <>
    {sky(u, [[0, '#BBA9E6'], [1, '#EFE7FB']])}
    {cloud(120, 380, 1.6, '#fff', 0.5)}{cloud(350, 560, 2, '#fff', 0.45)}{cloud(150, 800, 2.4, '#fff', 0.5)}
  </>,
  forest: (u) => {
    const tree = (x: number, base: number, h: number, fill: string) => <path key={`${x}${base}`} d={`M${x} ${base - h} L${x + h * 0.32} ${base} L${x - h * 0.32} ${base} Z`} fill={fill} />
    return <>
      {sky(u, [[0, '#A7CDC3'], [1, '#E2EFE8']])}
      {[30, 110, 190, 270, 350, 430].map((x) => tree(x, 760, 190, '#4F8A73'))}
      {[-10, 70, 150, 230, 310, 390].map((x) => tree(x, 860, 230, '#3D7462'))}
      <rect y="850" width={W} height="106" fill="#2F5E4E" />
      {[20, 120, 220, 320, 420].map((x) => tree(x, 956, 260, '#2F5E4E'))}
    </>
  },
  rain: (u) => {
    const r = seeded(81)
    return <>
      {sky(u, [[0, '#5B6979'], [1, '#97A5B3']])}
      {cloud(120, 120, 2.6, '#4A5664', 0.9)}{cloud(340, 160, 2.2, '#525F6E', 0.9)}
      {Array.from({ length: 70 }, (_, i) => { const x = r() * W; const y = 160 + r() * 800; return <line key={i} x1={x} y1={y} x2={x - 6} y2={y + 22} stroke="#fff" strokeWidth="1.3" strokeLinecap="round" opacity={0.25 + r() * 0.3} /> })}
    </>
  },
}

export function IllustBg({ id, style }: { id: IllustId; style?: CSSProperties }) {
  const u = `pi${useId().replace(/[^a-zA-Z0-9]/g, '')}`
  return (
    <svg aria-hidden viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="xMidYMid slice" style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', display: 'block', ...style }}>
      {ART[id](u)}
    </svg>
  )
}

/** 배경 판(기본 · 색 · 일러스트 · 사진) — 부모를 꽉 채운다 */
export function ProfileBgLayer({ bg }: { bg: ProfileBg }) {
  const base: CSSProperties = { position: 'absolute', inset: 0 }
  if (bg.kind === 'color') return <div aria-hidden style={{ ...base, background: bg.color, transition: 'background-color .25s ease' }} />
  if (bg.kind === 'illust') return <div aria-hidden style={{ ...base, background: PROFILE_BASE_BG }}><IllustBg id={bg.id} /></div>
  if (bg.kind === 'photo') return (
    <div aria-hidden style={{ ...base, background: '#1C1F23' }}>
      {/* eslint-disable-next-line @next/next/no-img-element -- 우리 버킷 공개 주소(next/image 거치지 않음) */}
      <img src={bg.url} alt="" draggable={false} style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: '55%', background: 'linear-gradient(180deg, rgba(0,0,0,0) 0%, rgba(0,0,0,.32) 100%)' }} />
    </div>
  )
  return <div aria-hidden style={{ ...base, background: PROFILE_BASE_BG }} />
}

// ── 배경효과(캔버스 한 장) ─────────────────────────────────────────────────────
const COUNT: Record<Exclude<ProfileEffect, 'none'>, number> = { sparkle: 26, snow: 44, heart: 14, bubble: 16 }

function star4(ctx: CanvasRenderingContext2D, x: number, y: number, r: number, rot: number) {
  const w = r * 0.07
  ctx.save()
  ctx.translate(x, y)
  ctx.rotate(rot)
  ctx.beginPath()
  ctx.moveTo(0, -r)
  ctx.quadraticCurveTo(w, -w, r, 0)
  ctx.quadraticCurveTo(w, w, 0, r)
  ctx.quadraticCurveTo(-w, w, -r, 0)
  ctx.quadraticCurveTo(-w, -w, 0, -r)
  ctx.fill()
  ctx.restore()
}
function heart(ctx: CanvasRenderingContext2D, x: number, y: number, s: number) {
  ctx.save()
  ctx.translate(x, y)
  ctx.scale(s / 16, s / 16)
  ctx.beginPath()
  ctx.moveTo(0, 5)
  ctx.bezierCurveTo(-1, 4, -8, -1, -8, -5)
  ctx.bezierCurveTo(-8, -9, -3, -10, 0, -6)
  ctx.bezierCurveTo(3, -10, 8, -9, 8, -5)
  ctx.bezierCurveTo(8, -1, 1, 4, 0, 5)
  ctx.fill()
  ctx.restore()
}

/** 배경효과 — 부모를 꽉 채우는 캔버스(누름은 통과) */
export function EffectCanvas({ effect, style }: { effect: ProfileEffect; style?: CSSProperties }) {
  const ref = useRef<HTMLCanvasElement | null>(null)
  useEffect(() => {
    const cv = ref.current
    if (!cv || effect === 'none') return
    const ctx = cv.getContext('2d')
    if (!ctx) return
    let w = 0
    let h = 0
    let dpr = 1
    const fit = () => {
      const r = cv.getBoundingClientRect()
      dpr = Math.min(2, window.devicePixelRatio || 1)
      w = r.width
      h = r.height
      cv.width = Math.max(1, Math.round(w * dpr))
      cv.height = Math.max(1, Math.round(h * dpr))
    }
    fit()
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(fit) : null
    ro?.observe(cv)
    const rnd = seeded(effect.length * 97 + 13)
    const ps = Array.from({ length: COUNT[effect] }, () => ({ x: rnd(), y: rnd(), s: rnd(), p: rnd() * Math.PI * 2, v: 0.6 + rnd() * 0.8, k: rnd() }))
    const reduce = typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches
    const t0 = performance.now()
    let raf = 0
    const draw = (now: number) => {
      const t = reduce ? 4 : (now - t0) / 1000
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
      ctx.clearRect(0, 0, w, h)
      for (const q of ps) {
        if (effect === 'sparkle') {
          const a = 0.18 + 0.82 * (0.5 + 0.5 * Math.sin(t * 1.5 * q.v + q.p))
          const y = (((q.y * h - t * 5 * q.v) % h) + h) % h
          ctx.fillStyle = `rgba(255,255,255,${a.toFixed(3)})`
          if (q.k < 0.58) star4(ctx, q.x * w, y, 5 + q.s * 6 * (0.75 + 0.25 * a), (q.k < 0.3 ? 0 : Math.PI / 4) + t * 0.15 * (q.k - 0.3))
          else { ctx.beginPath(); ctx.arc(q.x * w, y, 1.3 + q.s * 1.4, 0, Math.PI * 2); ctx.fill() }
        } else if (effect === 'snow') {
          const y = (((q.y + t * (0.025 + 0.035 * q.v)) % 1.06) - 0.03) * h
          const x = q.x * w + Math.sin(t * 0.7 * q.v + q.p) * 12
          ctx.fillStyle = `rgba(255,255,255,${(0.5 + 0.45 * q.s).toFixed(3)})`
          ctx.beginPath(); ctx.arc(x, y, 1.4 + q.s * 2.6, 0, Math.PI * 2); ctx.fill()
        } else {
          const f = (q.y + t * (0.022 + 0.026 * q.v)) % 1.1
          const y = (1.05 - f) * h
          const x = q.x * w + Math.sin(t * 0.8 * q.v + q.p) * 14
          const a = Math.max(0, Math.min(1, (1.05 - f) * 2.4)) * Math.min(1, f * 6)
          if (effect === 'heart') {
            ctx.fillStyle = q.k < 0.4 ? `rgba(255,143,177,${(0.9 * a).toFixed(3)})` : q.k < 0.7 ? `rgba(255,255,255,${(0.85 * a).toFixed(3)})` : `rgba(255,186,204,${(0.9 * a).toFixed(3)})`
            heart(ctx, x, y, 10 + q.s * 10)
          } else {
            const r = 6 + q.s * 15
            ctx.strokeStyle = `rgba(255,255,255,${(0.65 * a).toFixed(3)})`
            ctx.lineWidth = 1.2
            ctx.fillStyle = `rgba(255,255,255,${(0.08 * a).toFixed(3)})`
            ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill(); ctx.stroke()
            ctx.fillStyle = `rgba(255,255,255,${(0.7 * a).toFixed(3)})`
            ctx.beginPath(); ctx.ellipse(x - r * 0.38, y - r * 0.4, r * 0.22, r * 0.12, -0.7, 0, Math.PI * 2); ctx.fill()
          }
        }
      }
      if (!reduce) raf = requestAnimationFrame(draw)
    }
    raf = requestAnimationFrame(draw)
    return () => { cancelAnimationFrame(raf); ro?.disconnect() }
  }, [effect])
  if (effect === 'none') return null
  return <canvas ref={ref} aria-hidden style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', pointerEvents: 'none', display: 'block', ...style }} />
}

/** 배경효과 고르기 칸 그림(멈춘 작은 견본) */
export function EffectSwatch({ effect, size = 28 }: { effect: ProfileEffect; size?: number }) {
  const c = '#fff'
  if (effect === 'none') return <svg aria-hidden width={size} height={size} viewBox="0 0 28 28"><circle cx="14" cy="14" r="10" fill="none" stroke={c} strokeWidth="1.8" /><path d="M7 21 L21 7" stroke={c} strokeWidth="1.8" /></svg>
  if (effect === 'sparkle') return <svg aria-hidden width={size} height={size} viewBox="0 0 28 28" fill={c}><path d="M11 3 Q12 10 19 11 Q12 12 11 19 Q10 12 3 11 Q10 10 11 3Z" /><path d="M21 15 Q21.5 19 25 19.5 Q21.5 20 21 24 Q20.5 20 17 19.5 Q20.5 19 21 15Z" opacity=".8" /></svg>
  if (effect === 'snow') return <svg aria-hidden width={size} height={size} viewBox="0 0 28 28" fill={c}><circle cx="8" cy="7" r="2.4" /><circle cx="19" cy="10" r="1.8" /><circle cx="12" cy="17" r="2.8" opacity=".85" /><circle cx="22" cy="21" r="2.2" /><circle cx="6" cy="23" r="1.6" opacity=".8" /></svg>
  if (effect === 'heart') return <svg aria-hidden width={size} height={size} viewBox="0 0 28 28"><path d="M14 23 C 12 21 4 16 4 10.5 C 4 6.5 9 5 14 10 C 19 5 24 6.5 24 10.5 C 24 16 16 21 14 23 Z" fill="#FF9DB9" /></svg>
  return <svg aria-hidden width={size} height={size} viewBox="0 0 28 28"><circle cx="11" cy="15" r="7.5" fill="rgba(255,255,255,.1)" stroke={c} strokeWidth="1.4" /><circle cx="20.5" cy="8" r="4" fill="rgba(255,255,255,.1)" stroke={c} strokeWidth="1.3" /><ellipse cx="8.6" cy="12" rx="1.8" ry="1" fill={c} transform="rotate(-40 8.6 12)" /></svg>
}

// ── 디데이 12가지 ───────────────────────────────────────────────────────────
const SERIF = "'Noto Serif KR', 'Nanum Myeongjo', 'AppleMyungjo', 'Batang', serif"

function HeartLine({ color, size = '1em', fill = 'none' }: { color: string; size?: string; fill?: string }) {
  return (
    <svg aria-hidden viewBox="0 0 24 22" style={{ width: size, height: `calc(${size} * .92)`, display: 'block', flexShrink: 0 }}>
      <path d="M12 20 C 10 18.4 2.5 13.4 2.5 7.6 C 2.5 4.2 6.8 1.8 12 6.6 C 17.2 1.8 21.5 4.2 21.5 7.6 C 21.5 13.4 14 18.4 12 20 Z" fill={fill} stroke={color} strokeWidth="2.3" strokeLinejoin="round" />
    </svg>
  )
}

/**
 * 디데이 한 개(견본 칸·화면 꾸미기 같은 그림) — scale 1 = 견본 칸 크기(글자 16px 기준), 화면 꾸미기는 1.6.
 * label = 'D-12' · 'D-DAY' · 'D+3' / date = 'YYYY.MM.DD'
 */
export function DdayArt({ style, label, date, scale = 1 }: { style: number; label: string; date: string; scale?: number }) {
  const wrap: CSSProperties = { fontSize: 16 * scale, lineHeight: 1, color: '#fff', whiteSpace: 'nowrap', display: 'inline-flex', flexDirection: 'column', alignItems: 'center', letterSpacing: 0, userSelect: 'none' }
  const rest = label.slice(1)
  switch (style) {
    case 1:
      return <span style={wrap}><b style={{ fontSize: '1.55em', fontWeight: 700 }}>{label}</b><span style={{ marginTop: '.28em', fontSize: '.7em', fontWeight: 500, color: 'rgba(255,255,255,.72)' }}>{date}</span></span>
    case 2:
      return <span style={{ ...wrap, flexDirection: 'row', gap: '.04em', color: '#F6A8B8' }}><HeartLine color="#F6A8B8" size="1.25em" /><b style={{ fontSize: '1.45em', fontWeight: 700, letterSpacing: '.04em' }}>{rest}</b></span>
    case 3:
      return <span style={{ ...wrap, padding: '.32em .1em', borderTop: '.08em solid rgba(255,255,255,.85)', borderBottom: '.08em solid rgba(255,255,255,.85)' }}><span style={{ fontSize: '1.6em', fontWeight: 300, letterSpacing: '.02em' }}>{label}</span></span>
    case 4:
      return (
        <span style={{ ...wrap, position: 'relative', paddingTop: '.7em' }}>
          <b style={{ position: 'absolute', top: 0, left: '50%', transform: 'translateX(-50%)', fontSize: '1.75em', fontWeight: 700, color: '#1C1C1E', letterSpacing: '-.01em' }}>D-DAY</b>
          <b style={{ position: 'relative', fontSize: '1.35em', fontWeight: 700 }}>{label}</b>
        </span>
      )
    case 5:
      return (
        <span style={wrap}>
          <svg aria-hidden viewBox="0 0 100 8" style={{ width: '5.4em', height: '.45em', display: 'block', marginBottom: '.18em' }}>
            <line x1="0" y1="4" x2="44" y2="4" stroke="#fff" strokeWidth="1" opacity=".85" /><circle cx="50" cy="4" r="2.4" fill="#fff" /><line x1="56" y1="4" x2="100" y2="4" stroke="#fff" strokeWidth="1" opacity=".85" />
          </svg>
          <span style={{ fontFamily: SERIF, fontSize: '1.65em', fontWeight: 400 }}>{label}</span>
        </span>
      )
    case 6:
      return <span style={{ ...wrap, padding: '.28em .5em', border: '.14em solid #fff' }}><b style={{ fontSize: '1.3em', fontWeight: 700, letterSpacing: '.04em' }}>{label}</b></span>
    case 7:
      return <span style={{ ...wrap, padding: '.32em .55em', background: '#141414' }}><span style={{ fontSize: '1.3em', fontWeight: 500, letterSpacing: '.03em' }}>{label}</span></span>
    case 8:
      return (
        <span style={{ ...wrap, color: '#EC6274' }}>
          <span style={{ display: 'flex', alignItems: 'flex-end', gap: '.1em', marginBottom: '.1em' }}><HeartLine color="#E8505F" size="1.55em" fill="rgba(240,120,135,.35)" /><HeartLine color="#E8803A" size="1.05em" fill="rgba(240,160,110,.3)" /></span>
          <span style={{ fontSize: '1.4em', fontWeight: 500, fontStyle: 'italic', letterSpacing: '.02em' }}>{label}</span>
        </span>
      )
    case 9:
      return <span style={wrap}><span style={{ fontSize: '1.6em', fontWeight: 300, letterSpacing: '.02em' }}>{label}</span><span style={{ marginTop: '.18em', width: '100%', height: '.32em', background: '#6A6EE2' }} /></span>
    case 10:
      return (
        <span style={{ ...wrap, width: '5.2em', height: '5.2em', borderRadius: '50%', border: '.07em solid #CFB27A', justifyContent: 'center' }}>
          <span style={{ fontFamily: SERIF, fontSize: '1.05em', color: '#D9C49A' }}>{label}</span>
        </span>
      )
    case 11:
      return (
        <span style={wrap}>
          <span style={{ display: 'flex', alignItems: 'flex-end', marginBottom: '-.32em', position: 'relative', zIndex: 0 }}>
            <svg aria-hidden viewBox="0 0 64 40" style={{ width: '3.6em', height: '2.25em', display: 'block' }}>
              <path d="M24 38 C 21 35 6 27 6 15 C 6 7 16 3 24 12 C 32 3 42 7 42 15 C 42 27 27 35 24 38 Z" fill="#F7A9B8" stroke="#3A2A2A" strokeWidth="1.6" />
              <path d="M47 36 C 45 34 36 29 36 22 C 36 17 42 15 47 20 C 52 15 58 17 58 22 C 58 29 49 34 47 36 Z" fill="#F8DD80" stroke="#3A2A2A" strokeWidth="1.6" />
              <circle cx="19" cy="19" r="1.6" fill="#3A2A2A" /><circle cx="29" cy="19" r="1.6" fill="#3A2A2A" /><circle cx="44" cy="24" r="1.3" fill="#3A2A2A" /><circle cx="50" cy="24" r="1.3" fill="#3A2A2A" />
            </svg>
          </span>
          <span style={{ position: 'relative', zIndex: 1, padding: '.4em .8em', borderRadius: '1.2em', background: '#fff', border: '.12em solid #1E1E1E', color: '#111' }}><b style={{ fontSize: '1.1em', fontWeight: 700 }}>{label}</b></span>
        </span>
      )
    default:
      return <span style={wrap}><b style={{ fontSize: '1.6em', fontWeight: 700, textShadow: '0 1px 2px rgba(0,0,0,.12)' }}>{label}</b></span>
  }
}
