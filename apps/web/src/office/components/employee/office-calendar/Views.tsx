'use client'

/**
 * 서랍 보기 — 일(하루 시간표) · 시간표(한 주 시간 격자) · 목록(그 달 일정 줄) · 할 일(할 일만).
 * 좌우로 밀면 하루/한 주씩 넘어간다. 시간 칸 = 한 시간 56pt(일) / 48pt(주) · 겹치는 일정은 나란히 나눈다 · 오늘은 지금 시각 빨간 줄.
 */
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import { addDays, DOW_KO, dayTitle, dowOf, hmToMin, layoutWeek, lunarLabel, monthWeeks, timeLabel, weekStartOf } from '@/office/lib/office-chat/calendar'
import { hatch, itemsOn, type CalItem } from './items'
import { EventRow } from './DaySheet'

type Common = { items: CalItem[]; today: string; holidays: Set<string>; onOpen: (it: CalItem) => void; onToggle: (it: CalItem) => void }

/** 좌우 밀기(가로가 확실할 때만) */
function useSwipe(onSwipe: (dir: 1 | -1) => void) {
  const st = useRef<{ x: number; y: number; t: number } | null>(null)
  return {
    onTouchStart: (e: React.TouchEvent) => { st.current = { x: e.touches[0].clientX, y: e.touches[0].clientY, t: Date.now() } },
    onTouchEnd: (e: React.TouchEvent) => {
      const s = st.current
      st.current = null
      if (!s) return
      const dx = e.changedTouches[0].clientX - s.x, dy = e.changedTouches[0].clientY - s.y
      if (Math.abs(dx) > 60 && Math.abs(dx) > Math.abs(dy) * 1.6 && Date.now() - s.t < 700) onSwipe(dx < 0 ? 1 : -1)
    },
  }
}

/** 시간 있는 일정 → 겹침 칸 나누기 */
function placeTimed(list: CalItem[]): Array<{ it: CalItem; top: number; end: number; col: number; cols: number }> {
  const evs = list
    .filter((it) => it.time)
    .map((it) => { const s = hmToMin(it.time!); const e = it.endTime && it.start === it.end ? Math.max(s + 20, hmToMin(it.endTime)) : s + 60; return { it, top: s, end: Math.min(24 * 60, e), col: 0, cols: 1 } })
    .sort((a, b) => a.top - b.top || b.end - a.end)
  const groups: Array<typeof evs> = []
  let cur: typeof evs = []
  let curEnd = -1
  for (const e of evs) {
    if (cur.length && e.top >= curEnd) { groups.push(cur); cur = []; curEnd = -1 }
    cur.push(e)
    curEnd = Math.max(curEnd, e.end)
  }
  if (cur.length) groups.push(cur)
  for (const g of groups) {
    const colEnd: number[] = []
    for (const e of g) {
      let c = colEnd.findIndex((end) => end <= e.top)
      if (c < 0) { c = colEnd.length; colEnd.push(e.end) } else colEnd[c] = e.end
      e.col = c
    }
    for (const e of g) e.cols = colEnd.length
  }
  return evs
}

function NowLine({ hourH, left = 48 }: { hourH: number; left?: number }) {
  const [min, setMin] = useState(() => { const d = new Date(Date.now() + 9 * 3600_000); return d.getUTCHours() * 60 + d.getUTCMinutes() })
  useEffect(() => {
    const t = window.setInterval(() => { const d = new Date(Date.now() + 9 * 3600_000); setMin(d.getUTCHours() * 60 + d.getUTCMinutes()) }, 60_000)
    return () => window.clearInterval(t)
  }, [])
  return <div className="cal-now" style={{ top: (min / 60) * hourH, left }} />
}

function Hours({ hourH, children }: { hourH: number; children: ReactNode }) {
  return (
    <div style={{ position: 'relative', height: hourH * 24 + 16, paddingTop: 8 }}>
      {Array.from({ length: 24 }, (_, h) => (
        <div key={h} className="cal-hour" style={{ height: hourH }}><span>{h === 0 ? '' : h < 12 ? `오전 ${h}시` : h === 12 ? '오후 12시' : `오후 ${h - 12}시`}</span></div>
      ))}
      <div style={{ position: 'absolute', left: 0, right: 0, top: 8, height: hourH * 24 }}>{children}</div>
    </div>
  )
}

/** 주 띠(요일 + 날짜) — 일·시간표 머리 */
function WeekStrip({ days, sel, today, holidays, onPick, pad = 0 }: { days: string[]; sel: string | null; today: string; holidays: Set<string>; onPick: (d: string) => void; pad?: number }) {
  return (
    <div style={{ display: 'grid', gridTemplateColumns: `${pad ? `${pad}px ` : ''}repeat(7, minmax(0, 1fr))`, padding: '6px 0 8px', background: 'var(--c-head)', boxShadow: '0 1px 0 var(--c-line)', flexShrink: 0 }}>
      {pad ? <span /> : null}
      {days.map((d) => {
        const red = dowOf(d) === 0 || holidays.has(d)
        const on = d === sel, isT = d === today
        return (
          <button key={d} type="button" onClick={() => onPick(d)} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4 }}>
            <span style={{ fontSize: 11, color: red ? 'var(--c-sun)' : 'var(--c-t3)' }}>{DOW_KO[dowOf(d)]}</span>
            <span style={{ width: 30, height: 30, borderRadius: 15, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 15, fontWeight: isT || on ? 700 : 500,
              background: isT ? 'var(--c-today-bg)' : 'transparent', color: isT ? 'var(--c-today-fg)' : red ? 'var(--c-sun)' : 'var(--c-num)', boxShadow: on && !isT ? 'inset 0 0 0 1.3px var(--c-ring)' : 'none', transition: 'background-color .2s ease, box-shadow .2s ease' }}>
              {Number(d.slice(8))}
            </span>
          </button>
        )
      })}
    </div>
  )
}

export function DayView({ date, weekStart, lunar, onDate, ...c }: Common & { date: string; weekStart: 0 | 1; lunar: boolean; onDate: (d: string) => void }) {
  const HOUR = 56
  const scroller = useRef<HTMLDivElement | null>(null)
  const list = useMemo(() => itemsOn(c.items, date), [c.items, date])
  // 여러 날 걸친 일정은 시각이 있어도 종일 줄(그 날 몇 시부터인지는 줄 아래 글로) — 날마다 1시간 칸으로 그리지 않는다
  const allDay = list.filter((it) => !it.time || it.kind === 'todo' || it.start !== it.end)
  const timed = useMemo(() => placeTimed(list.filter((it) => it.kind !== 'todo' && it.time && it.start === it.end)), [list])
  const ws = weekStartOf(date, weekStart)
  const days = Array.from({ length: 7 }, (_, i) => addDays(ws, i))
  const swipe = useSwipe((dir) => onDate(addDays(date, dir)))
  useEffect(() => {
    const el = scroller.current
    if (!el) return
    const first = timed[0]?.top
    const nowMin = (() => { const d = new Date(Date.now() + 9 * 3600_000); return d.getUTCHours() * 60 })()
    el.scrollTo({ top: Math.max(0, ((date === c.today ? nowMin : first ?? 8 * 60) / 60) * HOUR - 80) })
  }, [date]) // eslint-disable-line react-hooks/exhaustive-deps -- 날짜가 바뀔 때만 위치 잡기
  const lun = lunar ? lunarLabel(date) : null
  return (
    <div style={{ display: 'flex', flexDirection: 'column', height: '100%' }} {...swipe}>
      <WeekStrip days={days} sel={date} today={c.today} holidays={c.holidays} onPick={onDate} />
      <div key={date} style={{ padding: '12px 20px 8px', display: 'flex', alignItems: 'baseline', gap: 8, animation: 'calFade .25s ease both' }}>
        <b style={{ fontSize: 17, fontWeight: 700, color: 'var(--c-t1)', letterSpacing: '-0.5px' }}>{dayTitle(date)}</b>
        {lun && <i style={{ fontStyle: 'normal', fontSize: 13, color: 'var(--c-t3)' }}>음 {lun}</i>}
      </div>
      {allDay.length > 0 && <div style={{ flexShrink: 0, maxHeight: 200, overflowY: 'auto', boxShadow: '0 1px 0 var(--c-line)' }}>{allDay.map((it, i) => <EventRow key={it.key} it={it} i={i} onOpen={() => c.onOpen(it)} onToggle={() => c.onToggle(it)} />)}</div>}
      <div ref={scroller} className="cal-scroll" key={`t-${date}`} style={{ paddingBottom: 'var(--cal-pad-b, 120px)', animation: 'calFade .25s ease both' }}>
        <Hours hourH={HOUR}>
          {date === c.today && <NowLine hourH={HOUR} />}
          {timed.map(({ it, top, end, col, cols }) => (
            <button key={it.key} type="button" className="cal-block" onClick={() => c.onOpen(it)}
              style={{ top: (top / 60) * HOUR + 1, height: Math.max(22, ((end - top) / 60) * HOUR - 2), left: `calc(54px + (100% - 62px) * ${col / cols})`, width: `calc((100% - 62px) / ${cols} - 2px)`,
                background: it.approximate ? hatch(it.color) : it.color }}>
              <span style={{ display: 'block', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{it.title}</span>
              <span style={{ display: 'block', fontWeight: 500, opacity: 0.85 }}>{timeLabel(it.time)}{it.ev?.location ? ` · ${it.ev.location}` : ''}</span>
            </button>
          ))}
        </Hours>
      </div>
    </div>
  )
}

export function WeekView({ date, weekStart, onDate, ...c }: Common & { date: string; weekStart: 0 | 1; onDate: (d: string) => void }) {
  const HOUR = 48
  const ws = weekStartOf(date, weekStart)
  const days = useMemo(() => Array.from({ length: 7 }, (_, i) => addDays(ws, i)), [ws])
  const swipe = useSwipe((dir) => onDate(addDays(date, dir * 7)))
  const scroller = useRef<HTMLDivElement | null>(null)
  const allDayItems = useMemo(() => c.items.filter((it) => !it.time || it.kind === 'todo' || it.start !== it.end), [c.items])
  const { segs, more } = useMemo(() => layoutWeek(days, allDayItems, 3), [days, allDayItems])
  const lanes = segs.reduce((m, s) => Math.max(m, s.lane + 1), more.some(Boolean) ? 3 : 0)
  const perDay = useMemo(() => days.map((d) => placeTimed(itemsOn(c.items, d).filter((it) => it.time && it.kind !== 'todo' && it.start === it.end))), [days, c.items])
  useEffect(() => { scroller.current?.scrollTo({ top: 8 * HOUR - 20 }) }, [ws])
  const GUT = 44
  return (
    <div style={{ display: 'flex', flexDirection: 'column', height: '100%' }} {...swipe}>
      <WeekStrip days={days} sel={date} today={c.today} holidays={c.holidays} onPick={onDate} pad={GUT} />
      {lanes > 0 && (
        <div style={{ position: 'relative', height: lanes * 18 + 8, marginLeft: GUT, flexShrink: 0, boxShadow: '0 1px 0 var(--c-line)' }}>
          {segs.map((s) => (
            <button key={`${s.item.key}-${s.c0}`} type="button" className={`cal-bar${s.contL ? ' cl' : ''}${s.contR ? ' cr' : ''}${s.item.kind === 'holiday' ? ' hol' : ''}${s.item.done ? ' done' : ''}`}
              onClick={() => { if (s.item.kind !== 'holiday') c.onOpen(s.item) }}
              style={{ top: 4 + s.lane * 18, left: `calc(${s.c0} * 100% / 7 + 2px)`, width: `calc(${s.c1 - s.c0 + 1} * 100% / 7 - 4px)`, background: s.item.kind === 'holiday' ? undefined : s.item.approximate ? hatch(s.item.color) : s.item.color }}>
              <span className="t">{s.item.title}</span>
            </button>
          ))}
          {more.map((n, i) => n > 0 && <span key={i} className="cal-more" style={{ top: 4 + 2 * 18, left: `calc(${i} * 100% / 7)`, width: 'calc(100% / 7)' }}>+{n}</span>)}
        </div>
      )}
      <div ref={scroller} className="cal-scroll" key={ws} style={{ paddingBottom: 'var(--cal-pad-b, 120px)', animation: 'calFade .25s ease both' }}>
        <div style={{ position: 'relative' }}>
          <Hours hourH={HOUR}>
            {days.includes(c.today) && <NowLine hourH={HOUR} left={GUT} />}
            {days.map((d, di) => perDay[di].map(({ it, top, end, col, cols }) => (
              <button key={`${d}-${it.key}`} type="button" className="cal-block" onClick={() => c.onOpen(it)}
                style={{ top: (top / 60) * HOUR + 1, height: Math.max(18, ((end - top) / 60) * HOUR - 2), padding: '2px 3px', fontSize: 10.5,
                  left: `calc(${GUT}px + (100% - ${GUT}px) * ${(di + col / cols) / 7} + 1px)`, width: `calc((100% - ${GUT}px) / 7 / ${cols} - 2px)`,
                  background: it.approximate ? hatch(it.color) : it.color }}>
                {it.title}
              </button>
            )))}
          </Hours>
          {/* 세로 칸 줄 */}
          <div style={{ position: 'absolute', top: 8, bottom: 8, left: GUT, right: 0, display: 'grid', gridTemplateColumns: 'repeat(7, 1fr)', pointerEvents: 'none' }}>
            {days.map((d) => <span key={d} style={{ boxShadow: '-1px 0 0 var(--c-line)' }} />)}
          </div>
        </div>
      </div>
    </div>
  )
}

export function ListView({ month, weekStart, lunar, ...c }: Common & { month: string; weekStart: 0 | 1; lunar: boolean }) {
  const weeks = monthWeeks(month, weekStart)
  const days = weeks.flat().filter((d) => d.slice(0, 7) === month)
  const groups = days.map((d) => ({ d, list: itemsOn(c.items, d) })).filter((g) => g.list.length > 0)
  const scroller = useRef<HTMLDivElement | null>(null)
  useEffect(() => {
    const el = scroller.current?.querySelector<HTMLElement>(`[data-d="${c.today}"]`) ?? scroller.current?.querySelector<HTMLElement>('[data-after-today]')
    if (el && scroller.current) scroller.current.scrollTo({ top: Math.max(0, el.offsetTop - 4) })
  }, [month]) // eslint-disable-line react-hooks/exhaustive-deps -- 달이 바뀔 때만
  const firstAfter = groups.find((g) => g.d >= c.today)?.d
  return (
    <div ref={scroller} className="cal-scroll" key={month} style={{ height: '100%', paddingBottom: 'var(--cal-pad-b, 120px)', animation: 'calFade .25s ease both' }}>
      {groups.length === 0 ? (
        <div className="cal-rise" style={{ padding: '72px 24px', textAlign: 'center', color: 'var(--c-t3)', fontSize: 15 }}>
          <TossIcon name="calendar31" size={40} color="var(--c-t4)" style={{ margin: '0 auto 12px' }} />
          {Number(month.slice(5))}월에는 일정이 없어요
        </div>
      ) : groups.map((g) => {
        const lun = lunar ? lunarLabel(g.d) : null
        const red = dowOf(g.d) === 0 || c.holidays.has(g.d)
        return (
          <section key={g.d} data-d={g.d} {...(g.d === firstAfter ? { 'data-after-today': '' } : {})}>
            <div className="cal-agenda-date" style={{ color: red ? 'var(--c-sun)' : undefined }}>
              {dayTitle(g.d)}{g.d === c.today && <span className="cal-ai" style={{ color: 'var(--c-t1)', background: 'var(--c-band)' }}>오늘</span>}{lun && <i>음 {lun}</i>}
            </div>
            {g.list.map((it, i) => <EventRow key={it.key} it={it} i={i} onOpen={() => c.onOpen(it)} onToggle={() => c.onToggle(it)} />)}
          </section>
        )
      })}
    </div>
  )
}

export function TodoView({ onAdd, ...c }: Common & { onAdd: () => void }) {
  // items = buildTodoItems(범위로 안 자름 · 반복은 오늘부터 첫 회)
  const list = c.items.filter((it) => it.kind === 'todo')
  const over = list.filter((it) => !it.done && it.start < c.today)
  const now = list.filter((it) => !it.done && it.start === c.today)
  const next = list.filter((it) => !it.done && it.start > c.today)
  const done = list.filter((it) => it.done)
  const grp = (title: string, l: CalItem[]) => l.length > 0 && (
    <section key={title}>
      <div className="cal-grp">{title} <span style={{ color: 'var(--c-t4)' }}>{l.length}</span></div>
      {l.map((it, i) => <EventRow key={it.key} it={{ ...it, title: it.title }} i={i} onOpen={() => c.onOpen(it)} onToggle={() => c.onToggle(it)} />)}
    </section>
  )
  return (
    <div className="cal-scroll" style={{ height: '100%', paddingBottom: 'var(--cal-pad-b, 120px)' }}>
      <button type="button" className="cal-list-row" style={{ color: 'var(--c-t2)', marginTop: 4 }} onClick={onAdd}>
        <span className="cal-tcheck" style={{ width: 24, height: 24, borderRadius: 12, margin: '0 2px 0 20px', boxShadow: 'inset 0 0 0 1.5px var(--c-teal)', color: 'var(--c-teal)' }}><TossIcon name="plus" size={14} /></span>
        할 일 추가
      </button>
      {list.length === 0 ? (
        <div className="cal-rise" style={{ padding: '56px 24px', textAlign: 'center', color: 'var(--c-t3)', fontSize: 15 }}>
          <TossIcon name="checkCircleLine" size={40} color="var(--c-t4)" style={{ margin: '0 auto 12px' }} />
          할 일이 없어요
        </div>
      ) : (
        <>
          {grp('지난 할 일', over)}
          {grp('오늘', now)}
          {grp('예정', next)}
          {grp('완료', done)}
        </>
      )}
    </div>
  )
}
