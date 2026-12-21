'use client'

/**
 * 서랍 '노션' 탭 = 사내 QA 보드(사장 녹화 2026-11-19 · 노션 iOS 'QA' 데이터베이스 프레임별 이식).
 *
 * 녹화 → 이 화면
 *   · 그림 표지 + 페이지 아이콘 + 큰 제목          → QaCover(추상 물결 SVG) + 고리 아이콘 + '원라인 QA'
 *   · '☷ 보기 이름 ⌄' · 검색 · 필터 · 정렬 · 파란 '+' → 보기(보드/목록) · 검색 줄 · 필터 시트 · 정렬 시트 · [+ 새로]
 *   · 칸반(칸 폭 ~248 · 옅은 색 칸 · 머리 알약(점+이름)+개수+'+') → 수정 요청 · 재수정 요청 · 진행 중 · 작업 완료(보류 = 맨 끝 '숨긴 그룹')
 *   · 흰 카드(r8 · 얇은 테) = 고리 아이콘 + 제목 + 태그 · 칸 끝 '+ 새 프로젝트' → '+ 새 항목'
 *   · 아래 떠 있는 유리(☰ · 'AI에게 질문하기' · 쓰기)  → 앱 네이티브 유리 floating(가운데 '이슈 찾기' · 오른쪽 쓰기) · 웹은 같은 모양 backdrop-filter
 *   · 카드 누름 → 뼈대 → 상세(QaCardPage)
 * 길게 누름(또는 오른쪽 클릭) = 칸 옮기기 시트. 손으로 옮겨도 그 뒤 작업 상태가 바뀌면 작업 상태가 이긴다(서버 qa-server.ts).
 * 카드에 걸린 작업이 끝나면 서버가 읽을 때 '작업 완료'로 옮긴다 → 8초마다 다시 읽어 저절로 옮겨지는 것이 보인다.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { kstYmd, officeCall } from '@/office/lib/office-chat/client'
import {
  QA_BOARD_STATUSES, QA_DEV_LABEL, QA_DEVICES, QA_KIND_LABEL, QA_KINDS, QA_LIMITS, QA_SORT_LABEL, QA_SOURCE_LABEL, QA_STATUS_LABEL, QA_STATUS_TONE, QA_STATUSES,
  qaGroups, qaMatches, qaSorted,
  type QaCard, type QaCardSummary, type QaDevice, type QaKind, type QaSort, type QaSource, type QaStatus,
} from '@/office/lib/office-chat/qa'
import { KSheet, Spinner, TossIcon, useKToast } from '../chat/chatKit'
import { ChatSearchField } from '../chat/ChatSearchField'
import { DeviceTag, KindTag, QA_CSS, QaCover, QaPageIcon, StatusPill, Tag, agoLabel, toneOf, usDate } from './qaKit'
import { QaCardPage } from './QaCardPage'

type Filter = { kinds: QaKind[]; devices: QaDevice[]; sources: QaSource[] }
const NO_FILTER: Filter = { kinds: [], devices: [], sources: [] }
type Sheet = null | { k: 'filter' } | { k: 'sort' } | { k: 'view' } | { k: 'new'; status: QaStatus } | { k: 'move'; card: QaCardSummary }
type ListResp = { cards: QaCardSummary[]; can_handoff: boolean; can_kakao: boolean }

const POLL_MS = 8000
const HOLD_MS = 450
const SOURCES: QaSource[] = ['manual', 'issue', 'dev_inbox']

export function QaBoard({ employeeId, dark, native, cmd, onOverlay }: {
  employeeId: string
  dark: boolean
  /** 앱이 떠 있는 단추를 그린다(웹은 제 단추를 그린다) */
  native: boolean
  /** 앱 떠 있는 단추 누름 — n 이 바뀔 때마다 한 번 */
  cmd: { k: 'find' | 'new'; n: number } | null
  /** 시트가 떠 있나 — 서랍이 앱 단추를 거두고 머리를 어둡게 */
  onOverlay: (open: boolean) => void
}) {
  const [cards, setCards] = useState<QaCardSummary[] | null>(null)
  const [state, setState] = useState<'ok' | 'error' | 'not_ready'>('ok')
  const [canHandoff, setCanHandoff] = useState(false)
  const [view, setView] = useState<'board' | 'list'>('board')
  const [query, setQuery] = useState('')
  const [searchOpen, setSearchOpen] = useState(false)
  const [filter, setFilter] = useState<Filter>(NO_FILTER)
  const [sort, setSort] = useState<QaSort>('updated')
  const [showHold, setShowHold] = useState(false)
  const [sheet, setSheet] = useState<Sheet>(null)
  const [open, setOpen] = useState<{ id: string; seed: QaCardSummary | null } | null>(null)
  const [toastNode, toast] = useKToast()
  const searchBoxRef = useRef<HTMLDivElement | null>(null)
  const loading = useRef(false)
  /** 이미 보이는 카드가 있으면 다시 읽기 실패로 화면을 오류로 덮지 않는다 */
  const hasCards = useRef(false)
  useEffect(() => { hasCards.current = !!cards }, [cards])

  const load = useCallback(async () => {
    if (loading.current) return
    loading.current = true
    const r = await officeCall<ListResp>(employeeId, 'qa_list', {}, 20_000)
    loading.current = false
    if (r.data?.ok) {
      setCards(r.data.cards)
      setCanHandoff(!!r.data.can_handoff)
      setState('ok')
    } else if (r.data?.code === 'NOT_READY_QA') setState('not_ready')
    else if (!hasCards.current) setState('error')
  }, [employeeId])

  // eslint-disable-next-line react-hooks/set-state-in-effect -- 열 때 한 번 서버에서 읽는다(setState 는 응답 뒤)
  useEffect(() => { void load() }, [load])
  // 8초마다 다시 읽기(보이는 동안 · 카드 판이 안 떠 있을 때) — 작업이 끝나면 카드가 저절로 '작업 완료'로 옮겨지는 게 보인다
  useEffect(() => {
    if (open) return
    const t = window.setInterval(() => { if (document.visibilityState === 'visible') void load() }, POLL_MS)
    const vis = () => { if (document.visibilityState === 'visible') void load() }
    document.addEventListener('visibilitychange', vis)
    return () => { window.clearInterval(t); document.removeEventListener('visibilitychange', vis) }
  }, [open, load])

  useEffect(() => { onOverlay(!!sheet) }, [sheet, onOverlay])
  useEffect(() => () => onOverlay(false), [onOverlay])

  const openSearch = useCallback(() => {
    setSearchOpen(true)
    // 이미 열린 칸을 다시 부르면(떠 있는 '이슈 찾기') 글칸에 손을 준다 — iOS 앱이면 InlineGlass 가 이 포커스를 네이티브 유리 글칸으로 넘긴다
    window.setTimeout(() => { const box = searchBoxRef.current; box?.querySelector('input')?.focus(); box?.scrollIntoView({ block: 'center', behavior: 'smooth' }) }, 60)
  }, [])
  // 앱 떠 있는 단추
  const lastCmd = useRef(0)
  useEffect(() => {
    if (!cmd || cmd.n === lastCmd.current) return
    lastCmd.current = cmd.n
    // 앱 유리 단추 누름(바깥 사건)을 검색 줄·새 항목 시트로 옮긴다(n 이 바뀔 때 한 번)
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 위 까닭
    if (cmd.k === 'find') openSearch()
    else setSheet({ k: 'new', status: 'todo' })
  }, [cmd, openSearch])

  const shown = useMemo(() => {
    if (!cards) return null
    const f = cards.filter((c) => qaMatches(c, query)
      && (!filter.kinds.length || filter.kinds.includes(c.kind))
      && (!filter.devices.length || c.devices.some((d) => filter.devices.includes(d)))
      && (!filter.sources.length || filter.sources.includes(c.source)))
    return qaSorted(f, sort)
  }, [cards, query, filter, sort])
  const groups = useMemo(() => (shown ? qaGroups(shown) : null), [shown])
  const filterOn = filter.kinds.length + filter.devices.length + filter.sources.length

  const patchLocal = (c: QaCardSummary | QaCard) => setCards((list) => {
    if (!list) return list
    const i = list.findIndex((x) => x.id === c.id)
    const slim: QaCardSummary = {
      id: c.id, title: c.title, kind: c.kind, status: c.status, feature: c.feature, sub_feature: c.sub_feature, devices: c.devices, test_date: c.test_date, source: c.source,
      dev_status: c.dev_status, auto: c.auto, photo_count: c.photo_count, comment_count: c.comment_count, recheck_result: c.recheck_result, created_by_name: c.created_by_name,
      created_at: c.created_at, updated_at: c.updated_at,
    }
    return i < 0 ? [slim, ...list] : list.map((x, j) => (j === i ? slim : x))
  })

  const move = async (c: QaCardSummary, status: QaStatus) => {
    if (c.status === status) return
    patchLocal({ ...c, status, auto: false, updated_at: new Date().toISOString() })
    const r = await officeCall<{ card: QaCardSummary | null }>(employeeId, 'qa_move', { id: c.id, status })
    if (r.data?.ok && r.data.card) { patchLocal(r.data.card); toast(`'${QA_STATUS_LABEL[status]}'(으)로 옮겼어요`) }
    else { patchLocal(c); toast(r.data?.error ?? '옮기지 못했어요') }
  }

  const holdCount = groups?.hold.length ?? 0
  const columns: QaStatus[] = showHold ? [...QA_BOARD_STATUSES, 'hold'] : [...QA_BOARD_STATUSES]

  return (
    <div className="k-fade" data-qa-board style={{ paddingBottom: native ? 12 : 84 }}>
      <style>{QA_CSS}</style>
      {/* 표지 + 아이콘 + 제목 */}
      <div style={{ position: 'relative', margin: '0 12px' }}>
        <QaCover height={92} dark={dark} radius={12} />
        <span aria-hidden style={{ position: 'absolute', left: 14, bottom: -20, width: 46, height: 46, borderRadius: 12, background: 'var(--k-card)', display: 'flex', alignItems: 'center', justifyContent: 'center',
          boxShadow: '0 0 0 .5px var(--qa-card-line), 0 2px 8px var(--qa-card-drop)' }}><QaPageIcon size={26} dark={dark} /></span>
      </div>
      <div style={{ padding: '28px 18px 0' }}>
        <div style={{ fontSize: 24, fontWeight: 700, letterSpacing: -0.5 }}>원라인 QA</div>
        <div style={{ marginTop: 4, fontSize: 13, lineHeight: 1.5, color: 'var(--k-t3)', wordBreak: 'keep-all' }}>이슈 처리 상황을 상태별로 봐요. 작업이 끝나면 저절로 &lsquo;작업 완료&rsquo;로 옮겨져요.</div>
      </div>

      {/* 보기 · 도구 줄 */}
      <div style={{ display: 'flex', alignItems: 'center', gap: 2, padding: '12px 10px 6px 12px' }}>
        <button type="button" className="qa-prop" onClick={() => setSheet({ k: 'view' })} style={{ width: 'auto', minHeight: 34, padding: '0 8px', gap: 6 }} aria-label="보기 바꾸기">
          <span style={{ display: 'flex', color: 'var(--k-t2)' }}><TossIcon name={view === 'board' ? 'tableVertical' : 'listLines'} size={17} /></span>
          <span style={{ fontSize: 14.5, fontWeight: 600 }}>{view === 'board' ? '상태별 보드' : '상태별 목록'}</span>
          <span style={{ display: 'flex', color: 'var(--k-t3)' }}><TossIcon name="arrowDown" size={13} /></span>
        </button>
        <span style={{ flex: 1 }} />
        <button type="button" className={`qa-tool${searchOpen || query ? ' on' : ''}`} aria-label="검색" onClick={() => (searchOpen ? (setSearchOpen(false), setQuery('')) : openSearch())}><TossIcon name="search" size={19} /></button>
        <button type="button" className={`qa-tool${filterOn ? ' on' : ''}`} aria-label="필터" onClick={() => setSheet({ k: 'filter' })}>
          <TossIcon name="listLines" size={19} />
          {filterOn > 0 && <span style={{ position: 'absolute', top: 4, right: 4, minWidth: 14, height: 14, borderRadius: 7, background: 'var(--k-blue)', color: '#FFFFFF', fontSize: 9.5, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '0 3px', letterSpacing: 0 }}>{filterOn}</span>}
        </button>
        <button type="button" className={`qa-tool${sort !== 'updated' ? ' on' : ''}`} aria-label="정렬" onClick={() => setSheet({ k: 'sort' })}>
          {/* 정렬 = 위·아래 꺾쇠 겹침(토스 아이콘 둘) */}
          <span style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}><TossIcon name="arrowUp" size={15} style={{ marginBottom: -6 }} /><TossIcon name="arrowDown" size={15} /></span>
        </button>
        <button type="button" className="k-press" onClick={() => setSheet({ k: 'new', status: 'todo' })}
          style={{ marginLeft: 4, height: 32, padding: '0 11px 0 8px', borderRadius: 8, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', fontSize: 14, fontWeight: 600, display: 'flex', alignItems: 'center', gap: 4 }}>
          <TossIcon name="plus" size={16} />새로
        </button>
      </div>
      {searchOpen && (
        // 검색칸 = iOS 앱이면 네이티브 유리 글칸(261219 사장 "인풋이나 버튼 전부 네이티브 리퀴드 글래스로")
        <div ref={searchBoxRef} className="k-fade" style={{ margin: '0 12px 6px', display: 'flex', alignItems: 'center', gap: 8 }}>
          <ChatSearchField autoFocus value={query} onChange={setQuery} label="QA 찾기" placeholder="제목 · 기능 · 기기로 찾기" onClose={() => { setQuery(''); setSearchOpen(false) }} />
          <button type="button" className="qa-tool" aria-label="검색 닫기" onClick={() => { setQuery(''); setSearchOpen(false) }} style={{ width: 30, height: 30 }}><TossIcon name="close" size={15} /></button>
        </div>
      )}
      {filterOn > 0 && (
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', padding: '0 12px 8px', scrollbarWidth: 'none' }}>
          {filter.kinds.map((k) => <FilterChip key={k} text={QA_KIND_LABEL[k]} onClear={() => setFilter((f) => ({ ...f, kinds: f.kinds.filter((x) => x !== k) }))} />)}
          {filter.devices.map((d) => <FilterChip key={d} text={QA_DEVICES.find((x) => x.key === d)?.label ?? d} onClear={() => setFilter((f) => ({ ...f, devices: f.devices.filter((x) => x !== d) }))} />)}
          {filter.sources.map((s) => <FilterChip key={s} text={QA_SOURCE_LABEL[s]} onClear={() => setFilter((f) => ({ ...f, sources: f.sources.filter((x) => x !== s) }))} />)}
        </div>
      )}

      {/* 본문 */}
      {state === 'not_ready' ? (
        <EmptyNote icon="clock" title="QA 보드를 준비하고 있어요" sub="잠시 뒤에 다시 열어 주세요." />
      ) : !groups ? (
        state === 'error' ? <EmptyNote icon="warning" title="불러오지 못했어요" sub="연결을 확인하고 다시 시도해 주세요." action={{ text: '다시 시도', run: () => void load() }} />
          : <BoardSkeleton />
      ) : view === 'board' ? (
        <div data-qa-kanban style={{ display: 'flex', gap: 8, overflowX: 'auto', padding: '2px 12px 10px', scrollbarWidth: 'none', WebkitOverflowScrolling: 'touch', alignItems: 'flex-start' }}>
          {columns.map((s) => (
            <Column key={s} status={s} dark={dark} cards={groups[s]} query={query}
              onOpen={(c) => setOpen({ id: c.id, seed: c })} onHold={(c) => setSheet({ k: 'move', card: c })}
              onAdd={() => setSheet({ k: 'new', status: s })} onHide={s === 'hold' ? () => setShowHold(false) : undefined} />
          ))}
          {!showHold && (
            <button type="button" className="k-press" onClick={() => setShowHold(true)} aria-label="숨긴 그룹 펼치기"
              style={{ flexShrink: 0, width: 132, minHeight: 92, borderRadius: 10, border: '1px dashed var(--k-line)', background: 'transparent', color: 'var(--k-t3)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 6, padding: 10 }}>
              <span style={{ display: 'flex' }}><TossIcon name="dots" size={18} /></span>
              <span style={{ fontSize: 12.5, lineHeight: 1.4, textAlign: 'center' }}>숨긴 그룹<br />보류 <b style={{ fontWeight: 700, letterSpacing: 0 }}>{holdCount}</b></span>
            </button>
          )}
        </div>
      ) : (
        <div style={{ padding: '2px 0 8px' }}>
          {QA_STATUSES.map((s) => (
            <ListGroup key={s} status={s} dark={dark} cards={groups[s]} onOpen={(c) => setOpen({ id: c.id, seed: c })} onHold={(c) => setSheet({ k: 'move', card: c })} onAdd={() => setSheet({ k: 'new', status: s })} />
          ))}
        </div>
      )}
      {groups && cards && cards.length === 0 && state === 'ok' && (
        <div style={{ padding: '6px 22px 4px', fontSize: 13, lineHeight: 1.55, color: 'var(--k-t3)', wordBreak: 'keep-all' }}>
          아직 등록된 항목이 없어요. [새로]로 직접 적거나, 채팅에서 버그·추가개발 이슈가 생기면 여기에 저절로 올라와요.
        </div>
      )}
      {groups && shown && cards && cards.length > 0 && shown.length === 0 && (
        <div style={{ padding: '6px 22px', fontSize: 13, color: 'var(--k-t3)' }}>조건에 맞는 항목이 없어요.</div>
      )}

      {/* 웹(앱 유리 없음) — 앱과 같은 자리 · 같은 모양의 떠 있는 유리 단추 */}
      {!native && !open && (
        <div style={{ position: 'fixed', left: 0, right: 0, bottom: 'calc(var(--k-sb) + 14px)', zIndex: 6, pointerEvents: 'none', display: 'flex', justifyContent: 'center' }}>
          <button type="button" className="k-glass k-press" onClick={openSearch}
            style={{ pointerEvents: 'auto', height: 46, padding: '0 20px', borderRadius: 23, border: 0, color: 'var(--k-t1)', fontSize: 15, fontWeight: 600, display: 'flex', alignItems: 'center', gap: 7 }}>
            <TossIcon name="search" size={18} />이슈 찾기
          </button>
          <button type="button" aria-label="새 항목" className="k-circle k-glass" onClick={() => setSheet({ k: 'new', status: 'todo' })}
            style={{ pointerEvents: 'auto', position: 'absolute', right: 16, bottom: -2, width: 50, height: 50, borderRadius: 25 }}>
            <TossIcon name="pencil" size={21} />
          </button>
        </div>
      )}

      {sheet?.k === 'new' && (
        <NewSheet employeeId={employeeId} status={sheet.status} dark={dark} onClose={() => setSheet(null)}
          onMade={(c) => { patchLocal(c); setSheet(null); window.setTimeout(() => setOpen({ id: c.id, seed: c }), 180) }} />
      )}
      {sheet?.k === 'move' && <MoveSheet card={sheet.card} dark={dark} onClose={() => setSheet(null)} onMove={(s) => void move(sheet.card, s)} onOpen={() => { const c = sheet.card; setSheet(null); window.setTimeout(() => setOpen({ id: c.id, seed: c }), 160) }} />}
      {sheet?.k === 'filter' && <FilterSheet filter={filter} onChange={setFilter} onClose={() => setSheet(null)} />}
      {sheet?.k === 'sort' && <PickSheet title="정렬" value={sort} options={(Object.keys(QA_SORT_LABEL) as QaSort[]).map((k) => [k, QA_SORT_LABEL[k]])} onPick={(v) => setSort(v as never)} onClose={() => setSheet(null)} />}
      {sheet?.k === 'view' && <PickSheet title="보기" value={view} options={[['board', '상태별 보드'], ['list', '상태별 목록']]} onPick={(v) => setView(v as never)} onClose={() => setSheet(null)} />}
      {open && (
        <QaCardPage employeeId={employeeId} id={open.id} seed={open.seed} canHandoff={canHandoff}
          onClose={() => { setOpen(null); void load() }}
          onChanged={patchLocal}
          onDeleted={(id) => { setCards((l) => l?.filter((c) => c.id !== id) ?? l); toast('지웠어요') }} />
      )}
      {toastNode}
    </div>
  )
}

// ── 칸(보드) ────────────────────────────────────────────────────────────────

function Column({ status, dark, cards, query, onOpen, onHold, onAdd, onHide }: {
  status: QaStatus; dark: boolean; cards: QaCardSummary[]; query: string
  onOpen: (c: QaCardSummary) => void; onHold: (c: QaCardSummary) => void; onAdd: () => void; onHide?: () => void
}) {
  const t = toneOf(QA_STATUS_TONE[status], dark)
  return (
    <section className="qa-col k-rise" aria-label={`${QA_STATUS_LABEL[status]} ${cards.length}개`} style={{ background: t.bg }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, height: 30, padding: '0 2px 0 4px' }}>
        <StatusPill status={status} dark={dark} size="sm" />
        <span style={{ fontSize: 13, color: t.text, fontWeight: 500, letterSpacing: 0 }}>{cards.length}</span>
        <span style={{ flex: 1 }} />
        {onHide && <button type="button" className="qa-tool" aria-label="보류 숨기기" onClick={onHide} style={{ width: 28, height: 28, color: t.text }}><TossIcon name="eyeOff" size={15} /></button>}
        <button type="button" className="qa-tool" aria-label={`${QA_STATUS_LABEL[status]}에 새 항목`} onClick={onAdd} style={{ width: 28, height: 28, color: t.text }}><TossIcon name="plus" size={16} /></button>
      </div>
      {cards.map((c, i) => <CardTile key={c.id} c={c} dark={dark} index={i} query={query} onOpen={() => onOpen(c)} onHold={() => onHold(c)} />)}
      <button type="button" className="qa-add" onClick={onAdd} style={{ color: t.text }}><TossIcon name="plus" size={15} />새 항목</button>
    </section>
  )
}

/** 길게 누름 = 옮기기(450ms · 8px 넘게 움직이면 취소) · 그냥 누름 = 열기 */
function useHold(onTap: () => void, onHold: () => void) {
  const timer = useRef<number | null>(null)
  const at = useRef<{ x: number; y: number } | null>(null)
  const fired = useRef(false)
  const [held, setHeld] = useState(false)
  const clear = () => { if (timer.current) window.clearTimeout(timer.current); timer.current = null; setHeld(false) }
  useEffect(() => () => { if (timer.current) window.clearTimeout(timer.current) }, [])
  return {
    held,
    bind: {
      onPointerDown: (e: React.PointerEvent) => {
        if (e.button !== 0) return
        fired.current = false
        at.current = { x: e.clientX, y: e.clientY }
        timer.current = window.setTimeout(() => {
          fired.current = true
          setHeld(true)
          try { navigator.vibrate?.(10) } catch { /* 없어도 그만 */ }
          window.setTimeout(() => { setHeld(false); onHold() }, 90)
        }, HOLD_MS)
      },
      onPointerMove: (e: React.PointerEvent) => {
        const a = at.current
        if (a && Math.hypot(e.clientX - a.x, e.clientY - a.y) > 8) clear()
      },
      onPointerUp: () => { if (timer.current) window.clearTimeout(timer.current); timer.current = null },
      onPointerCancel: clear,
      onPointerLeave: () => { if (timer.current) window.clearTimeout(timer.current); timer.current = null },
      onClick: () => { if (fired.current) { fired.current = false; return } onTap() },
      onContextMenu: (e: React.MouseEvent) => { e.preventDefault(); if (!fired.current) onHold() },
    },
  }
}

function CardTile({ c, dark, index, query, onOpen, onHold }: { c: QaCardSummary; dark: boolean; index: number; query: string; onOpen: () => void; onHold: () => void }) {
  const { held, bind } = useHold(onOpen, onHold)
  const working = c.dev_status === 'submitted' || c.dev_status === 'in_progress'
  return (
    <button type="button" className={`qa-card k-rise${held ? ' held' : ''}`} data-qa-card={c.id} {...bind} style={{ animationDelay: `${Math.min(index, 10) * 22}ms` }}>
      <span style={{ display: 'flex', alignItems: 'flex-start', gap: 7 }}>
        <span style={{ paddingTop: 1 }}><QaPageIcon size={16} dark={dark} /></span>
        <span style={{ flex: 1, minWidth: 0, fontSize: 14.5, fontWeight: 600, lineHeight: 1.4, display: '-webkit-box', WebkitLineClamp: 3, WebkitBoxOrient: 'vertical', overflow: 'hidden', wordBreak: 'break-word' }}>
          <Mark text={c.title} query={query} />
        </span>
      </span>
      <span style={{ display: 'flex', flexWrap: 'wrap', gap: 4 }}>
        <KindTag kind={c.kind} dark={dark} />
        {c.devices.map((d) => <DeviceTag key={d} device={d} dark={dark} />)}
        {c.feature && <Tag tone="gray" dark={dark}>{c.feature}</Tag>}
      </span>
      {(working || c.auto || c.photo_count > 0 || c.comment_count > 0 || c.test_date) && (
        <span style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 12, color: 'var(--k-t3)', letterSpacing: 0, minWidth: 0 }}>
          {working ? (
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5, color: 'var(--k-blue)', fontWeight: 600, minWidth: 0 }}>
              <Spinner size={10} color="var(--k-blue)" />{QA_DEV_LABEL[c.dev_status ?? ''] ?? '작업 중'}
            </span>
          ) : c.auto && c.status === 'done' ? (
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, color: toneOf('blue', dark).text, fontWeight: 600 }}><TossIcon name="checkCircle" size={13} />작업 끝 · 자동</span>
          ) : c.auto && c.status === 'redo' ? (
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, color: toneOf('orange', dark).text, fontWeight: 600 }}><TossIcon name="warning" size={13} />작업 실패 · 자동</span>
          ) : null}
          <span style={{ flex: 1 }} />
          {c.photo_count > 0 && <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3 }}><TossIcon name="picture" size={13} />{c.photo_count}</span>}
          {c.comment_count > 0 && <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3 }}><TossIcon name="chat" size={13} />{c.comment_count}</span>}
          {c.test_date && <span>{usDate(c.test_date)}</span>}
        </span>
      )}
    </button>
  )
}

/** 찾는 글 형광펜 */
function Mark({ text, query }: { text: string; query: string }) {
  const q = query.trim()
  if (!q) return <>{text}</>
  const words = q.split(/\s+/).filter(Boolean).map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
  const parts = text.split(new RegExp(`(${words.join('|')})`, 'gi'))
  return <>{parts.map((p, i) => (i % 2 ? <mark key={i} style={{ background: 'var(--k-hit)', color: 'inherit', borderRadius: 3 }}>{p}</mark> : p))}</>
}

// ── 목록 보기 ───────────────────────────────────────────────────────────────

function ListGroup({ status, dark, cards, onOpen, onHold, onAdd }: { status: QaStatus; dark: boolean; cards: QaCardSummary[]; onOpen: (c: QaCardSummary) => void; onHold: (c: QaCardSummary) => void; onAdd: () => void }) {
  const t = toneOf(QA_STATUS_TONE[status], dark)
  return (
    <section className="k-rise" style={{ margin: '0 12px 10px', borderRadius: 12, background: 'var(--k-card)', overflow: 'hidden', boxShadow: '0 0 0 .5px var(--qa-card-line)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, height: 40, padding: '0 6px 0 12px', background: t.bg }}>
        <StatusPill status={status} dark={dark} size="sm" />
        <span style={{ fontSize: 13, color: t.text, letterSpacing: 0 }}>{cards.length}</span>
        <span style={{ flex: 1 }} />
        <button type="button" className="qa-tool" aria-label={`${QA_STATUS_LABEL[status]}에 새 항목`} onClick={onAdd} style={{ width: 30, height: 30, color: t.text }}><TossIcon name="plus" size={16} /></button>
      </div>
      {cards.length === 0 ? <div style={{ padding: '10px 14px', fontSize: 13, color: 'var(--k-t4)' }}>비어 있어요</div>
        : cards.map((c) => <ListRow key={c.id} c={c} dark={dark} onOpen={() => onOpen(c)} onHold={() => onHold(c)} />)}
    </section>
  )
}

function ListRow({ c, dark, onOpen, onHold }: { c: QaCardSummary; dark: boolean; onOpen: () => void; onHold: () => void }) {
  const { held, bind } = useHold(onOpen, onHold)
  return (
    <button type="button" className="k-row" {...bind} style={{ minHeight: 48, gap: 8, padding: '8px 12px', borderTop: '.5px solid var(--k-line)', opacity: held ? 0.6 : 1, WebkitUserSelect: 'none', userSelect: 'none', WebkitTouchCallout: 'none' }}>
      <QaPageIcon size={16} dark={dark} />
      <span style={{ flex: 1, minWidth: 0, fontSize: 14.5, fontWeight: 500, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{c.title}</span>
      {(c.dev_status === 'submitted' || c.dev_status === 'in_progress') && <Spinner size={10} color="var(--k-blue)" />}
      <KindTag kind={c.kind} dark={dark} />
      <span style={{ fontSize: 12, color: 'var(--k-t3)', letterSpacing: 0, flexShrink: 0 }}>{agoLabel(c.updated_at)}</span>
    </button>
  )
}

// ── 빈 화면 · 뼈대 ──────────────────────────────────────────────────────────

function EmptyNote({ icon, title, sub, action }: { icon: 'clock' | 'warning'; title: string; sub: string; action?: { text: string; run: () => void } }) {
  return (
    <div className="k-fade" style={{ margin: '8px 12px', padding: '26px 18px', borderRadius: 12, background: 'var(--k-card)', textAlign: 'center' }}>
      <span style={{ display: 'inline-flex', color: 'var(--k-t3)' }}><TossIcon name={icon} size={26} /></span>
      <div style={{ marginTop: 8, fontSize: 15, fontWeight: 700 }}>{title}</div>
      <div style={{ marginTop: 4, fontSize: 13, color: 'var(--k-t3)' }}>{sub}</div>
      {action && <button type="button" className="k-press" onClick={action.run} style={{ marginTop: 14, height: 38, padding: '0 16px', borderRadius: 10, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 14, fontWeight: 600 }}>{action.text}</button>}
    </div>
  )
}

function BoardSkeleton() {
  return (
    <div aria-busy="true" aria-label="불러오는 중" style={{ display: 'flex', gap: 8, overflow: 'hidden', padding: '2px 12px 10px' }}>
      {[0, 1].map((i) => (
        <div key={i} className="qa-col" style={{ background: 'var(--k-card2)' }}>
          <span className="k-skel" style={{ width: 90, height: 22, borderRadius: 11 }} />
          {[0, 1, 2].map((j) => <span key={j} className="k-skel" style={{ height: 74, borderRadius: 8 }} />)}
        </div>
      ))}
    </div>
  )
}

function FilterChip({ text, onClear }: { text: string; onClear: () => void }) {
  return (
    <button type="button" className="qa-chip on" onClick={onClear} aria-label={`${text} 필터 빼기`} style={{ height: 30, fontSize: 13, padding: '0 8px 0 11px' }}>
      {text}<TossIcon name="close" size={12} />
    </button>
  )
}

// ── 시트 ────────────────────────────────────────────────────────────────────

function NewSheet({ employeeId, status, dark, onClose, onMade }: { employeeId: string; status: QaStatus; dark: boolean; onClose: () => void; onMade: (c: QaCard) => void }) {
  const [title, setTitle] = useState('')
  const [kind, setKind] = useState<QaKind>('bug')
  const [st, setSt] = useState<QaStatus>(status)
  const [busy, setBusy] = useState(false)
  const [err, setErr] = useState('')
  const make = async () => {
    const t = title.trim()
    if (!t || busy) return
    setBusy(true)
    setErr('')
    const r = await officeCall<{ card: QaCard | null }>(employeeId, 'qa_save', { patch: { title: t, kind, status: st, test_date: kstYmd() } })
    setBusy(false)
    if (r.data?.ok && r.data.card) onMade(r.data.card)
    else setErr(r.data?.error ?? '만들지 못했어요')
  }
  return (
    <KSheet onClose={onClose} title="새 항목" z={170}>
      {() => (
        <div style={{ padding: '6px 16px 16px' }}>
          <div style={{ borderRadius: 12, background: 'var(--k-input)', padding: '12px 14px' }}>
            <textarea className="qa-in" value={title} onChange={(e) => setTitle(e.target.value.replace(/\n/g, ' '))} maxLength={QA_LIMITS.title} autoFocus rows={2}
              placeholder="무엇이 문제인가요? 예: 정산 합계가 두 번 더해져요" aria-label="제목" onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); void make() } }} />
          </div>
          <div style={{ marginTop: 14, fontSize: 12.5, fontWeight: 600, color: 'var(--k-t3)' }}>종류</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 6 }}>
            {QA_KINDS.map((k) => <button key={k} type="button" className={`qa-chip${kind === k ? ' on' : ''}`} aria-pressed={kind === k} onClick={() => setKind(k)}>{QA_KIND_LABEL[k]}</button>)}
          </div>
          <div style={{ marginTop: 14, fontSize: 12.5, fontWeight: 600, color: 'var(--k-t3)' }}>상태</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 6, flexWrap: 'wrap' }}>
            {QA_STATUSES.map((s) => (
              <button key={s} type="button" aria-pressed={st === s} onClick={() => setSt(s)} className="k-press"
                style={{ border: 0, padding: 3, borderRadius: 15, background: 'transparent', boxShadow: st === s ? '0 0 0 2px var(--k-blue)' : 'none' }}>
                <StatusPill status={s} dark={dark} size="sm" />
              </button>
            ))}
          </div>
          {err && <div role="alert" style={{ marginTop: 12, fontSize: 13, color: 'var(--k-red2-ink)' }}>{err}</div>}
          <button type="button" className="k-press" disabled={!title.trim() || busy} onClick={() => void make()}
            style={{ width: '100%', height: 56, marginTop: 16, borderRadius: 17, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', fontSize: 17, fontWeight: 600, opacity: !title.trim() || busy ? 0.45 : 1, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}>
            {busy && <Spinner size={14} color="#FFFFFF" />}만들기
          </button>
        </div>
      )}
    </KSheet>
  )
}

function MoveSheet({ card, dark, onClose, onMove, onOpen }: { card: QaCardSummary; dark: boolean; onClose: () => void; onMove: (s: QaStatus) => void; onOpen: () => void }) {
  const linked = card.dev_status === 'submitted' || card.dev_status === 'in_progress'
  return (
    <KSheet onClose={onClose} z={170} title={<span style={{ display: 'block', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{card.title}</span>}>
      {(close) => (
        <div style={{ padding: '2px 0 12px' }}>
          <div style={{ padding: '0 20px 6px', fontSize: 12.5, color: 'var(--k-t3)' }}>{linked ? '작업 중인 항목이에요. 작업 상태가 바뀌면 그 칸으로 다시 옮겨져요.' : '옮길 칸을 고르세요'}</div>
          {QA_STATUSES.map((s) => (
            <button key={s} type="button" className="k-row" onClick={() => { onMove(s); close() }} style={{ height: 48, padding: '0 20px' }} aria-pressed={card.status === s}>
              <StatusPill status={s} dark={dark} />
              <span style={{ flex: 1 }} />
              {card.status === s && <span style={{ display: 'flex', color: 'var(--k-blue)' }}><TossIcon name="check" size={18} /></span>}
            </button>
          ))}
          <div style={{ height: .5, background: 'var(--k-line)', margin: '6px 20px' }} />
          <button type="button" className="k-row" onClick={onOpen} style={{ height: 48, padding: '0 20px', gap: 10 }}>
            <span style={{ display: 'flex', color: 'var(--k-t2)' }}><TossIcon name="document" size={19} /></span>
            <span style={{ fontSize: 15, fontWeight: 500 }}>열기</span>
          </button>
        </div>
      )}
    </KSheet>
  )
}

function FilterSheet({ filter, onChange, onClose }: { filter: Filter; onChange: (f: Filter) => void; onClose: () => void }) {
  const toggle = <K extends keyof Filter>(k: K, v: Filter[K][number]) => {
    const cur = filter[k] as Array<typeof v>
    onChange({ ...filter, [k]: cur.includes(v) ? cur.filter((x) => x !== v) : [...cur, v] })
  }
  const label = (t: string) => <div style={{ margin: '14px 0 8px', fontSize: 12.5, fontWeight: 600, color: 'var(--k-t3)' }}>{t}</div>
  return (
    <KSheet onClose={onClose} title="필터" z={170}>
      {(close) => (
        <div style={{ padding: '0 16px 16px' }}>
          {label('종류')}
          <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>{QA_KINDS.map((k) => <button key={k} type="button" className={`qa-chip${filter.kinds.includes(k) ? ' on' : ''}`} aria-pressed={filter.kinds.includes(k)} onClick={() => toggle('kinds', k)}>{QA_KIND_LABEL[k]}</button>)}</div>
          {label('테스트 기기')}
          <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>{QA_DEVICES.map((d) => <button key={d.key} type="button" className={`qa-chip${filter.devices.includes(d.key) ? ' on' : ''}`} aria-pressed={filter.devices.includes(d.key)} onClick={() => toggle('devices', d.key)}>{d.label}</button>)}</div>
          {label('어디서 왔나')}
          <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>{SOURCES.map((s) => <button key={s} type="button" className={`qa-chip${filter.sources.includes(s) ? ' on' : ''}`} aria-pressed={filter.sources.includes(s)} onClick={() => toggle('sources', s)}>{QA_SOURCE_LABEL[s]}</button>)}</div>
          <div style={{ display: 'flex', gap: 8, marginTop: 20 }}>
            <button type="button" className="k-press" onClick={() => onChange(NO_FILTER)} style={{ flex: 1, height: 56, borderRadius: 17, border: 0, background: 'var(--k-btn2)', color: 'var(--k-on-btn2)', fontSize: 17, fontWeight: 600 }}>초기화</button>
            <button type="button" className="k-press" onClick={close} style={{ flex: 1, height: 56, borderRadius: 17, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', fontSize: 17, fontWeight: 600 }}>보기</button>
          </div>
        </div>
      )}
    </KSheet>
  )
}

function PickSheet<T extends string>({ title, value, options, onPick, onClose }: { title: string; value: T; options: Array<[T, string]>; onPick: (v: T) => void; onClose: () => void }) {
  return (
    <KSheet onClose={onClose} title={title} z={170}>
      {(close) => (
        <div style={{ padding: '2px 0 12px' }}>
          {options.map(([k, label]) => (
            <button key={k} type="button" className="k-row" aria-pressed={value === k} onClick={() => { onPick(k); close() }} style={{ height: 50, padding: '0 20px' }}>
              <span style={{ flex: 1, fontSize: 15.5, fontWeight: value === k ? 700 : 500 }}>{label}</span>
              {value === k && <span style={{ display: 'flex', color: 'var(--k-blue)' }}><TossIcon name="check" size={18} /></span>}
            </button>
          ))}
        </div>
      )}
    </KSheet>
  )
}
