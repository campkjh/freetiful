'use client'

/**
 * QA 보드(서랍 '노션' 탭) 공용 조각 — 노션 색 · 상태 알약 · 태그 · 표지 그림 · 작은 CSS.
 *
 * 색 = 사장 녹화(노션 iOS 'QA' 데이터베이스)의 노션 색 그대로(라이트) · 나이트는 노션 다크 색을 쿨블랙 무대(#0B0F15)에 맞춰 알파로.
 *   칸 바탕(bg) · 태그(tag) · 글자(text = 점·강조) · 태그 글자(ink).
 * 표지 = 녹화의 그림 표지 자리 — 실제 사진·그림을 쓰지 않고 SVG 로 그린 추상 물결(지어낸 기록 아님).
 * ⚠ 글자 굵기 최대 700 · 아이콘은 토스 mono(TossIcon)만.
 */
import type { CSSProperties, ReactNode } from 'react'
import { QA_KIND_LABEL, QA_STATUS_LABEL, QA_STATUS_TONE, qaDeviceOf, type QaKind, type QaStatus, type QaTone } from '@/office/lib/office-chat/qa'
import { TossIcon } from '../TossIcon'

type ToneSet = { text: string; bg: string; tag: string; ink: string }

const LIGHT: Record<QaTone, ToneSet> = {
  red: { text: '#D44C47', bg: '#FDEBEC', tag: '#FFE2DD', ink: '#5D1715' },
  orange: { text: '#D9730D', bg: '#FBEBDD', tag: '#FADEC9', ink: '#49290E' },
  yellow: { text: '#CB912F', bg: '#FBF3DB', tag: '#FDECC8', ink: '#402C1B' },
  green: { text: '#448361', bg: '#EDF3EC', tag: '#DBEDDB', ink: '#1C3829' },
  blue: { text: '#337EA9', bg: '#E7F3F8', tag: '#D3E5EF', ink: '#183347' },
  purple: { text: '#9065B0', bg: '#F6F3F9', tag: '#E8DEEE', ink: '#412454' },
  pink: { text: '#C14C8A', bg: '#FAF1F5', tag: '#F5E0E9', ink: '#4C2337' },
  brown: { text: '#9F6B53', bg: '#F4EEEE', tag: '#EEE0DA', ink: '#442A1E' },
  gray: { text: '#787774', bg: '#F1F1EF', tag: '#E3E2E0', ink: '#32302C' },
}
const DARK: Record<QaTone, ToneSet> = {
  red: { text: '#DF5452', bg: 'rgba(110,54,48,.30)', tag: '#6E3630', ink: 'rgba(255,255,255,.88)' },
  orange: { text: '#C77D48', bg: 'rgba(133,76,29,.30)', tag: '#854C1D', ink: 'rgba(255,255,255,.88)' },
  yellow: { text: '#CA9849', bg: 'rgba(137,99,42,.30)', tag: '#89632A', ink: 'rgba(255,255,255,.88)' },
  green: { text: '#529E72', bg: 'rgba(43,89,63,.34)', tag: '#2B593F', ink: 'rgba(255,255,255,.88)' },
  blue: { text: '#379AD3', bg: 'rgba(40,69,108,.38)', tag: '#28456C', ink: 'rgba(255,255,255,.88)' },
  purple: { text: '#9D68D3', bg: 'rgba(73,47,100,.38)', tag: '#492F64', ink: 'rgba(255,255,255,.88)' },
  pink: { text: '#D15796', bg: 'rgba(105,49,76,.36)', tag: '#69314C', ink: 'rgba(255,255,255,.88)' },
  brown: { text: '#BA856F', bg: 'rgba(96,59,44,.36)', tag: '#603B2C', ink: 'rgba(255,255,255,.88)' },
  gray: { text: '#9B9B9B', bg: 'rgba(90,96,108,.22)', tag: '#3A414D', ink: 'rgba(255,255,255,.86)' },
}

export const toneOf = (t: QaTone, dark: boolean): ToneSet => (dark ? DARK : LIGHT)[t]
export const KIND_TONE: Record<QaKind, QaTone> = { bug: 'red', feature: 'green' }

/** 상태 알약(점 + 글) — 칸 머리·카드 속성·옮기기 시트 */
export function StatusPill({ status, dark, size = 'md' }: { status: QaStatus; dark: boolean; size?: 'sm' | 'md' }) {
  const t = toneOf(QA_STATUS_TONE[status], dark)
  const sm = size === 'sm'
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: sm ? 5 : 6, height: sm ? 22 : 24, padding: sm ? '0 8px 0 7px' : '0 9px 0 8px', borderRadius: 12,
      background: t.tag, color: t.ink, fontSize: sm ? 12.5 : 13, fontWeight: 500, whiteSpace: 'nowrap', letterSpacing: -0.1, flexShrink: 0 }}>
      <span aria-hidden style={{ width: 8, height: 8, borderRadius: 4, background: t.text, flexShrink: 0 }} />
      {QA_STATUS_LABEL[status]}
    </span>
  )
}

/** 노션 태그(네모 r4) */
export function Tag({ tone, dark, children, style }: { tone: QaTone; dark: boolean; children: ReactNode; style?: CSSProperties }) {
  const t = toneOf(tone, dark)
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', height: 20, padding: '0 6px', borderRadius: 4, background: t.tag, color: t.ink, fontSize: 12, fontWeight: 500,
      whiteSpace: 'nowrap', letterSpacing: -0.1, maxWidth: '100%', overflow: 'hidden', textOverflow: 'ellipsis', flexShrink: 0, ...style }}>{children}</span>
  )
}

export function KindTag({ kind, dark }: { kind: QaKind; dark: boolean }) {
  return <Tag tone={KIND_TONE[kind]} dark={dark}>{QA_KIND_LABEL[kind]}</Tag>
}

export function DeviceTag({ device, dark }: { device: string; dark: boolean }) {
  const d = qaDeviceOf(device)
  if (!d) return null
  return <Tag tone={d.tone} dark={dark}>{d.label}</Tag>
}

/** 페이지 아이콘(녹화의 파란 고리 화살표) */
export function QaPageIcon({ size = 18, dark }: { size?: number; dark: boolean }) {
  return <span aria-hidden style={{ display: 'flex', color: dark ? '#4A9DFF' : '#2F7BEA', flexShrink: 0 }}><TossIcon name="repeat" size={size} /></span>
}

/** 표지 — 추상 물결 그림(SVG). 실제 사진 아님 */
export function QaCover({ height, dark, radius = 0, style }: { height: number; dark: boolean; radius?: number; style?: CSSProperties }) {
  const c = dark
    ? { sky: '#16233A', a: '#24406B', b: '#2B5E7E', c: '#3A4F7A', d: '#5B4A7E', sun: '#C9A55A' }
    : { sky: '#DCE9F7', a: '#9FC3EA', b: '#7FB7C9', c: '#B9C8EE', d: '#D7C4EC', sun: '#F4CF7B' }
  return (
    <div aria-hidden style={{ height, borderRadius: radius, overflow: 'hidden', position: 'relative', background: c.sky, ...style }}>
      <svg viewBox="0 0 400 160" preserveAspectRatio="xMidYMid slice" width="100%" height="100%" style={{ display: 'block', position: 'absolute', inset: 0 }}>
        <defs>
          <linearGradient id="qa-cv-g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor={c.sky} /><stop offset="1" stopColor={c.c} /></linearGradient>
        </defs>
        <rect width="400" height="160" fill="url(#qa-cv-g)" />
        <circle cx="226" cy="44" r="20" fill={c.sun} opacity=".85" />
        <path d="M0 96 C60 70 110 112 170 92 S280 60 340 84 S400 96 400 96 V160 H0Z" fill={c.d} opacity=".75" />
        <path d="M0 112 C70 92 120 130 190 112 S300 86 360 108 S400 116 400 116 V160 H0Z" fill={c.a} opacity=".9" />
        <path d="M0 132 C80 118 140 146 220 132 S330 116 400 134 V160 H0Z" fill={c.b} />
      </svg>
    </div>
  )
}

/** 화면 CSS(보드 칸 · 카드 누름) — 뿌리 .ock 안에서만 */
export const QA_CSS = `
.qa-col { flex-shrink: 0; width: 248px; border-radius: 10px; padding: 8px 6px 6px; display: flex; flex-direction: column; gap: 6px; }
.qa-card { width: 100%; text-align: left; border: 0; border-radius: 8px; background: var(--k-card); padding: 10px 11px 9px; display: flex; flex-direction: column; gap: 7px; cursor: pointer;
  box-shadow: 0 0 0 .5px var(--qa-card-line), 0 1px 2px var(--qa-card-drop); transition: transform .16s cubic-bezier(.2,.9,.3,1.3), box-shadow .18s ease; -webkit-user-select: none; user-select: none;
  -webkit-touch-callout: none; color: var(--k-t1); }
.qa-card:active { transform: scale(.975); }
.qa-card.held { transform: scale(.96); box-shadow: 0 0 0 1.5px var(--k-blue), 0 6px 18px var(--qa-card-drop); }
.qa-add { height: 34px; border: 0; background: transparent; border-radius: 6px; display: flex; align-items: center; gap: 6px; padding: 0 8px; font-size: 13.5px; color: var(--k-t3); cursor: pointer; width: 100%; }
.qa-add:active { background: var(--k-glass-press); }
.qa-tool { width: 34px; height: 34px; border-radius: 8px; border: 0; background: transparent; display: flex; align-items: center; justify-content: center; color: var(--k-t2); cursor: pointer; flex-shrink: 0; padding: 0; position: relative; }
.qa-tool:active { background: var(--k-glass-press); }
.qa-tool.on { color: var(--k-blue); }
.qa-prop { width: 100%; min-height: 40px; display: flex; align-items: center; gap: 10px; border: 0; background: transparent; padding: 6px 2px; text-align: left; cursor: pointer; color: var(--k-t1); border-radius: 6px; }
.qa-prop:active { background: var(--k-glass-press); }
.qa-in { width: 100%; border: 0; outline: none; background: transparent; color: var(--k-t1); font-size: 16px; line-height: 1.5; padding: 0; resize: none; }
.qa-in::placeholder { color: var(--k-ph); }
.qa-chip { height: 34px; padding: 0 12px; border-radius: 17px; border: 0; background: var(--k-chip); color: var(--k-t1); font-size: 14px; font-weight: 500; display: inline-flex; align-items: center; gap: 6px; cursor: pointer; flex-shrink: 0; }
.qa-chip.on { background: var(--k-blue); color: #FFFFFF; font-weight: 600; }
.qa-chip:active { transform: scale(.96); }
.ock { --qa-card-line: rgba(15,15,15,.10); --qa-card-drop: rgba(15,15,15,.06); --qa-box: #F7F7F5; --qa-under: #191919; }
.ock.oc-night { --qa-card-line: rgba(255,255,255,.07); --qa-card-drop: rgba(0,0,0,.35); --qa-box: #161C25; --qa-under: #E7EAF1; }
`

/** 'YYYY-MM-DD' → 'MM/DD/YYYY'(녹화의 노션 날짜 꼴) */
export function usDate(ymd: string | null | undefined): string {
  if (!ymd || !/^\d{4}-\d{2}-\d{2}$/.test(ymd)) return ''
  const [y, m, d] = ymd.split('-')
  return `${m}/${d}/${y}`
}

/** 몇 분 전 · 몇 시간 전 · M월 D일 */
export function agoLabel(isoText: string | null | undefined): string {
  if (!isoText) return ''
  const t = new Date(isoText).getTime()
  if (!Number.isFinite(t)) return ''
  const s = Math.max(0, (Date.now() - t) / 1000)
  if (s < 60) return '방금'
  if (s < 3600) return `${Math.floor(s / 60)}분 전`
  if (s < 86400) return `${Math.floor(s / 3600)}시간 전`
  const d = new Date(t + 9 * 3600_000)
  return `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일`
}
