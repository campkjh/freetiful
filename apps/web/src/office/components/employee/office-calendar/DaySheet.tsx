'use client'

/**
 * 접힌 달 아래 '날 시트' — 녹화 실측: 바탕 #151515 · 손잡이 36×4 #555(위 8) · '11월 26일 목요일'(17 · 700) + '음 10.18'(13 · 회색) · 아래 줄 ·
 * 일정 줄 = 왼쪽 색 막대 4.5pt(x18) · 동그란 아이콘 26 · 제목 16 · 오른쪽 테두리 알약(채팅 원문 보기).
 * 손잡이·제목 칸을 끌거나, 목록이 맨 위일 때 아래로 끌면 시트가 내려가며 달이 다시 펼쳐진다(drag 가 --pc 를 직접 움직임).
 */
import { useEffect, useRef } from 'react'
import Link from 'next/link'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import { dayTitle, timeLabel } from '@/office/lib/office-chat/calendar'
import { hatch, type CalItem } from './items'
import { useLatest } from './motion'

/** 워크스페이스 구글 시트에서 온 일정 표시(초록 · 직함) — 누르면 워크스페이스 그 줄로(261221) */
export function SheetTag({ it }: { it: CalItem }) {
  if (it.ev?.source !== 'sheet') return null
  return <span className="cal-ai" style={{ color: '#03A66A', background: 'rgba(3,166,106,.14)' }}><TossIcon name="excel" size={9} />{it.ev.ws?.role ?? '시트'}</span>
}

export type SheetDrag = { start: (y: number) => void; move: (y: number) => void; end: () => void }

export function chatLink(messageId: string) {
  return `/chat?office=chat&m=${encodeURIComponent(messageId)}`
}

export function itemSub(it: CalItem): string {
  if (it.kind === 'holiday') return '대한민국 공휴일'
  const parts: string[] = []
  if (it.kind === 'todo') parts.push(it.time ? `알림 ${timeLabel(it.time)}` : '할 일')
  else {
    const md = (d: string) => `${Number(d.slice(5, 7))}.${Number(d.slice(8))}`
    if (it.start !== it.end) parts.push(it.time ? `${md(it.start)} ${timeLabel(it.time)} - ${md(it.end)}${it.endTime ? ` ${timeLabel(it.endTime)}` : ''}` : `${md(it.start)} - ${md(it.end)}`)
    else if (it.time) parts.push(it.endTime ? `${timeLabel(it.time)} - ${timeLabel(it.endTime)}` : timeLabel(it.time))
    else parts.push('하루 종일')
  }
  if (it.approximate) parts.push('대략')
  if (it.ev?.location) parts.push(it.ev.location)
  if (it.ev?.repeat && it.ev.repeat !== 'none') parts.push('반복')
  return parts.join(' · ')
}

export function EventRow({ it, onOpen, onToggle, i = 0 }: { it: CalItem; onOpen: () => void; onToggle: () => void; i?: number }) {
  const hol = it.kind === 'holiday'
  return (
    <div className="cal-evrow cal-rise" role="button" tabIndex={0} style={{ animationDelay: `${Math.min(i, 8) * 35}ms`, cursor: hol ? 'default' : 'pointer' }}
      onClick={() => { if (!hol) onOpen() }} onKeyDown={(e) => { if (e.key === 'Enter' && !hol) onOpen() }}>
      <span className="cal-evbar" style={{ background: it.approximate ? hatch(it.color) : it.color, opacity: it.done ? 0.4 : 1 }} />
      {it.kind === 'todo' ? (
        <button type="button" aria-label={it.done ? '안 한 일로' : '한 일로'} className={`cal-tcheck${it.done ? ' on' : ''}`} style={{ width: 24, height: 24, borderRadius: 12, margin: '0 2px' }}
          onClick={(e) => { e.stopPropagation(); onToggle() }}>
          {it.done && <TossIcon name="check" size={15} color="#FFFFFF" />}
        </button>
      ) : (
        <span className="cal-evico" style={{ background: `color-mix(in srgb, ${it.color} 22%, transparent)`, color: it.color }}>
          {hol ? <TossIcon name="star" size={15} /> : it.icon && <TossIcon name={it.icon} size={15} />}
        </span>
      )}
      <span className="cal-evtxt">
        <b style={it.done ? { textDecoration: 'line-through', color: 'var(--c-t3)' } : hol ? { color: 'var(--c-sun)' } : undefined}>
          {it.title}{it.ai && <span className="cal-ai"><TossIcon name="twinkle" size={9} />푸리링</span>}<SheetTag it={it} />
        </b>
        <small>{itemSub(it)}</small>
      </span>
      {it.ev?.source_message_id && (
        <Link href={chatLink(it.ev.source_message_id)} className="cal-pill" onClick={(e) => e.stopPropagation()}>
          채팅 원문 <TossIcon name="chat" size={12} />
        </Link>
      )}
    </div>
  )
}

export default function DaySheet({ date, lunar, items, onOpen, onToggle, onAdd, drag }: {
  date: string; lunar: string | null; items: CalItem[]; onOpen: (it: CalItem) => void; onToggle: (it: CalItem) => void; onAdd: () => void; drag: SheetDrag
}) {
  const listRef = useRef<HTMLDivElement | null>(null)
  const dragRef = useLatest(drag)

  // 목록이 맨 위일 때 아래로 끌면 시트를 끈다(스크롤과 나눔) — 비수동 touchmove 라 직접 단다
  useEffect(() => {
    const el = listRef.current
    if (!el) return
    let y0 = 0, active = false, decided = false
    const ts = (e: TouchEvent) => { y0 = e.touches[0].clientY; active = false; decided = false }
    const tm = (e: TouchEvent) => {
      const y = e.touches[0].clientY
      if (!decided) {
        if (Math.abs(y - y0) < 6) return
        decided = true
        active = y > y0 && el.scrollTop <= 0
        if (active) dragRef.current.start(y0)
      }
      if (active) { e.preventDefault(); dragRef.current.move(y) }
    }
    const te = () => { if (active) dragRef.current.end(); active = false; decided = false }
    el.addEventListener('touchstart', ts, { passive: true })
    el.addEventListener('touchmove', tm, { passive: false })
    el.addEventListener('touchend', te)
    el.addEventListener('touchcancel', te)
    return () => { el.removeEventListener('touchstart', ts); el.removeEventListener('touchmove', tm); el.removeEventListener('touchend', te); el.removeEventListener('touchcancel', te) }
  }, [dragRef, date]) // date — 목록 div 가 key 로 새로 붙는다

  const pid = useRef<number | null>(null)
  return (
    <>
      <div className="cal-handle-zone"
        onPointerDown={(e) => { pid.current = e.pointerId; e.currentTarget.setPointerCapture(e.pointerId); drag.start(e.clientY) }}
        onPointerMove={(e) => { if (pid.current === e.pointerId) drag.move(e.clientY) }}
        onPointerUp={(e) => { if (pid.current === e.pointerId) { pid.current = null; drag.end() } }}
        onPointerCancel={() => { if (pid.current != null) { pid.current = null; drag.end() } }}>
        <div className="cal-handle" />
        <div className="cal-dayhead" key={date} style={{ animation: 'calFade .25s ease both' }}>
          <b>{dayTitle(date)}</b>{lunar && <i>음 {lunar}</i>}
        </div>
      </div>
      <div ref={listRef} className="cal-daylist" key={`list-${date}`}>
        {items.length === 0 ? (
          <div className="cal-rise" style={{ padding: '34px 20px', textAlign: 'center' }}>
            <div style={{ fontSize: 15, color: 'var(--c-t3)' }}>등록된 일정이 없어요</div>
            <button type="button" className="cal-pill" style={{ marginTop: 14, height: 34, padding: '0 14px', borderRadius: 17, fontSize: 13.5 }} onClick={onAdd}>
              <TossIcon name="plus" size={14} /> 일정 추가
            </button>
          </div>
        ) : items.map((it, i) => <EventRow key={it.key} it={it} i={i} onOpen={() => onOpen(it)} onToggle={() => onToggle(it)} />)}
      </div>
    </>
  )
}
