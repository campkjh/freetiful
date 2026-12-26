'use client'
/**
 * 워크스페이스 — PC 의 시트(261226 사장 "PC 에서는 PC 답게 더 조작할 수 있게 · 쉽고 보기 좋게").
 *  · 표 = 칸을 누르면 그 자리에서 고친다. 체크 = 한 번 · 고르기/날짜 = 메뉴 · 글 = 입력(Enter 저장 · Tab 다음 칸 · Esc 취소)
 *  · 보드 = 고르는 칸(콜상태 · 담당 …)별로 세로 줄. 카드를 끌어 옮기면 그 값으로 바뀐다
 *  · 줄이 많아도 가볍게 = 보이는 만큼씩 이어 그린다
 */
import { useEffect, useMemo, useRef, useState } from 'react'
import type { WsRow, WsSheet } from '@/office/lib/office-chat/workspace'
import { TossIcon } from '../office-chat/TossIcon'
import { Switch, cellText, checkPair, opOf, optionsOf, useCellMenu } from './fields'
import { colName, rowSummary, statusTone } from './wsKit'
import { dayValue, isFormula, isOn, shownCols, useOf } from './cells'

const STEP = 60
/** 아래로 내리면 조금씩 더 그린다 */
function useMore(total: number, key: string) {
  const [n, setN] = useState({ key, n: STEP })
  const cur = n.key === key ? n.n : STEP
  const end = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const el = end.current
    if (!el || cur >= total) return
    const io = new IntersectionObserver((e) => { if (e.some((x) => x.isIntersecting)) setN({ key, n: cur + STEP }) }, { rootMargin: '600px' })
    io.observe(el)
    return () => io.disconnect()
  }, [cur, total, key])
  return { count: Math.min(cur, total), end }
}

const widthOf = (s: WsSheet, c: number): number => {
  const op = opOf(s, c), k = s.kinds[c]
  if (op === 'auto') return 62
  if (op === 'check') return 92
  if (op === 'day') return s.rows.slice(0, 40).some((r) => (r.d?.[c]?.length ?? 0) > 10) ? 178 : 124
  if (op === 'choice') return 124
  if (useOf(s, c)?.use === 'phone') return 140
  return k === 'title' ? 230 : k === 'notes' ? 280 : 168
}

type Put = (row: WsRow, c: number, v: string) => void

export function SheetTable({ sheet, rows, today, listKey, selected, put, saving, onOpen }: {
  sheet: WsSheet; rows: WsRow[]; today: string; listKey: string; selected: number | null
  put: Put; saving: (r: number, c: number) => boolean; onOpen: (r: number) => void
}) {
  const { show, node } = useCellMenu(today)
  const [edit, setEdit] = useState<{ r: number; c: number } | null>(null)
  const [sort, setSort] = useState<{ c: number; up: boolean } | null>(null)
  const [all, setAll] = useState(false)
  // 순번 칸은 따로 두지 않고 맨 왼쪽 번호로 보여 준다
  const num = useMemo(() => shownCols(sheet).find((c) => opOf(sheet, c) === 'auto') ?? -1, [sheet])
  const { cols, hidden } = useMemo(() => {
    const shown = shownCols(sheet).filter((c) => c !== num)
    const used = shown.filter((c) => opOf(sheet, c) !== 'text' || sheet.kinds[c] === 'title' || sheet.rows.some((r) => (r.cells[c] ?? '').trim()))
    const tc = used.findIndex((c) => sheet.kinds[c] === 'title')
    const list = all ? shown : used
    // 제목 칸을 맨 앞에 붙박이로
    const title = tc >= 0 ? used[tc] : list.find((c) => opOf(sheet, c) === 'text')
    return { cols: title == null ? list : [title, ...list.filter((c) => c !== title)], hidden: shown.length - used.length }
  }, [sheet, all, num])
  const sorted = useMemo(() => {
    if (!sort) return rows
    const { c, up } = sort
    const key = (r: WsRow) => (opOf(sheet, c) === 'day' ? dayValue(sheet, r, c, today) ?? '' : opOf(sheet, c) === 'check' ? (isOn(sheet, c, r.cells[c] ?? '') ? '1' : '0') : (r.cells[c] ?? '').trim())
    return rows.map((r) => ({ r, k: key(r) })).sort((a, b) => (!a.k !== !b.k ? (a.k ? -1 : 1) : a.k.localeCompare(b.k, 'ko', { numeric: true }) * (up ? 1 : -1) || a.r.r - b.r.r)).map((x) => x.r)
  }, [rows, sort, sheet, today])
  const { count, end } = useMore(sorted.length, `${listKey}|${sort?.c}|${sort?.up}`)
  const textCols = cols.filter((c) => opOf(sheet, c) === 'text')
  const next = (row: WsRow, c: number, back: boolean) => {
    const i = textCols.indexOf(c) + (back ? -1 : 1)
    const c2 = textCols[i]
    setEdit(c2 != null && !isFormula(sheet, row.r, c2) ? { r: row.r, c: c2 } : null)
  }

  return (
    <div className="wg-wrap">
      <div className="wg" role="grid" style={{ gridTemplateColumns: `44px ${cols.map((c, i) => `${i === 0 ? Math.max(210, widthOf(sheet, c)) : widthOf(sheet, c)}px`).join(' ')} minmax(0, 1fr)`, minWidth: 44 + cols.reduce((n, c, i) => n + (i === 0 ? Math.max(210, widthOf(sheet, c)) : widthOf(sheet, c)), 0) }}>
        <div className="wg-r head" role="row">
          <span className="wg-c no" />
          {cols.map((c, i) => (
            <button key={c} type="button" role="columnheader" className={`wg-c${i === 0 ? ' pin' : ''}`} title={colName(sheet, c)} aria-sort={sort?.c === c ? (sort.up ? 'ascending' : 'descending') : 'none'}
              onClick={() => setSort((s) => (s?.c !== c ? { c, up: true } : s.up ? { c, up: false } : null))}>
              <span>{colName(sheet, c).replace(/\s+/g, ' ')}</span>
              {sort?.c === c && <TossIcon name={sort.up ? 'arrowUp' : 'arrowDown'} size={14} />}
            </button>
          ))}
          <span className="wg-c" />
        </div>
        {sorted.slice(0, count).map((row) => (
          <div key={row.r} id={`ws-row-${row.r}`} role="row" className={`wg-r${selected === row.r ? ' sel' : ''}`}>
            <button type="button" className="wg-c no" aria-label={`${row.r}행 자세히`} onClick={() => onOpen(row.r)}><i>{num >= 0 ? (row.cells[num] ?? '').trim() || '·' : row.r}</i><TossIcon name="listLines" size={17} /></button>
            {cols.map((c, i) => {
              const op = opOf(sheet, c), raw = row.cells[c] ?? '', lock = isFormula(sheet, row.r, c) || op === 'auto'
              const cls = `wg-c ${op}${i === 0 ? ' pin' : ''}${saving(row.r, c) ? ' saving' : ''}${lock ? ' lock' : ''}`
              const name = colName(sheet, c)
              if (op === 'check') {
                const on = isOn(sheet, c, raw), p = checkPair(sheet, c)
                return <span key={c} role="gridcell" className={cls}><Switch on={on} label={name} disabled={lock} onToggle={() => put(row, c, on ? p.off : p.on)} /></span>
              }
              const text = cellText(sheet, row, c, today, true)
              if (edit?.r === row.r && edit.c === c) return <CellInput key={c} className={`${cls} on`} value={raw} label={name} onDone={(v, go) => { if (v != null && v !== raw.trim()) put(row, c, v); if (go) next(row, c, go === 'back'); else setEdit(null) }} />
              const tone = op === 'choice' && text ? statusTone(text) : null
              return (
                <button key={c} type="button" role="gridcell" className={cls} disabled={lock} title={text.length > 14 ? raw : undefined} aria-label={`${name} ${text || '비어 있음'}`}
                  onClick={(e) => (op === 'text' ? setEdit({ r: row.r, c }) : show(e.currentTarget, sheet, row, c, (v) => put(row, c, v)))}>
                  {tone ? <span className="wg-tag" style={{ background: tone.bg, color: tone.fg }}>{text}</span> : <span>{text}</span>}
                </button>
              )
            })}
            <span className="wg-c" />
          </div>
        ))}
      </div>
      <div ref={end} style={{ height: 1 }} />
      {(hidden > 0 || sheet.truncated) && (
        <div className="wg-foot">
          {hidden > 0 && <button type="button" onClick={() => setAll(!all)}>{all ? '빈 열 숨기기' : `빈 열 ${hidden}개 보기`}</button>}
          {sheet.truncated && <span>줄이 많아 앞부분만 보여요</span>}
        </div>
      )}
      {node}
    </div>
  )
}

function CellInput({ className, value, label, onDone }: { className: string; value: string; label: string; onDone: (v: string | null, go?: 'next' | 'back') => void }) {
  const [v, setV] = useState(value)
  const over = useRef(false)
  const finish = (x: string | null, go?: 'next' | 'back') => { if (over.current) return; over.current = true; onDone(x, go) }
  return (
    <span className={className} role="gridcell">
      <textarea autoFocus value={v} aria-label={label} rows={Math.min(6, Math.max(1, Math.ceil(v.length / 22), v.split('\n').length))} maxLength={5000}
        onFocus={(e) => e.currentTarget.select()} onChange={(e) => setV(e.target.value)} onBlur={() => finish(v.trim())}
        onKeyDown={(e) => {
          if (e.nativeEvent.isComposing) return
          if (e.key === 'Escape') { e.stopPropagation(); finish(null) }
          else if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); finish(v.trim()) }
          else if (e.key === 'Tab') { e.preventDefault(); finish(v.trim(), e.shiftKey ? 'back' : 'next') }
        }} />
    </span>
  )
}

/* ── 보드 ─────────────────────────────────────────────────────────────── */
export function SheetBoard({ sheet, rows, by, today, selected, put, onOpen }: { sheet: WsSheet; rows: WsRow[]; by: number; today: string; selected: number | null; put: Put; onOpen: (r: number) => void }) {
  const [drag, setDrag] = useState<number | null>(null)
  const [over, setOver] = useState<string | null>(null)
  const [open, setOpen] = useState<Record<string, number>>({})
  const lanes = useMemo(() => {
    const m = new Map<string, WsRow[]>(optionsOf(sheet, by).map((o) => [o, []]))
    const none: WsRow[] = []
    for (const r of rows) {
      const v = (r.cells[by] ?? '').trim()
      if (!v) { if (r.cells.some((x, c) => (x ?? '').trim() && opOf(sheet, c) !== 'auto')) none.push(r) } else if (m.has(v)) m.get(v)?.push(r); else m.set(v, [r])
    }
    return [...(none.length ? [['', none] as const] : []), ...m.entries()]
  }, [sheet, rows, by])
  const drop = (v: string) => {
    const row = rows.find((r) => r.r === drag)
    setOver(null); setDrag(null)
    if (row && (row.cells[by] ?? '').trim() !== v && !isFormula(sheet, row.r, by)) put(row, by, v)
  }
  return (
    <div className="wb">
      {lanes.map(([name, list]) => {
        const n = open[name] ?? 30
        return (
          <section key={name || '-'} className={`wb-l${over === name && drag != null ? ' over' : ''}`} aria-label={name || '비어 있음'}
            onDragOver={(e) => { e.preventDefault(); e.dataTransfer.dropEffect = 'move'; if (over !== name) setOver(name) }}
            onDragLeave={(e) => { if (!e.currentTarget.contains(e.relatedTarget as Node | null)) setOver((o) => (o === name ? null : o)) }}
            onDrop={(e) => { e.preventDefault(); drop(name) }}>
            <h4 style={name ? { color: statusTone(name).fg } : undefined}>{name || '비어 있음'}<small>{list.length}</small></h4>
            <div>
              {list.slice(0, n).map((row) => {
                const s = rowSummary(sheet, row)
                const dc = row.cells.findIndex((_, c) => opOf(sheet, c) === 'day' && !!(row.cells[c] ?? '').trim())
                const sub = [dc >= 0 ? cellText(sheet, row, dc, today, true) : '', s.owner, ...row.cells.filter((v, c) => (v ?? '').trim() && c !== by && c !== s.titleCol && c !== dc && opOf(sheet, c) === 'text' && !s.used.has(c)).slice(0, 1)].filter((x) => x && x !== name)
                return (
                  <button key={row.r} type="button" draggable className={`wb-c${selected === row.r ? ' sel' : ''}${drag === row.r ? ' drag' : ''}`} onClick={() => onOpen(row.r)}
                    onDragStart={(e) => { e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(row.r)); setDrag(row.r) }} onDragEnd={() => { setDrag(null); setOver(null) }}>
                    <b>{s.title || `${row.r}행`}</b>
                    {sub.map((x, i) => <span key={i}>{x}</span>)}
                  </button>
                )
              })}
              {list.length > n && <button type="button" className="wb-more" onClick={() => setOpen((o) => ({ ...o, [name]: n + 60 }))}>{list.length - n}개 더 보기</button>}
            </div>
          </section>
        )
      })}
    </div>
  )
}

export const GRID_CSS = `
.wg-wrap { flex: 1; min-height: 0; overflow: auto; overscroll-behavior: contain; padding-bottom: 28px; }
.wg { display: grid; }
.wg-r { display: contents; }
.oc-root .wg-c { position: relative; min-width: 0; min-height: 46px; display: flex; align-items: center; padding: 6px 12px; border: 0; border-bottom: 1px solid var(--ws-line); border-radius: 0; background: var(--oc-bg); font-size: 14.5px; font-weight: 500; line-height: 1.4; color: var(--oc-t1); text-align: left; }
.oc-root button.wg-c { cursor: pointer; }
.oc-root button.wg-c.lock { cursor: default; color: var(--oc-t3); }
.wg-c > span:not(.wg-tag) { min-width: 0; overflow: hidden; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow-wrap: anywhere; font-variant-numeric: tabular-nums; }
.oc-root .wg-c.pin { position: sticky; left: 44px; z-index: 2; font-weight: 600; }
.oc-root .wg-c.no { position: sticky; left: 0; z-index: 2; justify-content: center; padding: 0; color: var(--oc-t4); }
.wg-c.no i { font-style: normal; font-size: 12px; font-weight: 500; font-variant-numeric: tabular-nums; }
.wg-c.no svg { display: none !important; }
.oc-root .wg-r.head .wg-c { position: sticky; top: 0; z-index: 3; min-height: 40px; gap: 3px; font-size: 13px; font-weight: 600; color: var(--oc-t3); }
.wg-r.head .wg-c > span { -webkit-line-clamp: 1; }
.oc-root .wg-r.head .wg-c.pin, .oc-root .wg-r.head .wg-c.no { z-index: 4; }
.wg-tag { max-width: 100%; padding: 4px 9px; border-radius: 8px; font-size: 13px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.oc-root .wg-c .wf-sw { width: 42px; height: 26px; border-radius: 13px; }
.wg-c .wf-sw i { width: 20px; height: 20px; }
.wg-c .wf-sw.on i { transform: translateX(16px); }
.wg-c.saving::after { content: ''; position: absolute; right: 6px; top: 6px; width: 10px; height: 10px; border-radius: 6px; border: 1.5px solid var(--ws-blue); border-right-color: transparent; animation: wsSpin .8s linear infinite; }
.oc-root .wg-c.on { padding: 0; z-index: 5; overflow: visible; align-items: flex-start; }
.oc-root .wg-c.on textarea { position: absolute; left: 0; top: 0; min-width: 100%; width: max(100%, 200px); min-height: 100%; padding: 12px; border: 0; border-radius: 10px; outline: 2px solid var(--ws-blue); background: var(--oc-card); box-shadow: 0 8px 24px rgba(0,0,0,.14); color: var(--oc-t1); font-size: 14.5px; font-weight: 500; line-height: 1.4; resize: none; }
.oc-root .wg-r.sel .wg-c { background: var(--ws-blue-soft); }
@media (hover: hover) {
  .oc-root .wg-r:not(.head):not(.sel):hover .wg-c { background: var(--ws-hover); }
  .oc-root .wg-r:not(.head) button.wg-c:not(.lock):not(.no):hover { box-shadow: inset 0 0 0 1.5px var(--oc-fill2); }
  .wg-r:hover .wg-c.no svg { display: block !important; } .wg-r:hover .wg-c.no i { display: none; }
}
.wg-foot { position: sticky; left: 0; display: flex; gap: 14px; padding: 14px 16px; font-size: 13.5px; color: var(--oc-t3); width: max-content; }
.oc-root .wg-foot button { border: 0; background: none; padding: 0; font-size: 13.5px; font-weight: 600; color: var(--oc-t2); cursor: pointer; }
.wb { flex: 1; min-height: 0; display: flex; gap: 12px; overflow-x: auto; padding: 4px 20px 20px; }
.wb-l { flex: 0 0 264px; min-height: 0; display: flex; flex-direction: column; border-radius: 16px; background: var(--ws-lane); transition: box-shadow .15s ease; }
.wb-l.over { box-shadow: inset 0 0 0 2px var(--ws-blue); }
.wb-l h4 { flex: none; margin: 0; padding: 14px 16px 8px; font-size: 15px; font-weight: 700; color: var(--oc-t2); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.wb-l h4 small { margin-left: 6px; font-size: 13.5px; font-weight: 500; color: var(--oc-t3); }
.wb-l > div { flex: 1; min-height: 60px; overflow-y: auto; padding: 0 8px 8px; }
.oc-root .wb-c { width: 100%; display: block; margin-top: 6px; padding: 12px 13px; border: 0; border-radius: 12px; background: var(--oc-card); text-align: left; cursor: grab; box-shadow: 0 1px 2px rgba(0,0,0,.05); transition: box-shadow .15s ease, opacity .15s ease; }
.oc-night .wb-c { box-shadow: none; }
.wb-c b { display: block; font-size: 15px; font-weight: 600; line-height: 1.4; color: var(--oc-t1); overflow-wrap: anywhere; }
.wb-c span { display: block; margin-top: 3px; font-size: 13px; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.wb-c.sel { box-shadow: 0 0 0 2px var(--ws-blue); }
.wb-c.drag { opacity: .4; }
@media (hover: hover) { .wb-c:hover:not(.sel) { box-shadow: 0 3px 12px rgba(0,0,0,.1); } }
.oc-root .wb-more { width: 100%; height: 42px; margin-top: 6px; border: 0; background: none; font-size: 14px; font-weight: 600; color: var(--oc-t3); cursor: pointer; }
`
