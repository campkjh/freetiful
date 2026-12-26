'use client'

/**
 * 서랍 '노션' 탭 = 회사 판(261208 사장 — 원라인 QA 보드 자리).
 *  "채팅방 내용을 분석해서 어떤 사람이 해야 하는 일들을 todo 리스트로 · 횡스크롤 말고 그냥 리스트 · 요청 진행중 완료 섹션 · 이사별(CEO COO CTO CMO CPO 본부장)"
 *  "회사 현황 · 타임라인 · 각 이사진이 어떤 것들을 진행해 왔는지 히스토리"
 *
 * 위 = [할 일 | 회사 현황 | 타임라인 | 기여도] 칸 바꾸기.
 *  · 할 일 = 이사 칩(전체·CEO·COO·…·기타, 열린 일 수) → 이사를 고르면 그 사람 카드(지금까지 해 온 일) → 요청 / 진행중 / 완료 세로 목록(완료는 8개 + 더 보기).
 *    줄을 누르면 시트(내용·근거 원문·상태 바꾸기·고치기·지우기).
 *  · 회사 현황 = 요약 · 영역별 카드 · 숫자 · 이사진 한 줄씩(누르면 그 이사 할 일로).
 *  · 타임라인 = 달별(최근 먼저) 사건.
 *  · 기여도 = 이사진별 그래프·성과지표·인력금(ContribView, overview.contrib).
 * 아래 떠 있는 단추 = 가운데 'AI로 정리'(마지막으로 읽은 뒤 새 글을 읽어 할 일·상태·사건을 더한다) · 오른쪽 '+'(할 일 넣기). 앱은 네이티브 유리로 그린다.
 * 서버 = board-server.ts(board_get · todo_save · todo_set · todo_delete · board_analyze).
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import { KSheet, Spinner, TossIcon, useKToast } from '../chat/chatKit'
import { ContribView, type Contrib } from './ContribView'

type Status = 'requested' | 'in_progress' | 'done' | 'dropped'
type Todo = {
  id: string; exec_role: string | null; assignee: string; title: string; detail: string; status: Status; area: string | null
  requested_by: string | null; first_date: string | null; last_date: string | null; evidence: Array<{ date?: string | null; quote?: string }>
  source: string; created_at: string; updated_at: string; done_at: string | null
}
type Person = { person: string; exec_role?: string | null; title?: string; summary?: string; highlights?: string[]; current?: string[]; periods?: Array<{ range: string; text: string }> }
type TimelineItem = { date: string; title: string; detail?: string; kind?: string; people?: string[] }
type Overview = {
  summary?: string; as_of?: string
  sections?: Array<{ title: string; body: string }>
  metrics?: Array<{ name: string; value: string; date?: string; note?: string }>
  issues?: string[]
  notes?: Array<{ at: string; text: string }>
  contrib?: Contrib
}
type BoardResp = {
  roles: string[]
  brief: { overview: Overview; timeline: TimelineItem[]; people: Person[]; analyzed_until: string | null; analyzed_at: string | null } | null
  todos: Todo[]
  members: Array<{ id: string; name: string; exec_role: string | null }>
  pending: number
  analyzing: boolean
}

const STATUS_LABEL: Record<Status, string> = { requested: '요청', in_progress: '진행중', done: '완료', dropped: '보류' }
const STATUS_TONE: Record<Status, string> = { requested: '#FF8A3D', in_progress: '#3182F6', done: '#22B07D', dropped: '#9AA0A8' }
const KIND_TONE: Record<string, string> = {
  launch: '#3182F6', milestone: '#3182F6', product: '#3182F6', decision: '#8B5CF6', contract: '#22B07D', partnership: '#22B07D',
  hire: '#14B8A6', leave: '#9AA0A8', issue: '#FF5A4E', finance: '#F59E0B', metric: '#F59E0B', marketing: '#EC4899', meeting: '#64748B',
}
const DONE_PREVIEW = 8
const OTHER = '기타'

const CSS = `
.ob-seg { display: flex; gap: 6px; padding: 4px 16px 0; overflow-x: auto; scrollbar-width: none; }
.ob-seg::-webkit-scrollbar { display: none; }
.ob-chip { flex: none; display: inline-flex; align-items: center; gap: 5px; height: 34px; padding: 0 14px; border: 0; border-radius: 999px; background: var(--k-chip); color: var(--k-t2); font-size: 14.5px; font-weight: 600; letter-spacing: -0.3px; white-space: nowrap; transition: background-color .16s, color .16s, transform .1s; }
.ob-chip:active { transform: scale(.96); }
.ob-chip.on { background: var(--k-t1); color: var(--k-bg); font-weight: 700; }
.ob-chip .ob-n { display: inline-flex; align-items: center; justify-content: center; min-width: 19px; height: 19px; padding: 0 5px; border-radius: 999px; background: #F0573B; color: #fff; font-size: 11.5px; font-weight: 700; letter-spacing: 0; }
.ob-tabs { display: flex; margin: 2px 16px 4px; padding: 3px; border-radius: 12px; background: var(--k-chip); }
.ob-tab { flex: 1; height: 34px; border: 0; border-radius: 9px; background: transparent; color: var(--k-t3); font-size: 14px; font-weight: 600; transition: background-color .16s, color .16s; }
.ob-tab.on { background: var(--k-card); color: var(--k-t1); font-weight: 700; box-shadow: 0 1px 3px rgba(0,0,0,.08); }
.ob-card { margin: 10px 16px 0; border-radius: 16px; background: var(--k-card); overflow: hidden; }
.ob-sec { display: flex; align-items: center; gap: 7px; padding: 18px 20px 6px; font-size: 14px; font-weight: 700; color: var(--k-t1); }
.ob-sec i { width: 7px; height: 7px; border-radius: 50%; flex: none; }
.ob-sec b { font-weight: 600; color: var(--k-t3); font-size: 13.5px; }
.ob-row { display: flex; gap: 10px; width: 100%; padding: 13px 16px; border: 0; background: transparent; text-align: left; align-items: flex-start; }
.ob-row + .ob-row { border-top: .5px solid var(--k-line); }
.ob-row:active { background: var(--k-glass-press); }
.ob-dot { width: 18px; height: 18px; margin-top: 1px; border-radius: 50%; flex: none; display: flex; align-items: center; justify-content: center; }
.ob-title { font-size: 15px; font-weight: 600; line-height: 1.4; color: var(--k-t1); word-break: keep-all; overflow-wrap: anywhere; }
.ob-row.done .ob-title { color: var(--k-t2); }
.ob-meta { display: flex; flex-wrap: wrap; align-items: center; gap: 5px; margin-top: 4px; font-size: 12.5px; color: var(--k-t3); }
.ob-tag { height: 20px; padding: 0 6px; border-radius: 5px; background: var(--k-chip); color: var(--k-t2); font-size: 11.5px; font-weight: 700; line-height: 20px; letter-spacing: 0; }
.ob-detail { margin-top: 4px; font-size: 13px; line-height: 1.45; color: var(--k-t3); display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; word-break: keep-all; overflow-wrap: anywhere; }
.ob-more { width: 100%; height: 46px; border: 0; border-top: .5px solid var(--k-line); background: transparent; color: var(--k-t2); font-size: 14px; font-weight: 600; }
.ob-empty { padding: 18px 20px 20px; font-size: 13.5px; color: var(--k-t3); }
.ob-p { font-size: 14.5px; line-height: 1.65; color: var(--k-t1); white-space: pre-wrap; word-break: keep-all; overflow-wrap: anywhere; }
.ob-h { font-size: 13px; font-weight: 700; color: var(--k-t3); letter-spacing: -0.2px; }
.ob-li { position: relative; padding-left: 12px; font-size: 14px; line-height: 1.55; color: var(--k-t1); word-break: keep-all; overflow-wrap: anywhere; }
.ob-li::before { content: ''; position: absolute; left: 1px; top: .68em; width: 4px; height: 4px; border-radius: 50%; background: var(--k-t4); }
.ob-tl { position: relative; padding: 0 16px 0 40px; }
.ob-tl::before { content: ''; position: absolute; left: 25px; top: 0; bottom: 0; width: 1.5px; background: var(--k-line); }
.ob-tl-i { position: relative; padding: 9px 0; }
.ob-tl-i > i { position: absolute; left: -19px; top: 15px; width: 9px; height: 9px; border-radius: 50%; box-shadow: 0 0 0 3px var(--k-page); }
.ob-month { position: sticky; top: 0; z-index: 1; padding: 14px 20px 6px; font-size: 15px; font-weight: 700; color: var(--k-t1); background: var(--k-page); }
.ob-st { flex: 1; height: 44px; border: 0; border-radius: 12px; background: var(--k-chip); color: var(--k-t2); font-size: 14.5px; font-weight: 600; }
.ob-st.on { color: #fff; font-weight: 700; }
.ob-in { width: 100%; border: 0; outline: 0; background: transparent; color: var(--k-t1); font-size: 16px; line-height: 1.45; resize: none; font-family: inherit; }
.ob-in::placeholder { color: var(--k-ph); }
`

const sortKey = (t: Todo) => t.done_at ?? t.last_date ?? t.created_at
const md = (d: string | null | undefined) => (d && /^\d{4}-\d{2}-\d{2}/.test(d) ? `${Number(d.slice(5, 7))}.${Number(d.slice(8, 10))}` : '')
const ymd = (d: string | null | undefined) => (d && /^\d{4}-\d{2}-\d{2}/.test(d) ? `${d.slice(2, 4)}.${d.slice(5, 7)}.${d.slice(8, 10)}` : '')
/** 묶음 열쇠 = 직함 · 직함이 없으면 사람 이름(예전 이사 등) · 둘 다 없으면 '기타' */
const roleKey = (t: { exec_role: string | null; assignee?: string }) => t.exec_role || t.assignee?.trim() || OTHER

export function OfficeBoard({ employeeId, roomId, native, cmd, onOverlay }: {
  employeeId: string
  roomId: string
  /** 앱이 떠 있는 단추를 그린다(웹은 제 단추를 그린다) */
  native: boolean
  /** 앱 떠 있는 단추 누름 — n 이 바뀔 때마다 한 번 */
  cmd: { k: 'analyze' | 'new'; n: number } | null
  /** 시트가 떠 있나 — 서랍이 앱 단추를 거두고 머리를 어둡게 */
  onOverlay: (open: boolean) => void
}) {
  const [data, setData] = useState<BoardResp | null>(null)
  const [state, setState] = useState<'ok' | 'error'>('ok')
  const [view, setView] = useState<'todo' | 'status' | 'timeline' | 'contrib'>('todo')
  const [role, setRole] = useState<string>('all')
  const [openDone, setOpenDone] = useState(false)
  const [sheet, setSheet] = useState<null | { k: 'todo'; todo: Todo } | { k: 'new' } | { k: 'edit'; todo: Todo }>(null)
  const [busy, setBusy] = useState(false)
  const [toastNode, toast] = useKToast()
  const loading = useRef(false)

  const load = useCallback(async () => {
    if (loading.current) return
    loading.current = true
    const r = await officeCall<BoardResp>(employeeId, 'board_get', { room_id: roomId }, 20_000)
    loading.current = false
    if (r.data?.ok) { setData(r.data); setState('ok') } else setData((d) => { if (!d) setState('error'); return d })
  }, [employeeId, roomId])
  // eslint-disable-next-line react-hooks/set-state-in-effect -- 열 때 한 번 서버에서 읽는다(setState 는 응답 뒤)
  useEffect(() => { void load() }, [load])
  useEffect(() => { onOverlay(!!sheet) }, [sheet, onOverlay])
  useEffect(() => () => onOverlay(false), [onOverlay])

  const analyze = useCallback(async () => {
    if (busy) return
    setBusy(true)
    let added = 0, updated = 0, rounds = 0
    try {
      for (; rounds < 6; rounds++) {
        const r = await officeCall<{ added: number; updated: number; more: boolean }>(employeeId, 'board_analyze', { room_id: roomId }, 70_000)
        if (!r.data?.ok) { toast(r.data?.error ?? '푸리링 정리를 못 했어요'); break }
        added += r.data.added; updated += r.data.updated
        if (!r.data.more) break
      }
    } finally { setBusy(false) }
    await load()
    if (added || updated) toast(`새 할 일 ${added}개 · 상태 바뀜 ${updated}개`)
    else toast('새로 정리할 게 없어요')
  }, [busy, employeeId, roomId, load, toast])

  const lastCmd = useRef(0)
  useEffect(() => {
    if (!cmd || cmd.n === lastCmd.current) return
    lastCmd.current = cmd.n
    if (cmd.k === 'analyze') void analyze()
    else setSheet({ k: 'new' })
  }, [cmd, analyze])

  const patch = (t: Todo) => setData((d) => (d ? { ...d, todos: d.todos.some((x) => x.id === t.id) ? d.todos.map((x) => (x.id === t.id ? t : x)) : [t, ...d.todos] } : d))
  const setStatus = async (t: Todo, status: Status) => {
    patch({ ...t, status, done_at: status === 'done' ? t.done_at ?? new Date().toISOString() : null })
    const r = await officeCall<{ todo: Todo }>(employeeId, 'todo_set', { id: t.id, status })
    if (r.data?.ok && r.data.todo) patch(r.data.todo)
    else { patch(t); toast(r.data?.error ?? '바꾸지 못했어요') }
  }
  const remove = async (t: Todo) => {
    setData((d) => (d ? { ...d, todos: d.todos.filter((x) => x.id !== t.id) } : d))
    const r = await officeCall(employeeId, 'todo_delete', { id: t.id })
    if (!r.data?.ok) { patch(t); toast(r.data?.error ?? '지우지 못했어요') } else toast('지웠어요')
  }

  const roles = useMemo(() => {
    const base = data?.roles ?? ['CEO', 'COO', 'CSO', 'CTO', 'CMO', 'CPO', 'CFO', '본부장']
    const extra = new Map<string, number>()
    for (const t of data?.todos ?? []) { const k = roleKey(t); if (!base.includes(k) && k !== OTHER) extra.set(k, (extra.get(k) ?? 0) + 1) }
    const hasOther = (data?.todos ?? []).some((t) => roleKey(t) === OTHER)
    // 직함 없는 사람은 할 일 많은 순
    return [...base, ...[...extra].sort((a, b) => b[1] - a[1]).map(([k]) => k), ...(hasOther ? [OTHER] : [])]
  }, [data])
  const openCount = useMemo(() => {
    const m = new Map<string, number>()
    for (const t of data?.todos ?? []) if (t.status === 'requested' || t.status === 'in_progress') m.set(roleKey(t), (m.get(roleKey(t)) ?? 0) + 1)
    return m
  }, [data])
  const list = useMemo(() => (data?.todos ?? []).filter((t) => role === 'all' || roleKey(t) === role), [data, role])
  const groups = useMemo(() => {
    const by = (s: Status) => list.filter((t) => t.status === s).sort((a, b) => (sortKey(b) > sortKey(a) ? 1 : -1))
    return { requested: by('requested'), in_progress: by('in_progress'), done: by('done'), dropped: by('dropped') }
  }, [list])
  const nameOfRole = useCallback((r: string) => {
    const m = data?.members.find((x) => x.exec_role === r)
    if (m) return m.name
    const p = data?.brief?.people.find((x) => x.exec_role === r)
    return p?.person ?? (data?.roles.includes(r) ? '' : r)
  }, [data])
  const personOf = useCallback((r: string) => data?.brief?.people.find((x) => (x.exec_role || x.person || OTHER) === r) ?? null, [data])

  if (!data) {
    return (
      <div style={{ padding: '40px 0', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 12, color: 'var(--k-t3)', fontSize: 14 }}>
        {state === 'error' ? <>
          <span>판을 불러오지 못했어요</span>
          <button type="button" className="ob-chip" onClick={() => void load()}>다시 시도</button>
        </> : <Spinner size={18} />}
        <style>{CSS}</style>
      </div>
    )
  }

  const brief = data.brief
  const sel = role === 'all' ? null : personOf(role)
  return (
    <div className="k-fade" data-office-board style={{ paddingBottom: native ? 12 : 84 }}>
      <style>{CSS}</style>
      <div className="ob-tabs" role="tablist" aria-label="판 보기">
        {([['todo', '할 일'], ['status', '회사 현황'], ['timeline', '타임라인'], ['contrib', '기여도']] as const).map(([k, label]) => (
          <button key={k} type="button" role="tab" aria-selected={view === k} className={`ob-tab${view === k ? ' on' : ''}`} onClick={() => setView(k)}>{label}</button>
        ))}
      </div>
      {(data.pending > 0 || busy) && (
        <button type="button" className="k-press" onClick={() => void analyze()} disabled={busy}
          style={{ margin: '8px 16px 0', width: 'calc(100% - 32px)', minHeight: 40, padding: '8px 14px', borderRadius: 12, border: 0, background: 'var(--k-hit)', color: 'var(--k-blue)', fontSize: 13.5, fontWeight: 600, display: 'flex', alignItems: 'center', gap: 8, textAlign: 'left' }}>
          {busy ? <Spinner size={14} color="var(--k-blue)" /> : <TossIcon name="twinkle" size={16} />}
          <span style={{ flex: 1 }}>{busy ? '푸리링이 새 대화를 읽고 정리하는 중…' : `아직 정리 안 된 새 글 ${data.pending.toLocaleString()}개 — 눌러서 푸리링으로 정리`}</span>
        </button>
      )}

      {view === 'todo' && <>
        <div className="ob-seg" role="tablist" aria-label="이사별" style={{ paddingTop: 10 }}>
          {['all', ...roles].map((r) => {
            const n = r === 'all' ? [...openCount.values()].reduce((a, b) => a + b, 0) : openCount.get(r) ?? 0
            return (
              <button key={r} type="button" role="tab" aria-selected={role === r} className={`ob-chip${role === r ? ' on' : ''}`} onClick={() => { setRole(r); setOpenDone(false) }}>
                {r === 'all' ? '전체' : r}{n > 0 && <span className="ob-n">{n > 99 ? '99+' : n}</span>}
              </button>
            )
          })}
        </div>

        {role !== 'all' && (
          <div className="ob-card" style={{ padding: '16px 18px' }}>
            <div style={{ display: 'flex', alignItems: 'baseline', gap: 8 }}>
              <span style={{ fontSize: 18, fontWeight: 700 }}>{role === OTHER ? '담당자 없는 일' : nameOfRole(role) || role}</span>
              {role !== OTHER && roles.slice(0, 7).includes(role) && <span className="ob-tag">{role}</span>}
            </div>
            {sel?.title && <div style={{ marginTop: 4, fontSize: 13, color: 'var(--k-t3)' }}>{sel.title}</div>}
            {sel?.summary && <div className="ob-p" style={{ marginTop: 10, fontSize: 14, whiteSpace: 'pre-line' }}>{sel.summary}</div>}
            {!!sel?.highlights?.length && <>
              <div className="ob-h" style={{ marginTop: 14 }}>지금까지 해 온 일</div>
              <div style={{ marginTop: 6, display: 'flex', flexDirection: 'column', gap: 5 }}>
                {sel.highlights.map((h, i) => <div key={i} className="ob-li">{h}</div>)}
              </div>
            </>}
            {!!sel?.periods?.length && <>
              <div className="ob-h" style={{ marginTop: 14 }}>시기별</div>
              <div style={{ marginTop: 6, display: 'flex', flexDirection: 'column', gap: 8 }}>
                {sel.periods.map((p, i) => (
                  <div key={i}><div style={{ fontSize: 12.5, fontWeight: 700, color: 'var(--k-t2)' }}>{p.range}</div><div style={{ marginTop: 2, fontSize: 13.5, lineHeight: 1.55, color: 'var(--k-t1)', wordBreak: 'keep-all' }}>{p.text}</div></div>
                ))}
              </div>
            </>}
            <div style={{ display: 'flex', gap: 14, marginTop: 14, fontSize: 13, color: 'var(--k-t3)' }}>
              <span>요청 <b style={{ color: STATUS_TONE.requested }}>{groups.requested.length}</b></span>
              <span>진행중 <b style={{ color: STATUS_TONE.in_progress }}>{groups.in_progress.length}</b></span>
              <span>완료 <b style={{ color: STATUS_TONE.done }}>{groups.done.length}</b></span>
            </div>
          </div>
        )}

        {(['requested', 'in_progress', 'done'] as const).map((s) => {
          const items = groups[s]
          const shown = s === 'done' && !openDone ? items.slice(0, DONE_PREVIEW) : items
          return (
            <section key={s} aria-label={STATUS_LABEL[s]}>
              <div className="ob-sec"><i style={{ background: STATUS_TONE[s] }} />{STATUS_LABEL[s]}<b>{items.length}</b></div>
              <div className="ob-card" style={{ marginTop: 0 }}>
                {items.length === 0 ? <div className="ob-empty">{s === 'requested' ? '요청받은 일이 없어요' : s === 'in_progress' ? '진행 중인 일이 없어요' : '완료한 일이 아직 없어요'}</div> : <>
                  {shown.map((t) => <TodoRow key={t.id} t={t} showRole={role === 'all'} onOpen={() => setSheet({ k: 'todo', todo: t })} onToggle={() => void setStatus(t, t.status === 'done' ? 'in_progress' : t.status === 'requested' ? 'in_progress' : 'done')} />)}
                  {s === 'done' && items.length > DONE_PREVIEW && (
                    <button type="button" className="ob-more k-press" onClick={() => setOpenDone((v) => !v)}>{openDone ? '접기' : `완료 ${items.length - DONE_PREVIEW}개 더 보기`}</button>
                  )}
                </>}
              </div>
            </section>
          )
        })}
        {groups.dropped.length > 0 && (
          <div style={{ padding: '14px 20px 0', fontSize: 12.5, color: 'var(--k-t4)' }}>보류 {groups.dropped.length}개는 숨겨 두었어요</div>
        )}
      </>}

      {view === 'status' && <StatusView data={data} onRole={(r) => { setRole(r); setView('todo') }} nameOfRole={nameOfRole} openCount={openCount} />}
      {view === 'timeline' && <TimelineView items={brief?.timeline ?? []} />}
      {view === 'contrib' && <ContribView c={brief?.overview?.contrib} />}

      {brief?.analyzed_at && (
        <div style={{ padding: '18px 20px 0', fontSize: 12, color: 'var(--k-t4)', textAlign: 'center' }}>
          {brief.analyzed_until ? `${ymd(brief.analyzed_until.slice(0, 10))} 글까지 정리했어요` : ''}
        </div>
      )}

      {/* 웹(앱 유리 없음) — 앱과 같은 자리 · 같은 모양의 떠 있는 유리 단추 */}
      {!native && !sheet && (
        <div style={{ position: 'fixed', left: 0, right: 0, bottom: 'calc(var(--k-sb) + 14px)', zIndex: 6, pointerEvents: 'none', display: 'flex', justifyContent: 'center' }}>
          <button type="button" className="k-glass k-press" onClick={() => void analyze()} disabled={busy}
            style={{ pointerEvents: 'auto', height: 46, padding: '0 20px', borderRadius: 23, border: 0, color: 'var(--k-t1)', fontSize: 15, fontWeight: 600, display: 'flex', alignItems: 'center', gap: 7 }}>
            {busy ? <Spinner size={16} /> : <TossIcon name="twinkle" size={18} />}푸리링으로 정리
          </button>
          <button type="button" aria-label="할 일 넣기" className="k-circle k-glass" onClick={() => setSheet({ k: 'new' })}
            style={{ pointerEvents: 'auto', position: 'absolute', right: 16, bottom: -2, width: 50, height: 50, borderRadius: 25 }}>
            <TossIcon name="plus" size={22} />
          </button>
        </div>
      )}

      {sheet?.k === 'todo' && (
        <TodoSheet t={data.todos.find((x) => x.id === sheet.todo.id) ?? sheet.todo} onClose={() => setSheet(null)}
          onStatus={(s) => void setStatus(sheet.todo, s)}
          onEdit={() => { const t = sheet.todo; setSheet(null); window.setTimeout(() => setSheet({ k: 'edit', todo: t }), 200) }}
          onDelete={() => { const t = sheet.todo; setSheet(null); void remove(t) }} />
      )}
      {(sheet?.k === 'new' || sheet?.k === 'edit') && (
        <EditSheet employeeId={employeeId} roomId={roomId} roles={roles.filter((r) => r !== OTHER)} todo={sheet.k === 'edit' ? sheet.todo : null}
          defaultRole={role !== 'all' && role !== OTHER ? role : null} onClose={() => setSheet(null)}
          onSaved={(t) => { patch(t); setSheet(null); toast(sheet.k === 'edit' ? '고쳤어요' : '넣었어요') }} />
      )}
      {toastNode}
    </div>
  )
}

function TodoRow({ t, showRole, onOpen, onToggle }: { t: Todo; showRole: boolean; onOpen: () => void; onToggle: () => void }) {
  const done = t.status === 'done'
  return (
    <div className={`ob-row${done ? ' done' : ''}`} role="button" tabIndex={0} onClick={onOpen} onKeyDown={(e) => { if (e.key === 'Enter') onOpen() }}>
      <button type="button" aria-label={done ? '완료 취소' : '다음 단계로'} className="ob-dot k-press" onClick={(e) => { e.stopPropagation(); onToggle() }}
        style={{ border: done ? 0 : `1.6px solid ${STATUS_TONE[t.status]}`, background: done ? STATUS_TONE.done : 'transparent', color: '#FFFFFF', padding: 0 }}>
        {done && <TossIcon name="check" size={12} />}
        {t.status === 'in_progress' && <span style={{ width: 8, height: 8, borderRadius: 4, background: STATUS_TONE.in_progress }} />}
      </button>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div className="ob-title">{t.title}</div>
        <div className="ob-meta">
          {showRole && t.exec_role && <span className="ob-tag">{t.exec_role}</span>}
          {t.assignee && <span>{t.assignee}</span>}
          {t.requested_by && t.requested_by !== t.assignee && <span>· {t.requested_by} 요청</span>}
          {(t.done_at || t.last_date) && <span>· {md(done && t.done_at ? t.done_at.slice(0, 10) : t.last_date)}</span>}
        </div>
        {t.detail && <div className="ob-detail">{t.detail}</div>}
      </div>
    </div>
  )
}

function TodoSheet({ t, onClose, onStatus, onEdit, onDelete }: { t: Todo; onClose: () => void; onStatus: (s: Status) => void; onEdit: () => void; onDelete: () => void }) {
  const [sure, setSure] = useState(false)
  return (
    <KSheet onClose={onClose} z={170} expandable>
      {() => (
        <div style={{ padding: '4px 20px 20px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
            {t.exec_role && <span className="ob-tag">{t.exec_role}</span>}
            {t.assignee && <span style={{ fontSize: 13, color: 'var(--k-t2)', fontWeight: 600 }}>{t.assignee}</span>}
            {t.area && <span style={{ fontSize: 12.5, color: 'var(--k-t3)' }}>· {t.area}</span>}
          </div>
          <div style={{ marginTop: 8, fontSize: 19, fontWeight: 700, lineHeight: 1.4, wordBreak: 'keep-all', overflowWrap: 'anywhere' }}>{t.title}</div>
          {t.detail && <div className="ob-p" style={{ marginTop: 8, color: 'var(--k-t2)' }}>{t.detail}</div>}
          <div style={{ marginTop: 10, fontSize: 12.5, color: 'var(--k-t3)', display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            {t.requested_by && <span>{t.requested_by} 요청</span>}
            {t.first_date && <span>{ymd(t.first_date)}{t.last_date && t.last_date !== t.first_date ? ` ~ ${ymd(t.last_date)}` : ''}</span>}
            <span>{t.source === 'user' ? '직접 넣음' : '푸리링 정리'}</span>
          </div>
          {!!t.evidence?.length && (
            <div style={{ marginTop: 14, borderRadius: 12, background: 'var(--k-card2)', padding: '10px 12px', display: 'flex', flexDirection: 'column', gap: 6 }}>
              <div className="ob-h">대화 근거</div>
              {t.evidence.slice(0, 6).map((e, i) => (
                <div key={i} style={{ fontSize: 13.5, lineHeight: 1.5, color: 'var(--k-t1)', wordBreak: 'keep-all', overflowWrap: 'anywhere' }}>
                  {e.date && <span style={{ color: 'var(--k-t3)', marginRight: 6, fontSize: 12 }}>{ymd(e.date)}</span>}“{e.quote}”
                </div>
              ))}
            </div>
          )}
          <div className="ob-h" style={{ marginTop: 18 }}>상태</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 8 }}>
            {(['requested', 'in_progress', 'done', 'dropped'] as const).map((s) => (
              <button key={s} type="button" aria-pressed={t.status === s} className={`ob-st k-press${t.status === s ? ' on' : ''}`} onClick={() => onStatus(s)}
                style={t.status === s ? { background: STATUS_TONE[s] } : undefined}>{STATUS_LABEL[s]}</button>
            ))}
          </div>
          <div style={{ display: 'flex', gap: 8, marginTop: 18 }}>
            <button type="button" className="ob-st k-press" onClick={onEdit}>고치기</button>
            <button type="button" className="ob-st k-press" onClick={() => (sure ? onDelete() : setSure(true))} style={{ color: sure ? '#fff' : 'var(--k-red2-ink)', background: sure ? 'var(--k-red)' : undefined }}>
              {sure ? '한 번 더 누르면 지워요' : '지우기'}
            </button>
          </div>
        </div>
      )}
    </KSheet>
  )
}

function EditSheet({ employeeId, roomId, roles, todo, defaultRole, onClose, onSaved }: {
  employeeId: string; roomId: string; roles: string[]; todo: Todo | null; defaultRole: string | null; onClose: () => void; onSaved: (t: Todo) => void
}) {
  const [title, setTitle] = useState(todo?.title ?? '')
  const [detail, setDetail] = useState(todo?.detail ?? '')
  const [role, setRole] = useState<string | null>(todo ? todo.exec_role : defaultRole)
  const [status, setStatus] = useState<Status>(todo?.status ?? 'requested')
  const [busy, setBusy] = useState(false)
  const [err, setErr] = useState('')
  const save = async () => {
    if (!title.trim() || busy) return
    setBusy(true); setErr('')
    const r = await officeCall<{ todo: Todo }>(employeeId, 'todo_save', { id: todo?.id, room_id: roomId, title: title.trim(), detail: detail.trim(), exec_role: role, status })
    setBusy(false)
    if (r.data?.ok && r.data.todo) onSaved(r.data.todo)
    else setErr(r.data?.error ?? '저장하지 못했어요')
  }
  return (
    <KSheet onClose={onClose} title={todo ? '할 일 고치기' : '할 일 넣기'} z={170}>
      {() => (
        <div style={{ padding: '6px 16px 16px' }}>
          <div style={{ borderRadius: 12, background: 'var(--k-input)', padding: '12px 14px' }}>
            <textarea className="ob-in" value={title} onChange={(e) => setTitle(e.target.value.replace(/\n/g, ' '))} maxLength={200} autoFocus rows={2} placeholder="무엇을 해야 하나요?" aria-label="할 일" />
          </div>
          <div style={{ marginTop: 8, borderRadius: 12, background: 'var(--k-input)', padding: '12px 14px' }}>
            <textarea className="ob-in" value={detail} onChange={(e) => setDetail(e.target.value)} maxLength={2000} rows={3} placeholder="자세한 내용(선택)" aria-label="내용" style={{ fontSize: 15 }} />
          </div>
          <div className="ob-h" style={{ marginTop: 14 }}>담당 이사</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 6, flexWrap: 'wrap' }}>
            {roles.map((r) => <button key={r} type="button" aria-pressed={role === r} className={`ob-chip${role === r ? ' on' : ''}`} onClick={() => setRole(role === r ? null : r)}>{r}</button>)}
          </div>
          <div className="ob-h" style={{ marginTop: 14 }}>상태</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 6 }}>
            {(['requested', 'in_progress', 'done'] as const).map((s) => (
              <button key={s} type="button" aria-pressed={status === s} className={`ob-st k-press${status === s ? ' on' : ''}`} onClick={() => setStatus(s)}
                style={status === s ? { background: STATUS_TONE[s] } : undefined}>{STATUS_LABEL[s]}</button>
            ))}
          </div>
          {err && <div role="alert" style={{ marginTop: 12, fontSize: 13, color: 'var(--k-red2-ink)' }}>{err}</div>}
          <button type="button" className="k-press" disabled={!title.trim() || busy} onClick={() => void save()}
            style={{ width: '100%', height: 56, marginTop: 16, borderRadius: 17, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', fontSize: 17, fontWeight: 600, opacity: !title.trim() || busy ? 0.45 : 1, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}>
            {busy && <Spinner size={14} color="#FFFFFF" />}{todo ? '저장' : '넣기'}
          </button>
        </div>
      )}
    </KSheet>
  )
}

function StatusView({ data, onRole, nameOfRole, openCount }: { data: BoardResp; onRole: (r: string) => void; nameOfRole: (r: string) => string; openCount: Map<string, number> }) {
  const o = data.brief?.overview ?? {}
  const people = data.brief?.people ?? []
  if (!o.summary && !people.length) return <div className="ob-empty" style={{ textAlign: 'center', padding: '40px 20px' }}>아직 정리된 현황이 없어요 — 아래 '푸리링으로 정리'를 눌러 주세요</div>
  return (
    <div>
      {o.summary && (
        <div className="ob-card" style={{ padding: '16px 18px' }}>
          <div className="ob-h">회사 현황{o.as_of ? ` · ${o.as_of} 기준` : ''}</div>
          <div className="ob-p" style={{ marginTop: 8, whiteSpace: 'pre-line' }}>{o.summary}</div>
        </div>
      )}
      {!!o.metrics?.length && (
        <div className="ob-card" style={{ padding: '14px 18px' }}>
          <div className="ob-h">숫자로 보기</div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10, marginTop: 10 }}>
            {o.metrics.map((m, i) => (
              <div key={i} style={{ borderRadius: 12, background: 'var(--k-card2)', padding: '10px 12px' }}>
                <div style={{ fontSize: 12, color: 'var(--k-t3)', fontWeight: 600 }}>{m.name}</div>
                <div style={{ marginTop: 3, fontSize: 16, fontWeight: 700, wordBreak: 'keep-all' }}>{m.value}</div>
                {(m.note || m.date) && <div style={{ marginTop: 3, fontSize: 11.5, color: 'var(--k-t3)', lineHeight: 1.4 }}>{[m.date ? ymd(m.date) : '', m.note].filter(Boolean).join(' · ')}</div>}
              </div>
            ))}
          </div>
        </div>
      )}
      {!!o.issues?.length && (
        <div className="ob-card" style={{ padding: '14px 18px' }}>
          <div className="ob-h">지금 풀어야 할 것</div>
          <div style={{ marginTop: 8, display: 'flex', flexDirection: 'column', gap: 6 }}>{o.issues.map((x, i) => <div key={i} className="ob-li">{x}</div>)}</div>
        </div>
      )}
      {o.sections?.map((s, i) => (
        <div key={i} className="ob-card" style={{ padding: '14px 18px' }}>
          <div style={{ fontSize: 15, fontWeight: 700 }}>{s.title}</div>
          <div className="ob-p" style={{ marginTop: 6, fontSize: 14 }}>{s.body}</div>
        </div>
      ))}
      {!!people.length && <>
        <div className="ob-sec">이사진</div>
        <div className="ob-card" style={{ marginTop: 0 }}>
          {people.map((p, i) => {
            const r = p.exec_role || p.person || OTHER
            const n = openCount.get(r) ?? 0
            return (
              <button key={i} type="button" className="ob-row k-press" onClick={() => onRole(r)}>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    {p.exec_role && <span className="ob-tag">{p.exec_role}</span>}
                    <span className="ob-title">{p.person || nameOfRole(r)}</span>
                    {n > 0 && <span style={{ fontSize: 12, color: STATUS_TONE.requested, fontWeight: 700 }}>열린 일 {n}</span>}
                  </div>
                  {p.title && <div className="ob-meta">{p.title}</div>}
                  {p.summary && <div className="ob-detail">{p.summary}</div>}
                </div>
                <span style={{ color: 'var(--k-t4)', marginTop: 2 }}><TossIcon name="arrowRight" size={16} /></span>
              </button>
            )
          })}
        </div>
      </>}
      {!!o.notes?.length && (
        <div className="ob-card" style={{ padding: '14px 18px' }}>
          <div className="ob-h">최근 푸리링이 더한 사실</div>
          <div style={{ marginTop: 8, display: 'flex', flexDirection: 'column', gap: 6 }}>
            {[...o.notes].reverse().slice(0, 12).map((x, i) => <div key={i} className="ob-li">{x.text}</div>)}
          </div>
        </div>
      )}
    </div>
  )
}

function TimelineView({ items }: { items: TimelineItem[] }) {
  const months = useMemo(() => {
    const m = new Map<string, TimelineItem[]>()
    for (const x of [...items].filter((x) => x.date).sort((a, b) => (a.date < b.date ? 1 : -1))) {
      const k = x.date.slice(0, 7)
      if (!m.has(k)) m.set(k, [])
      m.get(k)!.push(x)
    }
    return [...m]
  }, [items])
  if (!months.length) return <div className="ob-empty" style={{ textAlign: 'center', padding: '40px 20px' }}>아직 정리된 타임라인이 없어요</div>
  return (
    <div style={{ marginTop: 4 }}>
      {months.map(([k, list]) => (
        <section key={k}>
          <div className="ob-month">{k.slice(0, 4)}년 {Number(k.slice(5, 7))}월 <span style={{ fontSize: 13, color: 'var(--k-t3)', fontWeight: 600 }}>{list.length}</span></div>
          <div className="ob-tl">
            {list.map((x, i) => (
              <div key={i} className="ob-tl-i">
                <i style={{ background: KIND_TONE[x.kind ?? ''] ?? '#9AA0A8' }} />
                <div style={{ display: 'flex', gap: 8, alignItems: 'baseline' }}>
                  <span style={{ flex: 'none', fontSize: 12.5, color: 'var(--k-t3)', fontWeight: 600, minWidth: 34 }}>{md(x.date)}</span>
                  <span style={{ fontSize: 15, fontWeight: 600, lineHeight: 1.4, wordBreak: 'keep-all', overflowWrap: 'anywhere' }}>{x.title}</span>
                </div>
                {x.detail && <div style={{ marginTop: 3, marginLeft: 42, fontSize: 13.5, lineHeight: 1.5, color: 'var(--k-t2)', wordBreak: 'keep-all', overflowWrap: 'anywhere' }}>{x.detail}</div>}
                {!!x.people?.length && <div style={{ marginTop: 3, marginLeft: 42, fontSize: 12, color: 'var(--k-t3)' }}>{x.people.join(' · ')}</div>}
              </div>
            ))}
          </div>
        </section>
      ))}
    </div>
  )
}
