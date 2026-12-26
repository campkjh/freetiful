'use client'
/**
 * 사내 워크스페이스(261221 사장 — "구글 드라이브 업무 시트를 폴더 뒤져 하나하나 찾지 말고 이사진이 한 번에 보고 앱 안에서 고치게").
 * 261226 사장 "핸드폰은 거의 열람 느낌이고 조작하기 힘들다 · 입력 최소화 · 원라인 사규관리처럼 세련되고 간편하게 · PC 는 PC 답게":
 *  · 폰 = 할 일을 날짜로 묶은 목록 하나(지난 일 · 오늘 · 내일 …) → 누르면 그 줄이 아래에서 열리고 누르는 대로 저장 · 그 밑에 시트 · 사진
 *  · PC(칸이 860 보다 넓을 때) = 왼쪽에 할 일 · 시트 · 사진, 오른쪽에 할 일 또는 시트 표/보드, 줄은 오른쪽 판
 *  · 직함 = 폰은 밑줄 글자 탭, PC 는 왼쪽 위 제목 메뉴(좁은 칸에서 탭이 잘리지 않게). 볼 수 있는 직함이 하나면 고를 것이 없다
 *  · 캘린더 딥링크 /chat?office=workspace&ws_file=…&ws_sheet=…&ws_r=…(&ws_back=1) → 그 줄을 바로 연다 · ws_back 이면 닫을 때 캘린더로
 *  · 채팅 업로드 알림 [바로가기] /chat?office=workspace&ws_m=사진첩(&ws_f=하위 폴더&ws_t=폴더 열쇠)
 * 데이터·권한 판정은 서버(ws_*) — 화면은 숨김만 한다.
 */
import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode, type RefObject } from 'react'
import { useRouter } from 'next/navigation'
import { goOffice, isDesk, officePath } from '@/lib/desk/env'
import { toast } from 'sonner'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { kstYmd } from '@/office/lib/office-chat/client'
import { wsApi, type WsHome, type WsRoleView, type WsRowRef, type WsFile, type WsMediaAlbum, type WsMediaFolder, type WsSource } from '@/office/lib/office-chat/workspace'
import { OFFICE_CSS, useOcClass, EmptyState } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { WS_CSS, agoText, dateParts, relDayText, timeText } from './wsKit'
import { HomeRow, ROW_CSS, StatusText } from './RowPanel'
import { Pop } from './fields'
import FileView from './FileView'
import SetupView from './SetupView'
import MediaView, { AlbumCover, albumLine } from './MediaView'

const ROLE_KEY = 'ft-ws-role-v1'

type RowAt = { file_id: string; sheet: string; r: number; title: string; back?: boolean }
type Panel = null | { kind: 'file'; file_id: string; title: string; sheet?: string } | { kind: 'setup'; role: string | null } | { kind: 'media'; source: WsSource; album: WsMediaAlbum | null; start?: { folder: WsMediaFolder; name: string } | null }

/** 주소의 사진첩 딥링크(ws_m · ws_f · ws_t) — 채팅 업로드 알림 [바로가기] */
function readMediaLink(): { source_id: string; folder: { id: string; ft: string } | null } | null {
  if (typeof window === 'undefined') return null
  const q = new URLSearchParams(window.location.search)
  const source_id = q.get('ws_m')
  if (!source_id || !/^[0-9a-f-]{36}$/i.test(source_id)) return null
  const f = q.get('ws_f')
  const t = q.get('ws_t')
  return { source_id, folder: f && t ? { id: f, ft: t } : null }
}

/** 주소의 딥링크(ws_file · ws_sheet · ws_r) — 한 번 읽고 지운다 */
function readDeepLink(): { file_id: string; row: RowAt | null } | null {
  if (typeof window === 'undefined') return null
  const q = new URLSearchParams(window.location.search)
  const file_id = q.get('ws_file')
  if (!file_id) return null
  const sheet = q.get('ws_sheet')
  const r = Number(q.get('ws_r'))
  return { file_id, row: sheet && Number.isInteger(r) && r > 0 ? { file_id, sheet, r, title: '일정', back: q.get('ws_back') === '1' } : null }
}

/** 이 화면에 주어진 칸이 넓은가(창이 아니라 칸 너비 — 사내 채팅 옆에 놓일 때도 맞게) */
function useWide(ref: RefObject<HTMLElement | null>, min = 860): boolean | null {
  const [wide, setWide] = useState<boolean | null>(null)
  useEffect(() => {
    const el = ref.current
    if (!el) return
    const ro = new ResizeObserver(() => setWide(el.clientWidth >= min))
    ro.observe(el)
    return () => ro.disconnect()
  }, [ref, min])
  return wide
}

export default function WorkspaceScreen({ session }: { session: EmployeeSession }) {
  void session
  const cls = useOcClass()
  const router = useRouter()
  const [home, setHome] = useState<WsHome | null>(null)
  const [homeErr, setHomeErr] = useState<string | null>(null)
  const [role, setRole] = useState<string | null>(null)
  const [view, setView] = useState<WsRoleView | null>(null)
  const [viewErr, setViewErr] = useState<string | null>(null)
  const [loadingRole, setLoadingRole] = useState(false)
  const [panel, setPanel] = useState<Panel>(null)
  const [at, setAt] = useState<RowAt | null>(null)
  const rootRef = useRef<HTMLDivElement>(null)
  const wide = useWide(rootRef)
  const [nowMs, setNowMs] = useState(() => Date.now())
  const today = useMemo(() => kstYmd(), [])
  const reqRef = useRef(0)
  const pollRef = useRef<number | null>(null)
  useEffect(() => () => { if (pollRef.current) window.clearTimeout(pollRef.current) }, [])

  const loadHome = useCallback(async () => {
    const r = await wsApi.home()
    if (!r.data?.ok) { setHomeErr(r.data?.code === 'FORBIDDEN' ? '이사진 계정만 쓸 수 있어요' : r.data?.error ?? '워크스페이스를 불러오지 못했어요'); return null }
    setHomeErr(null)
    setHome(r.data)
    return r.data
  }, [])

  // quiet = 이미 그린 화면을 조용히 바꿈(뼈대·오류 안 띄움) · 서버가 checking 이면 3.5초 뒤 다시(최대 6번)
  const loadRole = useCallback(async (rl: string, quiet = false, tries = 0) => {
    const id = ++reqRef.current
    if (pollRef.current) { window.clearTimeout(pollRef.current); pollRef.current = null }
    if (!quiet) setLoadingRole(true)
    const r = await wsApi.role(rl)
    if (id !== reqRef.current) return
    setLoadingRole(false)
    setNowMs(Date.now())
    if (!r.data?.ok) { if (!quiet) setViewErr(r.data?.error ?? '불러오지 못했어요'); return }
    setViewErr(null)
    setView(r.data)
    if (r.data.checking && tries < 6) pollRef.current = window.setTimeout(() => { void loadRole(rl, true, tries + 1) }, 3500)
  }, [])

  // 첫 진입 — 홈 → 고를 직함(저장해 둔 것 > 내 직함 > 볼 수 있는 첫 직함) · 딥링크면 그 시트를 바로 연다
  useEffect(() => {
    let alive = true
    const deep = readDeepLink()
    const media = deep ? null : readMediaLink()
    if (deep) {
      // eslint-disable-next-line react-hooks/set-state-in-effect -- 주소에서 한 번 읽어 판을 연다
      if (deep.row) setAt(deep.row)
      else setPanel({ kind: 'file', file_id: deep.file_id, title: '' })
      router.replace(officePath('/chat?office=workspace'))
    }
    if (media) {
      router.replace(officePath('/chat?office=workspace'))
      // 사진첩 이름·직함·(하위 폴더 이름)을 받아 판을 연다 — 권한 없음·빠진 사진첩이면 알림만
      void wsApi.mediaList(media.source_id, media.folder).then((r) => {
        if (!alive) return
        if (!r.data?.ok) { toast(r.data?.code === 'FORBIDDEN' ? '이 사진첩을 볼 권한이 없어요' : r.data?.error ?? '사진첩을 열지 못했어요'); return }
        const src = r.data.source
        const source: WsSource = { id: src.id, role: src.role, kind: 'media', drive_id: src.drive_id ?? (media.folder ? '' : r.data.folder_id), title: src.title, url: src.url, added_at: '' }
        const start = media.folder ? { folder: { id: media.folder.id, ft: media.folder.ft, name: r.data.folder_name ?? '' }, name: r.data.folder_name || '폴더' } : null
        setPanel({ kind: 'media', source, album: null, start })
      })
    }
    void loadHome().then((h) => {
      if (!alive || !h) return
      const viewable = h.roles.filter((x) => x.can_view)
      let saved: string | null = null
      try { saved = window.localStorage.getItem(ROLE_KEY) } catch { /* 없음 */ }
      const pick = viewable.find((x) => x.role === saved)?.role
        ?? viewable.find((x) => x.role === h.me.exec_role)?.role
        ?? viewable[0]?.role ?? null
      setRole(pick)
    })
    return () => { alive = false }
  }, [loadHome, router])

  useEffect(() => {
    if (!role) return
    try { window.localStorage.setItem(ROLE_KEY, role) } catch { /* 저장 못 해도 그만 */ }
    // 고른 칩이 칩 줄 밖이면 보이게(칩 줄만 옆으로 — 페이지는 안 움직인다)
    const chip = document.querySelector<HTMLElement>(`.ws-tabs [data-ws-role="${CSS.escape(role)}"]`)
    const row = chip?.parentElement
    if (chip && row) {
      const l = chip.offsetLeft - row.offsetLeft
      if (l < row.scrollLeft || l + chip.offsetWidth > row.scrollLeft + row.clientWidth) row.scrollTo({ left: Math.max(0, l - 16), behavior: 'smooth' })
    }
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 직함을 바꾸면 서버에서 읽기(응답 뒤 setState)
    setView((v) => (v && v.role === role ? v : null))
    void loadRole(role)
  }, [role, loadRole])

  // 앞으로 돌아오면 다시 읽기(다른 사람이 시트를 고쳤을 수 있다)
  useEffect(() => {
    const on = () => { if (document.visibilityState === 'visible' && role && !panel) void loadRole(role, true) }
    document.addEventListener('visibilitychange', on)
    return () => document.removeEventListener('visibilitychange', on)
  }, [role, panel, loadRole])

  // 볼 수 있는 직함만 — 사람도 시트도 없는 빈 직함은 연결하는 사람에게만
  const roles = useMemo(() => (home?.roles ?? []).filter((x) => x.can_view && (x.names.length > 0 || x.files > 0 || x.role === role)), [home, role])

  // 줄을 고치면 목록도 뒤에서 조용히 맞춘다
  const soon = useRef<number | null>(null)
  useEffect(() => () => { if (soon.current) window.clearTimeout(soon.current) }, [])
  const changed = useCallback(() => {
    if (soon.current) window.clearTimeout(soon.current)
    soon.current = window.setTimeout(() => { if (role) void loadRole(role, true) }, 1500)
  }, [loadRole, role])

  const openRow = (it: WsRowRef) => setAt({ file_id: it.file_id, sheet: it.sheet, r: it.r, title: it.title || `${it.sheet} ${it.r}행` })
  const openFile = (f: WsFile) => { setAt(null); setPanel({ kind: 'file', file_id: f.id, title: f.title }) }
  const [roleAt, setRoleAt] = useState<DOMRect | null>(null)
  const closeRoles = useCallback(() => setRoleAt(null), [])
  const openSetup = () => setPanel({ kind: 'setup', role })
  const closeMedia = useCallback(() => setPanel(null), [])
  const closePanel = useCallback(() => {
    setPanel(null)
    void loadHome()
    if (role) void loadRole(role, true)
  }, [loadHome, loadRole, role])
  // 캘린더에서 온 줄은 닫으면 캘린더로(뒤로 가기 = 캘린더가 남긴 바로 앞 기록)
  const closeRow = () => {
    const back = at?.back
    setAt(null)
    if (!back) return
    if (isDesk()) { goOffice('/chat?office=schedule', () => {}); return }
    if (window.history.length > 1) window.history.back()
    else window.location.href = '/chat?office=schedule'
  }

  const me = home?.me
  const bridge = home?.bridge
  const cur = view && view.role === role ? view : null
  const pickRole = (r: string) => { setRole(r); setAt(null); if (panel?.kind === 'file') setPanel(null) }
  const tabs = (roles.length > 1 || me?.can_setup) && (
    <div className="ws-top">
      <div className="ws-tabs line" role="tablist" aria-label="이사 직함">
        {roles.length > 1 && roles.map((c) => <button key={c.role} type="button" role="tab" aria-selected={role === c.role} data-ws-role={c.role} className={`ws-tab${role === c.role ? ' on' : ''}`} onClick={() => pickRole(c.role)}>{c.role}</button>)}
      </div>
      {me?.can_setup && <button type="button" className="oc-ibtn" aria-label="구글 드라이브 연결 설정" onClick={openSetup}><TossIcon name="setting" size={22} /></button>}
    </div>
  )
  const roleHead = role && (
    <div className="ws-top wp-role">
      {roles.length > 1
        ? <button type="button" className="wp-role-b" aria-haspopup="menu" aria-expanded={!!roleAt} aria-label={`직함 ${role}`} onClick={(e) => setRoleAt(e.currentTarget.getBoundingClientRect())}>{role}<TossIcon name="arrowDown" size={16} /></button>
        : <b>{role}</b>}
      {me?.can_setup && <button type="button" className="oc-ibtn" aria-label="구글 드라이브 연결 설정" onClick={openSetup}><TossIcon name="setting" size={22} /></button>}
      {roleAt && (
        <Pop at={new DOMRect(roleAt.left, roleAt.top, 216, roleAt.height)} width={216} onClose={closeRoles}>
          <div className="wf-menu" role="menu" aria-label="이사 직함" style={{ paddingTop: 8 }}>
            {roles.map((c) => (
              <button key={c.role} type="button" role="menuitemradio" aria-checked={c.role === role} className={c.role === role ? 'on' : ''} onClick={() => { closeRoles(); if (c.role !== role) pickRole(c.role) }}>
                <span>{c.role}</span><small>{c.names.join(', ')}</small>
              </button>
            ))}
          </div>
        </Pop>
      )}
    </div>
  )
  const rowPanel = at && <HomeRow key={`${at.file_id}|${at.sheet}|${at.r}`} at={at} today={today} side={!!wide} onChanged={changed} onClose={closeRow}
    onOpenSheet={(f, sheet) => { setAt(null); setPanel({ kind: 'file', file_id: f.id, title: f.title, sheet }) }} />
  const file = panel?.kind === 'file' ? panel : null
  const notices = (
    <>
      {homeErr && <EmptyState icon={<TossIcon name="lock" size={26} />} title={homeErr} desc={'이사 직함이 있는 사내 계정만 워크스페이스를 써요.\nCTO에게 직함 등록을 부탁해 주세요.'} />}
      {home && bridge && !bridge.connected && (
        <Notice title="구글 드라이브가 아직 연결 전이에요" desc={me?.can_setup ? '업무용 구글 계정을 한 번만 연결하면 시트를 여기서 보고 고칠 수 있어요.' : bridge.error ?? 'CTO가 연결하면 시트가 여기에 떠요.'} act={me?.can_setup ? { label: '연결하기', on: openSetup } : undefined} />
      )}
      {home && !homeErr && !role && <EmptyState icon={<TossIcon name="briefcase" size={26} />} title="볼 수 있는 워크스페이스가 없어요" desc="이사 직함이 정해지면 그 직함 업무가 여기에 떠요." />}
      {role && !cur && viewErr && !loadingRole && <Notice title={viewErr} act={{ label: '다시 불러오기', on: () => void loadRole(role) }} />}
      {cur && !cur.files.length && !cur.assigned.length && cur.sources.length > 0 && !cur.sources.some((x) => x.kind === 'media') && (
        <div className="wh-none"><b>아직 시트가 없어요</b><p>연결한 폴더에 시트를 넣으면 여기에 모여요</p></div>
      )}
      {cur && cur.sources.length === 0 && cur.files.length === 0 && (
        <Notice title="연결된 시트가 없어요" desc={me?.can_setup ? `구글 드라이브에서 ${role} 폴더나 시트를 고르면 그 안 시트가 전부 여기에 떠요.` : `CTO에게 ${role} 폴더 연결을 부탁해 주세요.`} act={me?.can_setup ? { label: `${role} 폴더 연결하기`, on: openSetup } : undefined} />
      )}
    </>
  )
  const todo = role && !viewErr && (!cur || cur.files.length > 0 || cur.assigned.length > 0) && <Todo view={cur} today={today} wide={!!wide} selected={wide ? at : null} onOpen={openRow} />

  return (
    <div ref={rootRef} className={`${cls} ws-root${wide ? ' wide' : ''}`} data-pull-refresh-ignore>
      <style>{OFFICE_CSS}</style>
      <style>{WS_CSS}</style>
      <style>{ROW_CSS}</style>
      <style>{HOME_CSS}</style>

      {wide === false && (
        <>
          {tabs}
          <div className="wh">
            {notices}
            {todo}
            {cur && <Shelf view={cur} role={cur.role} nowMs={nowMs} onFile={openFile} onAlbum={(source, album) => setPanel({ kind: 'media', source, album })} />}
          </div>
        </>
      )}
      {wide && (
        <div className="wp">
          <nav className="wp-side" aria-label="워크스페이스">
            {roleHead}
            <button type="button" className={`wp-i${file ? '' : ' on'}`} onClick={() => { setPanel(null); setAt(null) }}><TossIcon name="checkCircleLine" size={19} /><span>할 일</span></button>
            {cur && <Shelf slim view={cur} role={cur.role} nowMs={nowMs} current={file?.file_id ?? null} onFile={openFile} onAlbum={(source, album) => setPanel({ kind: 'media', source, album })} />}
          </nav>
          {file
            ? <FileView key={file.file_id} embed fileId={file.file_id} titleHint={file.title} sheetHint={file.sheet} today={today} onClose={closePanel} onChanged={changed} />
            : <><div className="wh"><h2>할 일</h2>{notices}{todo}</div>{rowPanel && <aside className="wp-row">{rowPanel}</aside>}</>}
        </div>
      )}

      {wide === false && file && <FileView key={file.file_id} fileId={file.file_id} titleHint={file.title} sheetHint={file.sheet} today={today} onClose={closePanel} onChanged={changed} />}
      {wide === false && rowPanel}
      {panel?.kind === 'media' && <MediaView source={panel.source} album={panel.album} start={panel.start ?? null} onClose={closeMedia} />}
      {panel?.kind === 'setup' && <SetupView initialRole={panel.role} onClose={closePanel} />}
    </div>
  )
}

function Notice({ title, desc, act }: { title: string; desc?: string; act?: { label: string; on: () => void } }) {
  return <div className="wh-note"><b>{title}</b>{desc && <p>{desc}</p>}{act && <button type="button" className="wr-b" onClick={act.on}>{act.label}</button>}</div>
}

/* ── 할 일 — 날짜로 묶은 목록 하나 ────────────────────────────────────────── */
type Item = WsRowRef & { from?: string }
const keyOf = (it: WsRowRef) => `${it.file_id}|${it.sheet}|${it.r}`

function Todo({ view, today, wide, selected, onOpen }: { view: WsRoleView | null; today: string; wide: boolean; selected: RowAt | null; onOpen: (it: WsRowRef) => void }) {
  const [past, setPast] = useState(3)
  // 폰은 아래 시트 · 사진까지 금방 닿게 짧게 접는다
  const [count, setCount] = useState(wide ? 20 : 8)
  const { late, days, loose, twin } = useMemo(() => {
    const all = new Map<string, Item>()
    for (const it of view?.assigned ?? []) all.set(keyOf(it), { ...it, from: it.role })
    for (const it of [...(view?.overdue ?? []), ...(view?.upcoming ?? [])]) if (!all.has(keyOf(it))) all.set(keyOf(it), it)
    const list = [...all.values()]
    // 같은 날 같은 이름이 여러 시트에 있으면 시트 이름(한 시트 안이면 탭 이름)을 붙여 구분한다
    const same = (x: Item, y: Item) => x !== y && x.date === y.date && x.title === y.title
    const by = (a: Item, b: Item) => `${a.date}${a.time ?? '99'}`.localeCompare(`${b.date}${b.time ?? '99'}`)
    return {
      late: list.filter((x) => x.date && x.date < today).sort((a, b) => -by(a, b)),
      days: list.filter((x) => x.date && x.date >= today).sort(by),
      loose: list.filter((x) => !x.date),
      twin: (x: Item) => { const t = list.filter((y) => same(x, y)); return t.some((y) => y.file_id === x.file_id) ? x.sheet : t.length ? x.file_title : null },
    }
  }, [view, today])
  if (!view) return <div>{Array.from({ length: 7 }, (_, i) => <div key={i} className="oc-skel" style={{ height: 22, borderRadius: 7, margin: '24px 0', width: `${[34, 88, 76, 92, 30, 84, 70][i]}%` }} />)}</div>
  if (!late.length && !days.length && !loose.length) return <div className="wh-none"><b>할 일이 없어요</b><p>45일 안에 날짜가 적힌 줄이 여기에 모여요</p></div>
  const groups: Array<[string, Item[]]> = []
  for (const it of days.slice(0, count)) {
    const last = groups[groups.length - 1]
    if (last && last[1][0].date === it.date) last[1].push(it)
    else groups.push([dayHead(it.date as string, today), [it]])
  }
  const line = (it: Item, day: boolean) => <TodoLine key={keyOf(it)} it={it} today={today} day={day} twin={twin(it)} on={!!selected && keyOf(it) === `${selected.file_id}|${selected.sheet}|${selected.r}`} onOpen={() => onOpen(it)} />
  return (
    <>
      {groups[0]?.[0] === '오늘' && <Group title="오늘" n={groups[0][1].length} hot>{groups[0][1].map((x) => line(x, false))}</Group>}
      {late.length > 0 && (
        <Group title="지난 일" n={late.length} red>
          {late.slice(0, past).map((x) => line(x, true))}
          {late.length > past && <button type="button" className="wh-more" onClick={() => setPast(past + 30)}>{late.length - past}개 더 보기</button>}
        </Group>
      )}
      {loose.length > 0 && <Group title="나에게 온 일" n={loose.length}>{loose.map((x) => line(x, false))}</Group>}
      {groups.filter((g) => g[0] !== '오늘').map(([t, list]) => <Group key={t} title={t}>{list.map((x) => line(x, false))}</Group>)}
      {days.length > count && <button type="button" className="wh-more" onClick={() => setCount(count + 40)}>{days.length - count}개 더 보기</button>}
    </>
  )
}

const dayHead = (d: string, today: string) => {
  const rel = relDayText(d, today)
  return rel === '오늘' || rel === '내일' ? rel : `${+d.slice(5, 7)}월 ${+d.slice(8, 10)}일 (${dateParts(d).dow})`
}

function Group({ title, n, red, hot, children }: { title: string; n?: number; red?: boolean; hot?: boolean; children: ReactNode }) {
  return <section className="wh-g"><h3 className={red ? 'red' : hot ? 'hot' : ''}>{title}{n != null && <small>{n}</small>}</h3>{children}</section>
}

function TodoLine({ it, today, day, twin, on, onOpen }: { it: Item; today: string; day: boolean; twin: string | null; on: boolean; onOpen: () => void }) {
  const steps = it.steps ?? [], done = steps.filter((x) => x.done).length
  const sub = [day && it.date ? `${+it.date.slice(5, 7)}.${+it.date.slice(8, 10)} (${relDayText(it.date, today)})` : null, it.time ? timeText(it.time) : null, twin ?? it.place, it.from ? `${it.from}에서` : it.owner].filter(Boolean)
  return (
    <button type="button" className={`wh-i${on ? ' on' : ''}`} onClick={onOpen}>
      <span><b>{it.title || `${it.sheet} ${it.r}행`}</b><small>{(sub.length ? sub : [it.file_title]).join(' · ')}</small></span>
      {steps.length > 0
        ? <span className={`wh-s${done === steps.length ? ' all' : ''}`} aria-label={`${steps.length}개 중 ${done}개 끝`}>{done === steps.length ? <TossIcon name="checkCircle" size={22} /> : <>{steps.map((x) => <i key={x.c} className={x.done ? 'on' : ''} />)}<em>{done}/{steps.length}</em></>}</span>
        : it.status ? <StatusText s={it.status} /> : null}
    </button>
  )
}

/* ── 시트 · 사진 — 폰은 아래 목록, PC 는 왼쪽 줄(slim) ─────────────────────── */
function Shelf({ view, role, nowMs, slim, current, onFile, onAlbum }: {
  view: WsRoleView; role: string; nowMs: number; slim?: boolean; current?: string | null
  onFile: (f: WsFile) => void; onAlbum: (source: WsSource, album: WsMediaAlbum | null) => void
}) {
  const [q, setQ] = useState('')
  const media = useMemo(() => view.sources.filter((x) => x.kind === 'media'), [view])
  const mediaKey = media.map((x) => x.id).join(',')
  const [albums, setAlbums] = useState<Record<string, WsMediaAlbum>>({})
  useEffect(() => {
    if (!mediaKey) return
    let alive = true
    void wsApi.media(role).then((r) => { if (alive && r.data?.ok) setAlbums(Object.fromEntries(r.data.albums.map((a) => [a.source_id, a]))) })
    return () => { alive = false }
  }, [role, mediaKey])
  const term = q.trim().toLowerCase()
  const files = view.files.filter((f) => !term || `${f.title} ${f.folder ?? ''}`.toLowerCase().includes(term))
  // 폴더가 둘 이상이면 폴더 이름으로 묶는다
  const folders = [...new Set(files.map((f) => f.folder ?? ''))]
  const find = view.files.length > 8 && <div className="ws-search" style={slim ? { margin: '12px 12px 4px' } : { margin: '4px 0 6px' }}><TossIcon name="search" size={17} /><input value={q} onChange={(e) => setQ(e.target.value)} placeholder="시트 찾기" aria-label="시트 찾기" /></div>
  if (slim) {
    return (
      <>
        {find}
        {folders.map((d) => (
          <div key={d} className="wp-g">
            <h4>{folders.length > 1 ? d || '그 밖' : '시트'}</h4>
            {files.filter((f) => (f.folder ?? '') === d).map((f) => <button key={f.id} type="button" className={`wp-i${current === f.id ? ' on' : ''}`} title={f.title} onClick={() => onFile(f)}><TossIcon name="document" size={19} /><span>{f.title}</span></button>)}
          </div>
        ))}
        {term && !files.length && <p className="wp-none">찾는 시트가 없어요</p>}
        {media.length > 0 && <div className="wp-g"><h4>사진</h4>{media.map((m) => <button key={m.id} type="button" className="wp-i" title={m.title} onClick={() => onAlbum(m, albums[m.id] ?? null)}><TossIcon name="picture" size={19} /><span>{m.title}</span></button>)}</div>}
      </>
    )
  }
  return (
    <>
      {view.files.length > 0 && (
        <section className="wh-g">
          <h3>시트<small>{view.files.length}</small></h3>
          {find}
          {files.map((f) => (
            <button key={f.id} type="button" className="wh-i" onClick={() => onFile(f)}>
              <span><b>{f.title}</b><small style={f.error ? { color: 'var(--oc-red)' } : undefined}>{f.error ?? ([f.folder, f.updated_at ? `${agoText(f.updated_at, nowMs)} 수정` : null].filter(Boolean).join(' · ') || '구글 시트')}</small></span>
              <TossIcon name="arrowRight" size={18} color="var(--oc-t4)" />
            </button>
          ))}
          {term && !files.length && <p className="wp-none">찾는 시트가 없어요</p>}
        </section>
      )}
      {media.length > 0 && (
        <section className="wh-g">
          <h3>사진<small>{media.length}</small></h3>
          {media.map((m) => (
            <button key={m.id} type="button" className="wh-i" onClick={() => onAlbum(m, albums[m.id] ?? null)}>
              <AlbumCover album={albums[m.id]} />
              <span><b>{m.title}</b><small style={albums[m.id]?.error ? { color: 'var(--oc-red)' } : undefined}>{albumLine(albums[m.id])}</small></span>
              <TossIcon name="arrowRight" size={18} color="var(--oc-t4)" />
            </button>
          ))}
        </section>
      )}
    </>
  )
}

const HOME_CSS = `
.wh { flex: 1; min-width: 0; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; padding: 0 20px calc(36px + env(safe-area-inset-bottom, 0px)); }
.wh h2 { margin: 0; padding: 22px 0 0; font-size: 20px; font-weight: 700; letter-spacing: -0.4px; }
.wh-g { padding-top: 26px; }
.wh-g h3 { margin: 0; padding-bottom: 4px; font-size: 17px; font-weight: 700; letter-spacing: -0.3px; color: var(--oc-t1); }
.wh-g h3 small { margin-left: 6px; font-size: 16px; font-weight: 600; color: var(--oc-t4); }
.wh-g h3.red small { color: var(--oc-red); }
.wh-g h3.hot small { color: var(--ws-blue); }
.oc-root .wh-i { width: 100%; min-height: 66px; display: flex; align-items: center; gap: 14px; padding: 11px 0; border: 0; background: none; text-align: left; cursor: pointer; -webkit-tap-highlight-color: transparent; }
.wh-i > span:not(.wh-s):not(.wr-st):not(.wsm-cover) { flex: 1; min-width: 0; }
.wh-i:active { opacity: .6; }
.wh-i b { display: block; font-size: 16.5px; font-weight: 600; line-height: 1.4; color: var(--oc-t1); overflow-wrap: anywhere; }
.wh-i small { display: block; margin-top: 2px; font-size: 14px; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.wh-s { flex: none; display: flex; align-items: center; gap: 3px; color: var(--ws-blue); }
.wh-s i { width: 14px; height: 5px; border-radius: 3px; background: var(--oc-fill2); }
.wh-s i.on { background: var(--ws-blue); }
.wh-s em { margin-left: 6px; font-style: normal; font-size: 14px; font-weight: 600; color: var(--oc-t3); font-variant-numeric: tabular-nums; }
.oc-root .wh-more { width: 100%; height: 48px; border: 0; background: none; font-size: 15px; font-weight: 600; color: var(--oc-t3); cursor: pointer; }
.wh-none { padding: 64px 0 40px; text-align: center; }
.wh-none b { font-size: 17px; font-weight: 600; color: var(--oc-t2); }
.wh-none p { margin: 6px 0 0; font-size: 14.5px; color: var(--oc-t3); }
.wh-note { margin-top: 20px; padding: 22px 20px; border-radius: 18px; background: var(--ws-card2); }
.wh-note b { font-size: 17px; font-weight: 700; }
.wh-note p { margin: 6px 0 0; font-size: 14.5px; line-height: 1.55; color: var(--oc-t3); }
.oc-root .wh-note .wr-b { width: 100%; margin-top: 16px; }
.ws-root.wide { container: wsroot / inline-size; }
.wp { flex: 1; min-height: 0; display: flex; }
.wp-side { flex: 0 0 248px; min-height: 0; overflow-y: auto; padding: 10px 0 20px; border-right: 1px solid var(--ws-line); }
.wp-role { justify-content: space-between; padding: 0 6px 8px 0; }
.wp-role b, .oc-root .wp-role-b { height: 44px; display: flex; align-items: center; gap: 4px; padding: 0 20px; border: 0; background: none; font-size: 20px; font-weight: 700; letter-spacing: -0.4px; color: var(--oc-t1); }
.oc-root .wp-role-b { cursor: pointer; }
.wp-role-b svg { color: var(--oc-t3); }
.wp-g h4 { margin: 0; padding: 18px 20px 6px; font-size: 13px; font-weight: 600; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.oc-root .wp-i { width: calc(100% - 20px); min-height: 40px; margin: 1px 10px; display: flex; align-items: center; gap: 10px; padding: 8px 10px; border: 0; border-radius: 11px; background: none; text-align: left; font-size: 15px; font-weight: 500; color: var(--oc-t2); cursor: pointer; }
.wp-i svg { color: var(--oc-t4); }
.wp-i span { flex: 1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.oc-root .wp-i.on { background: var(--ws-blue-soft); color: var(--ws-blue); font-weight: 600; }
.wp-i.on svg { color: var(--ws-blue); }
.wp-none { margin: 0; padding: 14px 20px; font-size: 14px; color: var(--oc-t3); }
.wp-side .ws-search input { height: 38px; border-radius: 11px; font-size: 14.5px; }
.wp .wh { padding: 0 28px 36px; }
.wp .wh > * { max-width: 760px; }
.oc-root .wp .wh-i { margin: 0 -12px; padding: 11px 12px; width: calc(100% + 24px); border-radius: 12px; }
.oc-root .wp .wh-i.on { background: var(--ws-blue-soft); }
@container wsroot (max-width: 1079px) { .wp:has(.wp-row, .wv-side) > .wp-side { display: none; } }
@media (hover: hover) { .oc-root .wp-i:not(.on):hover, .oc-root .wp .wh-i:not(.on):hover { background: var(--ws-card2); } }
.wp-row { flex: 0 0 372px; min-height: 0; overflow-y: auto; padding: 20px 20px 0; border-left: 1px solid var(--ws-line); background: var(--oc-card); }
.wp-row .wr-f { bottom: 0; margin: 8px 0 0; padding: 12px 0 20px; }
.wp-row .wr-gap { height: 1px; margin: 0; background: none; }
`
