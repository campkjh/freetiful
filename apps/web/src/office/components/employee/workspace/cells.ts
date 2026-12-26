'use client'
/**
 * 워크스페이스 — 칸 하나를 고치면 그 자리에서 저장한다(261226 사장 "입력을 최소화 · 간편하게").
 *  · 누르면 화면이 먼저 바뀌고(낙관) 구글 시트에는 뒤에서 쓴다. 같은 줄은 차례로 보낸다.
 *  · 서버에 '고치기 전 값(expect)' 을 같이 보내서, 그새 누가 고쳤으면 덮지 않고 최신 내용으로 바꿔 준다.
 *  · 저장되면 [되돌리기] 가 잠깐 뜬다.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { toast } from 'sonner'
import { wsApi, type WsRow, type WsSheet, type WsUse } from '@/office/lib/office-chat/workspace'
import { colName, parseSheetDate, rowWithDates } from './wsKit'

export const useOf = (s: WsSheet, c: number): WsUse | undefined => s.uses?.[c]
const PHONE_HEAD = /연락처|전화|휴대폰|핸드폰|직통번호|문의번호/
// 앞 글자 살피기 (?<!…) 는 옛 iOS 사파리에서 화면을 깨뜨린다 — 앞이 숫자인지는 아래에서 직접 본다
const PHONE = /\(?0\d{1,3}\)?[-.\s]*\d{3,4}[-.\s]*\d{4}(?!\d)|1[5-9]\d{2}[-.\s]?\d{4}(?!\d)/g
export type WsPhone = { who: string; no: string; tel: string }
/** 전화 걸 번호들 — 머리글이 연락처 · 전화인 칸만(사회자 이름 옆 번호로 잘못 걸지 않게). 한 칸에 '신랑 010… / 신부 010…' 처럼 둘이 적힌 줄이 있어 하나씩 뗀다(서버 workspace-use.ts phoneOf 와 같은 규칙) */
export function phonesOf(s: WsSheet, cells: string[]): WsPhone[] {
  const out: WsPhone[] = []
  s.headers.forEach((h, c) => {
    if (!PHONE_HEAD.test(String(h ?? '').replace(/\s+/g, ''))) return
    for (const line of (cells[c] ?? '').split(/\n|\//)) {
      let from = 0
      for (const m of line.matchAll(PHONE)) {
        if (/\d/.test(line[m.index! - 1] ?? '')) continue
        const tel = m[0].replace(/\D/g, '')
        if (!out.some((p) => p.tel === tel)) out.push({ who: line.slice(from, m.index).replace(/[\s:·,()\-]+/g, ' ').trim(), no: m[0].trim(), tel })
        from = m.index! + m[0].length
      }
    }
  })
  return out
}
export const isDay = (s: WsSheet, c: number) => s.kinds[c] === 'date' || s.kinds[c] === 'end_date' || useOf(s, c)?.use === 'day'
const ON = /^(true|o|○|◯|⭕️?|v|✓|✔️?|✅|☑️?|y|yes|완료|완|함|했음)$/i
export const isOn = (s: WsSheet, c: number, v: string) => { const u = useOf(s, c), t = v.trim(); return !!t && (ON.test(t) || (u?.use === 'check' && t === u.on)) }
/** 화면에 보일 칸 — 머리글도 값도 없는 칸은 뺀다 */
export const shownCols = (s: WsSheet): number[] => s.headers.map((_, c) => c).filter((c) => useOf(s, c)?.use !== 'none')
export const isFormula = (s: WsSheet, r: number, c: number) => s.formulas.includes(`${r},${c}`)

/** 'YYYY-MM-DD' → 그 칸에 적던 모양 */
export const dayText = (iso: string, fmt: string) => {
  const [y, m, d] = iso.slice(0, 10).split('-')
  return fmt.replace(/yyyy|yy|MM|M|dd|d/g, (t) => ({ yyyy: y, yy: y.slice(2), MM: m, M: String(+m), dd: d, d: String(+d) })[t] as string)
}
/** 연도 없이 적은 날짜('12/5' · '3월 2일')인가 — 화면에 해와 요일을 지어 붙이지 않는다 */
export const noYear = (s: WsSheet, row: WsRow, c: number) => !row.d?.[c] && !parseSheetDate(row.cells[c])
/** 그 칸의 날짜 값 'YYYY-MM-DD(THH:mm)' — 연도를 안 적었으면 두 달 뒤까지에서 가장 늦은 해로(기록은 대개 지난 날짜다) */
export function dayValue(s: WsSheet, row: WsRow, c: number, today: string): string | null {
  const iso = row.d?.[c] ?? parseSheetDate(row.cells[c])
  if (iso) return iso
  const m = /^(\d{1,2})\s*[./월-]\s*(\d{1,2})\s*일?$/.exec((row.cells[c] ?? '').trim())
  if (!m || +m[1] > 12 || +m[2] > 31) return null
  const y0 = +today.slice(0, 4), at = (y: number) => `${y}-${m[1].padStart(2, '0')}-${m[2].padStart(2, '0')}`
  return [y0 + 1, y0, y0 - 1].map(at).find((x) => Date.parse(x) <= Date.parse(today) + 60 * 86_400_000) ?? at(y0)
}
/** 고른 날짜를 시트에 보낼 글로 — 시각이 있던 칸은 시각을 지킨다 */
export function dayToCell(s: WsSheet, c: number, iso: string, was: string | null): string {
  const u = useOf(s, c)
  if (u?.use === 'day') return dayText(iso, u.fmt)
  return iso.length <= 10 && was && was.length > 10 ? iso + was.slice(10) : iso
}

type Edit = { fileId: string; sheet: WsSheet; row: WsRow; c: number; v: string }
export type PutCell = (x: Edit, quiet?: boolean) => void
/** 고치는 중인 줄 — truth = 서버가 확인한 줄 · over = 아직 답을 못 받은 칸 */
type Line = { truth: WsRow; over: Map<number, string>; tail: Promise<void> }

const isDateKind = (s: WsSheet, c: number) => s.kinds[c] === 'date' || s.kinds[c] === 'end_date'
function seen(s: WsSheet, line: Line): WsRow {
  if (!line.over.size) return line.truth
  const cells = line.truth.cells.slice(), d: Record<number, string> = { ...line.truth.d }
  for (const [c, v] of line.over) {
    while (cells.length <= c) cells.push('')
    cells[c] = v
    if (isDateKind(s, c)) { if (v) d[c] = v; else delete d[c] }
  }
  return { r: line.truth.r, cells, d }
}

export function useCellSave({ onRow, onReload }: {
  /** 줄이 바뀌었다(누른 즉시 · 저장됨 · 되돌림) */
  onRow: (fileId: string, sheet: string, row: WsRow) => void
  /** 줄이 밀렸다 — 통째로 다시 읽어야 한다 */
  onReload: () => void
}) {
  const lines = useRef(new Map<string, Line>())
  const [busy, setBusy] = useState<ReadonlySet<string>>(() => new Set())
  const cb = useRef({ onRow, onReload })
  useEffect(() => { cb.current = { onRow, onReload } }, [onRow, onReload])
  const again = useRef<PutCell>(() => {})

  const put: PutCell = useCallback((x, quiet) => {
    const { fileId, sheet, row, c, v } = x
    const key = `${fileId}|${sheet.name}|${row.r}`
    const line: Line = lines.current.get(key) ?? { truth: row, over: new Map(), tail: Promise.resolve() }
    const now = seen(sheet, line)
    if ((now.cells[c] ?? '') === v) return
    lines.current.set(key, line)
    const undo = isDateKind(sheet, c) ? line.truth.d?.[c] ?? line.truth.cells[c] ?? '' : line.truth.cells[c] ?? ''
    line.over.set(c, v)
    const draw = () => {
      cb.current.onRow(fileId, sheet.name, seen(sheet, line))
      setBusy((b) => { const n = new Set([...b].filter((k) => !k.startsWith(`${key}|`))); for (const i of line.over.keys()) n.add(`${key}|${i}`); return n })
    }
    draw()
    const send = async () => {
      if (line.over.get(c) !== v) return // 보내기 전에 같은 칸을 또 고쳤다 — 마지막 것만 보낸다
      const r = await wsApi.rowSave(fileId, sheet.name, row.r, [{ c, v, expect: line.truth.cells[c] ?? '' }])
      const d = r.data
      const mine = line.over.get(c) === v
      if (d?.ok && d.row) {
        line.truth = d.row
        if (mine) line.over.delete(c)
        draw()
        if (mine && !quiet) toast.success(`${colName(sheet, c).replace(/\s*\(.*$/, '').slice(0, 14)} 저장했어요`, { action: { label: '되돌리기', onClick: () => again.current({ fileId, sheet, row: line.truth, c, v: undo }, true) } })
        return
      }
      line.over.delete(c)
      const latest = d?.code === 'CONFLICT' && Array.isArray(d.current) ? d.current : null
      if (latest && !latest.length) { draw(); toast.error('시트 줄이 바뀌었어요 — 새로 불러올게요'); cb.current.onReload(); return }
      if (latest) line.truth = rowWithDates(sheet, row.r, latest)
      draw()
      toast.error(latest ? '다른 분이 방금 고쳤어요 — 최신 내용으로 바꿨어요' : d?.error ?? '저장하지 못했어요')
    }
    line.tail = line.tail.then(send).then(() => { if (!line.over.size && lines.current.get(key) === line) lines.current.delete(key) })
  }, [])
  useEffect(() => { again.current = put }, [put])

  return useMemo(() => ({
    put,
    saving: (fileId: string, sheet: string, r: number, c: number) => busy.has(`${fileId}|${sheet}|${r}|${c}`),
    /** 보내는 중인 것이 없다 — 있으면 새로 읽은 것으로 덮지 않는다 */
    idle: () => lines.current.size === 0,
  }), [put, busy])
}
export type CellSave = ReturnType<typeof useCellSave>
