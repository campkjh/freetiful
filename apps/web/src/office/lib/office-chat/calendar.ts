/**
 * 사내 캘린더 — 날짜 계산·음력·공휴일·반복 펼치기·주(週) 막대 자리 배정. 순수 TS(화면·시험이 같이 쓴다).
 * 날짜는 전부 KST 날짜 문자열 'YYYY-MM-DD'(UTC 자정 Date 로만 계산 — 기기 시간대와 무관).
 *
 * 음력 = Intl 'ko-KR-u-ca-dangi'(단기력 = 한국 음력). 기기가 dangi 를 모르면 'chinese'(거의 같다), 그것도 없으면 음력 없음(null).
 * 공휴일 = 관공서의 공휴일에 관한 규정의 고정 공휴일 + 음력 공휴일(설날·부처님오신날·추석) + 대체공휴일 규칙. 임시공휴일·선거일은 넣지 않는다(지어내지 않음).
 */

export const DAY_MS = 86_400_000
export const DOW_KO = ['일', '월', '화', '수', '목', '금', '토'] as const
export const DOW_LONG_KO = ['일요일', '월요일', '화요일', '수요일', '목요일', '금요일', '토요일'] as const

export const toDate = (ymd: string) => new Date(`${ymd}T00:00:00Z`)
export const ymdOf = (d: Date) => d.toISOString().slice(0, 10)
export const addDays = (ymd: string, n: number) => ymdOf(new Date(toDate(ymd).getTime() + n * DAY_MS))
export const diffDays = (a: string, b: string) => Math.round((toDate(b).getTime() - toDate(a).getTime()) / DAY_MS)
export const dowOf = (ymd: string) => toDate(ymd).getUTCDay()
export const ymd = (y: number, m: number, d: number) => `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`
export const daysInMonth = (y: number, m: number) => new Date(Date.UTC(y, m, 0)).getUTCDate()
export const isYmd = (v: unknown): v is string => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(toDate(v).getTime())

/** 'YYYY-MM' 에 n 달 더하기 */
export function addMonths(month: string, n: number): string {
  const [y, m] = month.split('-').map(Number)
  const d = new Date(Date.UTC(y, m - 1 + n, 1))
  return d.toISOString().slice(0, 7)
}

/** 같은 날(일)을 다른 달로 — 그 달에 없는 날이면 말일 */
export function sameDayIn(month: string, day: number): string {
  const [y, m] = month.split('-').map(Number)
  return ymd(y, m, Math.min(day, daysInMonth(y, m)))
}

/** 주 시작(0=일·1=월)에 맞춘 그 주 첫날 */
export function weekStartOf(d: string, weekStart: 0 | 1): string {
  return addDays(d, -((dowOf(d) - weekStart + 7) % 7))
}

/** 달력 칸 — 그 달 1일이 든 주부터 말일이 든 주까지(4~6주). 주마다 7일. */
export function monthWeeks(month: string, weekStart: 0 | 1 = 0): string[][] {
  const first = `${month}-01`
  const [y, m] = month.split('-').map(Number)
  const last = ymd(y, m, daysInMonth(y, m))
  const weeks: string[][] = []
  for (let s = weekStartOf(first, weekStart); s <= last; s = addDays(s, 7)) weeks.push(Array.from({ length: 7 }, (_, i) => addDays(s, i)))
  return weeks
}

/** 11월 26일 목요일 */
export const dayTitle = (d: string) => { const t = toDate(d); return `${t.getUTCMonth() + 1}월 ${t.getUTCDate()}일 ${DOW_LONG_KO[t.getUTCDay()]}` }
/** 2026. 11. 26. 목요일 */
export const fullDateLabel = (d: string) => { const t = toDate(d); return `${t.getUTCFullYear()}. ${t.getUTCMonth() + 1}. ${t.getUTCDate()}. ${DOW_LONG_KO[t.getUTCDay()]}` }
/** 11.26 (목) */
export const shortDateLabel = (d: string) => { const t = toDate(d); return `${t.getUTCMonth() + 1}.${t.getUTCDate()} (${DOW_KO[t.getUTCDay()]})` }

/** 'HH:MM' → 오전 2:00 */
export function timeLabel(t: string | null | undefined): string {
  if (!t) return '하루 종일'
  const [h, m] = t.split(':').map(Number)
  const h12 = h % 12 === 0 ? 12 : h % 12
  return `${h < 12 ? '오전' : '오후'} ${h12}:${String(m).padStart(2, '0')}`
}
export const isHm = (v: unknown): v is string => typeof v === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(v)
export const hmToMin = (t: string) => { const [h, m] = t.split(':').map(Number); return h * 60 + m }
export const minToHm = (n: number) => { const v = ((Math.round(n) % 1440) + 1440) % 1440; return `${String(Math.floor(v / 60)).padStart(2, '0')}:${String(v % 60).padStart(2, '0')}` }

// ── 음력 ────────────────────────────────────────────────────────────────────

export type LunarMD = { month: number; day: number; leap: boolean }
let lunarFmt: Intl.DateTimeFormat | null | undefined
function lunarFormatter(): Intl.DateTimeFormat | null {
  if (lunarFmt !== undefined) return lunarFmt
  lunarFmt = null
  for (const cal of ['dangi', 'chinese']) {
    try {
      const f = new Intl.DateTimeFormat(`ko-KR-u-ca-${cal}`, { month: 'numeric', day: 'numeric', timeZone: 'UTC' })
      if (f.resolvedOptions().calendar === cal) { lunarFmt = f; break }
    } catch { /* 이 계산기 없음 */ }
  }
  return lunarFmt
}
const lunarCache = new Map<string, LunarMD | null>()
/** 음력 월·일(윤달 표시) — 계산기가 없으면 null */
export function lunarOf(d: string): LunarMD | null {
  const hit = lunarCache.get(d)
  if (hit !== undefined) return hit
  const f = lunarFormatter()
  let out: LunarMD | null = null
  if (f) {
    try {
      const parts = f.formatToParts(new Date(`${d}T12:00:00Z`))
      const mRaw = parts.find((p) => p.type === 'month')?.value ?? ''
      const dRaw = parts.find((p) => p.type === 'day')?.value ?? ''
      const month = Number(mRaw.replace(/\D/g, ''))
      const day = Number(dRaw.replace(/\D/g, ''))
      if (month >= 1 && month <= 12 && day >= 1 && day <= 30) out = { month, day, leap: /윤|bis|leap/i.test(mRaw) }
    } catch { out = null }
  }
  if (lunarCache.size > 4000) lunarCache.clear()
  lunarCache.set(d, out)
  return out
}
/** '10.18' · 윤달은 '윤6.2' */
export function lunarLabel(d: string): string | null {
  const l = lunarOf(d)
  return l ? `${l.leap ? '윤' : ''}${l.month}.${l.day}` : null
}

/** 그 해(양력) 안에서 음력 m월 d일(평달) — 없으면 null */
function solarOfLunar(year: number, month: number, day: number): string | null {
  if (!lunarFormatter()) return null
  // 음력 1월 1일은 양력 1/21~2/20, 4/8 은 4/20~5/27, 8/15 는 9/7~10/7 사이 — 넉넉히 훑는다
  for (let d = ymd(year, 1, 1); d <= ymd(year, 12, 31); d = addDays(d, 1)) {
    const l = lunarOf(d)
    if (l && !l.leap && l.month === month && l.day === day) return d
  }
  return null
}

// ── 공휴일 ──────────────────────────────────────────────────────────────────

const holidayCache = new Map<number, Map<string, string>>()
const isWeekend = (d: string) => { const w = dowOf(d); return w === 0 || w === 6 }

/**
 * 대한민국 공휴일(그 해) — Map<날짜, 이름>. 일요일은 넣지 않는다(달력이 이미 빨갛다). 같은 날 둘이면 이름을 ' · ' 로 합친다.
 * 관공서의 공휴일에 관한 규정 기준:
 *  · 한글날 = 1990 이전 · 2013 부터 / 제헌절 = 2007 이전 · 2026 부터 / 노동절 = 2026 부터(2026-04-28 개정 · 5/1 시행)
 *  · 대체공휴일 — 그 날짜 하나에 대해 한 번: 대상 공휴일이 (설·추석 연휴는 일요일만, 나머지는 토·일)이거나 다른 공휴일과 겹치면
 *    '그 다음 첫 번째 비공휴일'(토·일·공휴일·이미 정한 대체일이 아닌 날).
 *    대상: 2014 설·추석·어린이날 / 2021 삼일절·광복절·개천절·한글날 / 2023 부처님오신날·성탄절 / 2026 노동절·제헌절. 신정·현충일은 대체 없음.
 */
export function koreanHolidays(year: number): Map<string, string> {
  const hit = holidayCache.get(year)
  if (hit) return hit
  type H = { d: string; name: string; sub: boolean; sunOnly: boolean }
  const hs: H[] = []
  const add = (d: string | null, name: string, sub: boolean, sunOnly = false) => { if (d) hs.push({ d, name, sub, sunOnly }) }
  const y = year
  add(ymd(y, 1, 1), '신정', false)
  add(ymd(y, 3, 1), '삼일절', y >= 2021)
  if (y >= 2026) add(ymd(y, 5, 1), '노동절', true)
  add(ymd(y, 5, 5), '어린이날', y >= 2014)
  add(ymd(y, 6, 6), '현충일', false)
  if (y <= 2007 || y >= 2026) add(ymd(y, 7, 17), '제헌절', y >= 2026)
  add(ymd(y, 8, 15), '광복절', y >= 2021)
  add(ymd(y, 10, 3), '개천절', y >= 2021)
  if (y <= 1990 || y >= 2013) add(ymd(y, 10, 9), '한글날', y >= 2021)
  add(ymd(y, 12, 25), '성탄절', y >= 2023)
  const seol = solarOfLunar(y, 1, 1)
  if (seol) { add(addDays(seol, -1), '설날 연휴', y >= 2014, true); add(seol, '설날', y >= 2014, true); add(addDays(seol, 1), '설날 연휴', y >= 2014, true) }
  add(solarOfLunar(y, 4, 8), '부처님오신날', y >= 2023)
  const chuseok = solarOfLunar(y, 8, 15)
  if (chuseok) { add(addDays(chuseok, -1), '추석 연휴', y >= 2014, true); add(chuseok, '추석', y >= 2014, true); add(addDays(chuseok, 1), '추석 연휴', y >= 2014, true) }

  const out = new Map<string, string>()
  const byDate = new Map<string, H[]>()
  for (const h of hs) {
    out.set(h.d, out.has(h.d) ? `${out.get(h.d)} · ${h.name}` : h.name)
    byDate.set(h.d, [...(byDate.get(h.d) ?? []), h])
  }
  const subs: string[] = []
  const nextFree = (from: string) => {
    let d = addDays(from, 1)
    while (isWeekend(d) || out.has(d) || subs.includes(d)) d = addDays(d, 1)
    return d
  }
  for (const d of [...byDate.keys()].sort()) {
    const g = byDate.get(d)!
    const subst = g.filter((h) => h.sub)
    if (!subst.length) continue
    const w = dowOf(d)
    const weekendHit = subst.some((h) => (h.sunOnly ? w === 0 : w === 0 || w === 6))
    if (weekendHit || g.length >= 2) subs.push(nextFree(d))
  }
  for (const s of subs) out.set(s, '대체공휴일')
  holidayCache.set(year, out)
  return out
}

/** 기간 안 공휴일 */
export function holidaysBetween(from: string, to: string): Array<{ date: string; name: string }> {
  const out: Array<{ date: string; name: string }> = []
  for (let y = Number(from.slice(0, 4)); y <= Number(to.slice(0, 4)); y++) {
    for (const [d, name] of koreanHolidays(y)) if (d >= from && d <= to) out.push({ date: d, name })
  }
  return out.sort((a, b) => a.date.localeCompare(b.date))
}

// ── 반복 펼치기 ─────────────────────────────────────────────────────────────

export type RepeatRule = 'none' | 'daily' | 'weekly' | 'monthly' | 'yearly'
export const REPEAT_LABEL: Record<RepeatRule, string> = { none: '반복 안 함', daily: '매일', weekly: '매주', monthly: '매월', yearly: '매년' }
export const isRepeat = (v: unknown): v is RepeatRule => v === 'none' || v === 'daily' || v === 'weekly' || v === 'monthly' || v === 'yearly'

/** 반복 일정의 [from, to] 안 시작일들(기간 일정이면 길이만큼 앞으로 당겨 겹치는 것까지). 반복 없으면 원래 시작일 하나. */
export function occurrenceStarts(start: string, end: string, repeat: RepeatRule, from: string, to: string, cap = 400): string[] {
  const span = Math.max(0, diffDays(start, end))
  if (repeat === 'none') return start <= to && end >= from ? [start] : []
  const out: string[] = []
  const lo = addDays(from, -span)
  const s = toDate(start)
  const sy = s.getUTCFullYear(), sm = s.getUTCMonth(), sd = s.getUTCDate()
  for (let i = 0; out.length < cap && i < 5000; i++) {
    let d: string
    if (repeat === 'daily') d = addDays(start, i)
    else if (repeat === 'weekly') d = addDays(start, i * 7)
    else if (repeat === 'monthly') {
      const y = sy + Math.floor((sm + i) / 12), m = ((sm + i) % 12) + 1
      if (sd > daysInMonth(y, m)) { if (ymd(y, m, 1) > to) break; continue } // 31일 반복 → 없는 달은 건너뜀
      d = ymd(y, m, sd)
    } else {
      const y = sy + i
      if (sm === 1 && sd === 29 && daysInMonth(y, 2) < 29) continue
      d = ymd(y, sm + 1, sd)
    }
    if (d > to) break
    if (d >= lo) out.push(d)
  }
  return out
}

// ── 주(週) 막대 자리 배정 ──────────────────────────────────────────────────

export type Spanned = { key: string; start: string; end: string; order: number }
export type WeekSeg<T extends Spanned> = { item: T; c0: number; c1: number; lane: number; contL: boolean; contR: boolean }

/**
 * 한 주(7일)에 걸친 것들의 막대 자리. 순서 = order 작은 것(공휴일) → 긴 것 → 시작 빠른 것 → 들어온 순서.
 * 걸친 날 모두에서 같은 줄을 찾되, 그 줄이 보이는 줄(maxLanes) 밖이면 날마다 조각으로 나눠 그 날 빈 줄에 다시 앉힌다(빈 줄 두고 숨기지 않게).
 * 그래도 못 앉은 조각이 있는 날만 마지막 줄을 '+N' 자리로 쓴다(그 날 마지막 줄 막대는 그 날에서 숨김 → '+N' 이 막대 위에 겹치지 않음).
 */
export function layoutWeek<T extends Spanned>(days: string[], items: T[], maxLanes: number): { segs: WeekSeg<T>[]; more: number[]; count: number[] } {
  const w0 = days[0], w6 = days[days.length - 1]
  const vis = Math.max(0, maxLanes)
  const inWeek = items
    .filter((it) => it.start <= w6 && it.end >= w0)
    .map((it, i) => ({ it, i, c0: it.start < w0 ? 0 : diffDays(w0, it.start), c1: it.end > w6 ? 6 : diffDays(w0, it.end) }))
    .sort((a, b) => a.it.order - b.it.order || (b.c1 - b.c0) - (a.c1 - a.c0) || a.c0 - b.c0 || a.i - b.i)
  const used: boolean[][] = []
  const row = (lane: number) => used[lane] ?? (used[lane] = Array(7).fill(false) as boolean[])
  const freeAt = (lane: number, c0: number, c1: number) => { const r = row(lane); for (let c = c0; c <= c1; c++) if (r[c]) return false; return true }
  const take = (lane: number, c0: number, c1: number) => { const r = row(lane); for (let c = c0; c <= c1; c++) r[c] = true }
  // 조각 = 한 줄에 앉은 연속 칸(o0~o1 = 원래 걸친 칸 — 이어짐 표시용)
  const pieces: Array<{ it: T; c0: number; c1: number; lane: number; o0: number; o1: number }> = []
  const count = Array(7).fill(0) as number[]
  for (const x of inWeek) {
    for (let c = x.c0; c <= x.c1; c++) count[c]++
    let lane = 0
    while (!freeAt(lane, x.c0, x.c1)) lane++
    if (lane < vis || x.c0 === x.c1) {
      take(lane, x.c0, x.c1)
      pieces.push({ it: x.it, c0: x.c0, c1: x.c1, lane, o0: x.c0, o1: x.c1 })
      continue
    }
    // 보이는 줄에 통째로 못 앉음 → 날마다 가장 낮은 빈 줄, 같은 줄 이웃 날은 한 조각으로
    for (let c = x.c0; c <= x.c1; c++) {
      let l = 0
      while (!freeAt(l, c, c)) l++
      take(l, c, c)
      const prev = pieces[pieces.length - 1]
      if (prev && prev.it === x.it && prev.lane === l && prev.c1 === c - 1) prev.c1 = c
      else pieces.push({ it: x.it, c0: c, c1: c, lane: l, o0: x.c0, o1: x.c1 })
    }
  }
  // 그 날 못 보여 준 조각이 있으면 마지막 줄은 '+N' 자리
  const hidden = Array(7).fill(false) as boolean[]
  for (const p of pieces) if (p.lane >= vis) for (let c = p.c0; c <= p.c1; c++) hidden[c] = true
  const cap = (c: number) => (hidden[c] ? Math.max(0, vis - 1) : vis)
  const shown = Array(7).fill(0) as number[]
  const segs: WeekSeg<T>[] = []
  for (const p of pieces) {
    let c = p.c0
    while (c <= p.c1) {
      if (p.lane >= cap(c)) { c++; continue }
      let e = c
      while (e + 1 <= p.c1 && p.lane < cap(e + 1)) e++
      segs.push({
        item: p.it, c0: c, c1: e, lane: p.lane,
        contL: c > p.o0 || p.it.start < days[c],
        contR: e < p.o1 || p.it.end > days[e],
      })
      for (let k = c; k <= e; k++) shown[k]++
      c = e + 1
    }
  }
  const more = count.map((n, c) => Math.max(0, n - shown[c]))
  return { segs, more, count }
}
