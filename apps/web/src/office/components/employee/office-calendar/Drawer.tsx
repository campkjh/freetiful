'use client'

/**
 * 햄버거 서랍(오른쪽에서 · 왼쪽 60pt 는 달이 어둡게 비침) — 녹화 실측: 바탕 #1D1D1D · 아래 단 #242424('모두 보기' · '캘린더 관리') ·
 * 머리 = 말풍선 + 캘린더 이름(18 · 700) + 검색 · 설정 · 보기 줄(월 · 일 · 시간표 · 목록 | 할 일) · 칸마다 '이름 ⌃'(접기) + 오른쪽 단추 · 색 체크박스 22(r4).
 * 우리 데이터: 사내 캘린더(내 캘린더 = 손 일정 · 할 일) · 채팅에서 온 일정(미팅 · 개발 일정) · 구독 캘린더(대한민국 공휴일) · 내 휴대폰 일정(웹에선 못 씀).
 * 오른쪽으로 밀면 닫힌다.
 */
import { useRef, useState, type ReactNode } from 'react'
import { toast } from 'sonner'
import { TossIcon, type TossIconName } from '@/office/components/employee/office-chat/TossIcon'
import { useEnterExit, useModalLock, Velocity } from './motion'
import { KIND_COLOR, type Filters } from './items'
import { Layer } from './Sheets'

export type CalView = 'month' | 'day' | 'week' | 'list' | 'todo'
export const isCalView = (v: unknown): v is CalView => v === 'month' || v === 'day' || v === 'week' || v === 'list' || v === 'todo'
const VIEWS: Array<{ v: CalView; label: string; icon: TossIconName }> = [
  { v: 'month', label: '월', icon: 'calendar31' },
  { v: 'day', label: '일', icon: 'calendarLine' },
  { v: 'week', label: '시간표', icon: 'calendarClock' },
  { v: 'list', label: '목록', icon: 'listLines' },
]

type Props = {
  view: CalView
  filters: Filters
  onView: (v: CalView) => void
  onFilters: (f: Filters) => void
  onSearch: () => void
  onSettings: () => void
  onAddEvent: () => void
  onClose: () => void
}

export default function CalDrawer({ view, filters, onView, onFilters, onSearch, onSettings, onAddEvent, onClose }: Props) {
  const [on, close] = useEnterExit(onClose, 340)
  useModalLock()
  const [open, setOpen] = useState({ office: true, chat: true, sub: true })
  const [dx, setDx] = useState(0)
  const st = useRef<{ x0: number; y0: number; id: number; axis: 0 | 1 | 2 } | null>(null)
  const vel = useRef(new Velocity())
  const after = (fn: () => void) => { close(); window.setTimeout(fn, 120) }

  const check = (k: keyof Filters, label: string, color: string) => {
    const v = filters[k]
    return (
      <button key={k} type="button" className="cal-check" role="checkbox" aria-checked={v} onClick={() => onFilters({ ...filters, [k]: !v })}>
        <span className="cal-box" style={{ background: v ? color : 'transparent', boxShadow: v ? 'none' : `inset 0 0 0 2px ${color}` }}>
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round"
            style={{ transform: v ? 'scale(1)' : 'scale(.4)', opacity: v ? 1 : 0 }}><path d="M5 12.5l4.5 4.5L19 7.5" /></svg>
        </span>
        {label}
      </button>
    )
  }

  const section = (id: keyof typeof open, title: string, right: ReactNode, children: ReactNode) => (
    <div className="cal-sec" key={id}>
      <div className="cal-sec-h">
        <button type="button" className={`t${open[id] ? '' : ' closed'}`} onClick={() => setOpen((o) => ({ ...o, [id]: !o[id] }))} aria-expanded={open[id]}>
          {title}
          <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M6 15l6-6 6 6" /></svg>
        </button>
        <span style={{ flex: 1 }} />
        {right}
      </div>
      <div className={`cal-sec-body${open[id] ? '' : ' closed'}`}><div>{children}</div></div>
    </div>
  )

  return (
    <Layer z={145}>
      <div className={`cal-scrim${on ? ' on' : ''}`} onClick={close} style={dx ? { opacity: Math.max(0, 1 - dx / 300) } : undefined} />
      <nav aria-label="캘린더 메뉴" className={`cal-drawer${on ? ' on' : ''}`}
        style={dx ? { transform: `translateX(${dx}px)`, transition: 'none' } : undefined}
        onPointerDown={(e) => { st.current = { x0: e.clientX, y0: e.clientY, id: e.pointerId, axis: 0 }; vel.current.reset(); vel.current.push(e.clientX) }}
        onPointerMove={(e) => {
          const s = st.current
          if (!s || s.id !== e.pointerId) return
          const ddx = e.clientX - s.x0, ddy = e.clientY - s.y0
          if (s.axis === 0) {
            if (ddx > 10 && Math.abs(ddx) > Math.abs(ddy) * 1.2) { s.axis = 1; e.currentTarget.setPointerCapture(e.pointerId) }
            else if (Math.abs(ddy) > 10 || ddx < -10) { s.axis = 2; return } else return
          }
          if (s.axis !== 1) return
          vel.current.push(e.clientX)
          setDx(Math.max(0, ddx))
        }}
        onPointerUp={() => {
          const s = st.current
          st.current = null
          if (!s || s.axis !== 1) return
          const v = vel.current.get()
          if (dx > 110 || v > 0.5) { setDx(0); close() } else setDx(0)
        }}
        onPointerCancel={() => { st.current = null; setDx(0) }}>
        <div style={{ height: 'var(--cal-sat, env(safe-area-inset-top, 0px))', flexShrink: 0 }} />
        <div className="cal-dr-top">
          <b><TossIcon name="chat" size={22} />사내 캘린더</b>
          <button type="button" className="cal-dr-ib" aria-label="일정 검색" onClick={() => after(onSearch)}><TossIcon name="search" size={23} /></button>
          <button type="button" className="cal-dr-ib" aria-label="캘린더 설정" onClick={() => after(onSettings)}><TossIcon name="setting" size={23} /></button>
        </div>
        <div className="cal-views">
          {VIEWS.map((x) => (
            <button key={x.v} type="button" className={`cal-view${view === x.v ? ' on' : ''}`} onClick={() => { onView(x.v); close() }}>
              <TossIcon name={x.icon} size={21} /><span>{x.label}</span>
            </button>
          ))}
          <span className="cal-view-sep" />
          <button type="button" className={`cal-view${view === 'todo' ? ' on' : ''}`} onClick={() => { onView('todo'); close() }}>
            <TossIcon name="checkCircleLine" size={21} /><span>할 일</span>
          </button>
        </div>
        <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain' }}>
          {section('office', '사내 캘린더',
            <button type="button" className="cal-dr-ib" aria-label="일정 추가" onClick={() => after(onAddEvent)}><TossIcon name="plus" size={20} color="var(--c-t3)" /></button>,
            [check('mine', '내 캘린더', KIND_COLOR.manual), check('todo', '할 일', KIND_COLOR.todo)])}
          {section('chat', '채팅에서 온 일정',
            <button type="button" className="cal-dr-ib" aria-label="목록으로 보기" onClick={() => { onView('list'); close() }}><TossIcon name="listLines" size={20} color="var(--c-t3)" /></button>,
            [check('meeting', '미팅', KIND_COLOR.meeting), check('eta', '개발 일정', KIND_COLOR.eta)])}
          {section('sub', '구독 캘린더',
            <button type="button" className="cal-dr-ib" aria-label="구독 캘린더 추가" onClick={() => toast('지금은 대한민국 공휴일만 구독할 수 있어요')}><TossIcon name="plus" size={20} color="var(--c-t3)" /></button>,
            [check('holiday', '대한민국 공휴일', KIND_COLOR.holiday)])}
          <button type="button" className="cal-check" style={{ height: 56 }}
            onClick={() => toast('휴대폰 일정 불러오기는 아직 준비 중이에요')}>
            <span style={{ width: 22, display: 'flex', justifyContent: 'center', color: 'var(--c-t2)' }}><TossIcon name="phone" size={21} /></span>
            내 휴대폰 일정 보기
          </button>
        </div>
        <div className="cal-dr-foot">
          <button type="button" onClick={() => onFilters({ mine: true, todo: true, meeting: true, eta: true, holiday: true })}>모두 보기</button>
          <button type="button" onClick={() => after(onSettings)}>캘린더 관리</button>
        </div>
      </nav>
    </Layer>
  )
}
