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

const norm = (s: string) => String(s ?? '').toLowerCase().replace(/[\s_\-·.:()[\]/&,+]/g, '')

/** 머리글 이름 → 칸 뜻 · 목록 안 순서 = 우선순위(같은 뜻 칸이 여럿이면 앞 별칭이 이긴다) */
const ALIASES: Array<[WsColKind, string[]]> = [
  ['end_date', ['종료일', '종료일자', '끝나는날', '종료날짜', 'enddate', 'end', '완료일']],
  ['date', ['마감일', '마감', '기한', '마감기한', '마감일자', '날짜', '일자', '일정일', '목표일', '예정일', '완료예정일', '시작일', '시작일자', '일시', '진행일', '행사일', '행사일자', '행사날짜', '예식일', '예식일자', '예식날짜', '예식일정', '행사일정', '촬영일', '촬영일정', '미팅일', '미팅일정', '회의일', '상담일', '상담일정', '방문일', '방문일정', 'due', 'duedate', 'deadline', 'date', 'startdate']],
  ['time', ['시간', '시각', '시작시간', '예식시간', '예식시각', '행사시간', '미팅시간', '진행시간', 'time', 'starttime']],
  ['status', ['상태', '진행상태', '진행현황', '현황', '진행', '처리상태', '배정상태', '완료여부', '완료', 'status', 'state']],
  ['owner', ['담당자', '담당', '담당자명', '담당이사', '담당임원', '책임자', '실무자', '소통담당자', 'owner', 'assignee', 'pic']],
  ['priority', ['우선순위', '중요도', '긴급도', 'priority']],
  ['title', ['업무명', '업무', '할일', '과제', '항목', '제목', '일정명', '행사명', '안건', '건명', '일정', '프로젝트', '프로젝트명', '내용', '업체명', '고객명', '신랑신부', '예식자', '고객', '상호', '상호명', '거래처', '이름', 'task', 'title', 'name', 'subject', 'item', 'company']],
  ['location', ['장소', '위치', '웨딩홀', '예식장', '예식홀', '예식홀이름', '홀이름', '홀명', '웨딩홀명', '홀', '베뉴', 'venue', 'location', 'place']],
  ['amount', ['금액', '비용', '예산', '단가', '매출', '가격', 'amount', 'price', 'cost']],
  ['notes', ['비고', '메모', '특이사항', '참고', '상세', '상세내용', '설명', '요청사항', '다음액션', '진행내용', 'notes', 'memo', 'note', 'remark', 'detail']],
]
/** 일정이 아닌 날짜(신청·접수·작성 시각) — 날짜 칸으로 안 본다 */
const NOT_SCHEDULE = /타임스탬프|timestamp|신청일|신청날짜|등록일|접수일|작성일|생성일|가입일|입력일|수정일|응답일|제출일|문의일|통화일|조회일|연락일|콜일|createdat|updatedat/
/** '돌잔치 일정'·'촬영 장소' 처럼 끝말로 뜻을 아는 머리글(두 글자 별칭은 부분 일치를 안 하니 따로) */
const SUFFIX: Array<[WsColKind, RegExp]> = [['date', /(일정|일자|날짜)$/], ['location', /장소$/]]
/** 캘린더에 넣을 날짜 칸인가 — 별칭으로 아는 날짜 머리글이거나 '일정·날짜·일시' 가 든 머리글(값만 날짜인 칸은 안 넣는다) */
const scheduleHeader = (h: string) => { const n = norm(h); if (!n || NOT_SCHEDULE.test(n)) return false; const k = headerHit(h)?.kind; return k === 'date' || k === 'end_date' || /일정|스케줄|schedule|날짜|일시|date/.test(n) }
/** 출퇴근·근태 탭은 캘린더에 안 넣는다 */
const NOT_CAL_TAB = /출퇴근|근태|출근|퇴근/
/** 부분 일치를 막는 말('담당자연락처'·'소요시간'·'진행자' 는 그 뜻이 아니다) */
const NOT_PARTIAL = /연락처|번호|전화|메일|소요|횟수|인원|수량|사람|자$/

/** 그 줄이 누구·어디인지 적는 칸 */
const NAME_HEAD = /(업체|기관|상호|웨딩홀|예식장|식장|고객|의뢰인|신청자|회사|매장|지점|거래처)명$|성함$|^이름$/

export type HeaderHit = { kind: WsColKind; exact: boolean; rank: number }
export function headerHit(h: string): HeaderHit | null {
  const n = norm(h)
  if (!n || NOT_SCHEDULE.test(n)) return null
  for (const [kind, words] of ALIASES) {
    const i = words.findIndex((w) => n === norm(w))
    if (i >= 0) return { kind, exact: true, rank: i }
  }
  if (NOT_PARTIAL.test(n)) return null
  for (const [kind, re] of SUFFIX) if (re.test(n)) return { kind, exact: false, rank: 50 }
  for (const [kind, words] of ALIASES) {
    if (kind === 'owner') continue // 담당자 칸은 권한에 쓰니 정확히 같을 때만
    const i = words.findIndex((w) => /^[가-힣]{3,}$/.test(norm(w)) && n.includes(norm(w)))
    if (i >= 0) return { kind, exact: false, rank: i }
  }
  return null
}
export const kindOfHeader = (h: string): WsColKind | null => headerHit(h)?.kind ?? null

/** 짝 잃은 서로게이트 고치기(Postgres jsonb·text 가 거부) */
export const wellFormed = (s: string) => s.replace(/[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g, '\uFFFD')
/** 글자(코드 포인트) 단위로 자르기 — char_length 제약과 같은 셈 */
export const clipCp = (s: string, n: number) => { const a = Array.from(wellFormed(s)); return a.length > n ? a.slice(0, n).join('') : a.join('') }

/**
 * 'YYYY-MM-DD' — 표시 글을 느슨하게(다리 날짜 값이 없을 때). 연도가 없으면 오늘(todayIso)에서 가장 가까운 해(12월에 '1/5' = 내년).
 * strict = 머리글로 날짜인지 모를 때(값 모양만으로 짐작) — '1.5' 같은 소수는 날짜로 안 본다('M/D'·'M월 D일'만).
 */
export function looseDate(s: string, todayIso: string, strict = false): string | null {
  const t = String(s ?? '').trim()
  if (!t) return null
  let m = t.match(/^(\d{4})\s*[.\-/년]\s*(\d{1,2})\s*[.\-/월]\s*(\d{1,2})\s*일?/)
  if (m) return ymd(+m[1], +m[2], +m[3])
  m = t.match(/^(\d{2})\s*[.\-/]\s*(\d{1,2})\s*[.\-/]\s*(\d{1,2})(?!\d)/)
  if (m) return ymd(2000 + +m[1], +m[2], +m[3])
  m = strict ? t.match(/^(\d{1,2})\s*(?:\/|월)\s*(\d{1,2})\s*일?(?![\d.])/) : t.match(/^(\d{1,2})\s*[.\-/월]\s*(\d{1,2})\s*일?(?![\d.])/)
  if (m) {
    const y0 = Number(todayIso.slice(0, 4))
    const t0 = Date.parse(`${todayIso}T00:00:00Z`)
    let best: string | null = null
    for (const y of [y0 - 1, y0, y0 + 1]) {
      const v = ymd(y, +m[1], +m[2])
      if (v && (!best || Math.abs(Date.parse(`${v}T00:00:00Z`) - t0) < Math.abs(Date.parse(`${best}T00:00:00Z`) - t0))) best = v
    }
    return best
  }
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
  if (/시간|분간|소요/.test(t)) return null
  let m = t.match(/(오전|오후|am|pm)?\s*(\d{1,2})\s*(?::|시(?!간))\s*(\d{1,2}|반)?\s*분?\s*(am|pm)?/i)
  if (!m) return null
  let h = +m[2]
  const min = m[3] === '반' ? 30 : m[3] ? +m[3] : 0
  const ap = (m[1] || m[4] || '').toLowerCase()
  if ((ap === '오후' || ap === 'pm') && h < 12) h += 12
  if ((ap === '오전' || ap === 'am') && h === 12) h = 0
  if (!ap && /^\d시/.test(t.slice(t.indexOf(m[2]))) && h >= 1 && h <= 6) h += 12
  if (!(h >= 0 && h <= 23 && min >= 0 && min <= 59)) return null
  // 숫자만('3') 은 시각 아님 — ':' 나 '시' 가 있어야
  if (!/[:시]/.test(t)) return null
  return `${String(h).padStart(2, '0')}:${String(min).padStart(2, '0')}`
}

/** 날짜 칸 글 뒤에 붙은 시각 — '26.12.5(토) 11시' → '11:00' · 날짜만이면 null */
export function timeAfterDate(s: string): string | null {
  const t = String(s ?? '').trim()
  const m = t.match(/^(\d{2,4}\s*[.\-/년]\s*)?\d{1,2}\s*[.\-/월]\s*\d{1,2}\s*일?\s*(\([^)]*\))?/)
  if (!m || !m[0]) return null
  const rest = t.slice(m[0].length).trim()
  return rest ? looseTime(rest) : null
}

const isNumLike = (s: string) => /^[\s\d,.\-+%₩원$]+$/.test(s) && /\d/.test(s)

/**
 * 머리글 줄 — 위 40줄 중 '짧은 글 칸이 2개 이상 · 비어 있지 않은 칸 대부분이 글'인 줄.
 * 아는 머리글이 2개 이상인 줄이 있으면 그중 가장 많은 줄(같으면 위) — 배정표처럼 위에 연락처 표가 있어도.
 * 없으면 그런 첫 줄(예전과 같게 위 15줄 안).
 */
export function findHeaderRow(display: string[][], dates: Record<string, string>): number {
  const lim = Math.min(display.length, 40)
  let first = 0
  let best = 0
  let bestScore = 1
  for (let r = 0; r < lim; r++) {
    const row = display[r] || []
    const filled = row.map((v, c) => ({ v: String(v ?? '').trim(), c })).filter((x) => x.v)
    if (filled.length < 2) continue
    const texty = filled.filter((x) => x.v.length <= 24 && !isNumLike(x.v) && !dates[`${r},${x.c}`] && !looseDate(x.v, '2026-06-30'))
    if (!(texty.length >= 2 && texty.length >= filled.length * 0.6)) continue
    const known = filled.filter((x) => x.v.length <= 24 && kindOfHeader(x.v)).length
    if (!first && r < 15 && (known >= 1 || r + 1 < display.length)) first = r + 1
    const below = display.slice(r + 1, r + 6).some((x) => (x || []).filter((v) => String(v ?? '').trim()).length >= 2)
    if (below && known > bestScore) { best = r + 1; bestScore = known }
  }
  return best || first
}

const colName = (c: number) => {
  let s = ''
  let n = c + 1
  while (n > 0) { const m = (n - 1) % 26; s = String.fromCharCode(65 + m) + s; n = Math.floor((n - 1) / 26) }
  return s
}

export function parseSheet(raw: RawSheet, todayIso: string): ParsedSheet {
  const display = Array.isArray(raw.display) ? raw.display : []
  const dates = raw.dates && typeof raw.dates === 'object' ? raw.dates : {}
  const width = Math.min(60, display.reduce((w, row) => Math.max(w, Array.isArray(row) ? row.length : 0), 0))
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
  // 칸마다 값 모양(날짜·시각 비율) — 시각만 든 칸(1899-12-30)은 날짜로 안 센다
  const shape = Array.from({ length: width }, (_, c) => {
    let filled = 0
    let dateHits = 0
    let strictHits = 0
    let timeHits = 0
    for (const x of body) {
      const v = x.cells[c].trim()
      if (!v) continue
      filled++
      const iso = dates[`${x.r - 1},${c}`]
      if (iso && iso.startsWith('1899-12-30')) { timeHits++; continue }
      if (iso || looseDate(v, todayIso)) dateHits++
      if (iso || looseDate(v, todayIso, true)) strictHits++
    }
    const need = Math.max(1, Math.ceil(filled * 0.6))
    return { filled, dateish: filled > 0 && dateHits >= need, strictDateish: filled > 0 && strictHits >= need, timeish: filled > 0 && timeHits >= need }
  })
  // 1) 머리글 — 뜻마다 가장 알맞은 칸 하나(정확히 같은 머리글 > 별칭 순위 > 왼쪽)
  const kinds: Record<number, WsColKind> = {}
  for (let c = 0; c < width; c++) kinds[c] = 'text'
  const hits = hr ? headers.map((h) => headerHit(h)) : headers.map(() => null)
  const better = (a: HeaderHit, ca: number, b: HeaderHit, cb: number) => (a.exact !== b.exact ? a.exact : a.rank !== b.rank ? a.rank < b.rank : ca < cb)
  const pick = new Map<WsColKind, number>()
  for (let c = 0; c < width; c++) {
    const h = hits[c]
    if (!h) continue
    // 날짜라는 머리글인데 값이 날짜가 아니면 글
    if ((h.kind === 'date' || h.kind === 'end_date') && shape[c].filled && !shape[c].dateish) continue
    if (h.kind === 'time' && shape[c].dateish && !shape[c].timeish) continue
    const cur = pick.get(h.kind)
    if (cur == null || better(h, c, hits[cur] as HeaderHit, cur)) pick.set(h.kind, c)
  }
  for (const [kind, c] of pick) kinds[c] = kind
  // 날짜 머리글 칸이 둘 이상이고 종료일이 없으면 = 날짜 오른쪽 다음 날짜 칸을 끝나는 날로
  if (pick.has('date') && !pick.has('end_date')) {
    const dc = pick.get('date') as number
    for (let c = dc + 1; c < width; c++) if (kinds[c] === 'text' && hits[c]?.kind === 'date' && (hits[c] as HeaderHit).rank < 50 && shape[c].dateish) { kinds[c] = 'end_date'; break }
  }
  // 종료일만 있고 날짜가 없으면 그게 날짜
  if (!pick.has('date') && pick.has('end_date')) { const ec = pick.get('end_date') as number; kinds[ec] = 'date'; pick.set('date', ec); pick.delete('end_date') }
  // 2) 값 모양 — 날짜 칸이 없으면 값 대부분이 날짜인 첫 칸(머리글이 '일정'·'항목' 이어도) · 시각도
  const has = (k: WsColKind) => Object.values(kinds).includes(k)
  for (let c = 0; c < width && !has('date'); c++) {
    if (kinds[c] !== 'text' && kinds[c] !== 'title') continue
    if (hr && NOT_SCHEDULE.test(norm(headers[c]))) continue
    if (kinds[c] === 'title' && hits[c]?.exact && hits[c]?.rank === 0) continue
    if (hits[c] ? shape[c].dateish : shape[c].strictDateish) kinds[c] = 'date'
  }
  for (let c = 0; c < width && !has('time'); c++) if (kinds[c] === 'text' && shape[c].timeish) kinds[c] = 'time'
  // 제목이 없으면 = 이름이라고 적힌 칸(웨딩홀명 · 업체명 · 성함) 먼저 — 영업 목록의 제목이 '강남구' 로 나오지 않게
  for (let c = 0; c < width && !has('title'); c++) if (kinds[c] === 'text' && shape[c].filled && !shape[c].dateish && NAME_HEAD.test(norm(headers[c]))) kinds[c] = 'title'
  // 그래도 없으면 = 날짜·숫자가 아닌 첫 글 칸
  if (!has('title')) {
    for (let c = 0; c < width; c++) {
      if (kinds[c] !== 'text' || hits[c]) continue
      if (hr && NOT_SCHEDULE.test(norm(headers[c]))) continue
      const vals = body.map((x) => x.cells[c].trim()).filter(Boolean)
      if (vals.length && vals.filter((v) => !isNumLike(v) && !looseDate(v, todayIso)).length >= vals.length * 0.6) { kinds[c] = 'title'; break }
    }
  }
  // 날짜 값(행마다)
  for (const row of body) {
    const d: Record<number, string> = {}
    for (let c = 0; c < width; c++) {
      if (kinds[c] !== 'date' && kinds[c] !== 'end_date') continue
      const iso = dates[`${row.r - 1},${c}`]
      const v = iso && !iso.startsWith('1899-12-30') ? iso : looseDate(row.cells[c], todayIso)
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
  // 제목 칸이 비면 다른 글 칸 — O·X 같은 표시와 '○○ 사회자' 칸은 빼고(261221 'O' 가 일정 제목이 됨)
  for (let c = 0; c < row.cells.length; c++) {
    const v = row.cells[c].trim()
    if (!v || ['date', 'end_date', 'time', 'status'].includes(s.kinds[c] ?? '') || isNumLike(v)) continue
    if (MARK.test(v) || /^(x|✕|✗|×|-|–|—|n|no|false|미정)$/i.test(v) || MC_HEAD.test((s.headers[c] ?? '').replace(/\s+/g, ''))) continue
    return v
  }
  // 날짜는 있는데 이름이 아직 없는 줄 — '신랑&신부 미정'(제목 칸 이름 + 미정)
  if (tc != null && (s.headers[tc] ?? '').trim()) return `${s.headers[tc].trim()} 미정`
  return ''
}

/**
 * 끝난 상태(할 일 체크 · 지난 일 빼기) — '결제완료'·'계약 완료'·체크박스 TRUE·✅·O 도 끝.
 * '배정 확정'·'운영 중'은 앞으로 할 일이라 아님 · '완료 예정'·'미완료'·'완료 전' 도 아님. (web workspace.ts wsIsDone 과 같게)
 */
export const DONE_WORDS = ['완료', '종료', '취소', '보류', '중단', 'done', 'closed', 'cancel', 'complete', 'finished']
export const isDone = (s: string | null | undefined) => {
  const t = String(s ?? '').trim().toLowerCase()
  if (!t) return false
  if (/^(true|y|yes|o|v|끝|완|✓|✔|✔️|✅|☑|☑️)$/.test(t)) return true
  if (/미완|예정|전$|필요|대기|false|불가|못/.test(t)) return false
  return DONE_WORDS.some((w) => t.includes(w))
}

const TITLE_TAIL = /(부대표님|부대표|대표이사|대표님|대표|이사님|이사|본부장님|본부장|팀장님|팀장|실장님|실장|사장님|사장|과장|부장|매니저|님)$/
const bareName = (s: string) => s.replace(/\s+/g, '').replace(TITLE_TAIL, '')

/** 닉네임 → 담당자 칸에서 찾을 이름('김정훈이사' → '김정훈') — 2~5자 한글 또는 영문 이름만 */
export function personTokens(nickname: string | null | undefined): string[] {
  const base = bareName(String(nickname ?? '').trim())
  return /^([가-힣]{2,5}|[A-Za-z][A-Za-z.]{1,30})$/.test(base) ? [base] : []
}

/** 담당자 칸 글이 이 직함 · 이 이름들을 가리키나 — 칸을 쉼표·빗금·공백으로 나눈 조각이 직함이거나 이름과 똑같을 때만('민수' ≠ '김민수') */
export function ownerMatches(owner: string, role: string, names: string[]): boolean {
  const o = String(owner ?? '').trim()
  if (!o) return false
  if (role && /^[A-Za-z]+$/.test(role)) {
    if (new RegExp(`(^|[^A-Za-z])${role}([^A-Za-z]|$)`, 'i').test(o)) return true
  }
  const parts = o.split(/[,/·&+;|\n]|\s+및\s+|\s+/).map((p) => p.trim()).filter(Boolean)
  const whole = bareName(o)
  if (role && !/^[A-Za-z]+$/.test(role) && (parts.some((p) => bareName(p) === role || p === role) || whole === role)) return true
  return names.some((n) => n.length >= 2 && (whole === n || parts.some((p) => bareName(p) === n)))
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

const MARK = /^(o|○|◯|●|◎|v|✓|✔|✔️|☑|☑️|✅|y|yes|true|확정)$/i
const MC_HEAD = /(사회자|진행자|쇼호스트|mc)$/i
/** 그 줄의 사회자 — '김현우 사회자' 칸들에 O 표시(→ '김현우') · 또는 '사회자' 칸의 이름 · 모두 '미정'이면 '미정' */
export function mcOf(s: ParsedSheet, row: WsRow): string {
  const marked: string[] = []
  let undecided = false
  for (let c = 0; c < s.headers.length; c++) {
    if (s.kinds[c] !== 'text') continue
    const h = String(s.headers[c] ?? '').trim()
    if (!MC_HEAD.test(norm(h))) continue
    const v = String(row.cells[c] ?? '').trim()
    if (!v) continue
    const who = h.replace(/\s*(사회자|진행자|쇼호스트|mc)\s*$/i, '').trim()
    if (!who) { if (v !== '미정') marked.push(v); else undecided = true; continue } // '사회자' 칸 = 이름이 값
    if (MARK.test(v) || (/확정|배정/.test(v) && !/미정|취소|불가/.test(v))) marked.push(who)
    else if (v === '미정') undecided = true
  }
  return marked.length ? [...new Set(marked)].join(', ') : undecided ? '미정' : ''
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
  const same = new Set<string>()
  for (const s of sheets) {
    const dc = colOf(s, 'date')
    if (dc == null) continue
    if (NOT_CAL_TAB.test(s.name) || (s.header_row && !scheduleHeader(s.headers[dc] ?? ''))) continue
    const tcol = colOf(s, 'time')
    if (tcol != null && NOT_CAL_TAB.test(s.headers[tcol] ?? '')) continue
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
      if (tc != null) time = looseTime(row.cells[tc]) ?? time
      else if (time == null) time = timeAfterDate(row.cells[dc])
      const status = sc != null ? row.cells[sc].trim() : ''
      const mcs = mcOf(s, row)
      const bits = [`${fileTitle} › ${s.name}`]
      if (mcs) bits.push(`사회자: ${mcs}`)
      if (status) bits.push(`상태: ${status}`)
      if (oc != null && row.cells[oc].trim()) bits.push(`담당: ${row.cells[oc].trim()}`)
      if (nc != null && row.cells[nc].trim()) bits.push(row.cells[nc].trim())
      const twin = `${start}|${time ?? ''}|${title}`
      if (same.has(twin)) continue // 사본 탭의 같은 줄
      same.add(twin)
      const base = `${fileId}|${s.name}|${start}|${title}`
      const n = (seen.get(base) ?? 0) + 1
      seen.set(base, n)
      out.push({
        ws_key: createHash('sha1').update(`${base}|${n}`).digest('hex'),
        ws_sheet: s.name,
        ws_row: row.r,
        title: clipCp(`[${role}] ${title}${mcs && mcs !== '미정' ? ` · ${mcs}` : ''}`, 120),
        note: clipCp(bits.join('\n'), 2000) || null,
        start_date: start,
        end_date: end,
        start_time: time,
        item_type: todoish ? 'todo' : 'event',
        done: todoish ? isDone(status) : false,
        location: lc != null ? clipCp(row.cells[lc].trim(), 200) || null : null,
      })
      if (out.length >= 600) return out
    }
  }
  return out
}
