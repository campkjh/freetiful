/**
 * 워크스페이스 — 칸의 쓰임(261226 사장 "입력을 최대한 최소화 · 간편하게").
 * 머리글과 이미 적힌 값으로 '어떤 입력으로 고칠 칸인지' 를 여기서만 정한다 — 웹 · 앱 · 맥은 이것만 보고 그린다.
 *  check  = 눌러서 켜고 끄기(대본 전달 · 업로드 · 여부) · choice = 쓰던 값에서 고르기(상태 · 담당 · 유형) · day = 날짜(그 칸에 적던 모양 그대로)
 *  phone = 전화 · link = 주소 · auto = 순번 · none = 머리글도 값도 없는 칸(화면에서 뺀다)
 * 시트 자체는 바꾸지 않는다. 짐작이 틀려도 모든 칸에 '직접 쓰기' 가 남아 있어 막히는 일은 없다.
 */
import { colOf, looseDate, type ParsedSheet, type WsRow } from './workspace-parse'

export type WsUse =
  | { use: 'check'; on: string; off: string }
  | { use: 'choice'; options: string[] }
  | { use: 'day'; fmt: string }
  | { use: 'phone' } | { use: 'link' } | { use: 'auto' } | { use: 'none' }

const squeeze = (s: string) => String(s ?? '').replace(/\s+/g, '')
const ON = /^(true|o|○|◯|⭕️?|v|✓|✔️?|✅|☑️?|y|yes|완료|완|함|했음)$/i
const OFF = /^(false|x|✕|✗|×|❌|n|no|미완|미완료|안함)$/i
export const isOn = (v: string | null | undefined) => ON.test(String(v ?? '').trim())

const AUTO = /^(순번|번호|연번|no\.?|#|id)$/i
const STEP = /(전달|업로드|숙지|확정|발송|입금|체크|완료)(여부)?$|여부$/
const PHONE_HEAD = /연락처|전화|휴대폰|핸드폰|직통번호|문의번호/
/** 010-0000-0000 · (02)000-0000 · 0507-0000-0000 · 1500-0000 */
const PHONE = /(?<!\d)\(?0\d{1,3}\)?[-.\s]*\d{3,4}[-.\s]*\d{4}(?!\d)|(?<!\d)1[5-9]\d{2}[-.\s]?\d{4}(?!\d)/
const LINK_HEAD = /홈페이지|링크|url$|사이트/i
const DAY_HEAD = /(통화|연락|방문|발송|접수|등록|신청|조회|미팅|상담|계약|입금)(일|일자|날짜)$/
const PICK_HEAD = /상태|유형|구분|분류|등급|담당|업종|종류|성별|결과|단계|우선순위|중요도/
/** 사람 · 고객이 적은 긴 답이나 추적 값 — 고르기로 만들지 않는다 */
const NOT_PICK = /메모|비고|내용|주소|이메일|메일|특이|요청|이유|utm|referrer|landing|^점수$/i

/** 'YYYY-MM-DD' 를 그 칸에 적던 모양으로 — 토큰: yyyy yy MM M dd d */
export function dayText(iso: string, fmt: string): string {
  const [y, m, d] = iso.slice(0, 10).split('-')
  return fmt.replace(/yyyy|yy|MM|M|dd|d/g, (t) => ({ yyyy: y, yy: y.slice(2), MM: m, M: String(+m), dd: d, d: String(+d) })[t] as string)
}
/** 시각까지 고른 날짜 — 구글 시트는 가운데 T 가 있으면 날짜가 아니라 글자로 적을 수 있어 사람이 치는 모양으로 바꾼다 */
export const sheetDay = (v: string) => v.replace(/^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2})$/, '$1 $2')
/** 적힌 날짜 글 → 모양(모르는 꼴이면 null) */
export function dayFormat(v: string): string | null {
  const t = v.trim()
  let m = t.match(/^(\d{4}|\d{2})(\s*(?:[.\-/]|년)\s*)(\d{1,2})(\s*(?:[.\-/]|월)\s*)(\d{1,2})(\s*(?:일|\.)?)$/)
  if (m) return `${m[1].length === 4 ? 'yyyy' : 'yy'}${m[2]}${m[3].length === 2 && m[3][0] === '0' ? 'MM' : 'M'}${m[4]}${m[5].length === 2 && m[5][0] === '0' ? 'dd' : 'd'}${m[6]}`
  m = t.match(/^(\d{1,2})(\s*(?:[./-]|월)\s*)(\d{1,2})(\s*일?)$/)
  if (m) return `${m[1].length === 2 && m[1][0] === '0' ? 'MM' : 'M'}${m[2]}${m[3].length === 2 && m[3][0] === '0' ? 'dd' : 'd'}${m[4]}`
  return null
}
/** 여러 값의 대표 모양 — 두 자리 달·날만 있으면 0 을 붙였는지 알 수 없으니, 0 붙은 것이 하나라도 있으면 붙인다 */
function formatOf(values: string[]): string {
  const n = new Map<string, number>()
  for (const v of values) { const f = dayFormat(v); if (f) n.set(f, (n.get(f) ?? 0) + 1) }
  const loose = (f: string) => f.replace(/MM/g, 'M').replace(/dd/g, 'd')
  const group = new Map<string, number>()
  for (const [f, k] of n) group.set(loose(f), (group.get(loose(f)) ?? 0) + k)
  const top = [...group.entries()].sort((a, b) => b[1] - a[1])[0]?.[0]
  if (!top) return 'yyyy-MM-dd'
  const mine = [...n.keys()].filter((f) => loose(f) === top)
  return top.replace(/M/, mine.some((f) => f.includes('MM')) ? 'MM' : 'M').replace(/d/, mine.some((f) => f.includes('dd')) ? 'dd' : 'd')
}

/** 많이 쓴 순 */
function byCount(values: string[]): Array<[string, number]> {
  const n = new Map<string, number>()
  for (const v of values) n.set(v, (n.get(v) ?? 0) + 1)
  return [...n.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0], 'ko'))
}

const memo = new WeakMap<ParsedSheet, Record<number, WsUse>>()
export function usesOf(s: ParsedSheet, todayIso: string): Record<number, WsUse> {
  const hit = memo.get(s)
  if (hit) return hit
  const out: Record<number, WsUse> = {}
  const columns = s.headers.map((_, c) => s.rows.map((r) => (r.cells[c] ?? '').trim()).filter(Boolean))
  const most = (list: string[], re: RegExp) => byCount(list.filter((v) => re.test(v)))[0]?.[0]
  const waiting: number[] = [] // 체크 칸인데 켠 값이 아직 없는 칸 — 옆 체크 칸이 쓰는 글자를 따른다
  s.headers.forEach((raw, c) => {
    const head = squeeze(raw), vals = columns[c], kind = s.kinds[c] ?? 'text'
    const named = !/^[A-Z]{1,2}$/.test(head) && !/^\d+열$/.test(head)
    if (!named && !vals.length) { out[c] = { use: 'none' }; return }
    if (AUTO.test(head)) { out[c] = { use: 'auto' }; return }
    if (kind === 'title' || kind === 'date' || kind === 'end_date' || kind === 'time' || kind === 'amount') return
    // 켜고 끄기 — 적힌 값이 전부 O · ✓ · TRUE 같은 표시이거나, 아직 비었고 머리글이 '전달 · 업로드 · 여부'
    const plain = head.replace(/\(.*$/, '')
    const same = vals.length > 1 && vals[0].length <= 6 && vals.every((v) => v === vals[0]) // '1' 이나 '전달함' 한 가지로만 표시하던 칸
    if (vals.length ? (STEP.test(plain) && same) || (vals.every((v) => ON.test(v) || OFF.test(v)) && (STEP.test(plain) || vals.some((v) => /^(true|false)$/i.test(v)))) : STEP.test(plain)) {
      const box = vals.some((v) => /^(true|false)$/i.test(v))
      const on = box ? 'TRUE' : most(vals, ON) ?? (same && !OFF.test(vals[0]) ? vals[0] : undefined)
      out[c] = { use: 'check', on: on ?? 'O', off: box ? 'FALSE' : '' }
      if (!on) waiting.push(c)
      return
    }
    const share = (test: (v: string) => boolean) => vals.length > 0 && vals.filter(test).length >= vals.length * 0.6
    if (share((v) => /^https?:\/\//i.test(v)) || (!vals.length && LINK_HEAD.test(head))) { out[c] = { use: 'link' }; return }
    if (share((v) => PHONE.test(v)) || (!vals.length && PHONE_HEAD.test(head))) { out[c] = { use: 'phone' }; return }
    if (DAY_HEAD.test(head) && (!vals.length || share((v) => !!looseDate(v, todayIso) && !!dayFormat(v)))) { out[c] = { use: 'day', fmt: formatOf(vals.slice(-200)) }; return }
    if (kind === 'status') { out[c] = { use: 'choice', options: s.statuses.length ? s.statuses.slice(0, 14) : ['대기', '진행 중', '완료'] }; return }
    if (kind === 'notes' || NOT_PICK.test(head) || PHONE_HEAD.test(head)) return
    // 고르기 — 같은 값을 되풀이해 쓰는 칸
    const short = byCount(vals.filter((v) => v.length <= 20 && !v.includes('\n')))
    if (!short.length) return
    const top = short.slice(0, 14), covered = top.reduce((n, [, k]) => n + k, 0)
    const wide = short.length <= 14 ? covered >= vals.length * 0.8 : covered >= vals.length * 0.9
    if (wide && (PICK_HEAD.test(head) || (vals.length >= 4 && vals.length >= short.length * 2)) && !top.every(([v]) => /^[\d.,\s]+$/.test(v))) out[c] = { use: 'choice', options: top.map(([v]) => v) }
  })
  if (waiting.length) {
    const others = Object.entries(out).flatMap(([c, u]) => (u.use === 'check' && !waiting.includes(Number(c)) ? columns[Number(c)] : []))
    const on = most(others.filter((v) => !/^(true|false)$/i.test(v)), ON) ?? 'O'
    for (const c of waiting) { const u = out[c]; if (u.use === 'check') u.on = on }
  }
  memo.set(s, out)
  return out
}

/** 줄 하나의 할 일 체크들 — 홈 목록에서 바로 누른다(v = 지금 적힌 글, 저장할 때 expect 로 되돌려 보낸다) */
export type WsStep = { c: number; label: string; v: string; done: boolean; on: string; off: string }
export function stepsOf(s: ParsedSheet, row: WsRow, todayIso: string): WsStep[] {
  const out: WsStep[] = []
  for (const [k, u] of Object.entries(usesOf(s, todayIso))) {
    const c = Number(k)
    if (u.use !== 'check' || out.length >= 6 || !STEP.test(squeeze(s.headers[c]).replace(/\(.*$/, ''))) continue
    if (s.formulas.includes(`${row.r},${c}`)) continue
    const v = row.cells[c] ?? ''
    out.push({ c, label: String(s.headers[c]).replace(/\s+/g, ' ').replace(/\s*\(.*$/, '').trim(), v, done: isOn(v) || (!!v.trim() && v.trim() === u.on), on: u.on, off: u.off })
  }
  return out
}
/** 전화 걸 번호 — 머리글이 연락처 · 전화인 칸의 첫 번호(사회자 이름 옆에 적힌 번호로 잘못 걸지 않게) */
export function phoneOf(s: ParsedSheet, row: WsRow, todayIso: string): string | null {
  for (const [c, u] of Object.entries(usesOf(s, todayIso))) {
    if (u.use !== 'phone' || !PHONE_HEAD.test(squeeze(s.headers[Number(c)]))) continue
    const m = (row.cells[Number(c)] ?? '').match(PHONE)
    if (m) return m[0].trim()
  }
  return null
}
export function placeOf(s: ParsedSheet, row: WsRow): string | null {
  const c = colOf(s, 'location')
  return c == null ? null : (row.cells[c] ?? '').trim().slice(0, 60) || null
}
