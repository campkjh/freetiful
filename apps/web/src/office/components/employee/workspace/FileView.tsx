'use client'
/**
 * 워크스페이스 › 시트 한 장(화면 전체 판) — 탭(시트) · 찾기 · 상태 거르기 · 줄 = 카드 · 누르면 아래에서 고치기 시트.
 *  · 저장 = 고친 칸만 { c, v, expect(고치기 전 값) } → 서버가 구글 시트에 쓰기 전에 지금 값과 맞춰 본다(누가 먼저 고쳤으면 CONFLICT → 최신값으로 바꿔 줌)
 *  · 수식 칸은 못 고친다(보기만) · 날짜 칸 = 날짜 고르기(값은 'YYYY-MM-DD') · 상태 칸 = 쓰인 값 칩 + 직접 쓰기
 *  · 내 직함 시트가 아니면(can_edit=false) 담당자 칸에 내 이름·직함이 있는 줄만 고친다(서버가 다시 막는다)
 *  · 새 줄 추가(261221 사장 "필수 선택 넣어줘") = 칸마다 필수(제목 · 날짜)/선택/자동(순번·id 는 다음 값을 미리 채움) · 필수가 비면 안 넣는다
 *    시트 끝에 순번만 매겨 둔 빈 줄(배정표처럼)이 있으면 그 첫 줄을 채운다(순번은 그 줄 것) · 없거나 그새 누가 채웠으면 맨 아래에 붙인다
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { toast } from 'sonner'
import { goOffice, isDesk } from '@/lib/desk/env'
import { wsApi, wsIsDone, type WsFileView, type WsMe, type WsRow, type WsSheet } from '@/office/lib/office-chat/workspace'
import { kstYmd } from '@/office/lib/office-chat/client'
import { OFFICE_CSS, OcSheet, useClosing, useOcClass } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { WS_CSS, StatusPill, agoText, colName, dateParts, relDayText, roleColor, parseSheetDate, rowSummary, rowWithDates, statusTone, timeText } from './wsKit'

/** back = 캘린더에서 왔다 — 고치기 창을 닫으면(닫기 · 저장 · 지우기) 캘린더로 돌아간다(261222 사장) */
export type FileFocus = { sheet: string; r: number; back?: boolean }

const SHOW_DONE_KEY = 'ft-ws-show-done-v1'

export default function FileView({ fileId, titleHint, focus, me, onClose }: {
  fileId: string; titleHint: string; focus: FileFocus | null; me: WsMe; onClose: () => void
}) {
  const cls = useOcClass()
  const [closing, close] = useClosing(onClose, 260)
  // 캘린더에서 온 줄 — 그 줄 창을 닫으면 캘린더로(뒤로 가기 = 캘린더가 남긴 바로 앞 기록) · 줄을 못 찾았으면 판 ← 도 캘린더로
  const backToCal = useRef(!!focus?.back)
  const goCal = useCallback(() => {
    backToCal.current = false
    if (isDesk()) { goOffice('/chat?office=schedule', () => {}); return }
    if (window.history.length > 1) window.history.back()
    else window.location.href = '/chat?office=schedule'
  }, [])
  const [data, setData] = useState<WsFileView | null>(null)
  const [err, setErr] = useState<string | null>(null)
  const [sheetName, setSheetName] = useState<string | null>(focus?.sheet ?? null)
  const [q, setQ] = useState('')
  const [status, setStatus] = useState<string | null>(null)
  const [showDone, setShowDone] = useState(() => { try { return window.localStorage.getItem(SHOW_DONE_KEY) !== '0' } catch { return true } })
  const [edit, setEdit] = useState<null | { mode: 'edit'; r: number } | { mode: 'add' }>(null)
  const [flash, setFlash] = useState<number | null>(null)
  const focusDone = useRef(false)
  const hasData = useRef(false)
  const listRef = useRef<HTMLDivElement>(null)
  const nowMs = useMemo(() => Date.now(), [data]) // eslint-disable-line react-hooks/exhaustive-deps
  const today = useMemo(() => kstYmd(), [])

  // 서버가 보관본으로 바로 답하고 뒤에서 구글과 맞춰 본다(checking) → 3초 뒤 조용히 다시(최대 6번) · 새로고침 단추 없음
  const pollRef = useRef<number | null>(null)
  useEffect(() => () => { if (pollRef.current) window.clearTimeout(pollRef.current) }, [])
  const load = useCallback(async (tries = 0) => {
    if (pollRef.current) { window.clearTimeout(pollRef.current); pollRef.current = null }
    const r = await wsApi.file(fileId)
    if (!r.data?.ok) {
      const m = r.data?.code === 'FORBIDDEN' ? '이 시트는 볼 수 없어요' : r.data?.error ?? '시트를 불러오지 못했어요'
      if (!hasData.current) setErr(m)
      else if (!tries) toast.error(m)
      return
    }
    setErr(null)
    hasData.current = true
    const next = r.data
    setData((d) => (tries && d && d.file.fetched_at === next.file.fetched_at ? d : next))
    setSheetName((s) => (s && next.sheets.some((x) => x.name === s) ? s : next.sheets[0]?.name ?? null))
    if (next.checking && tries < 6) pollRef.current = window.setTimeout(() => { void load(tries + 1) }, 3000)
  }, [fileId])

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 서버에서 읽기(응답 뒤 setState)
    void load()
  }, [load])

  const sheet = data?.sheets.find((s) => s.name === sheetName) ?? null

  // 딥링크(캘린더 · 홈 목록) — 그 줄로 가서 고치기 시트를 연다(한 번만)
  useEffect(() => {
    if (focusDone.current || !focus || !data || !sheet || sheet.name !== focus.sheet) return
    focusDone.current = true
    const row = sheet.rows.find((x) => x.r === focus.r)
    if (!row) { toast('그 줄을 찾지 못했어요 — 줄이 옮겨졌을 수 있어요'); return }
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 딥링크 한 번
    setFlash(row.r)
    setEdit({ mode: 'edit', r: row.r })
    window.setTimeout(() => {
      document.getElementById(`ws-row-${row.r}`)?.scrollIntoView({ block: 'center', behavior: 'instant' as ScrollBehavior })
    }, 60)
  }, [focus, data, sheet])

  useEffect(() => {
    if (flash == null) return
    const t = window.setTimeout(() => setFlash(null), 2400)
    return () => window.clearTimeout(t)
  }, [flash])

  const isMineRow = useCallback((s: WsSheet, row: WsRow) => {
    const oc = Number(Object.entries(s.kinds).find(([, k]) => k === 'owner')?.[0] ?? -1)
    if (oc < 0) return false
    const v = (row.cells[oc] ?? '').toLowerCase()
    if (!v) return false
    const name = (me.name ?? '').trim().toLowerCase()
    const role = (me.exec_role ?? '').trim().toLowerCase()
    return (!!name && v.includes(name)) || (!!role && v.split(/[\s,·/]+/).includes(role))
  }, [me])

  const rows = useMemo(() => {
    if (!sheet) return []
    const term = q.trim().toLowerCase()
    const sc = Number(Object.entries(sheet.kinds).find(([, k]) => k === 'status')?.[0] ?? -1)
    return sheet.rows.filter((row) => {
      if (term && !row.cells.some((v) => (v ?? '').toLowerCase().includes(term))) return false
      const st = sc >= 0 ? (row.cells[sc] ?? '').trim() : ''
      if (status && st !== status) return false
      if (!showDone && !status && st && wsIsDone(st)) return false
      return true
    })
  }, [sheet, q, status, showDone])

  const hasStatus = !!sheet && Object.values(sheet.kinds).includes('status')
  const doneCount = useMemo(() => {
    if (!sheet || !hasStatus) return 0
    const sc = Number(Object.entries(sheet.kinds).find(([, k]) => k === 'status')?.[0] ?? -1)
    return sheet.rows.filter((r) => wsIsDone(r.cells[sc])).length
  }, [sheet, hasStatus])

  const patchRow = (name: string, row: WsRow) => setData((d) => d && ({
    ...d, sheets: d.sheets.map((s) => s.name !== name ? s : { ...s, rows: s.rows.some((x) => x.r === row.r) ? s.rows.map((x) => x.r === row.r ? row : x) : [...s.rows, row] }),
  }))

  const title = data?.file.title || titleHint || '시트'
  const editRow = edit?.mode === 'edit' && sheet ? sheet.rows.find((x) => x.r === edit.r) ?? null : null

  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={`${cls} oc-panel`} role="dialog" aria-modal="true" aria-label={title} data-pull-refresh-ignore
      style={{ position: 'fixed', inset: 0, zIndex: 120, display: 'flex', flexDirection: 'column', background: 'var(--oc-bg)', animation: closing ? 'ocOut .26s cubic-bezier(.4,0,1,1) forwards' : undefined }}>
      <style>{OFFICE_CSS}</style>
      <style>{WS_CSS}</style>

      {/* 머리 */}
      <div style={{ flex: 'none', background: 'var(--oc-bg)', paddingTop: 'var(--ft-sat, 0px)' }}>
        <div style={{ height: 56, display: 'flex', alignItems: 'center', gap: 4, padding: '0 8px' }}>
          <button type="button" className="oc-ibtn" aria-label="뒤로" onClick={() => (backToCal.current ? goCal() : close())}><TossIcon name="back" size={24} /></button>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 17, fontWeight: 700, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{title}</div>
            {data && (
              <div style={{ fontSize: 12, color: 'var(--oc-t3)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                <span style={{ color: roleColor(data.file.role), fontWeight: 700 }}>{data.file.role}</span>
                {data.file.folder ? ` · ${data.file.folder}` : ''}{data.file.updated_at ? ` · ${agoText(data.file.updated_at, nowMs)} 수정` : ''}
              </div>
            )}
          </div>
          {data?.file.url && (
            <a className="oc-ibtn" aria-label="구글 시트로 열기" href={data.file.url} target="_blank" rel="noopener noreferrer"><TossIcon name="share" size={21} /></a>
          )}
        </div>
        {data && data.sheets.length > 1 && (
          <div className="ws-chips" style={{ padding: '0 16px 10px' }}>
            {data.sheets.map((s) => (
              <button key={s.name} type="button" className={`ws-chip soft${s.name === sheetName ? ' on' : ''}`}
                onClick={() => { setSheetName(s.name); setStatus(null); listRef.current?.scrollTo({ top: 0 }) }}>
                {s.name}<span style={{ opacity: 0.6, fontWeight: 600 }}>{s.rows.length}</span>
              </button>
            ))}
          </div>
        )}
      </div>

      <div ref={listRef} className="ws-body" style={{ paddingTop: 12, paddingBottom: 'calc(96px + var(--ft-sab, env(safe-area-inset-bottom, 0px)))' }}>
        {!data && !err && [0, 1, 2, 3].map((i) => <div key={i} className="oc-skel" style={{ height: 96, borderRadius: 18, marginTop: i ? 10 : 0 }} />)}
        {err && (
          <div className="ws-card" style={{ textAlign: 'center' }}>
            <div style={{ fontSize: 15.5, fontWeight: 700 }}>{err}</div>
            <button type="button" className="oc-btn secondary sm oc-press" style={{ marginTop: 14, width: '100%' }} onClick={() => { setErr(null); void load() }}>다시 불러오기</button>
          </div>
        )}

        {sheet && (
          <>
            <div className="ws-search">
              <TossIcon name="search" size={18} />
              <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={`${sheet.name}에서 찾기`} enterKeyHint="search" aria-label="찾기" />
            </div>
            {(sheet.statuses.length > 0 || doneCount > 0) && (
              <div className="ws-chips" style={{ marginTop: 10 }}>
                <button type="button" className={`ws-chip soft${!status ? ' on' : ''}`} onClick={() => setStatus(null)}>전체</button>
                {sheet.statuses.map((s) => {
                  const tone = statusTone(s)
                  return (
                    <button key={s} type="button" className={`ws-chip soft${status === s ? ' on' : ''}`} onClick={() => setStatus(status === s ? null : s)}>
                      <span aria-hidden style={{ width: 6, height: 6, borderRadius: 3, background: tone.fg }} />{s}
                    </button>
                  )
                })}
              </div>
            )}
            {!sheet.can_edit && (
              <div className="ws-note" style={{ marginTop: 10 }}>
                <TossIcon name="info" size={16} style={{ marginTop: 2 }} />
                <span>{data?.file.role} 시트라 보기만 할 수 있어요. 담당자가 나인 줄은 고칠 수 있어요.</span>
              </div>
            )}

            <div style={{ marginTop: 12 }}>
              {rows.length === 0 && (
                <div className="ws-card" style={{ textAlign: 'center', color: 'var(--oc-t3)', fontSize: 14.5 }}>
                  {sheet.rows.length === 0 ? '아직 줄이 없어요' : '맞는 줄이 없어요'}
                </div>
              )}
              {rows.map((row) => (
                <RowCard key={row.r} sheet={sheet} row={row} today={today} flash={flash === row.r} mine={isMineRow(sheet, row)}
                  onOpen={() => setEdit({ mode: 'edit', r: row.r })} />
              ))}
            </div>

            <div style={{ marginTop: 16, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 12, fontSize: 13, color: 'var(--oc-t4)' }}>
              <span>{rows.length}줄{sheet.truncated ? ' · 줄이 많아 앞부분만 보여요' : ''}</span>
              {hasStatus && doneCount > 0 && !status && (
                <button type="button" onClick={() => { const v = !showDone; setShowDone(v); try { window.localStorage.setItem(SHOW_DONE_KEY, v ? '1' : '0') } catch { /* 그만 */ } }}
                  style={{ border: 0, background: 'none', padding: 0, color: 'var(--oc-accent)', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
                  {showDone ? `끝난 ${doneCount}줄 숨기기` : `끝난 ${doneCount}줄 보기`}
                </button>
              )}
            </div>
          </>
        )}
      </div>

      {sheet?.can_edit && (
        <button type="button" className="ws-fab" aria-label="줄 추가" style={{ bottom: 'calc(18px + var(--ft-sab, env(safe-area-inset-bottom, 0px)))' }} onClick={() => setEdit({ mode: 'add' })}>
          <TossIcon name="plus" size={26} />
        </button>
      )}

      {edit && sheet && data && (edit.mode === 'add' || editRow) && (
        <RowEditor
          key={edit.mode === 'add' ? 'add' : `r${edit.mode === 'edit' ? edit.r : ''}`}
          fileId={data.file.id}
          sheet={sheet}
          row={edit.mode === 'edit' ? editRow : null}
          editable={sheet.can_edit || (!!editRow && isMineRow(sheet, editRow))}
          canDelete={sheet.can_edit && edit.mode === 'edit'}
          fileUrl={data.file.url}
          onSaved={(row) => { patchRow(sheet.name, row); setFlash(row.r) }}
          onConflict={(r, current) => patchRow(sheet.name, rowWithDates(sheet, r, current))}
          onDeleted={() => void load()}
          onClose={() => {
            const fromCal = backToCal.current && edit.mode === 'edit' && edit.r === focus?.r
            setEdit(null)
            if (fromCal) goCal()
          }}
        />
      )}
    </div>,
    document.body,
  )
}

/* ── 줄 카드 ─────────────────────────────────────────────────────────────── */
function RowCard({ sheet, row, today, flash, mine, onOpen }: { sheet: WsSheet; row: WsRow; today: string; flash: boolean; mine: boolean; onOpen: () => void }) {
  const s = rowSummary(sheet, row)
  const extra = useMemo(() => {
    const out: Array<[string, string]> = []
    for (let c = 0; c < row.cells.length && out.length < 3; c++) {
      if (s.used.has(c)) continue
      const v = (row.cells[c] ?? '').trim()
      if (!v) continue
      out.push([colName(sheet, c), v])
    }
    return out
  }, [sheet, row, s.used])
  const done = s.status && wsIsDone(s.status)
  const late = !!s.date && s.date < today && !done
  return (
    <button id={`ws-row-${row.r}`} type="button" className="ws-row" onClick={onOpen}
      style={{ outline: flash ? '2px solid var(--oc-accent-fill)' : undefined, outlineOffset: -2, opacity: done ? 0.62 : 1, transition: 'outline-color .3s ease, transform .12s ease' }}>
      <div className="ws-row-t">
        <b style={done ? { textDecoration: 'line-through', textDecorationColor: 'var(--oc-t4)' } : undefined}>{s.title || <span style={{ color: 'var(--oc-t4)' }}>{row.r}행 (제목 없음)</span>}</b>
        <StatusPill s={s.status} />
      </div>
      {(s.date || s.dateText || s.owner || s.priority || mine) && (
        <div className="ws-meta">
          {(s.date || s.dateText) && (
            <span style={late ? { color: 'var(--oc-red)', fontWeight: 600 } : s.date === today ? { color: 'var(--oc-accent)', fontWeight: 600 } : undefined}>
              <TossIcon name="calendarLine" size={14} />
              {s.date ? `${dateParts(s.date).md}(${dateParts(s.date).dow})` : s.dateText}
              {s.end && s.end !== s.date ? ` ~ ${dateParts(s.end).md}` : ''}
              {s.time ? ` ${timeText(s.time)}` : ''}
              {s.date ? <em style={{ fontStyle: 'normal', opacity: 0.75 }}> · {relDayText(s.date, today)}</em> : null}
            </span>
          )}
          {s.owner && <span><TossIcon name="user" size={14} />{s.owner}</span>}
          {s.priority && <span><TossIcon name="flag" size={14} />{s.priority}</span>}
          {mine && <span style={{ color: 'var(--oc-accent)', fontWeight: 700 }}>내 업무</span>}
        </div>
      )}
      {extra.length > 0 && (
        <dl className="ws-kv">
          {extra.map(([k, v]) => (<FragmentKV key={k} k={k} v={v} />))}
        </dl>
      )}
    </button>
  )
}

function FragmentKV({ k, v }: { k: string; v: string }) {
  return (<><dt>{k}</dt><dd>{v}</dd></>)
}

/* ── 새 줄 규칙 — 필수 · 선택 · 자동 ─────────────────────────────────────── */
type Need = 'need' | 'opt' | 'auto'
const AUTO_HEAD = /^(순번|번호|연번|no\.?|#|id)$/i

function addRules(sheet: WsSheet, ncol: number): { need: Need[]; auto: string[] } {
  const head = (c: number) => (sheet.headers[c] ?? '').replace(/\s+/g, '').trim()
  const need: Need[] = Array.from({ length: ncol }, () => 'opt')
  const auto: string[] = Array.from({ length: ncol }, () => '')
  for (let c = 0; c < ncol; c++) {
    if (!AUTO_HEAD.test(head(c))) continue
    need[c] = 'auto'
    if (/^id$/i.test(head(c))) { auto[c] = `ws${Date.now().toString(36)}${Math.random().toString(36).slice(2, 5)}`; continue }
    const nums = sheet.rows.map((r) => Number(String(r.cells[c] ?? '').trim())).filter((n) => Number.isInteger(n) && n >= 0)
    auto[c] = String(nums.length ? Math.max(...nums) + 1 : sheet.rows.length + 1)
  }
  const kindCol = (k: string) => Number(Object.entries(sheet.kinds).find(([c, kind]) => kind === k && need[Number(c)] !== 'auto')?.[0] ?? -1)
  let tc = kindCol('title')
  if (tc < 0) tc = Array.from({ length: ncol }, (_, c) => c).find((c) => need[c] !== 'auto' && !['date', 'end_date', 'time', 'status', 'amount'].includes(sheet.kinds[c] ?? '')) ?? -1
  if (tc >= 0) need[tc] = 'need'
  const dc = kindCol('date')
  if (dc >= 0) need[dc] = 'need'
  return { need, auto }
}

/* ── 고치기 시트 ─────────────────────────────────────────────────────────── */
/** 줄 고치기·새 줄 시트 — 캘린더 [+] › 구글 시트 일정(CalSheetAdd)도 새 줄로 쓴다(preset = 미리 채울 칸 · 날짜) */
export function RowEditor({ fileId, sheet, row, editable, canDelete, fileUrl, preset, addedText, kicker, addTitle, onSaved, onConflict, onDeleted, onClose }: {
  fileId: string
  preset?: Record<number, string>
  addedText?: string
  kicker?: string
  addTitle?: string
  sheet: WsSheet
  row: WsRow | null
  editable: boolean
  canDelete: boolean
  fileUrl: string
  onSaved: (row: WsRow) => void
  onConflict: (r: number, current: string[]) => void
  onDeleted: () => void
  onClose: () => void
}) {
  const ncol = Math.max(sheet.headers.length, row?.cells.length ?? 0, 1)
  const cols = useMemo(() => Array.from({ length: ncol }, (_, c) => c), [ncol])
  const formula = useMemo(() => new Set(sheet.formulas), [sheet.formulas])
  const isFormula = (c: number) => !!row && formula.has(`${row.r},${c}`)
  /** 칸의 '처음 값'(입력칸에 넣는 꼴) — 날짜 칸은 ISO, 나머지는 보이는 글자 */
  const initial = useCallback((c: number, r: WsRow | null) => {
    if (!r) return ''
    const k = sheet.kinds[c]
    if (k === 'date' || k === 'end_date') return r.d?.[c] ?? parseSheetDate(r.cells[c]) ?? r.cells[c] ?? ''
    return r.cells[c] ?? ''
  }, [sheet.kinds])
  const rules = useMemo(() => (row ? null : addRules(sheet, ncol)), [row, sheet, ncol])
  // 새 줄 = 시트 끝의 빈 줄(자동 칸만 차 있는 줄 — 순번만 매겨 둔 배정표 줄) 중 첫 줄 · 없으면 null(맨 아래에 붙임)
  const blank = useMemo(() => {
    if (row || !rules) return null
    const empty = (r: WsRow) => cols.every((c) => rules.need[c] === 'auto' || !String(r.cells[c] ?? '').trim())
    let last = -1
    sheet.rows.forEach((r, i) => { if (!empty(r)) last = i })
    return sheet.rows.slice(last + 1).find(empty) ?? null
  }, [row, rules, cols, sheet.rows])
  const [base, setBase] = useState<WsRow | null>(row)
  const [draft, setDraft] = useState<string[]>(() => cols.map((c) => (row ? initial(c, row)
    : preset?.[c] ?? (rules?.need[c] === 'auto' && blank && String(blank.cells[c] ?? '').trim() ? String(blank.cells[c]).trim() : rules?.auto[c] ?? ''))))
  const [tried, setTried] = useState(false)
  const [saving, setSaving] = useState(false)
  const [confirmDel, setConfirmDel] = useState(false)
  const [conflict, setConflict] = useState(false)

  const changed = cols.filter((c) => !isFormula(c) && draft[c] !== initial(c, base))
  const titleCol = rowSummary(sheet, base ?? { r: 0, cells: [] }).titleCol
  const heading = row ? (base?.cells[titleCol >= 0 ? titleCol : 0] || `${row.r}행`) : '새 줄'

  const save = async (close: () => void) => {
    if (saving) return
    if (!row) {
      const missing = cols.filter((c) => rules?.need[c] === 'need' && !(draft[c] ?? '').trim())
      if (missing.length) { setTried(true); toast.error(`필수 칸을 채워 주세요 — ${missing.map((c) => colName(sheet, c)).join(', ')}`); return }
      const cells = cols.filter((c) => (draft[c] ?? '').trim()).map((c) => ({ c, v: draft[c].trim() }))
      if (!cells.length) { toast('한 칸 이상 적어 주세요'); return }
      setSaving(true)
      // 빈 줄 채우기 — 바뀐 칸만(지금 값 = 빈 줄 값이어야 쓴다 · 그새 누가 채웠으면 CONFLICT → 맨 아래에 붙임)
      if (blank) {
        const edits = cells.filter((x) => x.v !== String(blank.cells[x.c] ?? '').trim()).map((x) => ({ ...x, expect: String(blank.cells[x.c] ?? '') }))
        const f = edits.length ? await wsApi.rowSave(fileId, sheet.name, blank.r, edits) : null
        if (f?.data?.ok && f.data.row) {
          setSaving(false)
          onSaved(f.data.row)
          toast.success(addedText ?? `구글 시트 ${blank.r}행에 넣었어요`)
          close()
          return
        }
      }
      const r = await wsApi.rowAdd(fileId, sheet.name, blank ? cells.filter((x) => rules?.need[x.c] !== 'auto') .concat(cols.filter((c) => rules?.need[c] === 'auto' && rules.auto[c]).map((c) => ({ c, v: rules!.auto[c] }))) : cells)
      setSaving(false)
      if (!r.data?.ok || !r.data.row) { toast.error(r.data?.error ?? '추가하지 못했어요'); return }
      onSaved(r.data.row)
      toast.success(addedText ?? '구글 시트에 줄을 추가했어요')
      close()
      return
    }
    if (!changed.length) { close(); return }
    setSaving(true)
    const edits = changed.map((c) => ({ c, v: draft[c], expect: base?.cells[c] ?? '' }))
    const r = await wsApi.rowSave(fileId, sheet.name, row.r, edits)
    setSaving(false)
    // 줄이 밀렸거나(지움·끼움) 내 담당 줄이 아니게 됐으면 current 가 빈 배열 — 통째로 다시 불러온다
    if (r.data?.code === 'CONFLICT' && (!Array.isArray(r.data.current) || !r.data.current.length)) {
      toast.error('시트 줄이 바뀌었어요 — 새로 불러올게요')
      onDeleted()
      close()
      return
    }
    if (r.data?.code === 'CONFLICT' && Array.isArray(r.data.current)) {
      const cur: WsRow = rowWithDates(sheet, row.r, r.data.current)
      setBase(cur)
      setDraft(cols.map((c) => initial(c, cur)))
      setConflict(true)
      onConflict(row.r, r.data.current)
      toast.error('다른 분이 방금 고쳤어요 — 최신 내용으로 바꿨어요')
      return
    }
    if (!r.data?.ok || !r.data.row) { toast.error(r.data?.error ?? '저장하지 못했어요'); return }
    onSaved(r.data.row)
    toast.success('저장했어요 · 구글 시트에도 바로 반영돼요')
    close()
  }

  const del = async (close: () => void) => {
    if (!row || saving) return
    if (!confirmDel) { setConfirmDel(true); return }
    setSaving(true)
    const r = await wsApi.rowDelete(fileId, sheet.name, row.r, base?.cells ?? row.cells)
    setSaving(false)
    if (r.data?.code === 'CONFLICT') { toast.error('다른 분이 방금 고쳐서 지우지 않았어요 — 다시 확인해 주세요'); setConfirmDel(false); onDeleted(); close(); return }
    if (!r.data?.ok) { toast.error(r.data?.error ?? '지우지 못했어요'); return }
    toast.success('줄을 지웠어요')
    onDeleted()
    close()
  }

  return (
    <OcSheet onClose={onClose} z={140}>
      {(close) => (
        <div>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: 10 }}>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--oc-t3)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{kicker ?? sheet.name}{row ? ` · ${row.r}행` : ''}</div>
              <div style={{ marginTop: 3, fontSize: 20, fontWeight: 700, lineHeight: 1.35, letterSpacing: '-0.4px', wordBreak: 'break-word' }}>{row ? heading : addTitle ?? '새 줄 추가'}</div>
            </div>
            <a href={fileUrl} target="_blank" rel="noopener noreferrer" className="ws-chip soft" style={{ textDecoration: 'none', marginTop: 2 }}>
              <TossIcon name="excel" size={14} />시트
            </a>
          </div>
          {!editable && (
            <div className="ws-note" style={{ marginTop: 14 }}><TossIcon name="lock" size={15} style={{ marginTop: 2 }} /><span>보기만 할 수 있는 줄이에요.</span></div>
          )}
          {conflict && (
            <div className="ws-note" style={{ marginTop: 14, background: 'rgba(232,131,12,.12)', color: 'var(--oc-warn)' }}>
              <TossIcon name="warning" size={15} style={{ marginTop: 2 }} /><span>다른 분이 먼저 고친 최신 내용이에요. 확인하고 다시 저장해 주세요.</span>
            </div>
          )}

          <div style={{ marginTop: 4 }}>
            {cols.map((c) => (
              <Field key={c} label={colName(sheet, c)} kind={sheet.kinds[c] ?? 'text'} value={draft[c] ?? ''} display={base?.cells[c] ?? ''}
                need={rules?.need[c]} miss={tried && rules?.need[c] === 'need' && !(draft[c] ?? '').trim()}
                statuses={sheet.statuses} readOnly={!editable || isFormula(c)} formula={isFormula(c)} changed={!!row && changed.includes(c)}
                onChange={(v) => setDraft((d) => { const n = d.slice(); n[c] = v; return n })} />
            ))}
          </div>

          {/* 저장 줄 = 시트 아래에 붙어 있다(칸이 많아도 스크롤 없이 저장)
              261222 사장 견본: [휴지통 아이콘] [닫기 · 연한 파랑] [저장 · 파랑] — 휴지통 한 번 = [취소] [지우기 · 빨강] 으로 바뀌어 한 번 더 확인 */}
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, position: 'sticky', bottom: 'calc(-20px - env(safe-area-inset-bottom, 0px))', zIndex: 2, marginTop: 14, marginBottom: 'calc(-20px - env(safe-area-inset-bottom, 0px))', paddingTop: 12, paddingBottom: 'calc(20px + env(safe-area-inset-bottom, 0px))', background: 'linear-gradient(to bottom, transparent, var(--oc-card) 12px)' }}>
            {!!row && canDelete && editable && (
              <button type="button" className="ws-del-ibtn oc-press" data-on={confirmDel ? '1' : undefined}
                style={{ color: confirmDel ? 'var(--oc-red)' : 'var(--oc-t3)' }} disabled={saving} onClick={() => void del(close)} aria-label={confirmDel ? '한 번 더 누르면 줄을 지워요' : '줄 지우기'}>
                <TossIcon name="bin" size={24} />
              </button>
            )}
            {confirmDel ? (
              <>
                <button type="button" className="oc-btn secondary oc-press" disabled={saving} onClick={() => setConfirmDel(false)}>취소</button>
                <button type="button" className="oc-btn ws-del-fill oc-press" disabled={saving} onClick={() => void del(close)}>{saving ? '지우는 중…' : '지우기'}</button>
              </>
            ) : (
              <>
                <button type="button" className="oc-btn secondary oc-press" onClick={close}>닫기</button>
                {editable && (
                  <button type="button" className="oc-btn primary oc-press" disabled={saving || (!!row && changed.length === 0)} onClick={() => void save(close)}>
                    {saving ? '저장 중…' : row ? '저장' : '추가하기'}
                  </button>
                )}
              </>
            )}
          </div>
        </div>
      )}
    </OcSheet>
  )
}

function Field({ label, kind, value, display, statuses, readOnly, formula, changed, need, miss, onChange }: {
  label: string; kind: string; value: string; display: string; statuses: string[]; readOnly: boolean; formula: boolean; changed: boolean
  need?: Need; miss?: boolean; onChange: (v: string) => void
}) {
  const lbl = (
    <span className={`ws-lbl${miss ? ' miss' : ''}`} style={changed ? { color: 'var(--ws-blue)' } : undefined}>
      {label}
      {need === 'need' && <span className="ws-need">필수</span>}
      {need === 'opt' && <span className="ws-need opt">선택</span>}
      {need === 'auto' && <span className="ws-need auto">자동</span>}
      {formula && <em>수식 · 시트에서 계산돼요</em>}{changed && !formula && <em style={{ color: 'var(--ws-blue)' }}>고침</em>}
    </span>
  )
  if (readOnly) {
    return (
      <label style={{ display: 'block' }}>
        {lbl}
        <div style={{ minHeight: 48, padding: '13px 16px', borderRadius: 14, background: 'var(--oc-fill)', color: display ? 'var(--oc-t2)' : 'var(--oc-t4)', fontSize: 15.5, lineHeight: 1.5, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>
          {display || '비어 있음'}
        </div>
      </label>
    )
  }
  if (kind === 'date' || kind === 'end_date') {
    const withTime = value.length > 10
    const ok = /^\d{4}-\d{2}-\d{2}/.test(value) || value === ''
    return (
      <label style={{ display: 'block' }}>
        {lbl}
        <div style={{ display: 'flex', gap: 8 }}>
          {ok ? (
            <input className="oc-field" type={withTime ? 'datetime-local' : 'date'} value={value} onChange={(e) => onChange(e.target.value)} style={{ flex: 1 }} />
          ) : (
            <input className="oc-field" value={value} onChange={(e) => onChange(e.target.value)} placeholder="예: 2026-12-24" style={{ flex: 1 }} />
          )}
          {value && <button type="button" className="oc-btn secondary sm oc-press" style={{ flex: 'none', width: 64, height: 52 }} onClick={() => onChange('')}>지우기</button>}
        </div>
      </label>
    )
  }
  if (kind === 'time') {
    const ok = /^\d{2}:\d{2}$/.test(value) || value === ''
    return (
      <label style={{ display: 'block' }}>
        {lbl}
        <input className="oc-field" type={ok ? 'time' : 'text'} value={value} onChange={(e) => onChange(e.target.value)} />
      </label>
    )
  }
  if (kind === 'status') {
    const opts = Array.from(new Set([...statuses, ...(value && !statuses.includes(value) ? [value] : [])]))
    return (
      <div>
        {lbl}
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
          {opts.map((s) => {
            const on = s === value
            const tone = statusTone(s)
            return (
              <button key={s} type="button" className="oc-press" onClick={() => onChange(on ? '' : s)}
                style={{ height: 38, padding: '0 14px', borderRadius: 12, border: on ? `1.5px solid ${tone.fg}` : '1.5px solid transparent', background: on ? tone.bg : 'var(--oc-fill)', color: on ? tone.fg : 'var(--oc-t2)', fontSize: 14.5, fontWeight: on ? 700 : 600, cursor: 'pointer' }}>
                {s}
              </button>
            )
          })}
        </div>
        <input className="oc-field" value={value} onChange={(e) => onChange(e.target.value)} placeholder="직접 쓰기" style={{ marginTop: 8, height: 44 }} />
      </div>
    )
  }
  const long = kind === 'notes' || kind === 'title' || value.length > 40 || value.includes('\n')
  return (
    <label style={{ display: 'block' }}>
      {lbl}
      {long
        ? <textarea className="ws-ta" value={value} onChange={(e) => onChange(e.target.value)} rows={kind === 'title' ? 2 : 3} style={kind === 'title' ? { minHeight: 64, fontWeight: 600 } : undefined} />
        : <input className="oc-field" value={value} onChange={(e) => onChange(e.target.value)} inputMode={kind === 'amount' ? 'decimal' : undefined} />}
    </label>
  )
}
