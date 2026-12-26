'use client'
/**
 * 워크스페이스 — 줄 하나(261226 사장 "핸드폰에서 조작하기 힘들다 · 입력 최소화").
 *  · RowDetail = 제목 · 전화/문자 · 누르면 바로 저장되는 칸들. 저장 단추가 없다. 빈 글 칸은 '빈 칸 N개 더 적기' 로 접는다.
 *  · HomeRow = 홈 · 캘린더에서 누른 줄. 큰 시트를 받지 않고 그 줄만 읽어 아래 시트(폰)나 오른쪽 판(PC)으로 연다.
 *  · NewRow = 새 줄. 꼭 필요한 칸과 고르는 칸만 먼저 보이고 나머지는 접는다. 순번은 저절로 매긴다.
 */
import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react'
import { toast } from 'sonner'
import { wsApi, type WsFile, type WsRow, type WsSheet } from '@/office/lib/office-chat/workspace'
import { OcSheet } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { FIELD_CSS, FieldLine, Pop, opOf, useCellMenu } from './fields'
import { colName, rowSummary, statusTone } from './wsKit'
import { isDay, phonesOf, shownCols, useCellSave, useOf, type CellSave } from './cells'

function Head({ kicker, title, actions }: { kicker: string; title: string; actions?: ReactNode }) {
  return (
    <div className="wr-h">
      <div><small>{kicker}</small><b>{title}</b></div>
      {actions}
    </div>
  )
}

/** 줄 하나 보고 고치기 */
export function RowDetail({ file, sheet, row, save, today, side, onOpenSheet, onDeleted, onClose, canDelete }: {
  file: WsFile; sheet: WsSheet; row: WsRow; save: CellSave; today: string; side?: boolean; canDelete: boolean
  onOpenSheet?: () => void; onDeleted: () => void; onClose: () => void
}) {
  const { show, node } = useCellMenu(today)
  const [more, setMore] = useState(false)
  const [ask, setAsk] = useState(false)
  const [busy, setBusy] = useState(false)
  const cols = useMemo(() => shownCols(sheet), [sheet])
  const s = rowSummary(sheet, row)
  const val = (c: number) => (row.cells[c] ?? '').trim()
  const auto = cols.find((c) => opOf(sheet, c) === 'auto')
  const quick = cols.filter((c) => ['check', 'choice', 'day'].includes(opOf(sheet, c)))
  const texts = cols.filter((c) => opOf(sheet, c) === 'text')
  const blank = texts.filter((c) => !val(c)).length
  const phones = useMemo(() => phonesOf(sheet, row.cells), [sheet, row])
  const [dial, setDial] = useState<{ at: DOMRect; how: 'tel' | 'sms' | 'copy' } | null>(null)
  const closeDial = useCallback(() => setDial(null), [])
  const ring = (how: 'tel' | 'sms' | 'copy', tel: string) => {
    if (how !== 'copy') { window.location.href = `${how}:${tel}`; return }
    void navigator.clipboard?.writeText(tel).then(() => toast.success('번호를 복사했어요'), () => toast.error('복사하지 못했어요'))
  }
  const dialBtn = (how: 'tel' | 'sms' | 'copy', icon: 'phone' | 'chat' | 'copy', label: string) => (
    <button type="button" aria-haspopup={phones.length > 1 ? 'menu' : undefined} onClick={(e) => (phones.length > 1 ? setDial({ at: e.currentTarget.getBoundingClientRect(), how }) : ring(how, phones[0].tel))}><TossIcon name={icon} size={18} />{label}</button>
  )
  const put = (c: number, v: string) => save.put({ fileId: file.id, sheet, row, c, v })
  const line = (c: number) => <FieldLine key={c} sheet={sheet} row={row} c={c} today={today} readOnly={false} put={put} menu={show} />

  const remove = async () => {
    setBusy(true)
    const r = await wsApi.rowDelete(file.id, sheet.name, row.r, row.cells)
    setBusy(false)
    if (r.data?.ok) { toast.success('줄을 지웠어요'); onDeleted(); onClose(); return }
    setAsk(false)
    toast.error(r.data?.code === 'CONFLICT' ? '다른 분이 방금 고쳐서 지우지 않았어요 — 다시 확인해 주세요' : r.data?.error ?? '지우지 못했어요')
    if (r.data?.code === 'CONFLICT') { onDeleted(); onClose() }
  }

  return (
    <div className="wr">
      <Head kicker={[sheet.name, auto != null && val(auto) ? `${val(auto)}번` : null].filter(Boolean).join(' · ')} title={s.title || `${row.r}행`}
        actions={<>
          {onOpenSheet && <button type="button" className="oc-ibtn" aria-label="시트 전체 보기" onClick={onOpenSheet}><TossIcon name="listLines" size={21} /></button>}
          <a className="oc-ibtn" aria-label="구글 시트로 열기" href={file.url} target="_blank" rel="noopener noreferrer"><TossIcon name="share" size={20} /></a>
          {side && <button type="button" className="oc-ibtn" aria-label="닫기" onClick={onClose}><TossIcon name="close" size={20} /></button>}
        </>} />
      {phones.length > 0 && (
        <div className="wr-tel">
          {side ? dialBtn('copy', 'copy', '번호 복사') : <>{dialBtn('tel', 'phone', '전화')}{dialBtn('sms', 'chat', '문자')}</>}
        </div>
      )}
      {dial && (
        <Pop at={dial.at} width={Math.max(248, Math.min(320, dial.at.width))} onClose={closeDial}>
          <div className="wf-menu" role="menu" aria-label="번호 고르기" style={{ paddingTop: 8 }}>
            {phones.map((p) => <button key={p.tel} type="button" role="menuitem" onClick={() => { closeDial(); ring(dial.how, p.tel) }}><span>{p.who || p.no}</span>{p.who && <small>{p.no}</small>}</button>)}
          </div>
        </Pop>
      )}
      {quick.length > 0 && <div className="wr-g">{quick.map(line)}</div>}
      {quick.length > 0 && texts.length > 0 && <div className="wr-gap" />}
      <div className="wr-g">{(more ? texts : texts.filter(val)).map(line)}</div>
      {!more && blank > 0 && <button type="button" className="wr-more" onClick={() => setMore(true)}>빈 칸 {blank}개 더 적기<TossIcon name="arrowDown" size={16} /></button>}
      <div className={`wr-f${side ? ' side' : ''}`}>
        {canDelete && !ask && <button type="button" className="ws-del-ibtn" style={{ color: 'var(--oc-t3)', height: 48 }} aria-label="줄 지우기" onClick={() => setAsk(true)}><TossIcon name="bin" size={23} /></button>}
        {ask
          ? <><button type="button" className="wr-b sub" disabled={busy} onClick={() => setAsk(false)}>취소</button><button type="button" className="wr-b del" disabled={busy} onClick={() => void remove()}>{busy ? '지우는 중' : '이 줄 지우기'}</button></>
          : !side && <button type="button" className="wr-b sub" onClick={onClose}>닫기</button>}
      </div>
      {node}
    </div>
  )
}

/** 홈 · 캘린더에서 누른 줄 — 그 줄만 읽어 바로 연다 */
export function HomeRow({ at, today, side, onOpenSheet, onChanged, onClose }: {
  at: { file_id: string; sheet: string; r: number; title: string; sub?: string }; today: string; side?: boolean
  onOpenSheet: (file: WsFile, sheet: string) => void; onChanged: () => void; onClose: () => void
}) {
  const [got, setGot] = useState<null | { file: WsFile; sheet: WsSheet; limited: boolean }>(null)
  const [err, setErr] = useState<string | null>(null)
  const load = useCallback(async () => {
    const r = await wsApi.row(at.file_id, at.sheet, at.r)
    if (r.data?.ok) { setErr(null); setGot({ file: r.data.file, sheet: r.data.sheet, limited: r.data.limited }) }
    else setErr(r.data?.code === 'FORBIDDEN' ? '이 줄은 볼 수 없어요' : r.data?.code === 'NOT_FOUND' ? '줄이 옮겨졌거나 지워졌어요' : r.data?.error ?? '불러오지 못했어요')
  }, [at.file_id, at.sheet, at.r])
  useEffect(() => { void load() }, [load]) // eslint-disable-line react-hooks/set-state-in-effect -- 서버에서 읽기
  const save = useCellSave({
    onRow: useCallback((_f: string, _s: string, row: WsRow) => { setGot((g) => g && { ...g, sheet: { ...g.sheet, rows: [row] } }); onChanged() }, [onChanged]),
    onReload: useCallback(() => { void load() }, [load]),
  })
  const row = got?.sheet.rows[0]
  const body = (close: () => void) => (
    <>
      <style>{FIELD_CSS}</style><style>{ROW_CSS}</style>
      {got && row
        ? <RowDetail file={got.file} sheet={got.sheet} row={row} save={save} today={today} side={side} canDelete={!got.limited}
            onOpenSheet={() => onOpenSheet(got.file, got.sheet.name)} onDeleted={onChanged} onClose={close} />
        : (
          <div className="wr">
            <Head kicker={at.sheet} title={at.title} actions={side ? <button type="button" className="oc-ibtn" aria-label="닫기" onClick={close}><TossIcon name="close" size={20} /></button> : undefined} />
            {err
              ? <div className="wr-err"><p>{err}</p><button type="button" className="wr-b sub" onClick={() => { setErr(null); void load() }}>다시 불러오기</button></div>
              : [0, 1, 2, 3, 4].map((i) => <div key={i} className="oc-skel" style={{ height: 20, borderRadius: 7, margin: '17px 0', width: `${[100, 84, 92, 70, 88][i]}%` }} />)}
          </div>
        )}
    </>
  )
  return side ? body(onClose) : <OcSheet onClose={onClose} z={140}>{body}</OcSheet>
}

/* ── 새 줄 ───────────────────────────────────────────────────────────────── */
const AUTO_HEAD = /^(순번|번호|연번|no\.?|#|id)$/i

function newRules(sheet: WsSheet) {
  const cols = shownCols(sheet)
  const auto: Record<number, string> = {}
  for (const c of cols) {
    const h = (sheet.headers[c] ?? '').replace(/\s+/g, '')
    if (useOf(sheet, c)?.use !== 'auto' && !AUTO_HEAD.test(h)) continue
    if (/^id$/i.test(h)) { auto[c] = `ws${Date.now().toString(36)}${Math.random().toString(36).slice(2, 5)}`; continue }
    const nums = sheet.rows.map((r) => Number(String(r.cells[c] ?? '').trim() || NaN)).filter((n) => Number.isInteger(n) && n >= 0)
    auto[c] = String(nums.length ? Math.max(...nums) + 1 : sheet.rows.length + 1)
  }
  const kind = (k: string) => cols.find((c) => sheet.kinds[c] === k && !(c in auto))
  const title = kind('title') ?? cols.find((c) => !(c in auto) && opOf(sheet, c) === 'text')
  const need = [title, kind('date')].filter((c): c is number => c != null)
  // 시트 끝의 빈 줄(순번만 매겨 둔 배정표 줄) 중 첫 줄을 채운다 · 없으면 맨 아래에 붙인다
  const empty = (r: WsRow) => r.cells.every((v, c) => c in auto || !String(v ?? '').trim() || /^false$/i.test(String(v).trim()))
  let last = -1
  sheet.rows.forEach((r, i) => { if (!empty(r)) last = i })
  const blank = sheet.rows.slice(last + 1).find(empty) ?? null
  return { cols, auto, need, blank }
}

export function NewRow({ fileId, sheet, today, side, preset, kicker, title = '새 줄', addedText, onSaved, onClose }: {
  fileId: string; sheet: WsSheet; today: string; side?: boolean; preset?: Record<number, string>; kicker?: string; title?: string; addedText?: string
  onSaved: (row: WsRow) => void; onClose: () => void
}) {
  const [rules] = useState(() => newRules(sheet))
  const [draft, setDraft] = useState<Record<number, string>>(() => ({ ...preset }))
  const [more, setMore] = useState(false)
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const { show, node } = useCellMenu(today)
  const { cols, auto, need, blank } = rules
  const row: WsRow = {
    r: 0, cells: sheet.headers.map((_, c) => draft[c] ?? ''),
    d: Object.fromEntries(Object.entries(draft).filter(([c, v]) => v && isDay(sheet, Number(c)) && /^\d{4}-\d{2}-\d{2}/.test(v))),
  }
  const first = cols.filter((c) => !(c in auto) && (need.includes(c) || ['choice', 'day'].includes(opOf(sheet, c)) || useOf(sheet, c)?.use === 'phone'))
  first.sort((a, b) => Number(need.includes(b)) - Number(need.includes(a)))
  const rest = cols.filter((c) => !(c in auto) && !first.includes(c))
  const line = (c: number) => <FieldLine key={c} sheet={sheet} row={row} c={c} today={today} readOnly={false} need={need.includes(c)} miss={tried && !draft[c]?.trim()}
    put={(i, v) => setDraft((d) => ({ ...d, [i]: v }))} menu={show} />

  const add = async (close: () => void) => {
    if (busy) return
    const miss = need.filter((c) => !draft[c]?.trim())
    if (miss.length) { setTried(true); toast.error(`${miss.map((c) => colName(sheet, c)).join(', ')} 칸을 채워 주세요`); return }
    const cells = Object.entries(draft).filter(([, v]) => v.trim()).map(([c, v]) => ({ c: Number(c), v: v.trim() }))
    setBusy(true)
    const done = (r: WsRow) => { onSaved(r); toast.success(addedText ?? '구글 시트에 넣었어요'); close() }
    if (blank) {
      // 그 줄에 매겨 둔 순번은 그대로 두고, 그새 누가 채웠으면(CONFLICT) 아래에서 다음 순번으로 맨 끝에 붙인다
      const nums = Object.entries(auto).map(([c, v]) => ({ c: Number(c), v })).filter((x) => !String(blank.cells[x.c] ?? '').trim())
      const f = await wsApi.rowSave(fileId, sheet.name, blank.r, [...cells, ...nums].map((x) => ({ ...x, expect: String(blank.cells[x.c] ?? '') })))
      if (f.data?.ok && f.data.row) { setBusy(false); done(f.data.row); return }
      if (f.data?.code !== 'CONFLICT') { setBusy(false); toast.error(f.data?.error ?? '추가하지 못했어요'); return }
    }
    const r = await wsApi.rowAdd(fileId, sheet.name, [...cells, ...Object.entries(auto).map(([c, v]) => ({ c: Number(c), v }))])
    setBusy(false)
    if (r.data?.ok && r.data.row) done(r.data.row)
    else toast.error(r.data?.error ?? '추가하지 못했어요')
  }

  const body = (close: () => void) => (
    <>
      <style>{FIELD_CSS}</style><style>{ROW_CSS}</style>
      <div className="wr">
        <Head kicker={kicker ?? sheet.name} title={title} actions={side ? <button type="button" className="oc-ibtn" aria-label="닫기" onClick={close}><TossIcon name="close" size={20} /></button> : undefined} />
        <div className="wr-g">{first.map(line)}{more && rest.map(line)}</div>
        {!more && rest.length > 0 && <button type="button" className="wr-more" onClick={() => setMore(true)}>{rest.length}칸 더 적기<TossIcon name="arrowDown" size={16} /></button>}
        <div className="wr-f">
          <button type="button" className="wr-b sub" onClick={close}>닫기</button>
          <button type="button" className="wr-b" disabled={busy} onClick={() => void add(close)}>{busy ? '넣는 중' : '추가'}</button>
        </div>
        {node}
      </div>
    </>
  )
  return side ? body(onClose) : <OcSheet onClose={onClose} z={140}>{body}</OcSheet>
}

/** 상태 글자(알약 없이) — 목록 오른쪽 */
export function StatusText({ s }: { s: string }) {
  const t = statusTone(s)
  return <span className="wr-st" style={{ color: t.fg.includes('t2') ? 'var(--oc-t3)' : t.fg }}>{s}</span>
}

export const ROW_CSS = `
.wr-h { display: flex; align-items: flex-start; gap: 2px; padding-bottom: 8px; }
.wr-h > div { flex: 1; min-width: 0; padding-right: 8px; }
.wr-h small { display: block; font-size: 13px; font-weight: 500; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.wr-h b { display: block; margin-top: 3px; font-size: 20px; font-weight: 700; line-height: 1.35; letter-spacing: -0.4px; overflow-wrap: anywhere; }
.oc-root .wr-h .oc-ibtn { color: var(--oc-t3); margin: -2px 0 0; }
.wr-h .oc-ibtn:last-child { margin-right: -9px !important; }
.wr-tel { display: flex; gap: 8px; padding: 6px 0 10px; }
.oc-root .wr-tel a, .oc-root .wr-tel button { flex: 1; height: 44px; display: flex; align-items: center; justify-content: center; gap: 6px; border: 0; border-radius: 13px; background: #E8F3FF; color: #2272EB; font-size: 15.5px; font-weight: 600; text-decoration: none; cursor: pointer; }
.oc-root.oc-night .wr-tel a, .oc-root.oc-night .wr-tel button { background: #1A2C47; color: #8AB8FF; }
.wr-gap { height: 10px; margin: 0 -20px; background: var(--oc-sub); }
.oc-night .wr-gap { background: var(--oc-line2); height: 1px; }
.oc-root .wr-more { width: 100%; height: 50px; display: flex; align-items: center; justify-content: center; gap: 4px; border: 0; border-top: 1px solid var(--ws-line); background: none; color: var(--oc-t3); font-size: 15px; font-weight: 600; cursor: pointer; }
.wr-f { display: flex; gap: 8px; align-items: center; position: sticky; bottom: calc(-20px - env(safe-area-inset-bottom, 0px)); z-index: 2; margin: 8px 0 calc(-20px - env(safe-area-inset-bottom, 0px)); padding: 12px 0 calc(20px + env(safe-area-inset-bottom, 0px)); background: linear-gradient(to top, var(--oc-card) 82%, transparent); }
.wr-f.side { justify-content: flex-start; }
.oc-root .wr-b { flex: 1; height: 48px; border: 0; border-radius: 14px; background: #3182F6; color: #FFFFFF; font-size: 17px; font-weight: 600; cursor: pointer; transition: transform .12s ease; }
.wr-b:active:not(:disabled) { transform: scale(.98); }
.wr-b:disabled { opacity: .5; }
.oc-root .wr-b.sub { background: #E8F3FF; color: #2272EB; }
.oc-root.oc-night .wr-b.sub { background: #1A2C47; color: #8AB8FF; }
.oc-root .wr-b.del { background: var(--oc-red); color: #FFFFFF; }
.wr-err { padding: 28px 0 8px; text-align: center; }
.wr-err p { margin: 0 0 18px; font-size: 15.5px; color: var(--oc-t2); }
.oc-root .wr-err .wr-b { width: 100%; }
.wr-st { flex: none; max-width: 110px; font-size: 14.5px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
`
