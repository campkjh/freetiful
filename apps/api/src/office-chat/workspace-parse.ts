/**
 * 사내 워크스페이스(261221) — 다리에서 읽은 시트(표시 값 · 날짜 · 수식 칸)를 화면용 표로 푸는 순수 함수들(DB·네트워크 없음 → 시험으로 돌린다).
 *  · 머리글 줄 찾기 · 칸 뜻 짐작(머리글 이름 + 값 모양) · 느슨한 날짜/시각 읽기 · 캘린더에 넣을 줄 뽑기 · 담당자 이름 맞추기.
 */
import { createHash } from 'node:crypto'

export type WsColKind = 'title' | 'date' | 'end_date' | 'time' | 'status' | 'owner' | 'priority' | 'notes' | 'location' | 'amount' | 'text'

export type RawSheet = { name: string; rows?: number; cols?: number; display: string[][]; dates?: Record<string, string>; formulas?: string[] }
export type WsRow = { r: number; cells: string[]; d?: Record<number, string> }
export type ParsedSheet = {
  name: string
  header_row: number
  headers: string[]
  kinds: Record<number, WsColKind>
  rows: WsRow[]
  formulas: string[]
  statuses: string[]
  truncated: boolean
}

const MAX_ROWS = 1500

const norm = (s: string) => String(s ?? '').toLowerCase().replace(/[\s_\-·.:()[\]/]/g, '')

/** 머리글 이름 → 칸 뜻(앞에 있는 것이 먼저) */
const ALIASES: Array<[WsColKind, string[]]> = [
  ['end_date', ['종료일', '종료일자', '끝나는날', '마감일자종료', 'enddate', 'end', '완료일']],
  ['date', ['날짜', '일자', '일정일', '마감일', '마감', '기한', '마감기한', '마감일자', '목표일', '예정일', '완료예정일', '시작일', '시작일자', '일시', '진행일', '행사일', '행사일자', '예식일', '예식일자', '예식날짜', '미팅일', '회의일', 'due', 'duedate', 'deadline', 'date', 'startdate']],
  ['time', ['시간', '시각', '시작시간', '예식시간', '행사시간', '미팅시간', '진행시간', 'time', 'starttime']],
  ['status', ['상태', '진행상태', '진행현황', '진행', '현황', '완료여부', '배정상태', '처리상태', 'status', 'state']],
  ['owner', ['담당자', '담당', '담당이사', '담당자명', '책임자', '실무자', '요청자', 'owner', 'assignee', 'pic', 'manager']],
  ['priority', ['우선순위', '중요도', '긴급도', 'priority']],
  ['title', ['업무명', '업무', '할일', '과제', '항목', '제목', '일정명', '일정', '행사명', '안건', '건명', '프로젝트', '프로젝트명', '내용', '업체명', '고객명', '이름', 'task', 'title', 'name', 'subject', 'item']],
  ['location', ['장소', '위치', '웨딩홀', '예식장', '홀', '베뉴', 'venue', 'location', 'place']],
  ['amount', ['금액', '비용', '예산', '단가', '매출', '가격', 'amount', 'price', 'cost']],
  ['notes', ['비고', '메모', '특이사항', '참고', '상세', '상세내용', '설명', '요청사항', '다음액션', '진행내용', 'notes', 'memo', 'note', 'remark', 'detail']],
]

export function kindOfHeader(h: string): WsColKind | null {
  const n = norm(h)
  if (!n) return null
  for (const [kind, words] of ALIASES) if (words.some((w) => n === norm(w))) return kind
  for (const [kind, words] of ALIASES) if (words.some((w) => norm(w).length >= 2 && n.includes(norm(w)))) return kind
  return null
}

/**
 * 'YYYY-MM-DD' — 표시 글을 느슨하게(다리 날짜 값이 없을 때).
 * strict = 머리글로 날짜인지 모를 때(값 모양만으로 짐작) — '1.5' 같은 소수는 날짜로 안 본다('M/D'·'M월 D일'만).
 */
export function looseDate(s: string, baseYear: number, strict = false): string | null {
  const t = String(s ?? '').trim()
  if (!t) return null
  let m = t.match(/^(\d{4})\s*[.\-/년]\s*(\d{1,2})\s*[.\-/월]\s*(\d{1,2})\s*일?/)
  if (m) return ymd(+m[1], +m[2], +m[3])
  m = t.match(/^(\d{2})\s*[.\-/]\s*(\d{1,2})\s*[.\-/]\s*(\d{1,2})(?!\d)/)
  if (m) return ymd(2000 + +m[1], +m[2], +m[3])
  m = strict ? t.match(/^(\d{1,2})\s*(?:\/|월)\s*(\d{1,2})\s*일?(?![\d.])/) : t.match(/^(\d{1,2})\s*[.\-/월]\s*(\d{1,2})\s*일?(?![\d.])/)
  if (m) return ymd(baseYear, +m[1], +m[2])
  return null
}
function ymd(y: number, mo: number, d: number): string | null {
  if (!(y >= 2000 && y <= 2100 && mo >= 1 && mo <= 12 && d >= 1 && d <= 31)) return null
  const dt = new Date(Date.UTC(y, mo - 1, d))
  if (dt.getUTCMonth() !== mo - 1) return null
  return `${y}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')}`
}

/** 'HH:mm' — '14:00' · '오후 2시 30분' · '2:30 PM' · '14시' */
export function looseTime(s: string): string | null {
  const t = String(s ?? '').trim()
  if (!t) return null
  let m = t.match(/(오전|오후|am|pm)?\s*(\d{1,2})\s*[:시]\s*(\d{1,2})?\s*분?\s*(am|pm)?/i)
  if (!m) return null
  let h = +m[2]
  const min = m[3] ? +m[3] : 0
  const ap = (m[1] || m[4] || '').toLowerCase()
  if ((ap === '오후' || ap === 'pm') && h < 12) h += 12
  if ((ap === '오전' || ap === 'am') && h === 12) h = 0
  if (!(h >= 0 && h <= 23 && min >= 0 && min <= 59)) return null
  // 숫자만('3') 은 시각 아님 — ':' 나 '시' 가 있어야
  if (!/[:시]/.test(t)) return null
  return `${String(h).padStart(2, '0')}:${String(min).padStart(2, '0')}`
}

const isNumLike = (s: string) => /^[\s\d,.\-+%₩원$]+$/.test(s) && /\d/.test(s)

/** 머리글 줄 — 위 15줄 중 '짧은 글 칸이 2개 이상 · 비어 있지 않은 칸 대부분이 글'인 첫 줄 */
export function findHeaderRow(display: string[][], dates: Record<string, string>): number {
  const lim = Math.min(display.length, 15)
  for (let r = 0; r < lim; r++) {
    const row = display[r] || []
    const filled = row.map((v, c) => ({ v: String(v ?? '').trim(), c })).filter((x) => x.v)
    if (filled.length < 2) continue
    const texty = filled.filter((x) => x.v.length <= 24 && !isNumLike(x.v) && !dates[`${r},${x.c}`] && !looseDate(x.v, 2026))
    const known = filled.filter((x) => kindOfHeader(x.v))
    if (texty.length >= 2 && texty.length >= filled.length * 0.6 && (known.length >= 1 || r + 1 < display.length)) return r + 1
  }
  return 0
}

const colName = (c: number) => {
  let s = ''
  let n = c + 1
  while (n > 0) { const m = (n - 1) % 26; s = String.fromCharCode(65 + m) + s; n = Math.floor((n - 1) / 26) }
  return s
}

export function parseSheet(raw: RawSheet, baseYear: number): ParsedSheet {
  const display = Array.isArray(raw.display) ? raw.display : []
  const dates = raw.dates && typeof raw.dates === 'object' ? raw.dates : {}
  const width = display.reduce((w, row) => Math.max(w, Array.isArray(row) ? row.length : 0), 0)
  const hr = findHeaderRow(display, dates)
  const headers = Array.from({ length: width }, (_, c) => {
    const h = hr ? String(display[hr - 1]?.[c] ?? '').trim() : ''
    return h || colName(c)
  })
  // 데이터 줄
  const body: WsRow[] = []
  let truncated = (raw.rows ?? display.length) > display.length
  for (let i = hr; i < display.length; i++) {
    const row = display[i] || []
    const cells = Array.from({ length: width }, (_, c) => String(row[c] ?? ''))
    if (!cells.some((v) => v.trim())) continue
    if (body.length >= MAX_ROWS) { truncated = true; break }
    body.push({ r: i + 1, cells })
  }
  // 칸 뜻 — 머리글 이름 먼저, 날짜는 값 모양으로도(60% 이상이 날짜)
  const kinds: Record<number, WsColKind> = {}
  const used = new Set<WsColKind>()
  for (let c = 0; c < width; c++) {
    const k = hr ? kindOfHeader(headers[c]) : null
    const vals = body.map((x) => x.cells[c].trim()).filter(Boolean)
    const hinted = k === 'date' || k === 'end_date'
    const dateHits = body.filter((x) => dates[`${x.r - 1},${c}`] || looseDate(x.cells[c], baseYear, !hinted)).length
    const dateish = vals.length >= 1 && dateHits >= Math.max(1, Math.ceil(vals.length * 0.6))
    let kind: WsColKind | null = k
    if (hinted && vals.length && !dateish) kind = 'text'
    // 값 대부분이 날짜면 머리글이 '일정'·'항목' 이어도 날짜 칸(시간 칸은 그대로)
    if (!hinted && k !== 'time' && dateish) kind = used.has('date') ? 'end_date' : 'date'
    if (kind === 'end_date' && !used.has('date') && !k) kind = 'date'
    // 같은 뜻 두 번째는 평범한 글(제목·상태·담당자는 첫 칸만)
    if (kind && kind !== 'text' && kind !== 'notes' && used.has(kind)) kind = kind === 'date' ? 'end_date' : 'text'
    if (kind === 'end_date' && used.has('end_date')) kind = 'text'
    if (kind) { kinds[c] = kind; used.add(kind) } else kinds[c] = 'text'
  }
  // 제목이 없으면 = 날짜·상태·담당·숫자가 아닌 첫 글 칸
  if (!used.has('title')) {
    for (let c = 0; c < width; c++) {
      if (kinds[c] !== 'text') continue
      const vals = body.map((x) => x.cells[c].trim()).filter(Boolean)
      if (vals.length && vals.filter((v) => !isNumLike(v)).length >= vals.length * 0.6) { kinds[c] = 'title'; break }
    }
  }
  // 날짜 값(행마다)
  for (const row of body) {
    const d: Record<number, string> = {}
    for (let c = 0; c < width; c++) {
      if (kinds[c] !== 'date' && kinds[c] !== 'end_date') continue
      const iso = dates[`${row.r - 1},${c}`]
      const v = iso && !iso.startsWith('1899-12-30') ? iso : looseDate(row.cells[c], baseYear)
      if (v) d[c] = v
    }
    if (Object.keys(d).length) row.d = d
  }
  // 상태 값(많이 쓴 순)
  const sc = Object.keys(kinds).map(Number).find((c) => kinds[c] === 'status')
  const freq = new Map<string, number>()
  if (sc != null) for (const row of body) { const v = row.cells[sc].trim(); if (v && v.length <= 20) freq.set(v, (freq.get(v) ?? 0) + 1) }
  const statuses = [...freq.entries()].sort((a, b) => b[1] - a[1]).slice(0, 20).map(([v]) => v)
  return {
    name: String(raw.name ?? ''),
    header_row: hr,
    headers,
    kinds,
    rows: body,
    formulas: Array.isArray(raw.formulas) ? raw.formulas.filter((x) => typeof x === 'string').slice(0, 20_000) : [],
    statuses,
    truncated,
  }
}

export const colOf = (s: ParsedSheet, kind: WsColKind): number | null => {
  const c = Object.keys(s.kinds).map(Number).find((k) => s.kinds[k] === kind)
  return c == null ? null : c
}

/** 그 줄의 제목 — 제목 칸 · 없으면 날짜·숫자 아닌 첫 글 */
export function rowTitle(s: ParsedSheet, row: WsRow): string {
  const tc = colOf(s, 'title')
  const t = tc != null ? row.cells[tc].trim() : ''
  if (t) return t
  for (let c = 0; c < row.cells.length; c++) {
    const v = row.cells[c].trim()
    if (v && s.kinds[c] !== 'date' && s.kinds[c] !== 'end_date' && s.kinds[c] !== 'time' && !isNumLike(v)) return v
  }
  return ''
}

/** 끝난 상태(할 일 체크 · 지난 일 빼기) — '배정 확정'·'운영 중'은 앞으로 할 일이라 넣지 않는다 · '완료 예정'은 안 끝남 */
export const DONE_WORDS = ['완료', '끝', '종료', '취소', '보류', '중단', '완료됨', 'done', 'closed', 'cancel', 'canceled', 'cancelled', '계약 완료', '진행 완료']
export const isDone = (s: string | null | undefined) => {
  const t = String(s ?? '').trim().toLowerCase()
  if (!t || /예정|전$|필요|대기/.test(t)) return false
  return DONE_WORDS.some((w) => t === w.toLowerCase() || t.startsWith(w.toLowerCase()))
}

/** 닉네임 → 담당자 칸에서 찾을 이름('김정훈이사' → '김정훈') */
export function personTokens(nickname: string | null | undefined): string[] {
  const n = String(nickname ?? '').trim().replace(/\s+/g, '')
  if (!n) return []
  const base = n.replace(/(부대표|대표이사|대표|이사님|이사|본부장님|본부장|님|팀장|실장|사장|과장|부장|매니저)$/, '')
  return base.length >= 2 ? [base] : []
}

/** 담당자 칸 글이 이 직함 · 이 이름들을 가리키나 */
export function ownerMatches(owner: string, role: string, names: string[]): boolean {
  const o = String(owner ?? '').trim()
  if (!o) return false
  if (/^[A-Za-z]+$/.test(role)) {
    if (new RegExp(`(^|[^A-Za-z])${role}([^A-Za-z]|$)`, 'i').test(o)) return true
  } else if (role && o.replace(/\s+/g, '').includes(role)) return true
  const flat = o.replace(/\s+/g, '')
  return names.some((n) => n.length >= 2 && flat.includes(n))
}

export type CalRow = {
  ws_key: string
  ws_sheet: string
  ws_row: number
  title: string
  note: string | null
  start_date: string
  end_date: string
  start_time: string | null
  item_type: 'event' | 'todo'
  done: boolean
  location: string | null
}

const addDays = (iso: string, n: number) => {
  const d = new Date(`${iso}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

/** 캘린더에 넣을 줄 — 날짜 칸이 있는 탭의 날짜 있는 줄(오늘 기준 -120일 ~ +400일, 파일당 600개까지) */
export function calendarRows(fileId: string, fileTitle: string, role: string, sheets: ParsedSheet[], todayIso: string): CalRow[] {
  const out: CalRow[] = []
  const lo = addDays(todayIso, -120)
  const hi = addDays(todayIso, 400)
  const seen = new Map<string, number>()
  for (const s of sheets) {
    const dc = colOf(s, 'date')
    if (dc == null) continue
    const ec = colOf(s, 'end_date')
    const tc = colOf(s, 'time')
    const sc = colOf(s, 'status')
    const oc = colOf(s, 'owner')
    const lc = colOf(s, 'location')
    const nc = colOf(s, 'notes')
    // 상태 칸이 있거나 '마감' 날짜면 할 일(체크) · 끝나는 날 칸이 있으면 기간 일정
    const todoish = ec == null && (sc != null || /마감|기한|due|deadline/i.test(s.headers[dc] ?? ''))
    for (const row of s.rows) {
      const dv = row.d?.[dc]
      if (!dv) continue
      const start = dv.slice(0, 10)
      if (start < lo || start > hi) continue
      const title = rowTitle(s, row)
      if (!title) continue
      let end = ec != null && row.d?.[ec] ? row.d[ec].slice(0, 10) : start
      if (end < start || end > addDays(start, 366) || todoish) end = start
      let time: string | null = dv.length > 10 && dv.slice(11, 16) !== '00:00' ? dv.slice(11, 16) : null
      if (tc != null) time = looseTime(row.cells[tc]) ?? (row.d?.[tc] && row.d[tc].length > 10 ? row.d[tc].slice(11, 16) : time)
      const status = sc != null ? row.cells[sc].trim() : ''
      const bits = [`${fileTitle} › ${s.name}`]
      if (status) bits.push(`상태: ${status}`)
      if (oc != null && row.cells[oc].trim()) bits.push(`담당: ${row.cells[oc].trim()}`)
      if (nc != null && row.cells[nc].trim()) bits.push(row.cells[nc].trim())
      const base = `${fileId}|${s.name}|${start}|${title}`
      const n = (seen.get(base) ?? 0) + 1
      seen.set(base, n)
      out.push({
        ws_key: createHash('sha1').update(`${base}|${n}`).digest('hex'),
        ws_sheet: s.name,
        ws_row: row.r,
        title: `[${role}] ${title}`.slice(0, 120),
        note: bits.join('\n').slice(0, 2000) || null,
        start_date: start,
        end_date: end,
        start_time: time,
        item_type: todoish ? 'todo' : 'event',
        done: todoish ? isDone(status) : false,
        location: lc != null ? row.cells[lc].trim().slice(0, 200) || null : null,
      })
      if (out.length >= 600) return out
    }
  }
  return out
}
