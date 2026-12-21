'use client'
/**
 * 워크스페이스 › 구글 드라이브 연결(CTO · 사내 루트만) — 화면 전체 판.
 *  1) 다리(Apps Script 웹 앱) 연결: 업무용 구글 계정으로 코드 붙여 넣기 → 웹 앱 배포 → 주소 붙여 넣기 → 연결(서버가 ping 으로 확인)
 *  2) 직함마다 폴더·시트 등록: 드라이브에서 고르기(폴더 들어가기) 또는 주소 붙여 넣기 — 폴더면 그 안 시트를 전부 찾아 둔다
 *  3) 지금 동기화(시트 다시 읽기 + 캘린더 반영)
 * 다리 코드엔 비밀값이 없다(처음 [연결] 때 서버가 다리에서 한 번 받아 간다) — 화면엔 펼치지 않고 복사만.
 */
import { useCallback, useEffect, useMemo, useState } from 'react'
import { createPortal } from 'react-dom'
import { toast } from 'sonner'
import { WS_ROLES, wsApi, type WsBrowse, type WsBrowseItem, type WsSetup, type WsSource } from '@/office/lib/office-chat/workspace'
import { OFFICE_CSS, OcSheet, useClosing, useOcClass } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { WS_CSS, agoText, roleColor } from './wsKit'

const SCRIPT_NEW_URL = 'https://script.google.com/home/projects/create'

export default function SetupView({ initialRole, onClose }: { initialRole: string | null; onClose: () => void }) {
  const cls = useOcClass()
  const [closing, close] = useClosing(onClose, 260)
  const [data, setData] = useState<WsSetup | null>(null)
  const [err, setErr] = useState<string | null>(null)
  const [url, setUrl] = useState('')
  const [connecting, setConnecting] = useState(false)
  const [showSteps, setShowSteps] = useState(false)
  const [role, setRole] = useState<string>(initialRole && (WS_ROLES as readonly string[]).includes(initialRole) ? initialRole : 'CEO')
  const [paste, setPaste] = useState('')
  const [adding, setAdding] = useState(false)
  const [browse, setBrowse] = useState<null | 'sheet' | 'media'>(null)
  const [syncing, setSyncing] = useState(false)
  const [nowMs, setNowMs] = useState(() => Date.now())

  const load = useCallback(async () => {
    const r = await wsApi.setup()
    setNowMs(Date.now())
    if (!r.data?.ok) { setErr(r.data?.code === 'FORBIDDEN' ? 'CTO만 연결을 설정할 수 있어요' : r.data?.error ?? '설정을 불러오지 못했어요'); return }
    setErr(null)
    setData(r.data)
  }, [])
  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 서버에서 읽기(응답 뒤 setState)
    void load()
  }, [load])

  const connected = !!data?.bridge.connected
  const stepsOpen = !connected || showSteps
  const roleSources = useMemo(() => (data?.sources ?? []).filter((s) => s.role === role), [data, role])
  const countOf = (r: string) => (data?.sources ?? []).filter((s) => s.role === r).length

  const copyScript = async () => {
    if (!data?.script) return
    try {
      await navigator.clipboard.writeText(data.script)
      toast.success('다리 코드를 복사했어요 — Apps Script 에 붙여 넣어 주세요')
    } catch {
      toast.error('복사하지 못했어요 — PC에서 다시 해 주세요')
    }
  }

  const connect = async () => {
    const u = url.trim()
    if (!/^https:\/\/script\.google(usercontent)?\.com\//.test(u)) { toast('웹 앱 주소(https://script.google.com/macros/s/…/exec)를 붙여 넣어 주세요'); return }
    setConnecting(true)
    const r = await wsApi.connect(u)
    setConnecting(false)
    if (!r.data?.ok) { toast.error(r.data?.error ?? '연결하지 못했어요 — 배포 설정(실행: 나 · 액세스: 모든 사용자)을 확인해 주세요'); return }
    toast.success(`연결했어요${r.data.bridge?.email ? ` · ${r.data.bridge.email}` : ''}`)
    setUrl('')
    setShowSteps(false)
    void load()
  }

  const addSource = async (idOrUrl: string, label?: string, kind?: 'media') => {
    const v = idOrUrl.trim()
    if (!v) return false
    setAdding(true)
    const r = await wsApi.sourceAdd(role, v, kind)
    setAdding(false)
    if (!r.data?.ok || !r.data.source) { toast.error(r.data?.error ?? '등록하지 못했어요'); return false }
    const s = r.data.source
    setData((d) => d && ({ ...d, sources: [...d.sources.filter((x) => x.id !== s.id), s] }))
    toast.success(`${role}에 ‘${label ?? s.title}’ ${s.kind === 'media' ? '사진첩으로 ' : ''}연결했어요`)
    return true
  }

  const removeSource = async (s: WsSource) => {
    const r = await wsApi.sourceRemove(s.id)
    if (!r.data?.ok) { toast.error(r.data?.error ?? '빼지 못했어요'); return }
    setData((d) => d && ({ ...d, sources: d.sources.filter((x) => x.id !== s.id) }))
    toast(`‘${s.title}’ 연결을 뺐어요`)
  }

  const sync = async () => {
    setSyncing(true)
    const r = await wsApi.sync()
    setSyncing(false)
    if (!r.data?.ok) { toast.error(r.data?.error ?? '동기화하지 못했어요'); return }
    if (r.data.running) { toast.success('동기화를 시작했어요 — 시트가 많아 조금 걸려요(끝나면 캘린더에 저절로 들어가요)'); return }
    toast.success(`시트 ${r.data.files ?? 0}개를 읽고 캘린더에 ${r.data.events ?? 0}개 반영했어요`)
  }

  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={`${cls} oc-panel`} role="dialog" aria-modal="true" aria-label="구글 드라이브 연결" data-pull-refresh-ignore
      style={{ position: 'fixed', inset: 0, zIndex: 120, display: 'flex', flexDirection: 'column', background: 'var(--oc-sub)', animation: closing ? 'ocOut .26s cubic-bezier(.4,0,1,1) forwards' : undefined }}>
      <style>{OFFICE_CSS}</style>
      <style>{WS_CSS}</style>
      <div style={{ flex: 'none', background: 'var(--oc-bg)', paddingTop: 'var(--ft-sat, 0px)' }}>
        <div style={{ height: 56, display: 'flex', alignItems: 'center', gap: 4, padding: '0 8px' }}>
          <button type="button" className="oc-ibtn" aria-label="뒤로" onClick={close}><TossIcon name="back" size={24} /></button>
          <div style={{ flex: 1, fontSize: 17, fontWeight: 700 }}>구글 드라이브 연결</div>
        </div>
      </div>

      <div className="ws-body" style={{ paddingTop: 12 }}>
        {!data && !err && <div className="oc-skel" style={{ height: 120, borderRadius: 20 }} />}
        {err && <div className="ws-card" style={{ textAlign: 'center', fontSize: 15.5, fontWeight: 700 }}>{err}</div>}

        {data && (
          <>
            {/* 연결 상태 */}
            <div className="ws-card ws-rise">
              <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                <span className="ws-fileico" style={connected ? undefined : { background: 'rgba(232,131,12,.12)', color: 'var(--oc-warn)' }}>
                  <TossIcon name={connected ? 'checkCircle' : 'link'} size={21} />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 16, fontWeight: 700 }}>{connected ? '업무용 구글 계정 연결됨' : '아직 연결 전이에요'}</div>
                  <div style={{ marginTop: 2, fontSize: 13, color: 'var(--oc-t3)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                    {connected ? [data.bridge.email, data.bridge.checked_at ? `${agoText(data.bridge.checked_at, nowMs)} 확인` : null].filter(Boolean).join(' · ') : '아래 4단계를 한 번만 하면 돼요(PC 권장)'}
                  </div>
                </div>
                {connected && (
                  <button type="button" className="ws-chip soft" onClick={() => setShowSteps((v) => !v)}>{showSteps ? '접기' : '다시 연결'}</button>
                )}
              </div>
              {data.bridge.error && (
                <div className="ws-note" style={{ marginTop: 12, background: 'var(--oc-red-soft)', color: 'var(--oc-red)' }}>
                  <TossIcon name="warning" size={15} style={{ marginTop: 2 }} /><span>{data.bridge.error}</span>
                </div>
              )}

              {stepsOpen && (
                <div style={{ marginTop: 12 }}>
                  <div className="ws-step">
                    <i>1</i>
                    <div style={{ flex: 1 }}>
                      <p><b>업무용 구글 계정</b>으로 Apps Script 새 프로젝트를 열어요.</p>
                      <a href={SCRIPT_NEW_URL} target="_blank" rel="noopener noreferrer" className="ws-chip soft" style={{ marginTop: 8, textDecoration: 'none' }}>
                        <TossIcon name="share" size={14} />Apps Script 열기
                      </a>
                    </div>
                  </div>
                  <div className="ws-step">
                    <i>2</i>
                    <div style={{ flex: 1 }}>
                      <p>원래 있던 코드를 지우고 <b>다리 코드</b>를 붙여 넣은 뒤 저장해요.</p>
                      <button type="button" className="ws-chip soft on" style={{ marginTop: 8 }} onClick={() => void copyScript()}>
                        <TossIcon name="copy" size={14} />다리 코드 복사 · {data.script.split('\n').length}줄
                      </button>
                      <div style={{ marginTop: 6, fontSize: 12, color: 'var(--oc-t4)' }}>비밀값은 처음 [연결]할 때 서버가 받아 가요. 다시 연결하려면 스크립트 편집기에서 resetLink_ 를 한 번 실행하세요.</div>
                    </div>
                  </div>
                  <div className="ws-step">
                    <i>3</i>
                    <p style={{ flex: 1 }}>오른쪽 위 <b>배포 → 새 배포</b> → 유형 <b>웹 앱</b> · 실행 사용자 <b>나</b> · 액세스 권한 <b>모든 사용자</b> → 배포 → 권한 검토에서 허용해요.</p>
                  </div>
                  <div className="ws-step">
                    <i>4</i>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <p>나온 <b>웹 앱 URL</b>을 붙여 넣고 연결을 눌러요.</p>
                      <input className="oc-field" value={url} onChange={(e) => setUrl(e.target.value)} placeholder="https://script.google.com/macros/s/…/exec"
                        style={{ marginTop: 8, fontSize: 14 }} autoCapitalize="off" autoCorrect="off" spellCheck={false} />
                      <button type="button" className="oc-btn primary sm oc-press" style={{ marginTop: 8, width: '100%' }} disabled={connecting || !url.trim()} onClick={() => void connect()}>
                        {connecting ? '확인하는 중…' : '연결'}
                      </button>
                    </div>
                  </div>
                </div>
              )}
            </div>

            {/* 직함별 폴더 · 시트 */}
            <section className="ws-sec ws-rise">
              <div className="ws-sec-h"><span>직함별 폴더 · 시트 · 사진첩</span><small>폴더를 넣으면 안의 시트를 전부 찾아요</small></div>
              <div className="ws-chips" style={{ paddingBottom: 10 }}>
                {WS_ROLES.map((r) => (
                  <button key={r} type="button" className={`ws-chip soft${role === r ? ' on' : ''}`} onClick={() => setRole(r)}>
                    <span aria-hidden style={{ width: 6, height: 6, borderRadius: 3, background: roleColor(r) }} />{r}
                    {countOf(r) > 0 && <span style={{ opacity: 0.6 }}>{countOf(r)}</span>}
                  </button>
                ))}
              </div>
              <div className="ws-list">
                {roleSources.length === 0 && <div style={{ padding: '16px', fontSize: 14, color: 'var(--oc-t3)' }}>{role}에 연결된 폴더·시트가 없어요</div>}
                {roleSources.map((s) => (
                  <div key={s.id} className="ws-item" style={{ cursor: 'default' }}>
                    <span className="ws-fileico" style={s.kind === 'folder' || s.kind === 'media' ? { background: 'rgba(49,130,246,.10)', color: 'var(--oc-accent)' } : undefined}>
                      <TossIcon name={s.kind === 'folder' ? 'folder' : s.kind === 'media' ? 'picture' : 'excel'} size={20} />
                    </span>
                    <span style={{ flex: 1, minWidth: 0 }}>
                      <b>{s.title}</b>
                      <small>{s.kind === 'folder' ? '폴더 · 안의 시트 전부' : s.kind === 'media' ? '사진첩 · 안의 사진·영상을 앱에서 보기' : '시트 하나'}</small>
                    </span>
                    <button type="button" className="ws-ibtn" aria-label={`${s.title} 연결 빼기`} onClick={() => void removeSource(s)} style={{ width: 34, height: 34 }}>
                      <TossIcon name="close" size={16} />
                    </button>
                  </div>
                ))}
              </div>
              <div style={{ display: 'flex', gap: 8, marginTop: 10 }}>
                <button type="button" className="oc-btn primary sm oc-press" disabled={!connected} onClick={() => setBrowse('sheet')}>
                  <TossIcon name="folder" size={18} />시트 고르기
                </button>
                <button type="button" className="oc-btn secondary sm oc-press" disabled={!connected} onClick={() => setBrowse('media')}>
                  <TossIcon name="picture" size={18} />사진·영상 폴더
                </button>
              </div>
              <div style={{ display: 'flex', gap: 8, marginTop: 8 }}>
                <input className="oc-field" value={paste} onChange={(e) => setPaste(e.target.value)} placeholder="또는 폴더·시트 주소 붙여 넣기"
                  style={{ height: 44, fontSize: 14.5, background: 'var(--oc-card)' }} autoCapitalize="off" autoCorrect="off" spellCheck={false} disabled={!connected} />
                <button type="button" className="oc-btn secondary sm oc-press" style={{ flex: 'none', width: 72, background: 'var(--oc-card)' }} disabled={!connected || adding || !paste.trim()}
                  onClick={() => void addSource(paste).then((ok) => { if (ok) setPaste('') })}>추가</button>
              </div>
            </section>

            {/* 동기화 */}
            <section className="ws-sec ws-rise">
              <div className="ws-sec-h"><span>동기화</span><small>10분마다 저절로</small></div>
              <div className="ws-card" style={{ padding: 16 }}>
                <div style={{ fontSize: 14, color: 'var(--oc-t2)', lineHeight: 1.55 }}>
                  시트를 다시 읽고, 날짜가 있는 줄을 사내 캘린더에 넣어요. 그 시트를 볼 수 있는 이사에게만 보여요.
                </div>
                <button type="button" className="oc-btn secondary sm oc-press" style={{ marginTop: 12, width: '100%' }} disabled={!connected || syncing} onClick={() => void sync()}>
                  <span className={syncing ? 'ws-spin' : undefined} style={{ display: 'flex' }}><TossIcon name="refresh" size={18} /></span>
                  {syncing ? '읽는 중…' : '지금 동기화'}
                </button>
              </div>
            </section>
          </>
        )}
      </div>

      {browse && (
        <DriveBrowser role={role} mode={browse}
          added={new Set((data?.sources ?? []).filter((s) => s.role === role && (browse === 'media' ? s.kind === 'media' : s.kind !== 'media')).map((s) => s.drive_id))}
          onAdd={(it) => addSource(it.id, it.title, browse === 'media' ? 'media' : undefined)} onClose={() => setBrowse(null)} />
      )}
    </div>,
    document.body,
  )
}

/* ── 드라이브 둘러보기 ────────────────────────────────────────────────────── */
function DriveBrowser({ role, mode, added, onAdd, onClose }: {
  /** media = 사진첩으로 넣기(폴더만) */
  role: string; mode: 'sheet' | 'media'; added: Set<string>; onAdd: (it: WsBrowseItem) => Promise<boolean>; onClose: () => void
}) {
  const media = mode === 'media'
  const [stack, setStack] = useState<Array<{ id: string | null; title: string }>>([{ id: null, title: '내 드라이브' }])
  const [data, setData] = useState<WsBrowse | null>(null)
  const [err, setErr] = useState<string | null>(null)
  const [busy, setBusy] = useState<string | null>(null)
  const [done, setDone] = useState<Set<string>>(() => new Set())
  const cur = stack[stack.length - 1]
  /** 지금 폴더나 그 위 폴더가 이미 연결됨 = 안의 시트는 따로 넣을 필요 없음 */
  const covered = !media && stack.some((s) => !!s.id && (added.has(s.id) || done.has(s.id)))
  /** 사진첩 모드 — 지금 폴더가 이미 사진첩 */
  const curAdded = !!cur.id && (added.has(cur.id) || done.has(cur.id))

  useEffect(() => {
    let alive = true
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 폴더 바뀔 때 서버에서 읽기
    setData(null)
    setErr(null)
    void wsApi.browse(cur.id ?? undefined).then((r) => {
      if (!alive) return
      if (!r.data?.ok) { setErr(r.data?.error ?? '드라이브를 읽지 못했어요'); return }
      setData(r.data)
    })
    return () => { alive = false }
  }, [cur.id])

  const items = useMemo(() => {
    const order = { folder: 0, sheet: 1, excel: 2, other: 3 } as const
    return (data?.items ?? []).slice().sort((a, b) => order[a.kind] - order[b.kind] || a.title.localeCompare(b.title, 'ko'))
  }, [data])

  const add = async (it: WsBrowseItem) => {
    setBusy(it.id)
    const ok = await onAdd(it)
    setBusy(null)
    if (ok) setDone((s) => new Set(s).add(it.id))
  }

  return (
    <OcSheet onClose={onClose} z={140}>
      {() => (
        <div style={{ minHeight: '62dvh', display: 'flex', flexDirection: 'column' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            {stack.length > 1 && (
              <button type="button" className="ws-ibtn" aria-label="위 폴더" onClick={() => setStack((s) => s.slice(0, -1))}><TossIcon name="back" size={20} /></button>
            )}
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 12.5, fontWeight: 600, color: roleColor(role) }}>{role}에 {media ? '사진첩 연결' : '연결'}</div>
              <div style={{ fontSize: 19, fontWeight: 700, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{cur.title}</div>
            </div>
            {media && cur.id && curAdded && (
              <span style={{ fontSize: 13, fontWeight: 700, color: 'var(--oc-ok)', display: 'flex', alignItems: 'center', gap: 3, whiteSpace: 'nowrap' }}><TossIcon name="check" size={15} />사진첩 연결됨</span>
            )}
            {media && cur.id && !curAdded && (
              <button type="button" className="ws-chip soft on" disabled={busy === cur.id}
                onClick={() => void add({ id: cur.id!, title: cur.title, kind: 'folder', url: data?.folder?.url ?? '', updated_at: null })}>
                이 폴더를 사진첩으로
              </button>
            )}
            {cur.id && covered && (
              <span style={{ fontSize: 13, fontWeight: 700, color: 'var(--oc-ok)', display: 'flex', alignItems: 'center', gap: 3, whiteSpace: 'nowrap' }}><TossIcon name="check" size={15} />폴더 연결됨</span>
            )}
            {!media && cur.id && !covered && (
              <button type="button" className="ws-chip soft on" disabled={busy === cur.id}
                onClick={() => void add({ id: cur.id!, title: cur.title, kind: 'folder', url: data?.folder?.url ?? '', updated_at: null })}>
                이 폴더 통째로
              </button>
            )}
          </div>
          {stack.length > 2 && (
            <div style={{ marginTop: 6, fontSize: 12.5, color: 'var(--oc-t4)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {stack.map((s) => s.title).join(' › ')}
            </div>
          )}
          <div style={{ marginTop: 12, flex: 1 }}>
            {!data && !err && [0, 1, 2, 3, 4].map((i) => <div key={i} className="oc-skel" style={{ height: 56, borderRadius: 14, marginTop: i ? 8 : 0 }} />)}
            {err && <div className="ws-note">{err}</div>}
            {data && items.length === 0 && <div className="ws-note">비어 있는 폴더예요</div>}
            {data && items.length > 0 && (
              <div className="ws-list" style={{ boxShadow: 'none', background: 'var(--oc-fill)' }}>
                {items.map((it) => {
                  const isAdded = added.has(it.id) || done.has(it.id)
                  const canAdd = media ? it.kind === 'folder' : it.kind === 'folder' || it.kind === 'sheet'
                  return (
                    <div key={it.id} className="ws-item" role={it.kind === 'folder' ? 'button' : undefined}
                      style={{ cursor: it.kind === 'folder' ? 'pointer' : 'default' }}
                      onClick={() => { if (it.kind === 'folder') setStack((s) => [...s, { id: it.id, title: it.title }]) }}>
                      <span className="ws-fileico" style={it.kind === 'folder' ? { background: 'rgba(49,130,246,.10)', color: 'var(--oc-accent)' } : it.kind === 'sheet' ? undefined : { background: 'var(--oc-fill2)', color: 'var(--oc-t3)' }}>
                        <TossIcon name={it.kind === 'folder' ? 'folder' : it.kind === 'other' ? 'file' : 'excel'} size={19} />
                      </span>
                      <span style={{ flex: 1, minWidth: 0 }}>
                        <b style={it.kind === 'other' || it.kind === 'excel' || (media && it.kind !== 'folder') ? { color: 'var(--oc-t3)' } : undefined}>{it.title}</b>
                        <small>{it.kind === 'folder' ? '폴더' : media ? '폴더를 골라 주세요' : it.kind === 'sheet' ? '구글 시트' : it.kind === 'excel' ? '엑셀 파일 — 구글 시트로 변환하면 연결돼요' : '시트가 아니에요'}</small>
                      </span>
                      {canAdd && covered && !isAdded && it.kind === 'sheet' && <span style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--oc-t4)', whiteSpace: 'nowrap' }}>폴더로 연결됨</span>}
                      {canAdd && !(covered && !isAdded && it.kind === 'sheet') && (isAdded
                        ? <span style={{ fontSize: 13, fontWeight: 700, color: 'var(--oc-ok)', display: 'flex', alignItems: 'center', gap: 3 }}><TossIcon name="check" size={15} />연결됨</span>
                        : <button type="button" className="ws-chip soft on" disabled={busy === it.id} onClick={(e) => { e.stopPropagation(); void add(it) }}>{busy === it.id ? '…' : '추가'}</button>)}
                      {it.kind === 'folder' && <span style={{ color: 'var(--oc-t4)', display: 'flex' }}><TossIcon name="arrowRight" size={16} /></span>}
                    </div>
                  )
                })}
              </div>
            )}
          </div>
        </div>
      )}
    </OcSheet>
  )
}
