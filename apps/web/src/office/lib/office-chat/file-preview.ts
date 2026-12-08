/**
 * 사내 채팅 **파일 미리보기**(카톡처럼, 261116 사장: "엑셀이나 ppt pdf 같은거 미리보기 추가해줘") — 순수 해석기·도우미(브라우저·노드 공용).
 *
 * 화면(chat/FilePreview.tsx)이 서명 주소(inline)로 파일을 받아 여기서 풀어 그린다. 어떤 문서도 바깥 서비스로 보내지 않는다(사내 문서).
 *  · 종류 판정  previewKindOf(name, mime) — pdf · xlsx · csv · pptx · docx · hwpx · text · image · video · audio · card(그 밖)
 *  · 엑셀       parseXlsx  — 시트 탭(workbook.xml 이름 · 숨김 시트 뺌) · 공유 문자열 · 인라인 문자열 · 숫자(간단 서식) · 참거짓 · 날짜 · 병합 칸
 *                           시트마다 1000줄 × 60칸까지(넘으면 more*). 시트 XML 은 1000줄 뒤를 잘라 낸 뒤에 DOMParser 에 넣는다(큰 시트에서 메모리 폭주 막기)
 *  · CSV        parseCsv   — 따옴표 · 칸 구분(, ; 탭) 자동 · 같은 상한. 글자 = decodeText(UTF-8 → 안 되면 EUC-KR, 한국 엑셀 CSV)
 *  · 파워포인트 parsePptx  — presentation.xml 순서대로 슬라이드 · 제목(크게)·본문 글·표·그림(슬라이드 rels → ppt/media) · docProps/thumbnail
 *  · 워드       parseDocx  — 문단(제목 단계·굵게·기울임·밑줄·목록) · 표 · 그림
 *  · 한글(hwpx) parseHwpx  — 본문 글·표만(간단)
 * 보안: 문서 XML·HTML 을 HTML 로 넣지 않는다 — 여기선 글·숫자·그림 바이트만 꺼내고 화면은 React 로 글자만 그린다.
 *       zip 은 safe-zip(디렉터리 크기 검사 + 풀며 세기) · DOCTYPE/ENTITY 있는 XML 은 거절 · 모든 실패는 throw → 화면은 '미리보기를 만들 수 없어요' 카드.
 */
import { openZip, resolvePart, type SafeZip, type ZipLimits } from './safe-zip'

export * from './file-kind'
import { extOf, TEXT_MAX_BYTES, SHEET_MAX_ROWS, SHEET_MAX_COLS, SHEET_MAX_SHEETS, SLIDE_MAX, DOC_MAX_BLOCKS, IMAGE_MAX_COUNT, IMAGE_MAX_BYTES, sniffImageMime, unsupportedReason } from './file-kind'

// ── 글자 ────────────────────────────────────────────────────────────────────

/** 바이트 → 글: BOM(UTF-8·UTF-16) → UTF-8(엄격) → EUC-KR(한국 엑셀 CSV·메모장) → UTF-8(느슨) */
export function decodeText(b: Uint8Array): string {
  if (b.length >= 2 && b[0] === 0xff && b[1] === 0xfe) return new TextDecoder('utf-16le').decode(b.subarray(2))
  if (b.length >= 2 && b[0] === 0xfe && b[1] === 0xff) return new TextDecoder('utf-16be').decode(b.subarray(2))
  const body = b.length >= 3 && b[0] === 0xef && b[1] === 0xbb && b[2] === 0xbf ? b.subarray(3) : b
  try { return new TextDecoder('utf-8', { fatal: true }).decode(body) } catch { /* 다음 */ }
  try { return new TextDecoder('euc-kr', { fatal: true }).decode(body) } catch { /* 다음 */ }
  return new TextDecoder('utf-8').decode(body)
}

/** 글 미리보기 — JSON 이면 보기 좋게 */
export function prettyText(name: string, text: string): string {
  if (extOf(name) === 'json' && text.length <= TEXT_MAX_BYTES) {
    try { return JSON.stringify(JSON.parse(text), null, 2) } catch { /* 그대로 */ }
  }
  return text
}

// ── 표(엑셀·CSV 공용 꼴) ────────────────────────────────────────────────────────

export type SheetMerge = { r0: number; c0: number; r1: number; c1: number }
export type SheetGrid = {
  name: string
  /** rows[r][c] — 빈 칸 = '' (가장 긴 줄 길이 = cols) */
  rows: string[][]
  cols: number
  /** 숫자 칸(오른쪽 정렬) — 'r:c' */
  numeric: Set<string>
  merges: SheetMerge[]
  moreRows: boolean
  moreCols: boolean
  /** 시트에 저장된 틀 고정(엑셀 '틀 고정' — sheetView pane ySplit·xSplit) */
  freeze?: { rows: number; cols: number }
  /** 이 시트만 못 읽음(나머지 시트는 보인다) */
  error?: string
}

export function colName(i: number): string {
  let s = ''
  let n = i + 1
  while (n > 0) { const r = (n - 1) % 26; s = String.fromCharCode(65 + r) + s; n = Math.floor((n - 1) / 26) }
  return s
}

/** 'AB12' → { r: 11, c: 27 } (0부터) */
export function cellRef(ref: string): { r: number; c: number } | null {
  const m = /^\$?([A-Za-z]{1,3})\$?(\d{1,7})$/.exec(String(ref ?? '').trim())
  if (!m) return null
  let c = 0
  for (const ch of m[1].toUpperCase()) c = c * 26 + (ch.charCodeAt(0) - 64)
  return { r: Number(m[2]) - 1, c: c - 1 }
}

export function parseCsv(text: string, maxRows = SHEET_MAX_ROWS, maxCols = SHEET_MAX_COLS, name = 'CSV'): SheetGrid {
  const src = text.charCodeAt(0) === 0xfeff ? text.slice(1) : text
  const firstLine = src.slice(0, src.search(/\r?\n|$/))
  const counts = { ',': 0, '\t': 0, ';': 0 } as Record<string, number>
  let inQ = false
  for (const ch of firstLine) { if (ch === '"') inQ = !inQ; else if (!inQ && ch in counts) counts[ch]++ }
  const delim = counts['\t'] > counts[','] && counts['\t'] >= counts[';'] ? '\t' : counts[';'] > counts[','] ? ';' : ','
  const rows: string[][] = []
  let row: string[] = []
  let cell = ''
  let q = false
  let moreRows = false
  let moreCols = false
  const pushCell = () => { if (row.length < maxCols) row.push(cell); else moreCols = true; cell = '' }
  const pushRow = () => { pushCell(); rows.push(row); row = [] }
  let i = 0
  for (; i < src.length; i++) {
    const ch = src[i]
    if (q) {
      if (ch === '"') { if (src[i + 1] === '"') { cell += '"'; i++ } else q = false } else cell += ch
      continue
    }
    if (ch === '"' && cell === '') q = true
    else if (ch === delim) pushCell()
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && src[i + 1] === '\n') i++
      pushRow()
      if (rows.length >= maxRows) { moreRows = /\S/.test(src.slice(i + 1)); break }
    } else cell += ch
  }
  if (i >= src.length && (cell !== '' || row.length)) pushRow()
  const cols = rows.reduce((a, r) => Math.max(a, r.length), 0)
  const numeric = new Set<string>()
  rows.forEach((r, ri) => r.forEach((v, ci) => { if (/^-?[\d,]+(\.\d+)?%?$/.test(v.trim()) && /\d/.test(v)) numeric.add(`${ri}:${ci}`) }))
  return { name, rows, cols, numeric, merges: [], moreRows, moreCols }
}

// ── XML ────────────────────────────────────────────────────────────────────

export type XmlParse = (text: string) => Document

const defaultXml: XmlParse = (t) => new DOMParser().parseFromString(t, 'application/xml')

export class PreviewError extends Error {
  constructor(message: string) { super(message); this.name = 'PreviewError' }
}

function xmlOf(parse: XmlParse, text: string | null, what: string): Document {
  if (text == null) throw new PreviewError(`${what} 이(가) 없어요`)
  // OOXML 에는 DOCTYPE 이 없다 — 엔티티 폭탄·외부 참조를 아예 받지 않는다
  if (/<!DOCTYPE|<!ENTITY/i.test(text)) throw new PreviewError(`${what} 에 DOCTYPE 이 있어요`)
  const doc = parse(text)
  if (!doc || !doc.documentElement || doc.getElementsByTagNameNS('*', 'parsererror').length || doc.documentElement.localName === 'parsererror') {
    throw new PreviewError(`${what} XML 이 깨졌어요`)
  }
  return doc
}

const kids = (el: Element | null | undefined, local: string): Element[] => {
  if (!el) return []
  const out: Element[] = []
  for (let c = el.firstElementChild; c; c = c.nextElementSibling) if (c.localName === local) out.push(c)
  return out
}
const kid = (el: Element | null | undefined, local: string): Element | null => {
  if (!el) return null
  for (let c = el.firstElementChild; c; c = c.nextElementSibling) if (c.localName === local) return c
  return null
}
const desc = (el: Element | Document | null | undefined, local: string): Element[] => (el ? Array.from(el.getElementsByTagNameNS('*', local)) : [])
/** 접두사 상관없이 이름(localName)으로 속성 — r:id · r:embed · w:val 같은 것 */
const attr = (el: Element | null | undefined, local: string): string | null => {
  if (!el) return null
  const direct = el.getAttribute(local)
  if (direct != null) return direct
  for (let i = 0; i < el.attributes.length; i++) { const a = el.attributes[i]; if (a.localName === local) return a.value }
  return null
}
/** 관계 id 속성(r:id · r:embed) — 같은 이름의 보통 속성(p:sldId 의 id="256")과 헷갈리지 않게 관계 이름공간 것을 먼저 */
const relId = (el: Element | null | undefined, local: string): string | null => {
  if (!el) return null
  for (let i = 0; i < el.attributes.length; i++) {
    const a = el.attributes[i]
    if (a.localName === local && (a.namespaceURI ?? '').includes('relationships')) return a.value
  }
  return el.getAttribute(`r:${local}`)
}
/** w:b · w:i 같은 켜짐 표지 — 있으면 켜짐, val 이 0/false/none 이면 꺼짐 */
const onFlag = (el: Element | null): boolean => {
  if (!el) return false
  const v = (attr(el, 'val') ?? '').toLowerCase()
  return !(v === '0' || v === 'false' || v === 'off' || v === 'none')
}

type Rel = { target: string; type: string; external: boolean }

function relsOf(zip: SafeZip, parse: XmlParse, part: string): Map<string, Rel> {
  const dir = part.split('/').slice(0, -1).join('/')
  const file = part.split('/').pop() ?? ''
  const relPath = `${dir ? dir + '/' : ''}_rels/${file}.rels`
  const text = zip.text(relPath)
  const out = new Map<string, Rel>()
  if (text == null) return out
  const doc = xmlOf(parse, text, relPath)
  for (const r of desc(doc, 'Relationship')) {
    const id = attr(r, 'Id')
    const target = attr(r, 'Target')
    if (!id || !target) continue
    const external = (attr(r, 'TargetMode') ?? '').toLowerCase() === 'external'
    out.set(id, { target: external ? target : resolvePart(part, target), type: attr(r, 'Type') ?? '', external })
  }
  return out
}

// ── 그림(파워포인트·워드 공용) ───────────────────────────────────────────────────

export type PreviewImage = { path: string; mime: string; bytes: Uint8Array }

/** 문서 안 그림 중 읽어 볼 확장자(래스터만 — svg·emf·wmf·tiff 는 안 읽는다). 종류는 확장자가 아니라 **바이트 앞머리**(sniffImageMime)로 정한다 */
const IMG_READ_EXT = new Set(['png', 'jpg', 'jpeg', 'jpe', 'gif', 'webp', 'bmp'])

class ImageBag {
  list: PreviewImage[] = []
  private index = new Map<string, number>()
  constructor(private zip: SafeZip) {}
  /** zip 안 그림 경로 → 번호(못 그리는 꼴 svg·emf·wmf·tiff · 앞머리가 래스터 그림이 아님 · 너무 큼 · 너무 많음 = -1) */
  add(path: string): number {
    const hit = this.index.get(path)
    if (hit != null) return hit
    if (!IMG_READ_EXT.has(extOf(path)) || this.list.length >= IMAGE_MAX_COUNT) return -1
    const size = this.zip.sizeOf(path)
    if (size < 0 || size > IMAGE_MAX_BYTES) return -1
    let bytes: Uint8Array | null = null
    try { bytes = this.zip.read(path) } catch { return -1 }
    if (!bytes) return -1
    // 이름이 .png 라도 속은 html·svg 일 수 있다 — 앞머리로 정한 래스터 종류만(그 종류가 blob 종류가 된다)
    const mime = sniffImageMime(bytes.subarray(0, 32))
    if (!mime) { this.index.set(path, -1); return -1 }
    this.list.push({ path, mime, bytes })
    this.index.set(path, this.list.length - 1)
    return this.list.length - 1
  }
}

// ── 엑셀 ────────────────────────────────────────────────────────────────────

export type Workbook = { sheets: SheetGrid[]; moreSheets: boolean }

/** 기본 서식 번호 중 날짜·시각(ko-KR 의 27~36·50~58 포함) */
const DATE_IDS = new Set([14, 15, 16, 17, 18, 19, 20, 21, 22, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 45, 46, 47, 50, 51, 52, 53, 54, 55, 56, 57, 58])
/** 기본 서식 중 시각만(그 밖 DATE_IDS 는 날짜, 22 는 날짜+시각) */
const TIME_ONLY_IDS = new Set([18, 19, 20, 21, 32, 33, 45, 46, 47, 55, 56])
const BUILTIN_FMT: Record<number, string> = { 1: '0', 2: '0.00', 3: '#,##0', 4: '#,##0.00', 9: '0%', 10: '0.00%', 11: '0.00E+00', 37: '#,##0 ;(#,##0)', 38: '#,##0 ;[Red](#,##0)', 39: '#,##0.00;(#,##0.00)', 40: '#,##0.00;[Red](#,##0.00)', 49: '@' }

type NumFmt = { code: string; date: boolean; time: boolean }
const FMT_MAX = 255

export function isDateFormat(code: string): { date: boolean; time: boolean } {
  if (code.length > FMT_MAX) return { date: false, time: false }
  // 첫 구역만 · 따옴표 글자·이스케이프·채움/간격 기호를 빼고 · [h] [mm] 같은 경과 시간 표지는 시각으로 · 나머지 [ ](색·로캘)는 버린다
  let s = (splitSections(code)[0] ?? '').replace(/"[^"]*"/g, '').replace(/\\./g, '').replace(/[_*]./g, '')
  const elapsed = /\[(h+|m+|s+)\]/i.test(s)
  s = s.replace(/\[[^\]]*\]/g, '')
  const time = elapsed || /[hs]/i.test(s) || /AM\/PM|A\/P/i.test(s)
  const date = /[yd]/i.test(s) || (/m/i.test(s) && !time)
  return { date, time }
}

function splitSections(code: string): string[] {
  const out: string[] = []
  let cur = ''
  let q = false
  for (let i = 0; i < code.length; i++) {
    const ch = code[i]
    if (ch === '"') q = !q
    if (ch === '\\' && !q) { cur += ch + (code[i + 1] ?? ''); i++; continue }
    if (ch === ';' && !q) { out.push(cur); cur = '' } else cur += ch
  }
  out.push(cur)
  return out
}

const pad2 = (n: number) => String(n).padStart(2, '0')

/** 엑셀 날짜 일련번호 → '2026-11-16' / '2026-11-16 09:30' / '09:30' */
export function excelDate(serial: number, fmt: { date: boolean; time: boolean }, date1904 = false): string {
  if (!Number.isFinite(serial)) return ''
  let days = Math.floor(serial)
  const frac = serial - days
  if (date1904) days += 1462
  // 1900 체계: 1900-02-29(가짜 날, 60) — 60 미만은 하루 당긴다
  const ms = Math.round(((days < 60 ? days + 1 : days) - 25569) * 86400000 + frac * 86400000)
  const d = new Date(ms)
  const ymd = `${d.getUTCFullYear()}-${pad2(d.getUTCMonth() + 1)}-${pad2(d.getUTCDate())}`
  const secs = d.getUTCSeconds()
  const hm = `${pad2(d.getUTCHours())}:${pad2(d.getUTCMinutes())}${secs ? `:${pad2(secs)}` : ''}`
  if (fmt.time && !fmt.date) return hm
  if (fmt.time && fmt.date) return `${ymd} ${hm}`
  return ymd
}

/** 간단 숫자 서식 — 퍼센트 · 소수 자리 · 천 단위 쉼표 · 앞뒤 글자(원·₩·괄호). 지수·분수 같은 나머지는 일반 표기 */
export function formatNumber(v: number, code: string | null): string {
  if (!Number.isFinite(v)) return String(v)
  const general = () => String(Number(v.toPrecision(Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-9 && v !== 0) ? 11 : 15)))
  if (!code || code.length > FMT_MAX || /^general$/i.test(code.trim()) || code === '@') return general()
  const secs = splitSections(code)
  const useNeg = v < 0 && secs.length > 1 && secs[1].trim() !== ''
  const sec = (useNeg ? secs[1] : secs[0]) ?? ''
  const clean = sec.replace(/\[[^\]]*\]/g, '').replace(/[_*]./g, '')
  if (/E[+-]/i.test(clean) || /\?\/[\d?#]/.test(clean)) return general()
  const start = clean.search(/[0#?]/)
  if (start < 0) return general()
  // 숫자 자리(0 # ? , .)가 이어지는 구간
  let from = start
  while (from > 0 && /[.,]/.test(clean[from - 1])) from--
  let end = start
  while (end < clean.length && /[0#?,.]/.test(clean[end])) end++
  const body = clean.slice(from, end)
  const literal = (t: string) => t.replace(/"([^"]*)"|\\(.)|([0#?,%])/g, (_m, q: string | undefined, e: string | undefined) => q ?? e ?? '')
  const prefix = literal(clean.slice(0, from))
  const suffix = literal(clean.slice(end))
  const pct = /%/.test(clean.replace(/"[^"]*"/g, ''))
  const dot = body.indexOf('.')
  const fracPart = dot >= 0 ? body.slice(dot + 1) : ''
  const decimals = (fracPart.match(/[0#?]/g) ?? []).length
  const minDec = (fracPart.match(/0/g) ?? []).length
  const group = (dot >= 0 ? body.slice(0, dot) : body).includes(',')
  const x = Math.abs(v) * (pct ? 100 : 1)
  let s = x.toFixed(Math.min(20, decimals))
  if (decimals > minDec && s.includes('.')) {
    let k = decimals - minDec
    while (k > 0 && s.endsWith('0')) { s = s.slice(0, -1); k-- }
    if (s.endsWith('.')) s = s.slice(0, -1)
  }
  if (group) { const [i, f] = s.split('.'); s = i.replace(/\B(?=(\d{3})+(?!\d))/g, ',') + (f != null ? `.${f}` : '') }
  return `${v < 0 && !useNeg ? '-' : ''}${prefix}${s}${pct ? '%' : ''}${suffix}`
}

export function parseXlsx(bytes: Uint8Array, opts: { parse?: XmlParse; limits?: ZipLimits; maxRows?: number; maxCols?: number } = {}): Workbook {
  const parse = opts.parse ?? defaultXml
  const maxRows = opts.maxRows ?? SHEET_MAX_ROWS
  const maxCols = opts.maxCols ?? SHEET_MAX_COLS
  const zip = openZip(bytes, opts.limits)
  const wbPath = 'xl/workbook.xml'
  const wb = xmlOf(parse, zip.text(wbPath), '통합 문서')
  const rels = relsOf(zip, parse, wbPath)
  const d1904 = (attr(desc(wb, 'workbookPr')[0], 'date1904') ?? '').toLowerCase()
  const date1904 = d1904 === '1' || d1904 === 'true'

  // 공유 문자열 — 읽기 글(rPh 발음 표기 빼고)
  const shared: string[] = []
  const ssRel = [...rels.values()].find((r) => /\/sharedStrings$/.test(r.type))
  const ssPath = ssRel?.target ?? 'xl/sharedStrings.xml'
  const ssText = zip.has(ssPath) ? zip.text(ssPath) : null
  if (ssText != null) {
    const ss = xmlOf(parse, ssText, '공유 문자열')
    for (const si of kids(ss.documentElement, 'si')) shared.push(richText(si))
  }

  // 서식 — 칸 스타일 번호 → 숫자 서식
  const fmts: NumFmt[] = []
  const stRel = [...rels.values()].find((r) => /\/styles$/.test(r.type))
  const stPath = stRel?.target ?? 'xl/styles.xml'
  if (zip.has(stPath)) {
    try {
      const st = xmlOf(parse, zip.text(stPath), '서식')
      const custom = new Map<number, string>()
      // 엑셀 서식 글은 255자까지 — 더 긴 것은 일반 표기(긴 '[[[[…' 서식으로 서식 해석을 오래 붙잡지 못하게)
      for (const nf of desc(st, 'numFmt')) { const code = attr(nf, 'formatCode') ?? ''; custom.set(Number(attr(nf, 'numFmtId')), code.length > FMT_MAX ? 'General' : code) }
      const cellXfs = desc(st, 'cellXfs')[0]
      for (const xf of kids(cellXfs, 'xf')) {
        const id = Number(attr(xf, 'numFmtId') ?? 0)
        const code = custom.get(id) ?? BUILTIN_FMT[id] ?? (DATE_IDS.has(id) ? 'yyyy-mm-dd' : 'General')
        const df = DATE_IDS.has(id) ? { date: !TIME_ONLY_IDS.has(id), time: TIME_ONLY_IDS.has(id) || id === 22 } : isDateFormat(code)
        fmts.push({ code, date: df.date, time: df.time })
      }
    } catch { /* 서식 없이도 숫자는 보인다 */ }
  }

  const sheetEls = desc(wb, 'sheet')
  const visible = sheetEls.filter((s) => !/^(hidden|veryHidden)$/i.test(attr(s, 'state') ?? ''))
  const list = (visible.length ? visible : sheetEls).slice(0, SHEET_MAX_SHEETS)
  const sheets: SheetGrid[] = []
  for (const s of list) {
    const name = attr(s, 'name') ?? `Sheet${sheets.length + 1}`
    const rid = relId(s, 'id')
    const rel = rid ? rels.get(rid) : undefined
    const path = rel && !rel.external ? rel.target : null
    if (!path || !zip.has(path)) { sheets.push(emptySheet(name, '시트를 찾지 못했어요')); continue }
    try {
      sheets.push(readSheet(zip.text(path) ?? '', name, parse, shared, fmts, date1904, maxRows, maxCols))
    } catch (e) {
      sheets.push(emptySheet(name, e instanceof Error && /너무|많아|비정상|커요/.test(e.message) ? '시트가 너무 커서 미리보기를 건너뛰었어요' : '이 시트는 미리보기를 만들 수 없어요'))
    }
  }
  if (!sheets.length) throw new PreviewError('시트가 없어요')
  return { sheets, moreSheets: (visible.length || sheetEls.length) > list.length }
}

function emptySheet(name: string, error?: string): SheetGrid {
  return { name, rows: [], cols: 0, numeric: new Set(), merges: [], moreRows: false, moreCols: false, error }
}

/** <si>·<is> 글 — <t> 를 모두 잇되 발음(rPh) 아래 것은 뺀다 */
function richText(el: Element): string {
  let s = ''
  const walk = (n: Element) => {
    for (let c = n.firstElementChild; c; c = c.nextElementSibling) {
      if (c.localName === 'rPh' || c.localName === 'phoneticPr') continue
      if (c.localName === 't') s += c.textContent ?? ''
      else walk(c)
    }
  }
  walk(el)
  return s
}

/**
 * '<' + (접두사:) + 이름 으로 여는 태그를 from 부터 찾는다 — 정규식 되짚기 없이(indexOf + 짧은 이름 확인만, 늘 선형).
 * 돌려줌: 태그 시작·'>' 다음 자리·접두사('x:' 또는 '')·스스로 닫힘. 못 찾으면 null.
 * (리뷰 고침: 닫는 태그 없는 '<mergeCells ' 를 수만 번 되풀이한 시트 = [\s\S]*? 정규식이 시작점마다 끝까지 훑어 수십 초 멈춤)
 */
function findOpenTag(xml: string, local: string, from: number, until = xml.length): { start: number; end: number; prefix: string; selfClose: boolean } | null {
  let p = from
  while (p < until) {
    const k = xml.indexOf(local, p)
    if (k < 0 || k >= until) return null
    p = k + local.length
    // 이름 뒤 = 공백·'>'·'/' 이어야(mergeCellsX 같은 것 아님)
    const after = xml.charCodeAt(k + local.length)
    if (!(after === 0x3e || after === 0x2f || after === 0x20 || after === 0x09 || after === 0x0a || after === 0x0d)) continue
    // 이름 앞 = '<' 또는 '<접두사:' (접두사는 짧게 — 64자 안)
    let q = k - 1
    let prefix = ''
    if (xml.charCodeAt(q) === 0x3a) {
      let r = q - 1
      while (r >= 0 && k - r <= 66 && /[\w.-]/.test(xml[r])) r--
      if (r < 0 || xml.charCodeAt(r) !== 0x3c || r + 1 >= q) continue
      prefix = xml.slice(r + 1, q + 1)
      q = r
    }
    if (xml.charCodeAt(q) !== 0x3c) continue
    const gt = xml.indexOf('>', p)
    if (gt < 0) return null
    return { start: q, end: gt + 1, prefix, selfClose: xml.charCodeAt(gt - 1) === 0x2f }
  }
  return null
}

/** 병합 칸 덩어리를 이만큼까지만 DOM 으로(그보다 크면 병합 없이 보인다) */
const MERGE_XML_MAX = 2 * 1024 * 1024

/**
 * 시트 XML → 앞 maxRows 줄만 남긴 XML(뿌리 태그·sheetData 태그 그대로) — 큰 시트를 통째로 DOM 으로 만들지 않는다.
 * 병합 칸(mergeCells)은 함께 · 틀 고정(sheetView pane)은 따로 읽어 준다. 모든 찾기는 indexOf(선형) — 정규식 되짚기 없음.
 */
export function trimSheetXml(xml: string, maxRows: number): { xml: string; more: boolean; freeze?: { rows: number; cols: number } } {
  const root = findOpenTag(xml, 'worksheet', 0)
  if (!root) return { xml, more: false }
  const sd = findOpenTag(xml, 'sheetData', root.end)
  if (!sd) return { xml, more: false }
  const freeze = readFreeze(xml, root.end, sd.start)
  if (sd.selfClose) return { xml, more: false, ...(freeze ? { freeze } : {}) }
  const rp = root.prefix
  const sp = sd.prefix
  const bodyStart = sd.end
  const closeAt = xml.indexOf(`</${sp}sheetData>`, bodyStart)
  const bodyEnd = closeAt < 0 ? xml.length : closeAt
  let count = 0
  let cut = bodyEnd
  let more = false
  for (let m = findOpenTag(xml, 'row', bodyStart, bodyEnd); m; m = findOpenTag(xml, 'row', m.end, bodyEnd)) {
    if (m.prefix !== sp) continue
    count++
    if (count > maxRows) { cut = m.start; more = true; break }
  }
  // 병합 칸(시트 데이터 뒤)은 함께 · 그 뒤 큰 덩어리(조건부 서식 등)는 버린다
  let merges = ''
  const after = closeAt < 0 ? xml.length : closeAt + `</${sp}sheetData>`.length
  const mc = findOpenTag(xml, 'mergeCells', after)
  if (mc && !mc.selfClose) {
    const close = `</${mc.prefix}mergeCells>`
    const e = xml.indexOf(close, mc.end)
    if (e > 0 && e + close.length - mc.start <= MERGE_XML_MAX) merges = xml.slice(mc.start, e + close.length)
  }
  return { xml: `${xml.slice(root.start, root.end)}${xml.slice(sd.start, sd.end)}${xml.slice(bodyStart, more ? cut : bodyEnd)}</${sp}sheetData>${merges}</${rp}worksheet>`, more, ...(freeze ? { freeze } : {}) }
}

/** 시트 머리(sheetData 앞)의 틀 고정 — <pane xSplit ySplit state="frozen|frozenSplit"/> */
function readFreeze(xml: string, from: number, until: number): { rows: number; cols: number } | null {
  const pane = findOpenTag(xml, 'pane', from, until)
  if (!pane || pane.end - pane.start > 2000) return null
  const tag = xml.slice(pane.start, pane.end)
  const num = (k: string) => { const m = new RegExp(`\\s${k}="(\\d{1,6})(?:\\.\\d+)?"`).exec(tag); return m ? Number(m[1]) : 0 }
  if (!/\sstate="frozen(Split)?"/.test(tag)) return null
  const rows = num('ySplit')
  const cols = num('xSplit')
  return rows || cols ? { rows, cols } : null
}

/** 병합 칸 — 읽는 수·받는 수 상한 */
const MERGE_READ_MAX = 5000
const MERGE_KEEP_MAX = 2000

/**
 * 병합 범위('A1:C2') → 표 안으로 자른 병합 목록. **겹치는 병합은 버린다**(엑셀은 겹침을 허락하지 않는다) —
 * 같은 큰 범위를 수천 번 적은 시트가 화면에서 칸 수억 개를 세지 않게(리뷰 고침). 칸 확인은 총 rows×cols×2 + 만 번까지만.
 */
export function acceptMerges(refs: string[], rows: number, cols: number): SheetMerge[] {
  const out: SheetMerge[] = []
  if (rows <= 0 || cols <= 0) return out
  const used = new Uint8Array(rows * cols)
  let budget = rows * cols * 2 + 10_000
  for (const ref of refs) {
    if (out.length >= MERGE_KEEP_MAX || budget <= 0) break
    const [a, b] = ref.split(':')
    const p = cellRef(a)
    const q = cellRef(b ?? a)
    if (!p || !q) continue
    const m = { r0: Math.min(p.r, q.r), c0: Math.min(p.c, q.c), r1: Math.min(Math.max(p.r, q.r), rows - 1), c1: Math.min(Math.max(p.c, q.c), cols - 1) }
    if (m.r0 >= rows || m.c0 >= cols || (m.r1 === m.r0 && m.c1 === m.c0)) continue
    let clash = false
    for (let r = m.r0; r <= m.r1 && !clash; r++) {
      for (let c = m.c0; c <= m.c1; c++) {
        budget--
        if (used[r * cols + c]) { clash = true; break }
      }
    }
    if (clash) continue
    for (let r = m.r0; r <= m.r1; r++) used.fill(1, r * cols + m.c0, r * cols + m.c1 + 1)
    out.push(m)
  }
  return out
}

/**
 * 고정할 머리 줄(0부터) — 엑셀 틀 고정이 있으면 그 마지막 고정 줄, 없으면 위 15줄 안에서 '칸이 둘 이상 찬 줄 중 넓게 합친 제목 칸(3칸 넘게)이 없는' 첫 줄.
 * 흔한 한국식 시트(1행 = 합친 제목 · 2행 = 머리 줄)에서 머리 줄이 굴러 사라지지 않게(리뷰 고침). 없으면 0(첫 줄).
 */
export function headRowOf(sheet: Pick<SheetGrid, 'rows' | 'cols' | 'merges' | 'freeze'>): number {
  const n = sheet.rows.length
  if (!n) return -1
  const fr = sheet.freeze?.rows ?? 0
  if (fr >= 1 && fr <= 20 && fr - 1 < n) return fr - 1
  const lim = Math.min(n, 15)
  for (let r = 0; r < lim; r++) {
    const row = sheet.rows[r]
    // 위에서 내려온 세로 병합에 걸친 줄은 머리 줄로 삼지 않는다(고정하면 칸이 빈다)
    if (sheet.merges.some((g) => g.r0 < r && g.r1 >= r)) continue
    const wide = sheet.merges.some((g) => g.r0 === r && g.c1 - g.c0 + 1 > 2 && (row[g.c0] ?? '') !== '')
    if (wide) continue
    let filled = 0
    for (let c = 0; c < row.length; c++) if (row[c] !== '' && !sheet.merges.some((g) => g.r0 === r && c > g.c0 && c <= g.c1)) filled++
    if (filled >= 2) return r
  }
  return 0
}

function readSheet(xml: string, name: string, parse: XmlParse, shared: string[], fmts: NumFmt[], date1904: boolean, maxRows: number, maxCols: number): SheetGrid {
  const trimmed = trimSheetXml(xml, maxRows)
  const doc = xmlOf(parse, trimmed.xml, `시트 ${name}`)
  const data = desc(doc, 'sheetData')[0]
  const grid: string[][] = []
  const numeric = new Set<string>()
  let moreRows = trimmed.more
  let moreCols = false
  let cols = 0
  let nextRow = 0
  for (const row of kids(data, 'row')) {
    const rAttr = Number(attr(row, 'r'))
    const r = Number.isFinite(rAttr) && rAttr > 0 ? rAttr - 1 : nextRow
    nextRow = r + 1
    if (r >= maxRows) { moreRows = true; break }
    let nextCol = 0
    for (const c of kids(row, 'c')) {
      const ref = cellRef(attr(c, 'r') ?? '')
      const ci = ref ? ref.c : nextCol
      nextCol = ci + 1
      if (ci >= maxCols) { moreCols = true; continue }
      const t = attr(c, 't') ?? 'n'
      const v = kid(c, 'v')?.textContent ?? ''
      let out = ''
      let isNum = false
      if (t === 's') out = shared[Number(v)] ?? ''
      else if (t === 'inlineStr') { const is = kid(c, 'is'); out = is ? richText(is) : '' }
      else if (t === 'str' || t === 'e') out = v
      else if (t === 'b') out = v === '1' ? 'TRUE' : v === '0' ? 'FALSE' : v
      else if (t === 'd') out = v.replace('T', ' ').replace(/(:\d\d)(\.\d+)?Z?$/, '$1').replace(/ 00:00(:00)?$/, '')
      else if (v !== '') {
        const num = Number(v)
        const fmt = fmts[Number(attr(c, 's') ?? 0)]
        if (!Number.isFinite(num)) out = v
        else if (fmt && (fmt.date || fmt.time)) out = excelDate(num, fmt, date1904)
        else { out = formatNumber(num, fmt?.code ?? null); isNum = true }
      }
      if (out === '') continue
      while (grid.length <= r) grid.push([])
      const line = grid[r]
      while (line.length < ci) line.push('')
      line[ci] = out
      if (isNum) numeric.add(`${r}:${ci}`)
      cols = Math.max(cols, ci + 1)
    }
  }
  const merges = acceptMerges(desc(doc, 'mergeCell').slice(0, MERGE_READ_MAX).map((mc) => String(attr(mc, 'ref') ?? '')), grid.length, cols)
  return { name, rows: grid, cols, numeric, merges, moreRows, moreCols, ...(trimmed.freeze ? { freeze: trimmed.freeze } : {}) }
}

// ── 파워포인트 ────────────────────────────────────────────────────────────────

export type SlidePara = { text: string; level: number; bold: boolean; bullet: boolean }
export type SlideItem =
  | { kind: 'title' | 'subtitle' | 'text'; paras: SlidePara[] }
  | { kind: 'image'; image: number }
  | { kind: 'table'; rows: string[][] }
export type Slide = { index: number; items: SlideItem[]; hidden: boolean }
export type Deck = { ratio: number; slides: Slide[]; images: PreviewImage[]; thumbnail: number; moreSlides: boolean }

export function parsePptx(bytes: Uint8Array, opts: { parse?: XmlParse; limits?: ZipLimits; maxSlides?: number } = {}): Deck {
  const parse = opts.parse ?? defaultXml
  const maxSlides = opts.maxSlides ?? SLIDE_MAX
  const zip = openZip(bytes, opts.limits)
  const presPath = 'ppt/presentation.xml'
  const pres = xmlOf(parse, zip.text(presPath), '프레젠테이션')
  const rels = relsOf(zip, parse, presPath)
  const sz = desc(pres, 'sldSz')[0]
  const cx = Number(attr(sz, 'cx'))
  const cy = Number(attr(sz, 'cy'))
  const ratio = cx > 0 && cy > 0 ? Math.min(3, Math.max(0.4, cx / cy)) : 16 / 9
  const order = desc(pres, 'sldId').map((s) => rels.get(relId(s, 'id') ?? '')).filter((r): r is Rel => !!r && !r.external).map((r) => r.target)
  // presentation.xml 에 목록이 없으면 이름 번호 순
  const paths = order.length ? order : zip.names().filter((n) => /^ppt\/slides\/slide\d+\.xml$/i.test(n)).sort((a, b) => Number(/(\d+)\.xml$/i.exec(a)?.[1]) - Number(/(\d+)\.xml$/i.exec(b)?.[1]))
  const bag = new ImageBag(zip)
  const slides: Slide[] = []
  for (const path of paths.slice(0, maxSlides)) {
    const index = slides.length + 1
    let doc: Document
    try { doc = xmlOf(parse, zip.text(path), `슬라이드 ${index}`) } catch (e) {
      if (e instanceof Error && /너무|많아|비정상|커요/.test(e.message)) throw e
      slides.push({ index, items: [], hidden: false }); continue
    }
    const srels = relsOf(zip, parse, path)
    const hidden = /^(0|false)$/i.test(attr(doc.documentElement, 'show') ?? '')
    const tree = desc(doc, 'spTree')[0]
    const items: SlideItem[] = []
    walkShapes(tree, items, srels, bag)
    // 제목을 앞으로(도형 순서가 제목보다 앞인 슬라이드가 많다)
    items.sort((a, b) => rank(a) - rank(b))
    slides.push({ index, items, hidden })
  }
  if (!slides.length) throw new PreviewError('슬라이드가 없어요')
  let thumbnail = -1
  for (const t of ['docProps/thumbnail.jpeg', 'docProps/thumbnail.jpg', 'docProps/thumbnail.png']) if (zip.has(t)) { thumbnail = bag.add(t); break }
  return { ratio, slides, images: bag.list, thumbnail, moreSlides: paths.length > slides.length }
}

const rank = (it: SlideItem) => (it.kind === 'title' ? 0 : it.kind === 'subtitle' ? 1 : 2)

function walkShapes(el: Element | undefined, items: SlideItem[], rels: Map<string, Rel>, bag: ImageBag) {
  if (!el) return
  for (let c = el.firstElementChild; c; c = c.nextElementSibling) {
    const n = c.localName
    if (n === 'grpSp') walkShapes(c, items, rels, bag)
    else if (n === 'sp') {
      const ph = desc(kid(c, 'nvSpPr'), 'ph')[0]
      const phType = (attr(ph, 'type') ?? '').toLowerCase()
      const kind = phType === 'title' || phType === 'ctrtitle' ? 'title' : phType === 'subtitle' ? 'subtitle' : 'text'
      if (['sldnum', 'dt', 'ftr'].includes(phType)) continue
      const paras = textBodyParas(kid(c, 'txBody'))
      if (paras.length) items.push({ kind, paras })
      // 그림으로 채운 도형
      const blip = desc(kid(c, 'spPr'), 'blip')[0]
      const img = blip ? imageOf(blip, rels, bag) : -1
      if (img >= 0) items.push({ kind: 'image', image: img })
    } else if (n === 'pic') {
      const blip = desc(kid(c, 'blipFill'), 'blip')[0]
      const img = blip ? imageOf(blip, rels, bag) : -1
      if (img >= 0) items.push({ kind: 'image', image: img })
    } else if (n === 'graphicFrame') {
      const tbl = desc(c, 'tbl')[0]
      if (tbl) {
        const rows = kids(tbl, 'tr').slice(0, 60).map((tr) => kids(tr, 'tc').slice(0, 20).map((tc) => textBodyParas(kid(tc, 'txBody')).map((p) => p.text).join('\n')))
        if (rows.some((r) => r.some((x) => x.trim()))) items.push({ kind: 'table', rows })
      }
    } else if (n === 'AlternateContent') {
      walkShapes(kid(c, 'Choice') ?? kid(c, 'Fallback') ?? undefined, items, rels, bag)
    }
  }
}

function imageOf(blip: Element, rels: Map<string, Rel>, bag: ImageBag): number {
  const id = relId(blip, 'embed')
  const rel = id ? rels.get(id) : undefined
  return rel && !rel.external ? bag.add(rel.target) : -1
}

function textBodyParas(body: Element | null): SlidePara[] {
  if (!body) return []
  const out: SlidePara[] = []
  for (const p of kids(body, 'p')) {
    let text = ''
    let bold = false
    for (let c = p.firstElementChild; c; c = c.nextElementSibling) {
      if (c.localName === 'r' || c.localName === 'fld') {
        text += kid(c, 't')?.textContent ?? ''
        const rPr = kid(c, 'rPr')
        if (rPr && /^(1|true)$/i.test(attr(rPr, 'b') ?? '')) bold = true
      } else if (c.localName === 'br') text += '\n'
    }
    if (!text.trim()) continue
    const pPr = kid(p, 'pPr')
    const level = Math.min(5, Number(attr(pPr, 'lvl') ?? 0) || 0)
    const bullet = !!(kid(pPr, 'buChar') || kid(pPr, 'buAutoNum'))
    out.push({ text, level, bold, bullet })
  }
  return out
}

// ── 워드 ────────────────────────────────────────────────────────────────────

export type DocRun = { text: string; b?: boolean; i?: boolean; u?: boolean }
export type DocBlock =
  | { kind: 'p'; heading: 0 | 1 | 2 | 3 | 4; title?: boolean; list: number; runs: DocRun[]; align?: 'center' | 'right' }
  | { kind: 'table'; rows: Array<Array<{ text: string; span: number; bold: boolean }>> }
  | { kind: 'image'; image: number }
export type DocPreview = { blocks: DocBlock[]; images: PreviewImage[]; more: boolean }

export function parseDocx(bytes: Uint8Array, opts: { parse?: XmlParse; limits?: ZipLimits; maxBlocks?: number } = {}): DocPreview {
  const parse = opts.parse ?? defaultXml
  const maxBlocks = opts.maxBlocks ?? DOC_MAX_BLOCKS
  const zip = openZip(bytes, opts.limits)
  const docPath = 'word/document.xml'
  const doc = xmlOf(parse, zip.text(docPath), '문서')
  const rels = relsOf(zip, parse, docPath)
  const styles = new Map<string, { heading: 0 | 1 | 2 | 3 | 4; title: boolean }>()
  if (zip.has('word/styles.xml')) {
    try {
      const st = xmlOf(parse, zip.text('word/styles.xml'), '스타일')
      for (const s of desc(st, 'style')) {
        const id = attr(s, 'styleId')
        if (!id) continue
        const nm = (attr(kid(s, 'name'), 'val') ?? '').toLowerCase()
        const ol = attr(desc(kid(s, 'pPr'), 'outlineLvl')[0], 'val')
        const hm = /heading\s*(\d)|제목\s*(\d)/.exec(nm)
        const title = nm === 'title' || nm === '제목'
        const lvl = hm ? Number(hm[1] ?? hm[2]) : ol != null && Number(ol) < 9 ? Number(ol) + 1 : 0
        if (title || lvl) styles.set(id, { heading: title ? 1 : (Math.min(4, Math.max(1, lvl)) as 1 | 2 | 3 | 4), title })
      }
    } catch { /* 스타일 없이도 글은 보인다 */ }
  }
  const bag = new ImageBag(zip)
  const blocks: DocBlock[] = []
  let more = false
  const body = desc(doc, 'body')[0]
  const push = (b: DocBlock) => { if (blocks.length >= maxBlocks) { more = true; return false } blocks.push(b); return true }
  const para = (p: Element) => {
    const pPr = kid(p, 'pPr')
    const styleId = attr(kid(pPr, 'pStyle'), 'val') ?? ''
    const st = styles.get(styleId) ?? (/^heading(\d)$/i.test(styleId) ? { heading: Math.min(4, Number(/\d/.exec(styleId)![0])) as 1 | 2 | 3 | 4, title: false } : /^title$/i.test(styleId) ? { heading: 1 as const, title: true } : null)
    const outline = attr(kid(pPr, 'outlineLvl'), 'val')
    const heading = st?.heading ?? (outline != null && Number(outline) < 4 ? ((Number(outline) + 1) as 1 | 2 | 3 | 4) : 0)
    const numPr = kid(pPr, 'numPr')
    const list = numPr ? Math.min(6, Number(attr(kid(numPr, 'ilvl'), 'val') ?? 0) + 1) : 0
    const jc = (attr(kid(pPr, 'jc'), 'val') ?? '').toLowerCase()
    const runs: DocRun[] = []
    const imgs: number[] = []
    const walk = (el: Element) => {
      for (let c = el.firstElementChild; c; c = c.nextElementSibling) {
        const n = c.localName
        if (n === 'r') {
          const rPr = kid(c, 'rPr')
          const fmt = { b: onFlag(kid(rPr, 'b')), i: onFlag(kid(rPr, 'i')), u: !!kid(rPr, 'u') && (attr(kid(rPr, 'u'), 'val') ?? 'single') !== 'none' }
          let t = ''
          for (let x = c.firstElementChild; x; x = x.nextElementSibling) {
            if (x.localName === 't') t += x.textContent ?? ''
            else if (x.localName === 'tab') t += '\t'
            else if (x.localName === 'br' || x.localName === 'cr') t += '\n'
            else if (x.localName === 'noBreakHyphen') t += '-'
            else if (x.localName === 'drawing' || x.localName === 'pict' || x.localName === 'object') {
              for (const blip of [...desc(x, 'blip'), ...desc(x, 'imagedata')]) {
                const id = relId(blip, 'embed') ?? relId(blip, 'id')
                const rel = id ? rels.get(id) : undefined
                const k = rel && !rel.external ? bag.add(rel.target) : -1
                if (k >= 0) imgs.push(k)
              }
            }
          }
          if (t) {
            const last = runs[runs.length - 1]
            if (last && !!last.b === fmt.b && !!last.i === fmt.i && !!last.u === fmt.u) last.text += t
            else runs.push({ text: t, ...(fmt.b ? { b: true } : {}), ...(fmt.i ? { i: true } : {}), ...(fmt.u ? { u: true } : {}) })
          }
        } else if (n === 'hyperlink' || n === 'ins' || n === 'smartTag' || n === 'sdt' || n === 'sdtContent' || n === 'fldSimple' || n === 'customXml') walk(c)
      }
    }
    walk(p)
    const align = jc === 'center' ? 'center' as const : jc === 'right' || jc === 'end' ? 'right' as const : undefined
    if (runs.some((r) => r.text.trim()) || !imgs.length) {
      if (!push({ kind: 'p', heading, ...(st?.title ? { title: true } : {}), list, runs, ...(align ? { align } : {}) })) return
    }
    for (const k of imgs) if (!push({ kind: 'image', image: k })) return
  }
  const table = (tbl: Element) => {
    const rows: Array<Array<{ text: string; span: number; bold: boolean }>> = []
    for (const tr of kids(tbl, 'tr').slice(0, 500)) {
      const cells = kids(tr, 'tc').slice(0, 40).map((tc) => {
        const span = Math.max(1, Math.min(40, Number(attr(kid(kid(tc, 'tcPr'), 'gridSpan'), 'val') ?? 1) || 1))
        const text = cellText(tc)
        const bs = desc(tc, 'b')
        const bold = bs.length > 0 && bs.every((b) => onFlag(b))
        return { text, span, bold }
      })
      rows.push(cells)
    }
    if (rows.length) push({ kind: 'table', rows })
  }
  const walkBody = (el: Element | undefined) => {
    if (!el) return
    for (let c = el.firstElementChild; c; c = c.nextElementSibling) {
      if (more) return
      if (c.localName === 'p') para(c)
      else if (c.localName === 'tbl') table(c)
      else if (c.localName === 'sdt') walkBody(kid(c, 'sdtContent') ?? undefined)
      else if (c.localName === 'customXml') walkBody(c)
    }
  }
  walkBody(body)
  // 끝의 빈 문단 정리
  while (blocks.length && blocks[blocks.length - 1].kind === 'p' && !(blocks[blocks.length - 1] as { runs: DocRun[] }).runs.some((r) => r.text.trim())) blocks.pop()
  return { blocks, images: bag.list, more }
}

// ── 표 칸 글 · 문단 나누기(워드·한글 공용 — 한 번 훑기) ────────────────────────────

/** 한 문단(표 칸 · 글상자 포함)에서 모으는 글·표 상한 */
const PARA_TABLES_MAX = 200
const CELL_TEXT_MAX = 4000

/**
 * 표 칸 글 — 칸 안 문단(안쪽 표·글상자의 문단까지)을 줄바꿈으로 잇는다. 칸 밑을 **한 번만** 훑는다
 * (예전 '문단마다 그 밑 글 전부'는 문단 안 문단(표·글상자)이 깊으면 같은 글을 여러 번 세고 겹쳐 적었다).
 */
function cellText(tc: Element): string {
  let s = ''
  const walk = (el: Element) => {
    for (let c = el.firstElementChild; c; c = c.nextElementSibling) {
      if (s.length > CELL_TEXT_MAX) return
      const n = c.localName
      if (n === 't') s += c.textContent ?? ''
      else if (n === 'delText' || n === 'instrText') continue
      else {
        if (n === 'p' && s && !s.endsWith('\n')) s += '\n'
        walk(c)
      }
    }
  }
  walk(tc)
  return s.slice(0, CELL_TEXT_MAX).trim()
}

/** 한글 문단 → 문단 자기 글(표 밖 t) + 맨 바깥 표들. 표를 만나면 그 안으로 내려가지 않는다(선형) */
function paraSplit(p: Element): { own: string; tables: Element[] } {
  let own = ''
  const tables: Element[] = []
  const walk = (el: Element) => {
    for (let c = el.firstElementChild; c; c = c.nextElementSibling) {
      const n = c.localName
      if (n === 'tbl') { if (tables.length < PARA_TABLES_MAX) tables.push(c) }
      else if (n === 't') own += c.textContent ?? ''
      else walk(c)
    }
  }
  walk(p)
  return { own, tables }
}

// ── 한글(hwpx, 간단) ──────────────────────────────────────────────────────────

export function parseHwpx(bytes: Uint8Array, opts: { parse?: XmlParse; limits?: ZipLimits; maxBlocks?: number } = {}): DocPreview {
  const parse = opts.parse ?? defaultXml
  const maxBlocks = opts.maxBlocks ?? DOC_MAX_BLOCKS
  const zip = openZip(bytes, opts.limits)
  const sections = zip.names().filter((n) => /^Contents\/section\d+\.xml$/i.test(n)).sort((a, b) => Number(/(\d+)\.xml$/i.exec(a)?.[1]) - Number(/(\d+)\.xml$/i.exec(b)?.[1]))
  if (!sections.length) throw new PreviewError('본문이 없어요')
  const blocks: DocBlock[] = []
  let more = false
  for (const s of sections) {
    const doc = xmlOf(parse, zip.text(s), '본문')
    const walk = (el: Element) => {
      for (let c = el.firstElementChild; c; c = c.nextElementSibling) {
        if (blocks.length >= maxBlocks) { more = true; return }
        if (c.localName === 'p') {
          // 문단 안 표는 따로(표 칸 글이 문단 글에 섞이지 않게) — 맨 바깥 표만, 안쪽 표 글은 칸 글에 들어간다.
          // 한 번 훑기로(표를 만나면 그 안으로 내려가지 않는다) — 예전 '표마다 다른 표 안에 있나' 견주기는 표 N개에 N² 이라 1KB 파일로 1분 넘게 멈췄다(리뷰 고침)
          const { own, tables } = paraSplit(c)
          if (own.trim() || !tables.length) blocks.push({ kind: 'p', heading: 0, list: 0, runs: [{ text: own }] })
          for (const tb of tables) {
            if (blocks.length >= maxBlocks) { more = true; return }
            const rows = kids(tb, 'tr').slice(0, 500).map((tr) => kids(tr, 'tc').slice(0, 40).map((tc) => ({
              text: cellText(tc),
              span: Math.max(1, Math.min(40, Number(attr(kid(tc, 'cellSpan'), 'colSpan') ?? 1) || 1)),
              bold: false,
            })))
            if (rows.some((r) => r.length)) blocks.push({ kind: 'table', rows })
          }
        } else walk(c)
      }
    }
    walk(doc.documentElement)
    if (more) break
  }
  while (blocks.length && blocks[blocks.length - 1].kind === 'p' && !(blocks[blocks.length - 1] as { runs: DocRun[] }).runs.some((r) => r.text.trim())) blocks.pop()
  return { blocks, images: [], more }
}

// ── 오류 → 사람 말 ─────────────────────────────────────────────────────────────

/** 해석 실패 → 카드 문구. 상한(폭탄 의심 포함)이면 '너무 커서', OLE(옛 형식·암호)면 따로 */
export function previewErrorText(e: unknown, name: string, bytes?: Uint8Array | null): string {
  if (bytes && bytes.length >= 8 && bytes[0] === 0xd0 && bytes[1] === 0xcf && bytes[2] === 0x11 && bytes[3] === 0xe0) {
    return ['xlsx', 'pptx', 'docx', 'xlsm', 'pptm', 'docm'].includes(extOf(name)) ? '암호가 걸린 문서는 미리보기를 만들 수 없어요' : unsupportedReason(name)
  }
  if (e && typeof e === 'object' && (e as { code?: string }).code === 'limit') return '파일이 너무 커서 미리보기를 건너뛰었어요'
  return '미리보기를 만들 수 없어요'
}
