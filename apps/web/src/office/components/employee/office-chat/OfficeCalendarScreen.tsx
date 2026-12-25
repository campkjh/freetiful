'use client'

/**
 * 원라인 사내 캘린더 (00368 · 00370) — 2026-11-16 사장 "이건 캘린더 부분 ui인데 완벽하게 일치하게 디자인해줘 기능도 · 네이티브 버튼글래스를 사용해서 다 디자인해줘 ·
 *   인터렉션이랑 그런것도 다 똑같이 해줘 · 아이콘들은 내가 첨부한 아이콘 써주고" — 녹화(iOS 26 메신저 캘린더 · 다크 · 리퀴드 글라스)를 프레임 단위로 맞춘 판.
 *
 *  · 머리(유리) = [X(채팅에서 왔을 때만)] · '11월 ⌄'(다른 해면 '2025년 11월 ⌄' → 연·월·일 바퀴 + 노랑 확인) · [보기 전환 · 종 · 햄버거] 알약
 *  · 달 전체 = 줄 높이를 화면에 꽉 채움 · 날마다 막대(아이콘 + 제목, 기간은 이어진 막대 · 넘치면 +N) · 일요일·공휴일 빨강 · 오늘 흰 동그라미 · 고른 날 테두리
 *  · 날짜를 누르면 달이 접히며(스프링) 아래에서 날 시트(‘11월 26일 목요일 음 10.18’ + 일정 줄)가 올라온다 — 시트를 끌어 내리면 다시 펼쳐짐
 *  · 좌우로 밀면 달 넘김 · 오늘 · + = 스피드다이얼(할 일 · 일정 · 구글 시트 일정) → 아래에서 올라오는 전체 폼
 *    구글 시트 일정(261221) = 워크스페이스 시트(날짜 칸 있는 내 직함 탭)를 골라 새 줄 폼 — 날짜는 고른 날 · 넣으면 시트 → 캘린더로 돌아온다(workspace/CalSheetAdd)
 *  · 햄버거 = 오른쪽 서랍(보기 월·일·시간표·목록·할 일 · 색 체크박스 거르기 · 검색 · 설정)
 *  · 앱(원라인 iOS)이면 머리줄·오늘·+ 를 네이티브 리퀴드 글라스로(useNativeGlass) — 웹은 같은 자리를 비우고, 덮개가 뜨면 dim/hidden
 *    프리티풀은 이 화면이 칩 줄 아래 끼워져 있어(OFFICE_EMBEDDED_UNDER_CHIPS) 머리 유리를 안 보내고 웹 머리·오늘·+ 를 그대로 그린다 —
 *    iOS 앱이면 그 단추 제자리에 InlineGlass 가 네이티브 유리를 얹는다(data-native-glass · 머리 알약 묶음은 유리 동그라미 셋으로, 261208)
 *  · 채팅에서 AI/규칙이 뽑은 일정은 'AI' 표시 + 원문 링크(source_message_id) — 고치면 손 일정이 되어 다시 분석해도 안 덮인다
 * 날짜는 전부 KST 'YYYY-MM-DD'. 15초마다 다시 읽는다(채팅에서 막 생긴 일정).
 */
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { toast } from 'sonner'
import { useRouter } from 'next/navigation'
import dynamic from 'next/dynamic'
import { goOffice } from '@/lib/desk/env'
import { wsApi, type WsCalTarget } from '@/office/lib/office-chat/workspace'
import type { OfficeEvent } from '@/office/lib/office-chat/contract'
import { kstYmd, officeCall } from '@/office/lib/office-chat/client'
import { addDays, addMonths, DOW_KO, lunarLabel, monthWeeks } from '@/office/lib/office-chat/calendar'
import { useNativeGlass, type GlassSpecInput } from '@/office/lib/native-glass/useNativeGlass'
import type { GlassEvent } from '@/office/lib/native-glass/contract'
import { OFFICE_EMBEDDED_UNDER_CHIPS } from '@/office/freetiful/embed'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { NotReady, OFFICE_CSS, useOcClass } from './officeKit'
import { TossIcon } from './TossIcon'
import { CAL_CSS } from '../office-calendar/calCss'
import { buildItems, buildTodoItems, DEFAULT_FILTERS, holidaySet, isFilters, itemsOn, normalizeEvent, type CalItem } from '../office-calendar/items'
import { spring, useDeviceState, useLatest, Velocity } from '../office-calendar/motion'
import MonthPager, { ROW_COMPACT } from '../office-calendar/MonthPager'
import DaySheet, { type SheetDrag } from '../office-calendar/DaySheet'
import CalDrawer, { isCalView, type CalView } from '../office-calendar/Drawer'
import { EventForm, TodoForm, type FormInit } from '../office-calendar/Forms'
import { BellSheet, DEFAULT_PREFS, isPrefs, SearchSheet, SettingsSheet, SpeedDial } from '../office-calendar/Panels'
import { DatePickerSheet } from '../office-calendar/Sheets'
import { DayView, ListView, TodoView, WeekView } from '../office-calendar/Views'

const CalSheetAdd = dynamic(() => import('../workspace/CalSheetAdd'), { ssr: false })

type Overlay = null | 'drawer' | 'dial' | 'picker' | 'bell' | 'search' | 'settings'
const HEAD_H = 60
const COMPACT_GAP = 24
const GLASS_GAP = 9
const DOW_H = 24

/** 보이는 달 앞뒤 한 달 + 이음 주 — 넘기는 동안 옆 달도 바로 그린다 */
function rangeOf(anchor: string): { from: string; to: string } {
  return { from: addDays(`${addMonths(anchor, -1)}-01`, -7), to: addDays(`${addMonths(anchor, 2)}-01`, 13) }
}

/** 시트 줄 상세로 갔다 돌아올 때 되살릴 캘린더 자리(세션 · 30분) */
const CAL_BACK_KEY = 'oc-cal-back-v1'

export default function OfficeCalendarScreen({ session }: { session: EmployeeSession }) {
  const cls = useOcClass()
  const night = cls.includes('oc-night')
  const employeeId = session.employee_id
  const router = useRouter()
  const [today, setToday] = useState(() => kstYmd())
  const [prefs, setPrefs] = useDeviceState('oc-cal-prefs-v1', DEFAULT_PREFS, isPrefs)
  const [filters, setFilters] = useDeviceState('oc-cal-filters-v1', DEFAULT_FILTERS, isFilters)
  const [view, setView] = useDeviceState<CalView>('oc-cal-view-v1', 'month', isCalView)
  const [month, setMonth] = useState(() => today.slice(0, 7))
  const [selected, setSelected] = useState(today)
  const [compact, setCompact] = useState(false)
  const [sheetOn, setSheetOn] = useState(false)
  const [events, setEvents] = useState<OfficeEvent[]>([])
  const [notReady, setNotReady] = useState(false)
  const [overlay, setOverlay] = useState<Overlay>(null)
  const [form, setForm] = useState<FormInit | null>(null)
  const [fromChat, setFromChat] = useState(false)
  // 구글 시트 일정 — 줄을 넣을 수 있는 시트(없으면 다이얼에 안 보임) · 고른 날
  const [wsTargets, setWsTargets] = useState<WsCalTarget[] | null>(null)
  const [sheetAdd, setSheetAdd] = useState<string | null>(null)
  const [box, setBox] = useState({ h: 0, top: 0, bottomGap: 0, sab: 0 })
  const rootRef = useRef<HTMLDivElement | null>(null)
  const sabRef = useRef<HTMLDivElement | null>(null)
  const addRef = useRef<HTMLButtonElement | null>(null)
  const cache = useRef(new Map<string, OfficeEvent[]>())

  useEffect(() => {
    const t = window.setInterval(() => setToday(kstYmd()), 60_000)
    try {
      // eslint-disable-next-line react-hooks/set-state-in-effect -- 주소(?from=chat)는 브라우저에서만 읽는다(useSearchParams 는 Suspense 경계가 필요)
      setFromChat(new URLSearchParams(window.location.search).get('from') === 'chat')
    } catch { /* 주소 못 읽음 */ }
    return () => window.clearInterval(t)
  }, [])

  useEffect(() => {
    let alive = true
    void wsApi.calTargets().then((r) => { if (alive && r.data?.ok) setWsTargets(r.data.targets) })
    return () => { alive = false }
  }, [])

  // ── 읽기 ──
  const anchor = view === 'month' ? month : selected.slice(0, 7)
  const { from, to } = useMemo(() => rangeOf(anchor), [anchor])
  const rangeKey = `${from}|${to}`
  // 늦게 온 응답이 지금 범위를 덮지 않게 — 마지막 요청 + 지금 범위일 때만 그린다(캐시는 제 키로 늘 채움)
  const reqSeq = useRef(0)
  const liveKey = useLatest(rangeKey)
  const load = useCallback(async () => {
    const key = `${from}|${to}`
    const seq = ++reqSeq.current
    const r = await officeCall<{ events: OfficeEvent[] }>(employeeId, 'events', { from, to, open_todos: true })
    if (r.data?.code === 'NOT_READY') { setNotReady(true); return }
    if (r.data?.ok) {
      const list = r.data.events.map(normalizeEvent)
      cache.current.set(key, list)
      if (seq === reqSeq.current && liveKey.current === key) setEvents(list)
    }
  }, [employeeId, from, to, liveKey])
  useEffect(() => {
    // 넘긴 달을 캐시로 바로 그리고 서버에서 다시 읽기 + 15초 폴
    const hit = cache.current.get(rangeKey)
    if (hit) setEvents(hit)
    void load()
    const t = window.setInterval(() => { if (document.visibilityState === 'visible') void load() }, 15_000)
    return () => window.clearInterval(t)
  }, [load, rangeKey])

  const items = useMemo(() => buildItems(events, from, to, filters), [events, from, to, filters])
  const todoItems = useMemo(() => (view === 'todo' ? buildTodoItems(events, today, filters) : []), [view, events, today, filters])
  const holidays = useMemo(() => holidaySet(items), [items])
  const dayItems = useMemo(() => itemsOn(items, selected), [items, selected])

  // ── 네이티브 유리 ──
  const [y, m] = anchor.split('-').map(Number)
  const titleText = String(y) === today.slice(0, 4) ? `${m}월` : `${y}년 ${m}월`
  const toggleIcon = view === 'month' && compact ? 'calendarClock' : 'tableHorizontal'
  const dimmed = overlay === 'dial' || overlay === 'picker' || overlay === 'bell' || overlay === 'search' || overlay === 'settings'
  const spec: GlassSpecInput = {
    dark: night,
    top: {
      leading: fromChat ? [{ id: 'cal.close', icon: 'close', label: '닫기' }] : [],
      title: titleText, titleId: 'cal.title', titleChevron: true, align: 'center', fade: false,
      trailing: [
        { id: 'cal.toggle', icon: toggleIcon, label: view !== 'month' ? '달력으로' : compact ? '달력 펼치기' : '날 일정 보기' },
        { id: 'cal.bell', icon: 'bell', label: '알림' },
        { id: 'cal.menu', icon: 'menu', label: '메뉴' },
      ],
    },
    floating: {
      center: { id: 'cal.today', text: '오늘', label: '오늘로' },
      trailing: { id: 'cal.add', icon: overlay === 'dial' ? 'close' : 'plus', label: overlay === 'dial' ? '닫기' : '할 일·일정 추가' },
    },
    dim: dimmed,
    hidden: overlay === 'drawer',
  }
  const onGlassRef = useRef<(e: GlassEvent) => void>(() => {})
  const glass = useNativeGlass(OFFICE_EMBEDDED_UNDER_CHIPS ? null : spec, (e) => onGlassRef.current(e))

  // 앱 유리가 덮는 몫 → 이 화면 안에서 비울 위·아래
  useLayoutEffect(() => {
    const el = rootRef.current
    if (!el) return
    const measure = () => {
      const r = el.getBoundingClientRect()
      setBox({ h: r.height, top: r.top, bottomGap: window.innerHeight - r.bottom, sab: sabRef.current?.offsetHeight ?? 0 })
    }
    measure()
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(measure) : null
    ro?.observe(el)
    window.addEventListener('resize', measure)
    return () => { ro?.disconnect(); window.removeEventListener('resize', measure) }
  }, [])
  // 앱 계약: layout.top = 화면 맨 위(상태바 포함) → 머리 알약 아래 끝 · layout.bottom = 화면 맨 아래 → 떠 있는 단추 위 끝(안전영역·탭바 포함).
  // ack 뒤 layout 이 오기 전(0)엔 웹 머리 높이로 버틴다(덜컥 방지). 녹화: 알약 아래 끝 → 요일 줄까지 9pt.
  const insTop = glass.active ? Math.max(0, glass.top - box.top) : 0
  const insBottom = glass.active ? Math.max(0, glass.bottom - box.bottomGap) : 0
  const headH = glass.active ? (glass.top > 0 ? insTop + GLASS_GAP : HEAD_H) : HEAD_H
  /** 목록 끝이 떠 있는 단추(앱이면 탭바 위까지)에 안 가리게 */
  const padB = Math.max(120, insBottom + 24)
  const gridTop = headH + DOW_H
  // 달 칸은 홈 표시줄(안전영역) 위에서 끝난다(녹화: 5주 = 156pt 씩 → 922 에서 끝) — 이 상자가 이미 그 위에서 끝나면 0
  const gridH = Math.max(0, box.h - gridTop - Math.max(0, box.sab - box.bottomGap))
  const rows = monthWeeks(month, prefs.weekStart).length
  const compactH = rows * ROW_COMPACT + COMPACT_GAP // 녹화 실측: 접힌 달 마지막 줄 아래 24pt 띄우고 시트
  const travel = Math.max(80, gridH - compactH)

  // ── 접기(--p) ──
  const pRef = useRef(0)
  const stopAnim = useRef<(() => void) | null>(null)
  const setP = useCallback((p: number) => {
    pRef.current = p
    const el = rootRef.current
    if (!el) return
    const pc = Math.max(0, Math.min(1, p))
    el.style.setProperty('--pc', pc.toFixed(4))
    el.style.setProperty('--lift', `${p > 1 ? Math.min(90, (p - 1) * 260) : 0}px`)
  }, [])
  useLayoutEffect(() => { setP(pRef.current) }, [setP])
  const animTo = useCallback((target: 0 | 1, v = 0) => {
    stopAnim.current?.()
    if (target === 1) { setCompact(true); setSheetOn(true) } else setCompact(false)
    stopAnim.current = spring(pRef.current, target, v, setP, () => { stopAnim.current = null; if (target === 0) setSheetOn(false) },
      { stiffness: 330, damping: 33 })
  }, [setP])
  useEffect(() => () => stopAnim.current?.(), [])
  // 시트 줄 상세(워크스페이스)에서 돌아옴 = 보던 달·날·펼친 날 목록 그대로 + 저장이 캘린더에 맞춰지는 틈(서버 1.5초) 뒤 한 번 더 읽기
  const loadLatest = useLatest(load)
  useLayoutEffect(() => {
    let saved: { month?: unknown; selected?: unknown; compact?: unknown; at?: unknown } | null = null
    try {
      saved = JSON.parse(window.sessionStorage.getItem(CAL_BACK_KEY) ?? 'null')
      window.sessionStorage.removeItem(CAL_BACK_KEY)
    } catch { saved = null }
    if (!saved || typeof saved.at !== 'number' || Date.now() - saved.at > 30 * 60_000) return
    /* eslint-disable react-hooks/set-state-in-effect -- 돌아올 때 한 번 되살리기(그리기 전에) */
    if (typeof saved.month === 'string' && /^\d{4}-\d{2}$/.test(saved.month)) setMonth(saved.month)
    if (typeof saved.selected === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(saved.selected)) setSelected(saved.selected)
    if (saved.compact === true) { pRef.current = 1; setP(1); setCompact(true); setSheetOn(true) }
    /* eslint-enable react-hooks/set-state-in-effect */
    const t = window.setTimeout(() => { void loadLatest.current() }, 2500)
    return () => window.clearTimeout(t)
  }, [setP, loadLatest])
  // 날 시트가 올라와 있는 동안 = 프리티풀 iOS 앱 아래 탭바를 내린다(261221 사장 "해당 일을 클릭할 때 네비게이션바가 살짝 숨겨졌다가")
  //  · 앱(ViewController overlayOpen)은 보이는 [aria-modal=true] 가 있으면 탭바를 스프링으로 내리고, 없어지면 올린다 → 아래 표시 조각
  //  · html[data-ft-nav-tuck] = 사내 칸(OfficeTab)이 탭바 자리까지 늘어 시트가 화면 끝까지 닿는다(iOS 앱만 · 웹 탭은 그대로)
  const navTuck = compact && view === 'month'
  useEffect(() => {
    if (!navTuck) return
    const root = document.documentElement
    root.setAttribute('data-ft-nav-tuck', '1')
    return () => root.removeAttribute('data-ft-nav-tuck')
  }, [navTuck])
  // 다른 보기로 가면 접힘 풀기
  useEffect(() => {
    if (view !== 'month' && pRef.current !== 0) {
      stopAnim.current?.()
      setP(0)
      // eslint-disable-next-line react-hooks/set-state-in-effect -- 보기 전환 때 접힘 상태 초기화
      setCompact(false)
      setSheetOn(false)
    }
  }, [view, setP])

  const dragSt = useRef<{ y0: number; p0: number } | null>(null)
  const vel = useRef(new Velocity())
  const drag: SheetDrag = {
    start: (yy) => { stopAnim.current?.(); stopAnim.current = null; dragSt.current = { y0: yy, p0: pRef.current }; vel.current.reset(); vel.current.push(yy) },
    move: (yy) => {
      const d = dragSt.current
      if (!d) return
      vel.current.push(yy)
      let p = d.p0 - (yy - d.y0) / travel
      if (p > 1) p = 1 + (p - 1) * 0.3
      setP(Math.max(0, p))
    },
    end: () => {
      if (!dragSt.current) return
      dragSt.current = null
      const v = (-vel.current.get() * 1000) / travel // p/초
      const target: 0 | 1 = v > 1.1 ? 1 : v < -1.1 ? 0 : pRef.current > 0.7 ? 1 : 0
      animTo(target, Math.max(-6, Math.min(6, v)))
    },
  }

  // ── 동작 ──
  const firstOrToday = (mo: string) => (today.slice(0, 7) === mo ? today : `${mo}-01`)
  const pick = (d: string) => {
    if (d.slice(0, 7) !== month) setMonth(d.slice(0, 7))
    setSelected(d)
    if (!compact) animTo(1)
  }
  const swipeMonth = (dir: 1 | -1) => {
    const next = addMonths(month, dir)
    setMonth(next)
    if (compact) setSelected(firstOrToday(next))
  }
  const goToday = () => {
    setMonth(today.slice(0, 7))
    setSelected(today)
  }
  const toggle = () => {
    if (view !== 'month') { setView('month'); setMonth(selected.slice(0, 7)); return }
    if (compact) animTo(0)
    else {
      if (selected.slice(0, 7) !== month) setSelected(firstOrToday(month))
      animTo(1)
    }
  }
  const goBack = () => {
    if (window.history.length > 1) window.history.back()
    else window.location.href = '/chat?office=chat'
  }
  const newDate = view === 'month' && !compact && selected.slice(0, 7) !== month ? firstOrToday(month) : selected
  const openItem = (it: CalItem) => { if (it.ev) openEvent(it.ev) }
  // 워크스페이스 구글 시트에서 온 일정(source 'sheet', 261221) = 폼 대신 워크스페이스 그 줄로 — 고치기·완료는 시트에서(구글 시트에 그대로 저장)
  const openSheetRow = (e: OfficeEvent) => {
    const ws = e.ws
    if (!ws) { toast('워크스페이스 시트에서 온 일정이에요'); return }
    // 상세를 닫으면 캘린더로 돌아온다(ws_back · 261222 사장) — 보던 달·날·펼친 날 목록은 세션에 맡겨 두고 돌아와서 그대로
    try { window.sessionStorage.setItem(CAL_BACK_KEY, JSON.stringify({ month, selected, compact, at: Date.now() })) } catch { /* 못 맡겨도 그만 */ }
    const q = new URLSearchParams({ office: 'workspace', ws_file: ws.file_id, ws_sheet: ws.sheet, ws_r: String(ws.r), ws_back: '1' })
    goOffice(`/chat?${q.toString()}`, (p) => router.push(p))
  }
  const openEvent = (e: OfficeEvent) => {
    if (e.source === 'sheet') { openSheetRow(e); return }
    setForm({ type: e.item_type === 'todo' ? 'todo' : 'event', event: e, date: e.start_date })
  }
  const toggleTodo = async (it: CalItem) => {
    const e = it.ev
    if (!e || it.kind !== 'todo') return
    if (e.source === 'sheet') { openSheetRow(e); return }
    const done = !it.done
    const rep = e.repeat !== 'none'
    const patch = (list: OfficeEvent[]) => list.map((x) => x.id !== e.id ? x : rep
      ? { ...x, done_dates: done ? [...x.done_dates, it.start] : x.done_dates.filter((d) => d !== it.start) }
      : { ...x, done })
    setEvents(patch)
    const r = await officeCall<{ event: OfficeEvent }>(employeeId, 'todo_done', { id: e.id, done, ...(rep ? { date: it.start } : {}) })
    if (!r.data?.ok) { toast.error(r.data?.code === 'NOT_READY_370' ? '할 일은 준비 중이에요' : r.data?.error ?? '바꾸지 못했어요'); void load() }
    else if (done) toast.success('할 일을 마쳤어요')
  }

  /** 스피드다이얼 자리 = + 단추 자리(앱이면 네이티브 + 위 끝 = glass.bottom) */
  const [dialAt, setDialAt] = useState({ right: 16, bottom: 16 })
  function toggleDial() {
    if (overlay === 'dial') { setOverlay(null); return }
    if (glass.active) setDialAt({ right: 16, bottom: Math.max(16, glass.bottom - 52) })
    else {
      const r = addRef.current?.getBoundingClientRect()
      setDialAt(r ? { right: window.innerWidth - r.right, bottom: window.innerHeight - r.bottom } : { right: 16, bottom: 16 + box.bottomGap })
    }
    setOverlay('dial')
  }

  const onGlass = (e: GlassEvent) => {
    if (e.type !== 'tap') return
    switch (e.id) {
      case 'cal.close': goBack(); break
      case 'cal.title': setOverlay('picker'); break
      case 'cal.toggle': toggle(); break
      case 'cal.bell': setOverlay('bell'); break
      case 'cal.menu': setOverlay('drawer'); break
      case 'cal.today': goToday(); break
      case 'cal.add': toggleDial(); break
    }
  }
  useLayoutEffect(() => { onGlassRef.current = onGlass })


  const lunar = prefs.lunar ? lunarLabel(selected) : null
  const common = { items, today, holidays, onOpen: openItem, onToggle: (it: CalItem) => void toggleTodo(it) }

  return (
    // data-emp-fill(유리 켜진 앱만) = 원라인 iOS 앱 떠 있는 탭바 밑까지 그린다 — 아래 몫은 위 glass.bottom 으로 이 화면이 직접 비운다.
    // 앱의 main::after 막대 몫 때문에 main 이 넘쳐 달력째 위로 끌려 올라가던 이중 스크롤을 막는다((employee)/employee-native-nav.css, 2026-11-16).
    // 유리 없는 옛 앱은 표지 없이 main 패딩(막대 위에서 끝남) — 웹 '오늘'·'+' 단추가 막대 밑에 깔리지 않게
    <div ref={rootRef} className={`${cls} cal-root`} data-pull-refresh-ignore data-emp-fill={glass.active ? '' : undefined}
      style={{ height: '100%', position: 'relative', overflow: 'hidden', display: 'flex', flexDirection: 'column', ['--cal-pad-b' as string]: `${padB}px` }}>
      <style>{OFFICE_CSS}</style>
      <style>{CAL_CSS}</style>
      <div ref={sabRef} aria-hidden style={{ position: 'absolute', width: 0, visibility: 'hidden', pointerEvents: 'none', height: 'var(--cal-sab, env(safe-area-inset-bottom, 0px))' }} />
      {/* iOS 탭바 내림 표시 — role=dialog 는 안 쓴다(InlineGlass 가 '창 밖' 유리 단추를 지움) · aria-hidden 도 안 단다(앱이 aria-hidden 안 표시는 건너뜀) */}
      {navTuck && <span data-ios-nav-tuck aria-modal="true" style={{ position: 'fixed', left: 0, top: '50%', width: 4, height: 4, opacity: 0, pointerEvents: 'none' }} />}

      <div className="cal-head" style={{ height: headH, padding: glass.active ? 0 : undefined }}>
        {!glass.active && (
          <>
            {fromChat && <button type="button" className="cal-gbtn cal-glass" data-native-glass="icon" aria-label="닫기" onClick={goBack}><TossIcon name="close" size={22} /></button>}
            <button type="button" className="cal-title" aria-label={`${titleText} — 날짜 고르기`} onClick={() => setOverlay('picker')}>
              <span key={titleText} style={{ animation: 'calFade .3s ease both' }}>{titleText}</span>
              <TossIcon name="arrowDown" size={18} />
            </button>
            {/* 달력·알림·메뉴 = 바탕 없는 아이콘 셋(유리·알약 묶음 없음 — 261221 사장) */}
            <div style={{ marginLeft: 'auto', display: 'flex', gap: 2, marginRight: -8 }}>
              <button type="button" className="cal-ibtn" aria-label={spec.top?.trailing?.[0]?.label} onClick={toggle}>
                <span key={toggleIcon} style={{ display: 'flex', animation: 'calPop .28s cubic-bezier(.2,.9,.3,1.2) both' }}><TossIcon name={toggleIcon} size={24} /></span>
              </button>
              <button type="button" className="cal-ibtn" aria-label="알림" onClick={() => setOverlay('bell')}><TossIcon name="bell" size={24} /></button>
              <button type="button" className="cal-ibtn" aria-label="메뉴" onClick={() => setOverlay('drawer')}><TossIcon name="menu" size={24} /></button>
            </div>
          </>
        )}
      </div>

      {notReady ? <NotReady what="사내 캘린더" /> : view === 'month' ? (
        <>
          <div className="cal-dow">
            {Array.from({ length: 7 }, (_, i) => (i + prefs.weekStart) % 7).map((d) => <span key={d} className={d === 0 ? 'sun' : undefined}>{DOW_KO[d]}</span>)}
          </div>
          {gridH > 0 && (
            <MonthPager month={month} weekStart={prefs.weekStart} items={items} holidays={holidays} today={today} selected={selected}
              gridH={gridH} onPick={pick} onSwipe={swipeMonth} />
          )}
          {sheetOn && (
            <div className="cal-daysheet" style={{ top: `calc(${gridTop}px + ${gridH}px * (1 - var(--pc)) + ${compactH}px * var(--pc) - var(--lift, 0px))` }}>
              <DaySheet date={selected} lunar={lunar} items={dayItems} onOpen={openItem} onToggle={(it) => void toggleTodo(it)} drag={drag}
                onAdd={() => setForm({ type: 'event', date: selected })} />
            </div>
          )}
        </>
      ) : (
        <div style={{ flex: 1, minHeight: 0, paddingBottom: 0 }}>
          {view === 'day' && <DayView {...common} date={selected} weekStart={prefs.weekStart} lunar={prefs.lunar} onDate={(d) => setSelected(d)} />}
          {view === 'week' && <WeekView {...common} date={selected} weekStart={prefs.weekStart} onDate={(d) => setSelected(d)} />}
          {view === 'list' && <ListView {...common} month={anchor} weekStart={prefs.weekStart} lunar={prefs.lunar} />}
          {view === 'todo' && <TodoView {...common} items={todoItems} onAdd={() => setForm({ type: 'todo', date: today })} />}
        </div>
      )}

      {!glass.active && (
        <>
          <button type="button" className="cal-today cal-glass" data-native-glass="text" style={{ bottom: 26 + insBottom }} onClick={goToday}>오늘</button>
          <button ref={addRef} type="button" className={`cal-add cal-glass${overlay === 'dial' ? ' open' : ''}`} data-native-glass="icon" data-native-glass-icon-size="26" style={{ bottom: 16 + insBottom }}
            aria-label="할 일·일정 추가" aria-expanded={overlay === 'dial'} onClick={toggleDial}>
            <span className="ic" style={{ display: 'flex', transform: overlay === 'dial' ? 'rotate(45deg)' : 'none' }}><TossIcon name="plus" size={26} /></span>
          </button>
        </>
      )}

      {overlay === 'dial' && (
        <SpeedDial anchor={dialAt} showX={!glass.active} onClose={() => setOverlay(null)}
          onTodo={() => setForm({ type: 'todo', date: newDate })} onEvent={() => setForm({ type: 'event', date: newDate })}
          onSheet={wsTargets?.length ? () => setSheetAdd(newDate) : undefined} />
      )}
      {sheetAdd && (
        <CalSheetAdd date={sheetAdd} targets={wsTargets} onClose={() => setSheetAdd(null)}
          onAdded={() => {
            // 서버가 1.5초 뒤 캘린더에 맞춘다 — 조금 뒤 두 번 다시 읽기
            cache.current.clear()
            window.setTimeout(() => { cache.current.clear(); void load() }, 2500)
            window.setTimeout(() => { cache.current.clear(); void load() }, 7000)
          }} />
      )}
      {overlay === 'drawer' && (
        <CalDrawer view={view} filters={filters} onFilters={setFilters} onClose={() => setOverlay(null)}
          onView={(v) => { setView(v); if (v === 'month') setMonth(selected.slice(0, 7)) }}
          onSearch={() => setOverlay('search')} onSettings={() => setOverlay('settings')} onAddEvent={() => setForm({ type: 'event', date: newDate })} />
      )}
      {overlay === 'picker' && (
        <DatePickerSheet value={view === 'month' && selected.slice(0, 7) !== month ? `${month}-01` : selected} onClose={() => setOverlay(null)}
          onPick={(d) => { setMonth(d.slice(0, 7)); setSelected(d) }} />
      )}
      {overlay === 'bell' && <BellSheet employeeId={employeeId} today={today} onOpen={openEvent} onClose={() => setOverlay(null)} />}
      {overlay === 'search' && (
        <SearchSheet employeeId={employeeId} onClose={() => setOverlay(null)}
          onOpen={(e) => { setSelected(e.start_date); setMonth(e.start_date.slice(0, 7)); openEvent(e) }} />
      )}
      {overlay === 'settings' && <SettingsSheet prefs={prefs} onPrefs={setPrefs} onClose={() => setOverlay(null)} />}
      {form?.type === 'event' && <EventForm employeeId={employeeId} init={form} onClose={() => setForm(null)} onSaved={() => { cache.current.clear(); void load() }} />}
      {form?.type === 'todo' && <TodoForm employeeId={employeeId} init={form} onClose={() => setForm(null)} onSaved={() => { cache.current.clear(); void load() }} />}
    </div>
  )
}
