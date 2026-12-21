'use client'
/**
 * 사내 워크스페이스(261221 사장 — "구글 드라이브 업무 시트를 폴더 뒤져 하나하나 찾지 말고, 스케줄 옆 '워크스페이스'에서
 * 이사진(CEO·COO·CSO·CMO …)이 한 번에 보고 앱 안에서 고치게 · 서로 연동 · 아주 간편하게 · CTO 는 전부 다 보이게").
 *
 *  · 위 = 직함 칩(내가 볼 수 있는 것만 진하게 · CTO·루트는 전부) + [설정](CTO·루트)
 *  · 직함 홈 = 머리 카드(직함 · 사람 · 시트 수 · 동기화) → 놓친 업무 · 나에게 온 업무(다른 이사 시트의 담당자 = 나) · 다가오는 일정 · 시트 목록
 *  · 시트를 누르면 화면 전체 판(FileView) — 줄 = 카드, 누르면 아래 시트에서 바로 고침(구글 시트에 그대로 저장)
 *  · 캘린더 딥링크 /chat?office=workspace&ws_file=…&ws_sheet=…&ws_r=… → 그 줄을 바로 연다
 * 데이터·권한 판정은 서버(ws_*) — 화면은 숨김만 한다.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { kstYmd } from '@/office/lib/office-chat/client'
import { wsApi, type WsHome, type WsRoleCard, type WsRoleView, type WsRowRef, type WsFile } from '@/office/lib/office-chat/workspace'
import { OFFICE_CSS, useOcClass, EmptyState } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { WS_CSS, RoleBadge, Section, StatusPill, agoText, dateParts, relDayText, roleColor, timeText } from './wsKit'
import FileView, { type FileFocus } from './FileView'
import SetupView from './SetupView'

const ROLE_KEY = 'ft-ws-role-v1'

type Panel = null | { kind: 'file'; file_id: string; title: string; focus: FileFocus | null } | { kind: 'setup'; role: string | null }

/** 주소의 딥링크(ws_file · ws_sheet · ws_r) — 한 번 읽고 지운다 */
function readDeepLink(): { file_id: string; focus: FileFocus | null } | null {
  if (typeof window === 'undefined') return null
  const q = new URLSearchParams(window.location.search)
  const file_id = q.get('ws_file')
  if (!file_id) return null
  const sheet = q.get('ws_sheet')
  const r = Number(q.get('ws_r'))
  return { file_id, focus: sheet && Number.isFinite(r) && r > 0 ? { sheet, r } : null }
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
  const [refreshing, setRefreshing] = useState(false)
  const [panel, setPanel] = useState<Panel>(null)
  const [nowMs, setNowMs] = useState(() => Date.now())
  const today = useMemo(() => kstYmd(), [])
  const reqRef = useRef(0)

  const loadHome = useCallback(async () => {
    const r = await wsApi.home()
    if (!r.data?.ok) { setHomeErr(r.data?.code === 'FORBIDDEN' ? '이사진 계정만 쓸 수 있어요' : r.data?.error ?? '워크스페이스를 불러오지 못했어요'); return null }
    setHomeErr(null)
    setHome(r.data)
    return r.data
  }, [])

  const loadRole = useCallback(async (rl: string, refresh = false) => {
    const id = ++reqRef.current
    if (refresh) setRefreshing(true)
    else setLoadingRole(true)
    const r = await wsApi.role(rl, refresh)
    if (id !== reqRef.current) return
    setLoadingRole(false)
    setRefreshing(false)
    setNowMs(Date.now())
    if (!r.data?.ok) { setViewErr(r.data?.error ?? '불러오지 못했어요'); if (refresh) toast.error(r.data?.error ?? '새로 읽지 못했어요'); return }
    setViewErr(null)
    setView(r.data)
    if (refresh) toast.success('구글 시트에서 새로 읽었어요')
  }, [])

  // 첫 진입 — 홈 → 고를 직함(저장해 둔 것 > 내 직함 > 볼 수 있는 첫 직함) · 딥링크면 그 시트를 바로 연다
  useEffect(() => {
    let alive = true
    const deep = readDeepLink()
    if (deep) {
      // eslint-disable-next-line react-hooks/set-state-in-effect -- 주소에서 한 번 읽어 판을 연다
      setPanel({ kind: 'file', file_id: deep.file_id, title: '', focus: deep.focus })
      router.replace('/chat?office=workspace')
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
    const chip = document.querySelector<HTMLElement>(`.ws-chips [data-ws-role="${CSS.escape(role)}"]`)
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
    const on = () => { if (document.visibilityState === 'visible' && role && !panel) void loadRole(role) }
    document.addEventListener('visibilitychange', on)
    return () => document.removeEventListener('visibilitychange', on)
  }, [role, panel, loadRole])

  const chips = useMemo(() => {
    if (!home) return [] as WsRoleCard[]
    // 볼 수 있는 직함 + 사람·시트가 있는 직함(회색) — 빈 직함은 CTO·루트만 본다(연결하라고)
    return home.roles.filter((x) => x.can_view || x.names.length > 0 || x.files > 0)
  }, [home])

  const openRef = (it: WsRowRef) => setPanel({ kind: 'file', file_id: it.file_id, title: it.file_title, focus: { sheet: it.sheet, r: it.r } })
  const openFile = (f: WsFile) => setPanel({ kind: 'file', file_id: f.id, title: f.title, focus: null })

  const closePanel = useCallback(() => {
    setPanel(null)
    void loadHome()
    if (role) void loadRole(role)
  }, [loadHome, loadRole, role])

  const me = home?.me
  const bridge = home?.bridge

  return (
    <div className={`${cls} ws-root`} data-pull-refresh-ignore>
      <style>{OFFICE_CSS}</style>
      <style>{WS_CSS}</style>

      <div className="ws-top">
        <div className="ws-chips" role="tablist" aria-label="이사 직함">
          {!home && !homeErr && [0, 1, 2, 3].map((i) => <span key={i} className="oc-skel" style={{ flex: 'none', width: 64, height: 34, borderRadius: 17 }} />)}
          {chips.map((c) => (
            <button key={c.role} type="button" role="tab" aria-selected={role === c.role} data-ws-role={c.role}
              className={`ws-chip${role === c.role ? ' on' : ''}`}
              style={c.can_view ? undefined : { opacity: 0.42 }}
              onClick={() => {
                if (!c.can_view) { toast(`${c.role} 워크스페이스는 ${c.role}와 CTO만 볼 수 있어요`); return }
                setRole(c.role)
              }}>
              <span aria-hidden style={{ width: 7, height: 7, borderRadius: 4, background: roleColor(c.role), opacity: role === c.role ? 1 : 0.8 }} />
              {c.role}
              {c.role === me?.exec_role && <span style={{ fontSize: 11.5, fontWeight: 600, opacity: 0.7 }}>나</span>}
            </button>
          ))}
        </div>
        {me?.can_setup && (
          <button type="button" className="ws-ibtn" aria-label="구글 드라이브 연결 설정" onClick={() => setPanel({ kind: 'setup', role })}>
            <TossIcon name="setting" size={20} />
          </button>
        )}
      </div>

      <div className="ws-body">
        {homeErr && (
          <EmptyState icon={<TossIcon name="lock" size={26} />} title={homeErr} desc={'이사 직함이 있는 사내 계정만 워크스페이스를 써요.\nCTO에게 직함 등록을 부탁해 주세요.'} />
        )}

        {/* 구글 연결 안 됨 */}
        {home && bridge && !bridge.connected && (
          <div className="ws-card ws-rise" style={{ marginTop: 4, display: 'flex', gap: 14, alignItems: 'center' }}>
            <span className="ws-fileico" style={{ background: 'rgba(232,131,12,.12)', color: 'var(--oc-warn)' }}><TossIcon name="link" size={20} /></span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 15.5, fontWeight: 700 }}>구글 드라이브가 아직 연결 전이에요</div>
              <div style={{ marginTop: 3, fontSize: 13.5, color: 'var(--oc-t3)', lineHeight: 1.45 }}>
                {me?.can_setup ? '업무용 구글 계정을 한 번만 연결하면 시트를 여기서 보고 고칠 수 있어요.' : bridge.error ?? 'CTO가 연결하면 시트가 여기에 떠요.'}
              </div>
            </div>
            {me?.can_setup && <button type="button" className="oc-btn primary sm oc-press" style={{ flex: 'none', padding: '0 16px' }} onClick={() => setPanel({ kind: 'setup', role })}>연결</button>}
          </div>
        )}

        {home && !homeErr && !role && (
          <EmptyState icon={<TossIcon name="briefcase" size={26} />} title="볼 수 있는 워크스페이스가 없어요" desc="이사 직함이 정해지면 그 직함 업무가 여기에 떠요." />
        )}

        {role && (
          <RoleHome
            key={role}
            role={role}
            view={view && view.role === role ? view : null}
            err={viewErr}
            loading={loadingRole}
            refreshing={refreshing}
            canSetup={!!me?.can_setup}
            connected={!!bridge?.connected}
            isMine={role === me?.exec_role}
            today={today}
            nowMs={nowMs}
            onRefresh={() => void loadRole(role, true)}
            onRetry={() => void loadRole(role)}
            onOpenRef={openRef}
            onOpenFile={openFile}
            onSetup={() => setPanel({ kind: 'setup', role })}
          />
        )}
      </div>

      {panel?.kind === 'file' && me && (
        <FileView fileId={panel.file_id} titleHint={panel.title} focus={panel.focus} me={me} onClose={closePanel} />
      )}
      {panel?.kind === 'setup' && (
        <SetupView initialRole={panel.role} onClose={closePanel} />
      )}
    </div>
  )
}

/* ── 직함 홈 ─────────────────────────────────────────────────────────────── */
function RoleHome({ role, view, err, loading, refreshing, canSetup, connected, isMine, today, nowMs, onRefresh, onRetry, onOpenRef, onOpenFile, onSetup }: {
  role: string
  view: WsRoleView | null
  err: string | null
  loading: boolean
  refreshing: boolean
  canSetup: boolean
  connected: boolean
  isMine: boolean
  today: string
  nowMs: number
  onRefresh: () => void
  onRetry: () => void
  onOpenRef: (it: WsRowRef) => void
  onOpenFile: (f: WsFile) => void
  onSetup: () => void
}) {
  const c = roleColor(role)
  const lastFetch = useMemo(() => {
    const ts = (view?.files ?? []).map((f) => f.fetched_at).filter((x): x is string => !!x).sort()
    return ts.length ? ts[ts.length - 1] : null
  }, [view])
  const week = useMemo(() => (view?.upcoming ?? []).filter((x) => x.date && relWithin(x.date, today, 7)).length, [view, today])

  if (!view) {
    if (err && !loading) {
      return (
        <div className="ws-card ws-rise" style={{ marginTop: 8, textAlign: 'center' }}>
          <div style={{ fontSize: 15.5, fontWeight: 700 }}>{err}</div>
          <button type="button" className="oc-btn secondary sm oc-press" style={{ marginTop: 14, width: '100%' }} onClick={onRetry}>다시 불러오기</button>
        </div>
      )
    }
    return (
      <div style={{ marginTop: 6 }}>
        <div className="oc-skel" style={{ height: 136, borderRadius: 20 }} />
        <div className="oc-skel" style={{ height: 22, width: 120, borderRadius: 8, marginTop: 26 }} />
        <div className="oc-skel" style={{ height: 210, borderRadius: 20, marginTop: 12 }} />
      </div>
    )
  }

  const noSources = view.sources.length === 0 && view.files.length === 0

  return (
    <>
      {/* 머리 카드 */}
      <div className="ws-card ws-rise" style={{ marginTop: 4, position: 'relative', overflow: 'hidden' }}>
        <div aria-hidden style={{ position: 'absolute', right: -40, top: -50, width: 160, height: 160, borderRadius: 80, background: `color-mix(in srgb, ${c} 8%, transparent)` }} />
        <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 14 }}>
          <RoleBadge role={role} size={48} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 19, fontWeight: 700, letterSpacing: '-0.4px' }}>{role} 워크스페이스{isMine && <span style={{ marginLeft: 6, fontSize: 13, fontWeight: 600, color: c }}>내 업무</span>}</div>
            <div style={{ marginTop: 3, fontSize: 13.5, color: 'var(--oc-t3)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {view.names.length ? view.names.join(' · ') : '아직 이 직함인 사람이 없어요'}
            </div>
          </div>
          <button type="button" className="ws-ibtn" aria-label="구글 시트에서 새로 읽기" disabled={refreshing || !connected} onClick={onRefresh} style={!connected ? { opacity: 0.4 } : undefined}>
            <span className={refreshing ? 'ws-spin' : undefined} style={{ display: 'flex' }}><TossIcon name="refresh" size={19} /></span>
          </button>
        </div>
        <div style={{ position: 'relative', display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 8, marginTop: 16 }}>
          <Stat n={view.overdue.length} label="놓친 업무" tone={view.overdue.length ? 'var(--oc-red)' : undefined} />
          <Stat n={week} label="이번 주" tone={week ? 'var(--oc-accent)' : undefined} />
          <Stat n={view.assigned.length} label="나에게 온 업무" tone={view.assigned.length ? c : undefined} />
        </div>
        <div style={{ position: 'relative', marginTop: 12, fontSize: 12.5, color: 'var(--oc-t4)' }}>
          시트 {view.files.length}개{lastFetch ? ` · ${agoText(lastFetch, nowMs)} 읽음` : ''} · 날짜가 있는 줄은 스케줄에도 들어가요
        </div>
      </div>

      {noSources && (
        <div className="ws-card ws-rise" style={{ marginTop: 14, textAlign: 'center', padding: '26px 20px' }}>
          <div style={{ width: 52, height: 52, borderRadius: 18, margin: '0 auto', background: 'var(--oc-fill)', color: 'var(--oc-t3)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name="folder" size={24} /></div>
          <div style={{ marginTop: 12, fontSize: 16, fontWeight: 700 }}>연결된 시트가 없어요</div>
          <div style={{ marginTop: 5, fontSize: 13.5, color: 'var(--oc-t3)', lineHeight: 1.5 }}>
            {canSetup ? `구글 드라이브에서 ${role} 폴더나 시트를 고르면\n그 안 시트가 전부 여기에 떠요.` : `CTO에게 ${role} 폴더 연결을 부탁해 주세요.`}
          </div>
          {canSetup && <button type="button" className="oc-btn primary sm oc-press" style={{ marginTop: 16, width: '100%' }} onClick={onSetup}>{role} 폴더 연결하기</button>}
        </div>
      )}

      {view.overdue.length > 0 && (
        <Section title="놓친 업무" sub={`${view.overdue.length}`}>
          <RefList items={view.overdue} today={today} onOpen={onOpenRef} tone="red" showFile />
        </Section>
      )}

      {view.assigned.length > 0 && (
        <Section title="나에게 온 업무" sub="다른 이사 시트에서">
          <RefList items={view.assigned} today={today} onOpen={onOpenRef} showRole />
        </Section>
      )}

      {!noSources && (
        <Section title="다가오는 일정" sub={view.upcoming.length ? `${view.upcoming.length}` : undefined}>
          {view.upcoming.length === 0
            ? <div className="ws-list" style={{ padding: '18px 16px', fontSize: 14, color: 'var(--oc-t3)' }}>45일 안에 날짜가 있는 업무가 없어요</div>
            : <RefList items={view.upcoming} today={today} onOpen={onOpenRef} showFile />}
        </Section>
      )}

      {view.files.length > 0 && (
        <Section title="시트" sub={`${view.files.length}`} right={canSetup ? <button type="button" onClick={onSetup} style={{ border: 0, background: 'none', color: 'var(--oc-accent)', fontSize: 13.5, fontWeight: 600, cursor: 'pointer', padding: 0 }}>폴더 관리</button> : undefined}>
          <div className="ws-list">
            {view.files.map((f) => (
              <button key={f.id} type="button" className="ws-item" onClick={() => onOpenFile(f)}>
                <span className="ws-fileico"><TossIcon name="excel" size={20} /></span>
                <span style={{ flex: 1, minWidth: 0 }}>
                  <b>{f.title}</b>
                  <small>
                    {f.error ? <span style={{ color: 'var(--oc-red)' }}>{f.error}</span>
                      : [f.folder, f.updated_at ? `${agoText(f.updated_at, nowMs)} 수정` : null].filter(Boolean).join(' · ') || '구글 시트'}
                  </small>
                </span>
                <span style={{ color: 'var(--oc-t4)', display: 'flex' }}><TossIcon name="arrowRight" size={18} /></span>
              </button>
            ))}
          </div>
        </Section>
      )}
    </>
  )
}

function relWithin(ymd: string, today: string, days: number) {
  const a = Date.UTC(+ymd.slice(0, 4), +ymd.slice(5, 7) - 1, +ymd.slice(8, 10))
  const b = Date.UTC(+today.slice(0, 4), +today.slice(5, 7) - 1, +today.slice(8, 10))
  const n = Math.round((a - b) / 86_400_000)
  return n >= 0 && n < days
}

function Stat({ n, label, tone }: { n: number; label: string; tone?: string }) {
  return (
    <div style={{ background: 'var(--oc-fill)', borderRadius: 14, padding: '11px 12px' }}>
      <div style={{ fontSize: 21, fontWeight: 700, color: tone ?? 'var(--oc-t2)', letterSpacing: '-0.5px' }}>{n}</div>
      <div style={{ marginTop: 1, fontSize: 12.5, fontWeight: 600, color: 'var(--oc-t3)', whiteSpace: 'nowrap' }}>{label}</div>
    </div>
  )
}

function RefList({ items, today, onOpen, tone, showFile, showRole }: {
  items: WsRowRef[]; today: string; onOpen: (it: WsRowRef) => void; tone?: 'red'; showFile?: boolean; showRole?: boolean
}) {
  return (
    <div className="ws-list">
      {items.map((it) => {
        const dp = it.date ? dateParts(it.date) : null
        const isToday = it.date === today
        const sub = [
          it.date ? relDayText(it.date, today) : null,
          it.time ? timeText(it.time) : null,
          it.owner ? it.owner : null,
          showFile ? it.file_title : null,
        ].filter(Boolean).join(' · ')
        return (
          <button key={`${it.file_id}:${it.sheet}:${it.r}`} type="button" className="ws-item" onClick={() => onOpen(it)}>
            {dp ? (
              <span className={`ws-date${tone === 'red' ? ' red' : isToday ? ' today' : ''}`}><b>{dp.md}</b><small>{dp.dow}</small></span>
            ) : (
              <span className="ws-date"><TossIcon name="memo" size={18} color="var(--oc-t3)" /></span>
            )}
            <span style={{ flex: 1, minWidth: 0 }}>
              <b>{it.title || `${it.sheet} ${it.r}행`}</b>
              <small>
                {showRole && <span style={{ color: roleColor(it.role), fontWeight: 700 }}>{it.role} · </span>}
                {sub || it.file_title}
              </small>
            </span>
            <StatusPill s={it.status} />
          </button>
        )
      })}
    </div>
  )
}
