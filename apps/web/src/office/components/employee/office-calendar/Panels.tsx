'use client'

/**
 * 캘린더 덮개 — 스피드다이얼(+ → 할 일 · 일정) · 종(다가오는 7일 + AI 가 채팅에서 올린 일정) · 검색 · 설정.
 * 스피드다이얼 녹화 실측: 스크림 60% · 동그라미 52(할 일 청록 #00BEC4 · 일정 파랑 #2D93F7) · 이름 15.5/700 흰색 왼쪽 ·
 *   + 위 20pt 에 일정, 그 위 16pt 에 할 일 · 튀어나옴(작게→정비율, 차례로) · + 는 45° 돌아 ×.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import Link from 'next/link'
import type { OfficeEvent } from '@/office/lib/office-chat/contract'
import { officeCall } from '@/office/lib/office-chat/client'
import { addDays, diffDays, shortDateLabel, timeLabel } from '@/office/lib/office-chat/calendar'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import { buildItems, DEFAULT_FILTERS, kindOf, KIND_COLOR, normalizeEvent, type CalItem } from './items'
import { useEnterExit } from './motion'
import { BSheet, Layer, Switch } from './Sheets'
import { chatLink, EventRow, SheetTag } from './DaySheet'

export type Prefs = { weekStart: 0 | 1; lunar: boolean }
export const DEFAULT_PREFS: Prefs = { weekStart: 0, lunar: true }
export const isPrefs = (v: unknown): v is Prefs => !!v && typeof v === 'object' && ((v as Prefs).weekStart === 0 || (v as Prefs).weekStart === 1) && typeof (v as Prefs).lunar === 'boolean'

/** + 다이얼 — onSheet 가 있으면 맨 아래(+ 바로 위)에 '구글 시트 일정'(워크스페이스 시트에 줄 넣기 · 261221) */
export function SpeedDial({ anchor, showX, onTodo, onEvent, onSheet, onClose }: {
  anchor: { right: number; bottom: number }; showX: boolean; onTodo: () => void; onEvent: () => void; onSheet?: () => void; onClose: () => void
}) {
  const [on, close] = useEnterExit(onClose, 260)
  const pick = (fn: () => void) => { fn(); close() }
  const firstBottom = anchor.bottom + 52 + 20
  const evBottom = onSheet ? firstBottom + 52 + 16 : firstBottom
  const todoBottom = evBottom + 52 + 16
  return (
    <Layer z={142}>
      <div className={`cal-scrim${on ? ' on' : ''}`} onClick={close} />
      {onSheet && (
        <button type="button" className={`cal-dial-item${on ? ' on' : ''}`} style={{ bottom: firstBottom, right: anchor.right, transitionDelay: on ? '0ms' : '60ms' }} onClick={() => pick(onSheet)}>
          <span>구글 시트 일정</span><i style={{ background: '#0F9D58' }}><TossIcon name="excel" size={24} /></i>
        </button>
      )}
      <button type="button" className={`cal-dial-item${on ? ' on' : ''}`} style={{ bottom: todoBottom, right: anchor.right, transitionDelay: on ? (onSheet ? '70ms' : '45ms') : '0ms' }} onClick={() => pick(onTodo)}>
        <span>할 일</span><i style={{ background: 'var(--c-teal)' }}><TossIcon name="checkCircleLine" size={26} /></i>
      </button>
      <button type="button" className={`cal-dial-item${on ? ' on' : ''}`} style={{ bottom: evBottom, right: anchor.right, transitionDelay: on ? (onSheet ? '35ms' : '0ms') : '30ms' }} onClick={() => pick(onEvent)}>
        <span>일정</span><i style={{ background: 'var(--c-blue)' }}><TossIcon name="calendarCheck" size={24} /></i>
      </button>
      {showX && (
        <button type="button" aria-label="닫기" className="cal-add cal-glass open" style={{ bottom: anchor.bottom, right: anchor.right, position: 'absolute' }} onClick={close}>
          <span className="ic" style={{ display: 'flex', transform: on ? 'rotate(45deg)' : 'none' }}><TossIcon name="plus" size={26} /></span>
        </button>
      )}
    </Layer>
  )
}

const relDay = (d: string, today: string) => {
  const n = diffDays(today, d)
  return n === 0 ? '오늘' : n === 1 ? '내일' : n === -1 ? '어제' : shortDateLabel(d)
}

/** 종 — 다가오는 7일(일정·할 일) + AI 가 채팅에서 올린 일정(최근 14일 안에 생긴 것) */
export function BellSheet({ employeeId, today, onOpen, onClose }: { employeeId: string; today: string; onOpen: (e: OfficeEvent) => void; onClose: () => void }) {
  const [events, setEvents] = useState<OfficeEvent[] | null>(null)
  const load = useCallback(async () => {
    const r = await officeCall<{ events: OfficeEvent[] }>(employeeId, 'events', { from: addDays(today, -45), to: addDays(today, 60), open_todos: true })
    setEvents(r.data?.ok ? r.data.events.map(normalizeEvent) : [])
  }, [employeeId, today])
  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 서버에서 읽기(응답 뒤 setState)
    void load()
  }, [load])
  const [nowMs] = useState(() => Date.now())
  const upcoming = useMemo(() => {
    if (!events) return []
    const to = addDays(today, 7)
    const list = buildItems(events, today, to, { ...DEFAULT_FILTERS, holiday: true }).filter((it) => !it.done && it.end >= today)
    return list.sort((a, b) => (a.start < today ? today : a.start).localeCompare(b.start < today ? today : b.start) || a.order - b.order || (a.time ?? '').localeCompare(b.time ?? ''))
  }, [events, today])
  const ai = useMemo(() => (events ?? [])
    .filter((e) => e.source !== 'manual' && e.source !== 'sheet' && e.created_at && nowMs - new Date(e.created_at).getTime() < 14 * 86_400_000)
    .sort((a, b) => b.created_at.localeCompare(a.created_at)).slice(0, 12), [events, nowMs])
  return (
    <BSheet onClose={onClose} maxHeight="86%">
      {(close) => (
        <>
          <div className="cal-sheet-title" style={{ paddingTop: 4 }}>알림</div>
          <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', paddingBottom: 20 }}>
            {events === null ? <div style={{ padding: '20px', color: 'var(--c-t3)', fontSize: 14 }}>불러오는 중…</div> : (
              <>
                <div className="cal-grp">다가오는 7일</div>
                {upcoming.length === 0 ? <div style={{ padding: '6px 20px 14px', color: 'var(--c-t3)', fontSize: 14 }}>7일 안에 일정이 없어요</div>
                  : upcoming.map((it, i) => (
                    <BellRow key={it.key} it={it} i={i} label={relDay(it.start < today ? today : it.start, today)} onOpen={() => { if (it.ev) { onOpen(it.ev); close() } }} />
                  ))}
                <div className="cal-grp" style={{ marginTop: 8 }}>푸리링이 채팅에서 추가</div>
                {ai.length === 0 ? <div style={{ padding: '6px 20px 14px', color: 'var(--c-t3)', fontSize: 14 }}>최근 2주 동안 채팅에서 온 일정이 없어요</div>
                  : ai.map((e, i) => {
                    const c = e.color ?? KIND_COLOR[kindOf(e)]
                    return (
                      <div key={e.id} className="cal-evrow cal-rise" role="button" tabIndex={0} style={{ animationDelay: `${i * 30}ms` }} onClick={() => { onOpen(e); close() }}>
                        <span className="cal-evbar" style={{ background: c }} />
                        <span className="cal-evico" style={{ background: `color-mix(in srgb, ${c} 22%, transparent)`, color: c }}><TossIcon name="twinkle" size={15} /></span>
                        <span className="cal-evtxt">
                          <b>{e.title}</b>
                          <small>{shortDateLabel(e.start_date)}{e.start_date !== e.end_date ? ` - ${shortDateLabel(e.end_date)}` : ''} · {e.start_time ? timeLabel(e.start_time) : '하루 종일'}{e.approximate ? ' · 대략' : ''}</small>
                          <span className="cal-ai" style={{ marginLeft: 0, marginTop: 4 }}><TossIcon name="twinkle" size={9} />푸리링이 채팅에서 추가</span>
                        </span>
                        {e.source_message_id && <Link href={chatLink(e.source_message_id)} className="cal-pill" onClick={(ev) => ev.stopPropagation()}>원문 <TossIcon name="chat" size={12} /></Link>}
                      </div>
                    )
                  })}
              </>
            )}
          </div>
        </>
      )}
    </BSheet>
  )
}

function BellRow({ it, i, label, onOpen }: { it: CalItem; i: number; label: string; onOpen: () => void }) {
  const hol = it.kind === 'holiday'
  return (
    <div className="cal-evrow cal-rise" role="button" tabIndex={0} style={{ animationDelay: `${i * 30}ms` }} onClick={() => { if (!hol) onOpen() }}>
      <span className="cal-evbar" style={{ background: it.color }} />
      <span style={{ width: 44, flexShrink: 0, fontSize: 12.5, fontWeight: 700, color: label === '오늘' ? 'var(--c-blue)' : 'var(--c-t2)' }}>{label}</span>
      <span className="cal-evtxt">
        <b style={hol ? { color: 'var(--c-sun)' } : undefined}>{it.title}{it.ai && <span className="cal-ai"><TossIcon name="twinkle" size={9} />푸리링</span>}<SheetTag it={it} /></b>
        <small>{hol ? '대한민국 공휴일' : it.kind === 'todo' ? `할 일${it.time ? ` · 알림 ${timeLabel(it.time)}` : ''}` : it.time ? timeLabel(it.time) : '하루 종일'}{it.ev?.remind_minutes != null ? ' · 알림 설정됨' : ''}</small>
      </span>
    </div>
  )
}

/** 검색 — 제목·설명·장소 */
export function SearchSheet({ employeeId, onOpen, onClose }: { employeeId: string; onOpen: (e: OfficeEvent) => void; onClose: () => void }) {
  const [q, setQ] = useState('')
  const [res, setRes] = useState<OfficeEvent[] | null>(null)
  const seq = useRef(0)
  const inputRef = useRef<HTMLInputElement | null>(null)
  useEffect(() => { const t = window.setTimeout(() => inputRef.current?.focus(), 380); return () => window.clearTimeout(t) }, [])
  useEffect(() => {
    const term = q.trim()
    const my = ++seq.current
    if (!term) return
    const t = window.setTimeout(async () => {
      const r = await officeCall<{ events: OfficeEvent[] }>(employeeId, 'event_search', { q: term })
      if (my === seq.current) setRes(r.data?.ok ? r.data.events.map(normalizeEvent) : [])
    }, 280)
    return () => window.clearTimeout(t)
  }, [q, employeeId])
  const shown = q.trim() ? res : null
  return (
    <BSheet onClose={onClose} maxHeight="92%">
      {(close) => (
        <>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, margin: '2px 16px 8px', height: 46, borderRadius: 12, padding: '0 12px', background: 'var(--c-band)' }}>
            <TossIcon name="search" size={19} color="var(--c-t3)" />
            <input ref={inputRef} value={q} onChange={(e) => setQ(e.target.value)} placeholder="일정 검색" aria-label="일정 검색" enterKeyHint="search"
              style={{ flex: 1, minWidth: 0, border: 0, outline: 0, background: 'transparent', fontSize: 16, color: 'var(--c-t1)' }} />
            {q && <button type="button" aria-label="지우기" onClick={() => setQ('')} style={{ color: 'var(--c-t3)', display: 'flex' }}><TossIcon name="close" size={18} /></button>}
          </div>
          <div style={{ flex: 1, minHeight: 280, overflowY: 'auto', paddingBottom: 20 }}>
            {shown === null ? <div style={{ padding: '18px 20px', color: 'var(--c-t3)', fontSize: 14 }}>제목 · 설명 · 장소로 찾아요</div>
              : shown.length === 0 ? <div style={{ padding: '18px 20px', color: 'var(--c-t3)', fontSize: 14 }}>‘{q.trim()}’ 일정이 없어요</div>
              : shown.map((e, i) => {
                const [it] = buildItems([{ ...e, repeat: 'none' }], e.start_date, e.end_date, { ...DEFAULT_FILTERS })
                if (!it) return null
                return (
                  <div key={e.id}>
                    <div className="cal-grp" style={{ paddingTop: i ? 8 : 4, paddingBottom: 0 }}>{shortDateLabel(e.start_date)}{e.start_date.slice(0, 4) !== String(new Date().getFullYear()) ? ` · ${e.start_date.slice(0, 4)}` : ''}</div>
                    <EventRow it={it} i={i} onOpen={() => { onOpen(e); close() }} onToggle={() => { onOpen(e); close() }} />
                  </div>
                )
              })}
          </div>
        </>
      )}
    </BSheet>
  )
}

export function SettingsSheet({ prefs, onPrefs, onClose }: { prefs: Prefs; onPrefs: (p: Prefs) => void; onClose: () => void }) {
  return (
    <BSheet onClose={onClose}>
      {() => (
        <div style={{ paddingBottom: 18 }}>
          <div className="cal-sheet-title" style={{ paddingTop: 4 }}>캘린더 설정</div>
          <div className="cal-list-row" style={{ cursor: 'default' }}>
            <span style={{ flex: 1 }}>한 주 시작</span>
            <span style={{ display: 'flex', background: 'var(--c-band)', borderRadius: 10, padding: 3, position: 'relative' }}>
              <span style={{ position: 'absolute', top: 3, bottom: 3, left: 3, width: 64, borderRadius: 8, background: 'var(--c-panel)', boxShadow: '0 1px 4px rgba(0,0,0,.15)', transform: `translateX(${prefs.weekStart * 64}px)`, transition: 'transform .26s cubic-bezier(.2,.9,.3,1.1)' }} />
              {(['일요일', '월요일'] as const).map((l, i) => (
                <button key={l} type="button" onClick={() => onPrefs({ ...prefs, weekStart: i as 0 | 1 })}
                  style={{ position: 'relative', width: 64, height: 32, fontSize: 13.5, fontWeight: prefs.weekStart === i ? 700 : 500, color: prefs.weekStart === i ? 'var(--c-t1)' : 'var(--c-t3)' }}>{l}</button>
              ))}
            </span>
          </div>
          <div className="cal-list-row" style={{ cursor: 'default' }}>
            <span style={{ flex: 1 }}>음력 날짜 보기<small style={{ display: 'block', fontSize: 12.5, color: 'var(--c-t3)', marginTop: 2 }}>날 제목 옆 ‘음 10.18’</small></span>
            <Switch on={prefs.lunar} onChange={(v) => onPrefs({ ...prefs, lunar: v })} label="음력 날짜 보기" />
          </div>
        </div>
      )}
    </BSheet>
  )
}
