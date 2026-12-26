'use client'
/**
 * 워크스페이스 › 시트 한 장.
 *  · 폰 = 화면 전체 판. 한 줄에 하나씩 깔끔한 목록(제목 · 날짜/담당 · 상태) → 누르면 아래에서 줄 고치기
 *  · PC(embed) = 오른쪽 칸에 표(그 자리에서 고치기) 또는 보드 + 줄 상세 판
 *  · 거르기 = 고르는 칸(콜상태 · 담당 …)마다 하나씩, '비어 있음' 도 고를 수 있다 · 끝난 줄은 접어 둔다
 *  · 저장 · 충돌은 cells.ts 가 맡는다(누르면 바로 저장)
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { wsApi, wsIsDone, type WsFile, type WsFileView, type WsRow, type WsSheet } from '@/office/lib/office-chat/workspace'
import { OFFICE_CSS, OcSheet, useClosing, useOcClass } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { FIELD_CSS, Pop, cellText, mainChoice, opOf, optionsOf } from './fields'
import { GRID_CSS, SheetBoard, SheetTable } from './SheetGrid'
import { NewRow, ROW_CSS, RowDetail, StatusText } from './RowPanel'
import { WS_CSS, agoText, colName, rowSummary } from './wsKit'
import { dayValue, isOn, shownCols, useCellSave, useOf } from './cells'

const VIEW_KEY = 'ft-ws-view-v1'
const NONE = '\u0000'

export default function FileView({ fileId, titleHint, sheetHint, embed, today, onClose, onChanged }: {
  fileId: string; titleHint: string; sheetHint?: string | null; embed?: boolean; today: string; onClose: () => void; onChanged?: () => void
}) {
  const cls = useOcClass()
  const [closing, close] = useClosing(onClose, 260)
  const [data, setData] = useState<WsFileView | null>(null)
  const [err, setErr] = useState<string | null>(null)
  const [tab, setTab] = useState<string | null>(sheetHint ?? null)
  const [q, setQ] = useState('')
  const [pick, setPick] = useState<Record<number, string>>({})
  const [showDone, setShowDone] = useState(false)
  const [open, setOpen] = useState<number | 'new' | null>(null)
  const [view, setView] = useState<'table' | 'board'>(() => { try { return window.localStorage.getItem(VIEW_KEY) === 'board' ? 'board' : 'table' } catch { return 'table' } })
  const [by, setBy] = useState<number | null>(null)
  const [menu, setMenu] = useState<null | { at: DOMRect; c: number }>(null)
  const poll = useRef<number | null>(null)
  const idle = useRef<() => boolean>(() => true)
  const scroll = useRef<HTMLDivElement>(null)

  // 서버가 보관본으로 바로 답하고 뒤에서 구글과 맞춰 본다(checking) → 3초 뒤 조용히 다시(최대 6번)
  const load = useCallback(async (tries = 0) => {
    if (poll.current) window.clearTimeout(poll.current)
    const r = await wsApi.file(fileId)
    const d = r.data
    if (!d?.ok) {
      const m = d?.code === 'FORBIDDEN' ? '이 시트는 볼 수 없어요' : d?.error ?? '시트를 불러오지 못했어요'
      if (!tries) setErr(m)
      return
    }
    setErr(null)
    // 저장하는 중에 온 옛 자료로는 덮지 않는다
    if (idle.current()) setData((now) => (tries && now && now.file.fetched_at === d.file.fetched_at ? now : d))
    setTab((t) => (t && d.sheets.some((x) => x.name === t) ? t : d.sheets[0]?.name ?? null))
    if ((d.checking || !idle.current()) && tries < 6) poll.current = window.setTimeout(() => { void load(tries + 1) }, 3000)
  }, [fileId])
  useEffect(() => { void load(); return () => { if (poll.current) window.clearTimeout(poll.current) } }, [load]) // eslint-disable-line react-hooks/set-state-in-effect -- 서버에서 읽기

  const patch = useCallback((name: string, row: WsRow) => setData((d) => d && ({
    ...d, sheets: d.sheets.map((s) => (s.name !== name ? s : { ...s, rows: s.rows.some((x) => x.r === row.r) ? s.rows.map((x) => (x.r === row.r ? row : x)) : [...s.rows, row] })),
  })), [])
  const save = useCellSave({
    onRow: useCallback((_f: string, name: string, row: WsRow) => { patch(name, row); onChanged?.() }, [patch, onChanged]),
    onReload: useCallback(() => { setOpen(null); void load() }, [load]),
  })
  useEffect(() => { idle.current = save.idle }, [save])

  const sheet = data?.sheets.find((s) => s.name === tab) ?? null
  const mc = sheet ? mainChoice(sheet) : -1
  const choices = useMemo(() => (sheet ? shownCols(sheet).filter((c) => opOf(sheet, c) === 'choice' && optionsOf(sheet, c).length > 0).sort((a, b) => Number(b === mc) - Number(a === mc)) : []), [sheet, mc])
  const sc = sheet ? Number(Object.entries(sheet.kinds).find(([, k]) => k === 'status')?.[0] ?? -1) : -1
  // 끝난 줄 = 상태가 끝남 · 상태 칸이 없는 시트(배정표)는 날짜가 지났고 체크도 다 된 줄
  const past = useMemo(() => {
    if (!sheet || sc >= 0) return null
    const day = Number(Object.entries(sheet.kinds).find(([, k]) => k === 'date')?.[0] ?? -1)
    return day < 0 ? null : { day, checks: sheet.headers.map((_, c) => c).filter((c) => opOf(sheet, c) === 'check') }
  }, [sheet, sc])
  const doneRow = useCallback((r: WsRow) => (sc >= 0 ? wsIsDone(r.cells[sc])
    : !!sheet && !!past && (dayValue(sheet, r, past.day, today) ?? '9').slice(0, 10) < today && past.checks.every((c) => isOn(sheet, c, r.cells[c] ?? ''))), [sc, sheet, past, today])
  // 순번만 매겨 둔 빈 줄은 목록에서 뺀다(새 줄이 그 줄을 채운다)
  const live = useMemo(() => (sheet ? sheet.rows.filter((r) => r.cells.some((v, c) => (v ?? '').trim() && !/^false$/i.test(v.trim()) && opOf(sheet, c) !== 'auto')) : []), [sheet])
  const picked = Object.values(pick).length > 0
  const rows = useMemo(() => {
    const term = q.trim().toLowerCase(), num = term.replace(/\D/g, '')
    return live.filter((r) => {
      if (term && !r.cells.some((v) => (v ?? '').toLowerCase().includes(term) || (num.length >= 4 && num.length === term.replace(/[\s-]/g, '').length && (v ?? '').replace(/\D/g, '').includes(num)))) return false
      for (const [c, v] of Object.entries(pick)) if ((r.cells[Number(c)] ?? '').trim() !== (v === NONE ? '' : v)) return false
      return showDone || picked || !!term || !doneRow(r)
    })
  }, [live, q, pick, picked, showDone, doneRow])
  const doneCount = useMemo(() => live.filter(doneRow).length, [live, doneRow])
  const [seen, setSeen] = useState({ key: '', n: 60 })
  const listKey = `${tab}|${q}|${JSON.stringify(pick)}|${showDone}`
  const n = seen.key === listKey ? seen.n : 60
  const endRef = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const el = endRef.current
    if (!el || n >= rows.length) return
    const io = new IntersectionObserver((e) => { if (e.some((x) => x.isIntersecting)) setSeen({ key: listKey, n: n + 60 }) }, { rootMargin: '500px' })
    io.observe(el)
    return () => io.disconnect()
  }, [n, rows.length, listKey])

  const row = typeof open === 'number' ? sheet?.rows.find((x) => x.r === open) ?? null : null
  const title = data?.file.title || titleHint || '시트'
  const board = by != null && choices.includes(by) ? by : choices[0]
  const canAdd = !!sheet?.can_edit && !data?.limited
  const go = (name: string) => { setTab(name); setPick({}); setQ(''); setOpen(null); setBy(null); scroll.current?.scrollTo({ top: 0 }) }
  const setMode = (v: 'table' | 'board') => { setView(v); try { window.localStorage.setItem(VIEW_KEY, v) } catch { /* 저장 못 해도 그만 */ } }

  const tabs = data && data.sheets.length > 1 && (
    <div className="ws-tabs line" role="tablist" aria-label="시트 탭">
      {data.sheets.map((s) => <button key={s.name} type="button" role="tab" aria-selected={s.name === tab} className={`ws-tab${s.name === tab ? ' on' : ''}`} onClick={() => go(s.name)}>{s.name}</button>)}
    </div>
  )
  const tools = sheet && live.length > 0 && (
    <div className="wv-tools">
      <div className="ws-search"><TossIcon name="search" size={18} /><input value={q} onChange={(e) => setQ(e.target.value)} placeholder="이름, 번호, 메모 찾기" enterKeyHint="search" aria-label="찾기" /></div>
      <div className="wv-f">
        {choices.slice(0, 5).map((c) => (
          <button key={c} type="button" className={c in pick ? 'on' : ''} onClick={(e) => setMenu({ at: e.currentTarget.getBoundingClientRect(), c })}>
            {c in pick ? (pick[c] === NONE ? `${short(sheet, c)} 비어 있음` : pick[c]) : short(sheet, c)}<TossIcon name="arrowDown" size={14} />
          </button>
        ))}
        {doneCount > 0 && !picked && <button type="button" className={showDone ? 'on' : ''} aria-pressed={showDone} onClick={() => setShowDone(!showDone)}>끝난 일 {doneCount}</button>}
      </div>
    </div>
  )
  const filterMenu = menu && sheet && <FilterMenu at={menu.at} sheet={sheet} rows={live} c={menu.c} value={pick[menu.c]} onClose={() => setMenu(null)}
    onPick={(v) => setPick((p) => { const x = { ...p }; if (v == null) delete x[menu.c]; else x[menu.c] = v; return x })} />

  const wait = err
    ? <div className="wv-mid"><b>{err}</b><button type="button" className="wr-b sub" style={{ flex: 'none', padding: '0 22px', marginTop: 16 }} onClick={() => { setErr(null); void load() }}>다시 불러오기</button></div>
    : <div style={{ padding: '10px 20px' }}>{Array.from({ length: 8 }, (_, i) => <div key={i} className="oc-skel" style={{ height: 22, borderRadius: 7, margin: '22px 0', width: `${[92, 70, 84, 96, 64, 88, 76, 90][i]}%` }} />)}</div>
  const nothing = sheet && rows.length === 0 && <div className="wv-mid"><b>{live.length === 0 ? '아직 적힌 줄이 없어요' : '맞는 줄이 없어요'}</b>{live.length === 0 && canAdd && <p>＋ 를 누르면 첫 줄을 적을 수 있어요</p>}</div>
  const styles = <><style>{OFFICE_CSS}</style><style>{WS_CSS}</style><style>{FIELD_CSS}</style><style>{ROW_CSS}</style><style>{GRID_CSS}</style><style>{VIEW_CSS}</style></>
  const added = (r: WsRow) => { if (sheet) patch(sheet.name, r); onChanged?.() }

  if (embed) {
    return (
      <div className="wv">
        {styles}
        <div className="wv-main">
          <header className="wv-h">
            <div><h2>{title}</h2><small>{[data?.file.folder, data?.file.updated_at ? `${agoText(data.file.updated_at, Date.now())} 수정` : null].filter(Boolean).join(' · ')}</small></div>
            {choices.length > 0 && (
              <div className="wv-seg" role="tablist" aria-label="보는 방법">
                {(['table', 'board'] as const).map((v) => <button key={v} type="button" role="tab" aria-selected={view === v} className={view === v ? 'on' : ''} onClick={() => setMode(v)}>{v === 'table' ? '표' : '보드'}</button>)}
              </div>
            )}
            {data && <a className="oc-ibtn" aria-label="구글 시트로 열기" title="구글 시트로 열기" href={data.file.url} target="_blank" rel="noopener noreferrer"><TossIcon name="share" size={20} /></a>}
            {canAdd && <button type="button" className="wv-add" onClick={() => setOpen('new')}><TossIcon name="plus" size={18} />새 줄</button>}
          </header>
          {tabs}
          {tools}
          {view === 'board' && choices.length > 1 && sheet && (
            <div className="wv-by">{choices.map((c) => <button key={c} type="button" className={board === c ? 'on' : ''} onClick={() => setBy(c)}>{short(sheet, c)}별</button>)}</div>
          )}
          {!sheet ? wait : nothing || (view === 'board' && board != null
            ? <SheetBoard sheet={sheet} rows={rows} by={board} today={today} selected={row?.r ?? null} onOpen={setOpen} put={(r, c, v) => save.put({ fileId, sheet, row: r, c, v })} />
            : <SheetTable sheet={sheet} rows={rows} today={today} listKey={listKey} selected={row?.r ?? null} onOpen={setOpen}
                put={(r, c, v) => save.put({ fileId, sheet, row: r, c, v })} saving={(r, c) => save.saving(fileId, sheet.name, r, c)} />)}
        </div>
        {sheet && data && (row || open === 'new') && (
          <aside className="wv-side">
            {row
              ? <RowDetail key={row.r} file={data.file} sheet={sheet} row={row} save={save} today={today} side canDelete={canAdd} onDeleted={() => { void load(); onChanged?.() }} onClose={() => setOpen(null)} />
              : <NewRow key="new" fileId={fileId} sheet={sheet} today={today} side onSaved={added} onClose={() => setOpen(null)} />}
          </aside>
        )}
        {filterMenu}
      </div>
    )
  }

  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={`${cls} oc-panel`} role="dialog" aria-modal="true" aria-label={title} data-pull-refresh-ignore
      style={{ position: 'fixed', inset: 0, zIndex: 120, display: 'flex', flexDirection: 'column', background: 'var(--oc-bg)', animation: closing ? 'ocOut .26s cubic-bezier(.4,0,1,1) forwards' : undefined }}>
      {styles}
      <div className="wv-top">
        <button type="button" className="oc-ibtn" aria-label="뒤로" onClick={close}><TossIcon name="back" size={24} /></button>
        <h2>{title}</h2>
        {data && <a className="oc-ibtn" aria-label="구글 시트로 열기" href={data.file.url} target="_blank" rel="noopener noreferrer"><TossIcon name="share" size={21} /></a>}
      </div>
      {tabs}
      <div ref={scroll} className="wv-scroll">
        {!sheet ? wait : (
          <>
            {tools}
            {nothing}
            <div className="wv-list">
              {rows.slice(0, n).map((r) => <RowLine key={r.r} sheet={sheet} row={r} today={today} main={mc} done={doneRow(r)} onOpen={() => setOpen(r.r)} />)}
            </div>
            <div ref={endRef} style={{ height: 1 }} />
            {rows.length > 0 && <p className="wv-end">{rows.length}줄{sheet.truncated ? ' · 줄이 많아 앞부분만 보여요' : ''}</p>}
          </>
        )}
      </div>
      {canAdd && <button type="button" className="ws-fab" aria-label="새 줄" style={{ bottom: 'calc(18px + var(--ft-sab, env(safe-area-inset-bottom, 0px)))' }} onClick={() => setOpen('new')}><TossIcon name="plus" size={26} color="#FFFFFF" /></button>}
      {sheet && data && row && <SheetRow key={row.r} file={data.file} sheet={sheet} row={row} save={save} today={today} canDelete={canAdd} onDeleted={() => { void load(); onChanged?.() }} onClose={() => setOpen(null)} />}
      {sheet && open === 'new' && <NewRow fileId={fileId} sheet={sheet} today={today} onSaved={added} onClose={() => setOpen(null)} />}
      {filterMenu}
    </div>,
    document.body,
  )
}

const short = (s: WsSheet, c: number) => colName(s, c).replace(/\s*\(.*$/, '').replace(/\s+/g, ' ').slice(0, 12)

function SheetRow(p: { file: WsFile; sheet: WsSheet; row: WsRow; save: ReturnType<typeof useCellSave>; today: string; canDelete: boolean; onDeleted: () => void; onClose: () => void }) {
  return <OcSheet onClose={p.onClose}>{(close) => <RowDetail {...p} onClose={close} />}</OcSheet>
}

/** 폰 목록 한 줄 — 제목 · 날짜와 담당 · 오른쪽에 상태(없으면 체크 진행) */
function RowLine({ sheet, row, today, main, done, onOpen }: { sheet: WsSheet; row: WsRow; today: string; main: number; done: boolean; onOpen: () => void }) {
  const s = rowSummary(sheet, row)
  const day = row.cells.findIndex((v, c) => (v ?? '').trim() && opOf(sheet, c) === 'day')
  const late = day >= 0 && !done && Object.values(sheet.kinds).includes('status') && (dayValue(sheet, row, day, today) ?? '9').slice(0, 10) < today
  const checks = row.cells.map((_, c) => c).filter((c) => opOf(sheet, c) === 'check')
  const choice = main >= 0 ? main : checks.length ? -1 : row.cells.findIndex((v, c) => (v ?? '').trim() && opOf(sheet, c) === 'choice' && sheet.kinds[c] !== 'owner')
  const st = choice >= 0 ? (row.cells[choice] ?? '').trim() : ''
  const extra = row.cells.filter((v, c) => (v ?? '').trim() && c !== s.titleCol && c !== day && c !== choice && !s.used.has(c) && opOf(sheet, c) === 'text' && !['link', 'phone'].includes(useOf(sheet, c)?.use ?? '')).slice(0, day >= 0 ? 1 : 2)
  return (
    <button id={`ws-row-${row.r}`} type="button" className={`wv-row${done ? ' done' : ''}`} onClick={onOpen}>
      <span>
        <b>{s.title || `${row.r}행`}</b>
        <small>{day >= 0 && <em className={late ? 'late' : ''}>{cellText(sheet, row, day, today, true)}</em>}{[s.owner, ...extra].filter(Boolean).map((x, i) => <i key={i}>{x}</i>)}</small>
      </span>
      {st ? <StatusText s={st} /> : main < 0 && checks.length > 0 ? <span className="wv-n">{checks.filter((c) => isOn(sheet, c, row.cells[c] ?? '')).length}/{checks.length}</span> : null}
    </button>
  )
}

function FilterMenu({ at, sheet, rows, c, value, onPick, onClose }: { at: DOMRect; sheet: WsSheet; rows: WsRow[]; c: number; value: string | undefined; onPick: (v: string | null) => void; onClose: () => void }) {
  const count = new Map<string, number>()
  for (const r of rows) { const v = (r.cells[c] ?? '').trim() || NONE; count.set(v, (count.get(v) ?? 0) + 1) }
  const list = [...optionsOf(sheet, c).filter((o) => count.has(o)), ...(count.has(NONE) ? [NONE] : [])]
  const pick = (v: string | null) => { onPick(v); onClose() }
  return (
    <Pop at={new DOMRect(at.left, at.top, Math.max(at.width, 232), at.height)} width={232} onClose={onClose}>
      <div className="wf-pop-h">{colName(sheet, c)}</div>
      <div className="wf-menu">
        <button type="button" className={value == null ? 'on' : ''} onClick={() => pick(null)}><span>전체</span><small>{rows.length}</small></button>
        {list.map((o) => <button key={o} type="button" className={value === o ? 'on' : ''} onClick={() => pick(o)}><span>{o === NONE ? '비어 있음' : o}</span><small>{count.get(o)}</small></button>)}
      </div>
    </Pop>
  )
}

const VIEW_CSS = `
.oc-root { --ws-hover: #FAFBFC; --ws-lane: #F6F7F9; }
.oc-root.oc-night { --ws-hover: #131922; --ws-lane: #131922; }
.wf-menu small { flex: none; font-size: 13.5px; color: var(--oc-t4); font-variant-numeric: tabular-nums; }
.wv-top { flex: none; display: flex; align-items: center; gap: 2px; min-height: 52px; padding: var(--ft-sat, 0px) 8px 0; }
.wv-top h2 { flex: 1; min-width: 0; margin: 0; font-size: 20px; font-weight: 700; letter-spacing: -0.4px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.wv-scroll { flex: 1; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; padding-bottom: calc(96px + var(--ft-sab, env(safe-area-inset-bottom, 0px))); }
.wv-tools { padding: 14px 20px 6px; }
.wv-f { display: flex; gap: 16px; overflow-x: auto; scrollbar-width: none; margin-top: 6px; }
.wv-f::-webkit-scrollbar { display: none; }
.oc-root .wv-f button { flex: none; height: 38px; display: flex; align-items: center; gap: 3px; padding: 0; border: 0; background: none; font-size: 14.5px; font-weight: 600; color: var(--oc-t3); cursor: pointer; }
.oc-root .wv-f button.on { color: var(--ws-blue); }
.oc-root .wv-row { width: 100%; display: flex; align-items: center; gap: 14px; padding: 15px 20px; border: 0; background: none; text-align: left; cursor: pointer; }
.wv-row > span:first-child { flex: 1; min-width: 0; }
.wv-row:active { background: var(--oc-fill); }
.wv-row b { display: block; font-size: 16.5px; font-weight: 600; line-height: 1.4; color: var(--oc-t1); overflow-wrap: anywhere; }
.wv-row small { display: block; margin-top: 3px; font-size: 14px; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.wv-row small:empty { display: none; }
.wv-row small em, .wv-row small i { font-style: normal; }
.wv-row small em.late { color: var(--oc-red); }
.wv-row small > * + *::before { content: ' · '; color: var(--oc-t4); }
.wv-row.done b, .wv-row.done .wr-st { color: var(--oc-t4) !important; }
.wv-n { flex: none; font-size: 14.5px; font-weight: 600; color: var(--oc-t3); font-variant-numeric: tabular-nums; }
.wv-end { margin: 18px 0 0; text-align: center; font-size: 13px; color: var(--oc-t4); }
.wv-mid { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; padding: 72px 24px; text-align: center; }
.wv-mid b { font-size: 16.5px; font-weight: 600; color: var(--oc-t2); }
.wv-mid p { margin: 6px 0 0; font-size: 14.5px; color: var(--oc-t3); }
.wv { flex: 1; min-width: 0; min-height: 0; display: flex; }
.wv-main { flex: 1; min-width: 0; display: flex; flex-direction: column; }
.wv-h { flex: none; display: flex; align-items: center; gap: 10px; padding: 20px 20px 6px; }
.wv-h > div:first-child { flex: 1; min-width: 0; }
.wv-h h2 { margin: 0; font-size: 20px; font-weight: 700; letter-spacing: -0.4px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.wv-h small { display: block; margin-top: 2px; font-size: 13px; color: var(--oc-t3); }
.wv-h .oc-ibtn { color: var(--oc-t3); }
.wv-seg { flex: none; display: flex; gap: 2px; padding: 3px; border-radius: 11px; background: var(--oc-fill); }
.oc-root .wv-seg button { height: 32px; padding: 0 14px; border: 0; border-radius: 8px; background: none; font-size: 14.5px; font-weight: 600; color: var(--oc-t3); cursor: pointer; }
.oc-root .wv-seg button.on { background: var(--oc-card-raise); color: var(--oc-t1); box-shadow: 0 1px 3px rgba(0,0,0,.1); }
.oc-root .wv-add { flex: none; height: 40px; display: flex; align-items: center; gap: 5px; padding: 0 16px 0 12px; border: 0; border-radius: 12px; background: #3182F6; color: #fff; font-size: 15px; font-weight: 600; cursor: pointer; }
.wv .wv-tools { display: flex; align-items: center; gap: 20px; padding: 12px 20px; }
.wv .wv-tools .ws-search { flex: 0 1 280px; }
.wv .wv-tools .ws-search input { height: 40px; border-radius: 12px; font-size: 15px; }
.wv .wv-f { flex: 1; margin: 0; }
.wv-by { flex: none; display: flex; gap: 14px; padding: 0 20px 10px; }
.oc-root .wv-by button { padding: 0; border: 0; background: none; font-size: 14px; font-weight: 600; color: var(--oc-t4); cursor: pointer; }
.oc-root .wv-by button.on { color: var(--oc-t1); }
.wv-side { flex: 0 0 372px; min-height: 0; overflow-y: auto; padding: 20px 20px 0; border-left: 1px solid var(--ws-line); background: var(--oc-card); animation: wvSide .28s cubic-bezier(.16,1,.3,1) both; }
@keyframes wvSide { from { opacity: 0; transform: translateX(18px); } to { opacity: 1; transform: none; } }
.wv-side .wr-f { bottom: 0; margin: 8px 0 0; padding: 12px 0 20px; }
.wv-side .wr-gap { height: 1px; margin: 0; background: none; }
`
