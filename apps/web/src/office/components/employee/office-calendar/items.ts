/**
 * 캘린더 칸에 그릴 것(CalItem) — 일정·할 일·공휴일을 한 꼴로. 반복은 보이는 범위 안으로 펼친다.
 * 색 = 일정에 고른 색(color) > 종류 기본색(내 캘린더 파랑 · 할 일 청록 · 미팅 노랑 · 개발 일정 보라 · 공휴일 빨강).
 */
import type { OfficeEvent, OfficeEventCategory, OfficeEventKind } from '@/office/lib/office-chat/contract'
import { holidaysBetween, occurrenceStarts, addDays, diffDays, type Spanned } from '@/office/lib/office-chat/calendar'
import type { TossIconName } from '@/office/components/employee/office-chat/TossIcon'

export type CalKind = 'manual' | 'meeting' | 'eta' | 'todo' | 'holiday'

export type CalItem = Spanned & {
  ev: OfficeEvent | null
  title: string
  time: string | null
  endTime: string | null
  color: string
  icon: TossIconName | null
  kind: CalKind
  approximate: boolean
  done: boolean
  ai: boolean
}

export type Filters = { mine: boolean; todo: boolean; meeting: boolean; eta: boolean; holiday: boolean }
export const DEFAULT_FILTERS: Filters = { mine: true, todo: true, meeting: true, eta: true, holiday: true }
export const isFilters = (v: unknown): v is Filters =>
  !!v && typeof v === 'object' && (['mine', 'todo', 'meeting', 'eta', 'holiday'] as const).every((k) => typeof (v as Record<string, unknown>)[k] === 'boolean')

export const KIND_COLOR: Record<CalKind, string> = {
  manual: 'var(--c-blue)', todo: 'var(--c-teal)', meeting: 'var(--c-yellow)', eta: 'var(--c-purple)', holiday: 'var(--c-red)',
}
export const KIND_LABEL: Record<Exclude<CalKind, 'holiday' | 'todo'>, string> = { manual: '내 캘린더', meeting: '미팅', eta: '개발 일정' }
export const KIND_ICON: Record<CalKind, TossIconName> = { manual: 'calendarCheck', todo: 'checkCircleLine', meeting: 'userTwo', eta: 'clock', holiday: 'star' }
export const CAT_ICON: Record<OfficeEventCategory, TossIconName> = { meeting: 'userTwo', dev: 'pencil', deploy: 'paperPlane', off: 'moon', etc: 'pin' }

/** 제목 앞 색 점 팔레트 */
export const EVENT_COLORS: Array<{ hex: string; name: string }> = [
  { hex: '#2D93F7', name: '파랑' }, { hex: '#F0A800', name: '노랑' }, { hex: '#00BEC4', name: '청록' }, { hex: '#F37368', name: '빨강' },
  { hex: '#9B7BF5', name: '보라' }, { hex: '#34C759', name: '초록' }, { hex: '#8E8E93', name: '회색' },
]

/** 서버가 00370 전이면 새 칸이 없다 — 기본값으로 채운다 */
export function normalizeEvent(e: OfficeEvent): OfficeEvent {
  const x = e as Partial<OfficeEvent> & OfficeEvent
  return {
    ...x,
    item_type: x.item_type === 'todo' ? 'todo' : 'event', done: x.done === true, done_dates: Array.isArray(x.done_dates) ? x.done_dates : [],
    end_time: x.end_time ?? null, location: x.location ?? null, attendees: Array.isArray(x.attendees) ? x.attendees : [],
    remind_minutes: typeof x.remind_minutes === 'number' ? x.remind_minutes : null, repeat: x.repeat ?? 'none', category: x.category ?? null, color: x.color ?? null,
  }
}

export function kindOf(e: Pick<OfficeEvent, 'item_type' | 'kind'>): CalKind {
  return e.item_type === 'todo' ? 'todo' : (e.kind as OfficeEventKind)
}
export const colorOf = (e: OfficeEvent) => e.color ?? KIND_COLOR[kindOf(e)]
export const iconOf = (e: OfficeEvent): TossIconName => (e.category ? CAT_ICON[e.category] : KIND_ICON[kindOf(e)])

/** 빗금(대략 일정) */
export const hatch = (c: string) => `repeating-linear-gradient(-45deg, ${c} 0 5px, color-mix(in srgb, ${c} 45%, transparent) 5px 9px)`

export function filterOk(k: CalKind, f: Filters): boolean {
  return k === 'manual' ? f.mine : k === 'todo' ? f.todo : k === 'meeting' ? f.meeting : k === 'eta' ? f.eta : f.holiday
}

/** 일정 하나의 s 날짜 회차 → CalItem */
function itemOf(e: OfficeEvent, s: string): CalItem {
  const kind = kindOf(e)
  const span = Math.max(0, diffDays(e.start_date, e.end_date))
  const done = kind === 'todo' && (e.repeat !== 'none' ? e.done_dates.includes(s) : e.done)
  return {
    key: e.repeat !== 'none' ? `${e.id}@${s}` : e.id, start: s, end: addDays(s, span), order: kind === 'todo' ? 2 : 1,
    ev: e, title: e.title, time: e.start_time, endTime: e.end_time, color: colorOf(e), icon: iconOf(e), kind,
    approximate: e.approximate, done, ai: (e.source !== 'manual' && e.source !== 'sheet') || !!e.source_message_id,
  }
}

/** [from, to] 안에 그릴 것 — 반복 펼침 · 거르기 · 공휴일 */
export function buildItems(events: OfficeEvent[], from: string, to: string, f: Filters): CalItem[] {
  const out: CalItem[] = []
  for (const e of events) {
    if (!filterOk(kindOf(e), f)) continue
    for (const s of occurrenceStarts(e.start_date, e.end_date, e.repeat, from, to)) out.push(itemOf(e, s))
  }
  if (f.holiday) {
    for (const h of holidaysBetween(from, to)) {
      out.push({ key: `hol-${h.date}`, start: h.date, end: h.date, order: 0, ev: null, title: h.name, time: null, endTime: null, color: KIND_COLOR.holiday, icon: null, kind: 'holiday', approximate: false, done: false, ai: false })
    }
  }
  return out
}

/**
 * 할 일 보기 목록 — 달 칸과 달리 범위로 자르지 않는다(서버가 open_todos 로 준 180일 안 밀린 할 일까지 '지난 할 일'에).
 * 반복 할 일은 오늘부터 1년 안 첫 회 하나.
 */
export function buildTodoItems(events: OfficeEvent[], today: string, f: Filters): CalItem[] {
  if (!f.todo) return []
  const out: CalItem[] = []
  const seen = new Set<string>()
  for (const e of events) {
    if (e.item_type !== 'todo' || seen.has(e.id)) continue
    seen.add(e.id)
    if (e.repeat === 'none') { out.push(itemOf(e, e.start_date)); continue }
    const next = occurrenceStarts(e.start_date, e.end_date, e.repeat, today, addDays(today, 366), 1)[0]
    if (next) out.push(itemOf(e, next))
  }
  return out.sort((a, b) => a.start.localeCompare(b.start) || (a.time ?? '').localeCompare(b.time ?? '') || a.title.localeCompare(b.title))
}

/** 그 날 것 — 공휴일 → 종일 → 시간순 → 할 일 */
export function itemsOn(items: CalItem[], d: string): CalItem[] {
  return items
    .filter((it) => it.start <= d && it.end >= d)
    .sort((a, b) => a.order - b.order || (a.time ? 1 : 0) - (b.time ? 1 : 0) || (a.time ?? '').localeCompare(b.time ?? '') || a.title.localeCompare(b.title))
}

export function holidaySet(items: CalItem[]): Set<string> {
  return new Set(items.filter((i) => i.kind === 'holiday').map((i) => i.start))
}
