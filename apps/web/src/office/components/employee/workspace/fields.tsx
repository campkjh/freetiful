'use client'
/**
 * 워크스페이스 — 칸을 고치는 부품(261226 사장 "입력 최소화 · 사규관리처럼 세련되고 간편하게").
 *  · 체크 = 스위치 · 고르기 = 쓰던 값 메뉴 · 날짜 = 오늘/내일/다음 주/달력 · 글 = 그 줄에서 바로 적기
 *  · 어떤 부품을 쓸지는 서버가 준 칸 쓰임(uses)이 정한다 — 여기서 짐작하지 않는다
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import type { WsRow, WsSheet } from '@/office/lib/office-chat/workspace'
import { OFFICE_CSS, useOcClass } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { colName, dateParts, statusTone, timeText } from './wsKit'
import { dayToCell, dayValue, isDay, isFormula, isOn, noYear, useOf } from './cells'

export type CellOp = 'check' | 'choice' | 'day' | 'text' | 'auto'
/** 이 칸을 무엇으로 고치나 */
export function opOf(s: WsSheet, c: number): CellOp {
  const u = useOf(s, c)
  if (isDay(s, c)) return 'day'
  if (u?.use === 'check' || u?.use === 'choice' || u?.use === 'auto') return u.use
  return s.kinds[c] === 'status' ? 'choice' : 'text'
}
export function optionsOf(s: WsSheet, c: number): string[] {
  const u = useOf(s, c)
  return u?.use === 'choice' ? u.options : s.kinds[c] === 'status' ? s.statuses : []
}
/** 줄의 지금 상태를 말해 주는 고르기 칸(상태 · 단계 · 결과) — 목록 오른쪽 · 보드 · 거르기에서 먼저 쓴다 */
export function mainChoice(s: WsSheet): number {
  const all = s.headers.map((_, c) => c).filter((c) => opOf(s, c) === 'choice')
  return all.find((c) => s.kinds[c] === 'status') ?? all.find((c) => /상태|단계|진행|결과/.test(s.headers[c] ?? '')) ?? -1
}
export const checkPair = (s: WsSheet, c: number) => { const u = useOf(s, c); return u?.use === 'check' ? { on: u.on, off: u.off } : { on: 'O', off: '' } }

const DOW = ['일', '월', '화', '수', '목', '금', '토']
const pad = (n: number) => String(n).padStart(2, '0')
export const addDays = (ymd: string, n: number) => new Date(Date.parse(`${ymd.slice(0, 10)}T00:00:00Z`) + n * 86_400_000).toISOString().slice(0, 10)
/** '12월 26일 (토) 오후 1:00' — 올해가 아니면 연도까지 */
export function dayLabel(iso: string, today: string, short = false): string {
  const p = dateParts(iso), m = +iso.slice(5, 7), d = +iso.slice(8, 10)
  const y = p.y !== +today.slice(0, 4) ? (short ? `${String(p.y).slice(2)}.` : `${p.y}년 `) : ''
  const t = iso.length > 10 ? ` ${timeText(iso.slice(11, 16))}` : ''
  return short ? `${y}${m}.${d} (${p.dow})${t}` : `${y}${m}월 ${d}일 (${p.dow})${t}`
}
/** 화면에 보일 글 */
export function cellText(s: WsSheet, row: WsRow, c: number, today: string, short = false): string {
  const raw = (row.cells[c] ?? '').trim()
  if (!raw) return ''
  if (isDay(s, c)) {
    const iso = dayValue(s, row, c, today)
    if (iso && noYear(s, row, c)) return short ? `${+iso.slice(5, 7)}.${+iso.slice(8, 10)}` : `${+iso.slice(5, 7)}월 ${+iso.slice(8, 10)}일`
    return iso ? dayLabel(iso, today, short) : raw
  }
  return raw
}

/* ── 뜨는 판(메뉴 · 달력) — 누른 자리 옆에 뜬다 ─────────────────────────────── */
export function Pop({ at, width, onClose, children }: { at: DOMRect; width: number; onClose: () => void; children: ReactNode }) {
  const cls = useOcClass()
  const box = useRef<HTMLDivElement>(null)
  const [pos, setPos] = useState<{ left: number; top: number; up: boolean } | null>(null)
  useLayoutEffect(() => {
    const el = box.current
    if (!el) return
    const place = () => {
      const vw = window.innerWidth, vh = window.visualViewport?.height ?? window.innerHeight, h = el.offsetHeight
      const below = at.bottom + 6 + h <= vh - 12
      const top = below ? at.bottom + 6 : Math.max(12, Math.min(at.top - 6 - h, vh - 12 - h))
      setPos({ left: Math.max(12, Math.min(at.right - width, vw - width - 12)), top, up: !below })
    }
    place()
    const ro = new ResizeObserver(place)
    ro.observe(el)
    return () => ro.disconnect()
  }, [at, width])
  useEffect(() => {
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopPropagation(); onClose() } }
    window.addEventListener('keydown', key, true)
    return () => window.removeEventListener('keydown', key, true)
  }, [onClose])
  return createPortal(
    <div className={`${cls} wf-root`} style={{ position: 'fixed', inset: 0, zIndex: 220, background: 'transparent' }} data-pull-refresh-ignore
      onClick={(e) => { e.stopPropagation(); onClose() }} onPointerDown={(e) => e.stopPropagation()}>
      <style>{OFFICE_CSS}</style>
      <style>{FIELD_CSS}</style>
      <div ref={box} className="wf-pop" onClick={(e) => e.stopPropagation()}
        style={{ width, left: pos?.left ?? 0, top: pos?.top ?? 0, visibility: pos ? 'visible' : 'hidden', transformOrigin: pos?.up ? '80% 100%' : '80% 0%' }}>{children}</div>
    </div>,
    document.body,
  )
}

/** 고르기 — 쓰던 값 + 직접 쓰기 + 비우기 */
export function PickMenu({ at, label, value, options, onPick, onClose }: { at: DOMRect; label: string; value: string; options: string[]; onPick: (v: string) => void; onClose: () => void }) {
  const [q, setQ] = useState('')
  const [own, setOwn] = useState<string | null>(null)
  const all = value && !options.includes(value) ? [value, ...options] : options
  const list = q.trim() ? all.filter((o) => o.toLowerCase().includes(q.trim().toLowerCase())) : all
  const pick = (v: string) => { onPick(v); onClose() }
  return (
    <Pop at={at} width={236} onClose={onClose}>
      <div className="wf-pop-h">{label}</div>
      {own == null ? (
        <>
          {all.length > 10 && <input className="wf-in" value={q} onChange={(e) => setQ(e.target.value)} placeholder="찾기" aria-label="값 찾기" style={{ margin: '0 8px 6px', width: 'calc(100% - 16px)' }} />}
          <div className="wf-menu" role="listbox" aria-label={label}>
            {list.map((o) => (
              <button key={o} type="button" role="option" aria-selected={o === value} className={o === value ? 'on' : ''} onClick={() => pick(o)}>
                <span>{o}</span>{o === value && <TossIcon name="check" size={18} />}
              </button>
            ))}
            {!list.length && <p>{all.length ? '찾는 값이 없어요' : '아직 쓰던 값이 없어요'}</p>}
          </div>
          <div className="wf-pop-f">
            <button type="button" onClick={() => setOwn(q.trim())}>직접 쓰기</button>
            {!!value && <button type="button" onClick={() => pick('')}>비우기</button>}
          </div>
        </>
      ) : (
        <form onSubmit={(e) => { e.preventDefault(); if (own.trim()) pick(own.trim()) }} style={{ padding: '0 8px 8px' }}>
          <input className="wf-in" autoFocus value={own} onChange={(e) => setOwn(e.target.value)} placeholder="새 값" aria-label={`${label} 직접 쓰기`} maxLength={200} />
          <div className="wf-pop-b"><button type="button" onClick={() => setOwn(null)}>취소</button><button type="submit" className="pri" disabled={!own.trim()}>넣기</button></div>
        </form>
      )}
    </Pop>
  )
}

/** 날짜 고르기 — 오늘 · 내일 · 다음 주 · 달력(시각이 있던 칸은 시각도) */
export function DayMenu({ at, label, value, today, withTime, onPick, onClose }: { at: DOMRect; label: string; value: string | null; today: string; withTime: boolean; onPick: (iso: string) => void; onClose: () => void }) {
  const cur = value?.slice(0, 10) ?? null
  const [ym, setYm] = useState((cur ?? today).slice(0, 7))
  const [time, setTime] = useState(value && value.length > 10 ? value.slice(11, 16) : '')
  const y = +ym.slice(0, 4), m = +ym.slice(5, 7)
  const first = new Date(Date.UTC(y, m - 1, 1)).getUTCDay(), last = new Date(Date.UTC(y, m, 0)).getUTCDate()
  const go = (n: number) => { const d = new Date(Date.UTC(y, m - 1 + n, 1)); setYm(`${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}`) }
  const pick = (d: string) => { onPick(d && withTime && time ? `${d}T${time}` : d); onClose() }
  return (
    <Pop at={at} width={300} onClose={onClose}>
      <div className="wf-pop-h">{label}</div>
      <div className="wf-quick">
        {([['오늘', 0], ['내일', 1], ['다음 주', 7]] as const).map(([t, n]) => <button key={t} type="button" className={cur === addDays(today, n) ? 'on' : ''} onClick={() => pick(addDays(today, n))}>{t}</button>)}
      </div>
      <div className="wf-cal-h">
        <button type="button" aria-label="이전 달" onClick={() => go(-1)}><TossIcon name="back" size={16} /></button>
        <b>{y !== +today.slice(0, 4) ? `${y}년 ` : ''}{m}월</b>
        <button type="button" aria-label="다음 달" onClick={() => go(1)}><TossIcon name="arrowRight" size={16} /></button>
      </div>
      <div className="wf-cal">
        {DOW.map((d) => <i key={d}>{d}</i>)}
        {Array.from({ length: first }, (_, i) => <span key={`b${i}`} />)}
        {Array.from({ length: last }, (_, i) => {
          const d = `${ym}-${pad(i + 1)}`
          return <button key={d} type="button" className={d === cur ? 'on' : d === today ? 'today' : ''} aria-pressed={d === cur} onClick={() => pick(d)}>{i + 1}</button>
        })}
      </div>
      {withTime && (
        <label className="wf-time">시각
          <input type="time" value={time} onChange={(e) => setTime(e.target.value)} />
          <button type="button" disabled={!cur || !time || value?.slice(11, 16) === time} onClick={() => cur && pick(cur)}>적용</button>
        </label>
      )}
      {!!value && <div className="wf-pop-f"><button type="button" onClick={() => { onPick(''); onClose() }}>비우기</button></div>}
    </Pop>
  )
}

export function Switch({ on, label, disabled, onToggle }: { on: boolean; label: string; disabled?: boolean; onToggle?: () => void }) {
  return <button type="button" role="switch" aria-checked={on} aria-label={label} disabled={disabled} className={`wf-sw${on ? ' on' : ''}`} onClick={onToggle}><i /></button>
}

/** 고르기·날짜를 어디서든(목록 · 표 · 상세) 같은 판으로 연다 */
export function useCellMenu(today: string) {
  const [open, setOpen] = useState<null | { at: DOMRect; sheet: WsSheet; row: WsRow; c: number; put: (v: string) => void }>(null)
  const close = useCallback(() => setOpen(null), [])
  const show = useCallback((el: Element, sheet: WsSheet, row: WsRow, c: number, put: (v: string) => void) => setOpen({ at: el.getBoundingClientRect(), sheet, row, c, put }), [])
  const node = open && (opOf(open.sheet, open.c) === 'day'
    ? <DayMenu at={open.at} label={colName(open.sheet, open.c)} value={dayValue(open.sheet, open.row, open.c, today)} today={today}
        withTime={/\d{1,2}:\d{2}/.test(open.row.cells[open.c] ?? '') || open.sheet.rows.slice(0, 40).some((r) => (r.d?.[open.c]?.length ?? 0) > 10)}
        onPick={(iso) => open.put(iso ? dayToCell(open.sheet, open.c, iso, null) : '')} onClose={close} />
    : <PickMenu at={open.at} label={colName(open.sheet, open.c)} value={(open.row.cells[open.c] ?? '').trim()} options={optionsOf(open.sheet, open.c)} onPick={open.put} onClose={close} />)
  return { show, node }
}
export type ShowMenu = ReturnType<typeof useCellMenu>['show']

/** 칸 한 줄 — 이름 왼쪽 · 값 오른쪽(긴 글은 아래로) */
export function FieldLine({ sheet, row, c, today, readOnly, need, miss, put, menu }: {
  sheet: WsSheet; row: WsRow; c: number; today: string; readOnly: boolean; need?: boolean; miss?: boolean
  put: (c: number, v: string) => void; menu: ShowMenu
}) {
  const raw = row.cells[c] ?? ''
  const op = opOf(sheet, c)
  const locked = readOnly || isFormula(sheet, row.r, c)
  const [draft, setDraft] = useState<string | null>(null)
  const name = colName(sheet, c)
  const text = cellText(sheet, row, c, today)
  const label = <span className="wf-l">{name.replace(/\s*\n\s*/g, ' ')}{need && <em className={miss ? 'miss' : ''}>필수</em>}</span>
  if (op === 'check') {
    const p = checkPair(sheet, c), on = isOn(sheet, c, raw)
    // 체크 칸에 다른 말이 적혀 있으면(예: '보류') 그 말도 보여 준다
    const odd = raw.trim() && !on && raw.trim() !== p.off && !/^(false|x)$/i.test(raw.trim()) ? raw.trim() : ''
    return (
      <div className="wf" onClick={() => !locked && put(c, on ? p.off : p.on)} style={locked ? undefined : { cursor: 'pointer' }}>
        {label}<span className="wf-v">{odd}</span>
        <span style={{ display: 'flex' }} onClick={(e) => e.stopPropagation()}><Switch on={on} label={name} disabled={locked} onToggle={() => put(c, on ? p.off : p.on)} /></span>
      </div>
    )
  }
  if (op === 'choice' || op === 'day') {
    const tone = op === 'choice' && sheet.kinds[c] === 'status' && text ? statusTone(text).fg : undefined
    return (
      <button type="button" className="wf" disabled={locked} onClick={(e) => menu(e.currentTarget, sheet, row, c, (v) => put(c, v))}>
        {label}<span className={`wf-v${text ? '' : ' nil'}`} style={tone ? { color: tone } : undefined}>{text || (locked ? '없음' : '고르기')}</span>
        {!locked && <TossIcon name="arrowDown" size={16} color="var(--oc-t4)" className="wf-ch" />}
      </button>
    )
  }
  if (draft != null) {
    const done = () => { if (draft.trim() !== raw.trim()) put(c, draft.trim()); setDraft(null) }
    const long = draft.length > 24 || draft.includes('\n') || sheet.kinds[c] === 'notes'
    return (
      <div className="wf edit">
        {label}
        <textarea className="wf-in" autoFocus rows={long ? 4 : 1} value={draft} aria-label={name} maxLength={5000}
          onFocus={(e) => e.currentTarget.setSelectionRange(e.currentTarget.value.length, e.currentTarget.value.length)}
          inputMode={useOf(sheet, c)?.use === 'phone' ? 'tel' : sheet.kinds[c] === 'amount' ? 'decimal' : undefined}
          onChange={(e) => setDraft(e.target.value)} onBlur={done}
          onKeyDown={(e) => {
            if (e.key === 'Escape') { e.stopPropagation(); setDraft(null) }
            if (e.key === 'Enter' && !e.nativeEvent.isComposing && (!long || e.metaKey || e.ctrlKey)) { e.preventDefault(); e.currentTarget.blur() }
          }} />
      </div>
    )
  }
  const stack = text.length > 22 || text.includes('\n')
  const link = useOf(sheet, c)?.use === 'link' && /^https?:\/\//.test(text)
  return (
    <div className={`wf${stack ? ' stack' : ''}`} role={locked ? undefined : 'button'} tabIndex={locked ? undefined : 0} style={locked ? undefined : { cursor: 'text' }}
      onClick={() => { if (!locked && !window.getSelection()?.toString()) setDraft(raw) }} onKeyDown={(e) => { if (!locked && e.key === 'Enter' && e.target === e.currentTarget) { e.preventDefault(); setDraft(raw) } }}>
      {label}<span className={`wf-v${text ? '' : ' nil'}`}>{text || (locked ? '없음' : '적기')}</span>
      {link && <a href={text} target="_blank" rel="noopener noreferrer" onClick={(e) => e.stopPropagation()} aria-label="링크 열기" className="wf-ch"><TossIcon name="link" size={17} /></a>}
    </div>
  )
}

export const FIELD_CSS = `
.oc-root { --ws-blue: #3180F7; --ws-blue-soft: #EDF4FF; --ws-line: #EEF0F3; }
.oc-root.oc-night { --ws-blue-soft: #1A2C47; --ws-line: #262D38; }
.oc-root .wf { width: 100%; min-height: 54px; display: flex; align-items: center; gap: 12px; padding: 8px 0; border: 0; border-bottom: 1px solid var(--ws-line); background: none; text-align: left; font-size: 16px; line-height: 1.45; color: var(--oc-t1); -webkit-tap-highlight-color: transparent; outline: none; }
.oc-root button.wf { cursor: pointer; }
.oc-root button.wf:disabled { cursor: default; opacity: 1; }
.wf:focus-visible { box-shadow: inset 0 -2px 0 var(--ws-blue); }
.wf:last-child { border-bottom: 0; }
.wf-l { flex: none; max-width: 46%; font-size: 15px; font-weight: 500; color: var(--oc-t3); word-break: keep-all; overflow-wrap: anywhere; }
.wf-l em { margin-left: 6px; font-style: normal; font-size: 12px; font-weight: 600; color: var(--ws-blue); }
.wf-l em.miss { color: var(--oc-red); }
.wf-v { flex: 1; min-width: 0; text-align: right; font-weight: 600; white-space: pre-wrap; overflow-wrap: anywhere; }
.wf-v.nil { color: var(--oc-t4); font-weight: 500; }
.wf-ch { margin-left: -6px; }
.wf.stack, .wf.edit { flex-direction: column; align-items: stretch; gap: 5px; padding: 13px 0; }
.wf.stack .wf-l, .wf.edit .wf-l { max-width: 100%; }
.wf.stack .wf-v { text-align: left; font-weight: 500; line-height: 1.55; }
.oc-root .wf-in { width: 100%; min-height: 44px; padding: 10px 13px; border: 1.5px solid transparent; border-radius: 12px; background: var(--oc-input); color: var(--oc-t1); font-size: 16px; font-weight: 500; line-height: 1.45; outline: none; resize: none; caret-color: var(--ws-blue); display: block; }
.oc-root .wf-in:focus { border-color: var(--ws-blue); background: var(--oc-card); }
.oc-root .wf-sw { flex: none; position: relative; width: 50px; height: 30px; padding: 0; border: 0; border-radius: 15px; background: var(--oc-fill2); cursor: pointer; transition: background-color .2s ease; }
.wf-sw i { position: absolute; left: 3px; top: 3px; width: 24px; height: 24px; border-radius: 12px; background: #fff; box-shadow: 0 1px 3px rgba(0,0,0,.18); transition: transform .24s cubic-bezier(.3,1.3,.5,1); }
.oc-root .wf-sw.on { background: var(--ws-blue); }
.wf-sw.on i { transform: translateX(20px); }
.wf-sw:disabled { opacity: .5; cursor: default; }
.wf-pop { position: absolute; max-height: min(460px, calc(100dvh - 24px)); display: flex; flex-direction: column; overflow: hidden auto; border-radius: 18px; background: var(--oc-card-raise); box-shadow: 0 12px 40px rgba(0,0,0,.18), 0 0 0 1px rgba(0,0,0,.04); animation: wfPop .2s cubic-bezier(.2,1.1,.4,1) both; }
.oc-night .wf-pop { box-shadow: 0 14px 44px rgba(0,0,0,.6), 0 0 0 1px var(--oc-line2); }
@keyframes wfPop { from { opacity: 0; transform: scale(.94); } to { opacity: 1; transform: none; } }
.wf-pop-h { padding: 14px 16px 8px; font-size: 13px; font-weight: 600; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: none; }
.wf-menu { overflow-y: auto; padding: 0 8px 6px; min-height: 0; }
.wf-menu p { margin: 0; padding: 8px 8px 12px; font-size: 14.5px; color: var(--oc-t3); }
.oc-root .wf-menu button { width: 100%; min-height: 44px; display: flex; align-items: center; gap: 8px; padding: 9px 8px; border: 0; border-radius: 10px; background: none; font-size: 16px; font-weight: 500; color: var(--oc-t1); text-align: left; cursor: pointer; }
.wf-menu button span { flex: 1; min-width: 0; overflow-wrap: anywhere; }
.oc-root .wf-menu button.on { color: var(--ws-blue); font-weight: 700; }
.wf-pop-f { flex: none; display: flex; justify-content: space-between; padding: 6px 8px 8px; border-top: 1px solid var(--ws-line); }
.oc-root .wf-pop-f button { height: 38px; padding: 0 8px; border: 0; background: none; font-size: 14.5px; font-weight: 600; color: var(--oc-t2); cursor: pointer; border-radius: 10px; }
.wf-pop-b { display: flex; gap: 8px; margin-top: 8px; }
.oc-root .wf-pop-b button { flex: 1; height: 42px; border: 0; border-radius: 12px; background: #E8F3FF; color: #2272EB; font-size: 15px; font-weight: 600; cursor: pointer; }
.oc-root.oc-night .wf-pop-b button { background: #1A2C47; color: #8AB8FF; }
.oc-root .wf-pop-b button.pri { background: #3182F6; color: #fff; }
.wf-pop-b button:disabled { opacity: .45; }
.wf-quick { display: flex; gap: 6px; padding: 0 14px 6px; }
.oc-root .wf-quick button { flex: 1; height: 38px; border: 0; border-radius: 11px; background: var(--oc-fill); color: var(--oc-t1); font-size: 14.5px; font-weight: 600; cursor: pointer; }
.oc-root .wf-quick button.on { background: var(--ws-blue-soft); color: var(--ws-blue); }
.wf-cal-h { display: flex; align-items: center; justify-content: space-between; padding: 4px 10px 0; }
.wf-cal-h b { font-size: 15.5px; font-weight: 700; }
.oc-root .wf-cal-h button { width: 38px; height: 38px; border: 0; background: none; color: var(--oc-t3); display: flex; align-items: center; justify-content: center; cursor: pointer; }
.wf-cal { display: grid; grid-template-columns: repeat(7, 1fr); padding: 0 12px 12px; justify-items: center; }
.wf-cal i { height: 28px; font-style: normal; font-size: 12px; font-weight: 500; color: var(--oc-t4); line-height: 28px; }
.oc-root .wf-cal button { width: 37px; height: 37px; border: 0; border-radius: 19px; background: none; font-size: 15px; font-weight: 500; color: var(--oc-t1); font-variant-numeric: tabular-nums; cursor: pointer; }
.oc-root .wf-cal button.today { color: var(--ws-blue); font-weight: 700; }
.oc-root .wf-cal button.on { background: var(--ws-blue); color: #fff; font-weight: 700; }
.wf-time { display: flex; align-items: center; gap: 10px; padding: 8px 16px 12px; border-top: 1px solid var(--ws-line); font-size: 14.5px; font-weight: 500; color: var(--oc-t3); }
.oc-root .wf-time input { flex: 1; min-width: 0; height: 38px; padding: 0 10px; border: 0; border-radius: 10px; background: var(--oc-input); font-size: 16px; font-weight: 600; color: var(--oc-t1); outline: none; }
.oc-root .wf-time button { height: 38px; padding: 0 6px; border: 0; background: none; font-size: 15px; font-weight: 700; color: var(--ws-blue); cursor: pointer; }
.wf-time button:disabled { opacity: .35; }
@media (hover: hover) { .oc-root .wf-menu button:hover, .oc-root .wf-pop-f button:hover { background: var(--oc-fill); } .oc-root .wf-cal button:not(.on):hover { background: var(--oc-fill); } }
@media (prefers-reduced-motion: reduce) { .wf-pop, .wf-sw i { animation: none; transition: none; } }
`
