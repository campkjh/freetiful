/**
 * 머리 밑 유리 탭 줄(GlassTabs) 정리 — 앱 NativeGlassModel 의 정리 규칙과 같게(계약 = ./contract.ts 머리 주석).
 * 순수 함수: 웹이 보낼 칸과 "앱이 실제로 그릴 칸이 있나"(0칸이면 앱도 안 그림 → 웹이 제 줄을 그린다)를 같은 기준으로 판단한다.
 * 글자 수 = 글자 묶음(grapheme) — 앱 Swift String.count·prefix 와 같은 단위. 코드포인트·UTF-16 으로 세면 국기·그림 문자·결합 문자가
 * 계약보다 짧게, 또는 묶음 한가운데에서 잘려 깨진 글자가 앱으로 간다.
 */
import {
  GLASS_TAB_COUNT_MAX, GLASS_TAB_DEFAULT_TINT, GLASS_TAB_ID_MAX, GLASS_TAB_MAX, GLASS_TAB_TEXT_MAX,
  type GlassTab, type GlassTabs,
} from './contract'

const NUM = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/

/** 앱 GlassColor.parse 가 읽는 꼴인가 — '#RGB' · '#RRGGBB' · '#RRGGBBAA' · 'rgb(r,g,b)' · 'rgba(r,g,b,a)' 만(40자 이하) */
export function isGlassColor(raw: unknown): raw is string {
  if (typeof raw !== 'string') return false
  const s = raw.trim().toLowerCase()
  if (!s || !graphemesAtMost(s, 40)) return false
  if (s.startsWith('rgb')) {
    const open = s.indexOf('(')
    const close = s.lastIndexOf(')')
    if (open < 0 || close < 0 || open >= close) return false
    const parts = s.slice(open + 1, close).split(',').map((p) => p.trim())
    return (parts.length === 3 || parts.length === 4) && parts.every((p) => NUM.test(p) && Number.isFinite(Number(p)))
  }
  if (!s.startsWith('#')) return false
  const hex = s.slice(1)
  return /^[0-9a-f]+$/.test(hex) && (hex.length === 3 || hex.length === 6 || hex.length === 8)
}

/** 글자 묶음 쪼개기 — Intl.Segmenter 가 없는 옛 브라우저(앱 유리는 iOS 26 웹뷰라 늘 있음)만 코드포인트로 대신한다. */
const segmenter: { segment(s: string): Iterable<{ segment: string }> } | null =
  typeof Intl !== 'undefined' && typeof Intl.Segmenter === 'function' ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null

function* graphemes(s: string): Iterable<string> {
  if (segmenter) for (const g of segmenter.segment(s)) yield g.segment
  else yield* s
}

/** 글자 묶음 n개 이하인가(앱 `s.count <= n`). 묶음 하나 ≥ UTF-16 1칸이라 길이 n 이하면 바로 참 · 넘으면 n+1개째에서 멈춤. */
export function graphemesAtMost(s: string, n: number): boolean {
  if (s.length <= n) return true
  const it = graphemes(s)[Symbol.iterator]()
  for (let k = 0; !it.next().done; ) if (++k > n) return false
  return true
}

/** 앞 n 글자 묶음(앱 String(s.prefix(n))) — 묶음 한가운데에서 자르지 않는다. */
export function graphemePrefix(s: string, n: number): string {
  if (s.length <= n) return s
  let out = ''
  let k = 0
  for (const g of graphemes(s)) {
    if (k++ >= n) break
    out += g
  }
  return out
}

function cleanTab(t: unknown): GlassTab | null {
  if (!t || typeof t !== 'object') return null
  const { id, text, count, dot } = t as Partial<Record<keyof GlassTab, unknown>>
  if (typeof id !== 'string' || !id || !graphemesAtMost(id, GLASS_TAB_ID_MAX)) return null
  if (typeof text !== 'string' || !text) return null
  const out: GlassTab = { id, text: graphemePrefix(text, GLASS_TAB_TEXT_MAX) }
  if (typeof count === 'string' && count) out.count = graphemePrefix(count, GLASS_TAB_COUNT_MAX)
  if (isGlassColor(dot)) out.dot = dot
  return out
}

/**
 * 계약대로 정리한 탭 줄 — 칸 정리(틀린 칸 버림) 뒤 앞 16칸 · 0칸이면 null(= tabs 없음) ·
 * selected 가 칸에 없으면 빼고 · tint 틀리면 기본 파랑.
 */
export function normalizeGlassTabs(tabs: GlassTabs | null | undefined): GlassTabs | null {
  if (!tabs || typeof tabs !== 'object' || !Array.isArray(tabs.items)) return null
  const items: GlassTab[] = []
  for (const raw of tabs.items) {
    const t = cleanTab(raw)
    if (t) items.push(t)
    if (items.length >= GLASS_TAB_MAX) break
  }
  if (items.length === 0) return null
  const out: GlassTabs = { items, tint: isGlassColor(tabs.tint) ? tabs.tint : GLASS_TAB_DEFAULT_TINT }
  if (typeof tabs.selected === 'string' && items.some((t) => t.id === tabs.selected)) out.selected = tabs.selected
  return out
}
