/**
 * 작은 .xlsx 작성기 — 계정 만들기(00290) 결과를 **브라우저에서** 엑셀 파일로(서버에 비밀번호를 남기지 않는다).
 * 새 의존성 없음: Office Open XML(SpreadsheetML) 최소 부품 + zip(무압축 STORE · CRC32)만 직접 쓴다.
 *  · 글자는 공유 문자열(sharedStrings, t="s") — 숫자처럼 생긴 아이디(001)·비밀번호도 엑셀이 숫자로 바꾸지 않는다(텍스트 서식 '@' 도 같이).
 *  · UTF-8 XML 이라 한글이 깨지지 않는다(CSV 의 BOM·코드페이지 문제 없음).
 *  · 머리줄 굵게 · 틀 고정 · 자동 필터 · 칸 너비.
 * 순수 함수(buildXlsx · buildTsv)는 account-factory.test.ts 가 파이썬(zipfile·openpyxl)으로 다시 읽어 확인한다.
 */

export const XLSX_MIME = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'

export type XlsxSheet = {
  name: string
  head: readonly string[]
  rows: ReadonlyArray<readonly string[]>
  /** 칸 너비(글자 수) — 없으면 내용으로 어림 */
  widths?: readonly number[]
}

// ── zip(STORE) ───────────────────────────────────────────────────────────────

let CRC_TABLE: Uint32Array | null = null
function crcTable(): Uint32Array {
  if (CRC_TABLE) return CRC_TABLE
  const t = new Uint32Array(256)
  for (let n = 0; n < 256; n += 1) {
    let c = n
    for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    t[n] = c >>> 0
  }
  CRC_TABLE = t
  return t
}

export function crc32(bytes: Uint8Array): number {
  const t = crcTable()
  let c = 0xffffffff
  for (let i = 0; i < bytes.length; i += 1) c = t[(c ^ bytes[i]) & 0xff] ^ (c >>> 8)
  return (c ^ 0xffffffff) >>> 0
}

function dosTime(d: Date): { time: number; date: number } {
  const y = Math.max(1980, d.getFullYear())
  return {
    time: (d.getHours() << 11) | (d.getMinutes() << 5) | Math.floor(d.getSeconds() / 2),
    date: ((y - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate(),
  }
}

/** 무압축 zip — 파일 이름은 UTF-8(일반 목적 비트 11) */
export function zipStore(files: ReadonlyArray<{ name: string; data: Uint8Array }>, when = new Date()): Uint8Array {
  const enc = new TextEncoder()
  const { time, date } = dosTime(when)
  const locals: Uint8Array[] = []
  const centrals: Uint8Array[] = []
  let offset = 0
  for (const f of files) {
    const name = enc.encode(f.name)
    const crc = crc32(f.data)
    const size = f.data.length
    const lh = new Uint8Array(30 + name.length)
    const lv = new DataView(lh.buffer)
    lv.setUint32(0, 0x04034b50, true)
    lv.setUint16(4, 20, true) // 풀 버전
    lv.setUint16(6, 0x0800, true) // UTF-8 이름
    lv.setUint16(8, 0, true) // STORE
    lv.setUint16(10, time, true)
    lv.setUint16(12, date, true)
    lv.setUint32(14, crc, true)
    lv.setUint32(18, size, true)
    lv.setUint32(22, size, true)
    lv.setUint16(26, name.length, true)
    lv.setUint16(28, 0, true)
    lh.set(name, 30)
    locals.push(lh, f.data)

    const ch = new Uint8Array(46 + name.length)
    const cv = new DataView(ch.buffer)
    cv.setUint32(0, 0x02014b50, true)
    cv.setUint16(4, 20, true)
    cv.setUint16(6, 20, true)
    cv.setUint16(8, 0x0800, true)
    cv.setUint16(10, 0, true)
    cv.setUint16(12, time, true)
    cv.setUint16(14, date, true)
    cv.setUint32(16, crc, true)
    cv.setUint32(20, size, true)
    cv.setUint32(24, size, true)
    cv.setUint16(28, name.length, true)
    cv.setUint16(30, 0, true)
    cv.setUint16(32, 0, true)
    cv.setUint16(34, 0, true)
    cv.setUint16(36, 0, true)
    cv.setUint32(38, 0, true)
    cv.setUint32(42, offset, true)
    ch.set(name, 46)
    centrals.push(ch)
    offset += lh.length + size
  }
  const cdSize = centrals.reduce((s, c) => s + c.length, 0)
  const end = new Uint8Array(22)
  const ev = new DataView(end.buffer)
  ev.setUint32(0, 0x06054b50, true)
  ev.setUint16(8, files.length, true)
  ev.setUint16(10, files.length, true)
  ev.setUint32(12, cdSize, true)
  ev.setUint32(16, offset, true)
  const out = new Uint8Array(offset + cdSize + end.length)
  let p = 0
  for (const part of [...locals, ...centrals, end]) { out.set(part, p); p += part.length }
  return out
}

// ── SpreadsheetML ─────────────────────────────────────────────────────────────

/** XML 1.0 이 못 담는 제어 글자는 뺀다(탭·줄바꿈은 둔다) */
const xmlText = (s: string) => s
  .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f￾￿]/g, '')
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

const colName = (i: number) => {
  let s = ''
  let n = i + 1
  while (n > 0) { const m = (n - 1) % 26; s = String.fromCharCode(65 + m) + s; n = Math.floor((n - 1) / 26) }
  return s
}

/** 시트 이름 — 31자 · []:*?/\ 금지 */
export const sheetName = (s: string) => (s.replace(/[[\]:*?/\\]/g, ' ').trim() || 'Sheet1').slice(0, 31)

/** 글자 너비 어림 — 한글·전각은 2칸 */
const visualLen = (s: string) => [...s].reduce((n, ch) => n + (/[ᄀ-ᇿ　-鿿가-힯＀-￯]/.test(ch) ? 2 : 1), 0)

export function buildXlsx(sheet: XlsxSheet, when = new Date()): Uint8Array {
  const enc = new TextEncoder()
  const strings: string[] = []
  const index = new Map<string, number>()
  const sst = (v: string) => {
    let i = index.get(v)
    if (i === undefined) { i = strings.length; strings.push(v); index.set(v, i) }
    return i
  }
  const all = [sheet.head, ...sheet.rows]
  const ncol = Math.max(1, ...all.map((r) => r.length))
  const widths = Array.from({ length: ncol }, (_, c) => {
    const w = sheet.widths?.[c]
    if (w) return w
    return Math.min(40, Math.max(8, ...all.map((r) => visualLen(String(r[c] ?? ''))))) + 2
  })
  let rowsXml = ''
  all.forEach((r, ri) => {
    const style = ri === 0 ? 1 : 2
    let cells = ''
    for (let c = 0; c < ncol; c += 1) {
      const v = String(r[c] ?? '')
      cells += `<c r="${colName(c)}${ri + 1}" t="s" s="${style}"><v>${sst(v)}</v></c>`
    }
    rowsXml += `<row r="${ri + 1}">${cells}</row>`
  })
  const lastRef = `${colName(ncol - 1)}${all.length}`
  const sheetXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    + '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    + `<dimension ref="A1:${lastRef}"/>`
    + '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
    + '<sheetFormatPr defaultRowHeight="18"/>'
    + `<cols>${widths.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1"/>`).join('')}</cols>`
    + `<sheetData>${rowsXml}</sheetData>`
    + `<autoFilter ref="A1:${lastRef}"/>`
    + '</worksheet>'
  const sstXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    + `<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="${all.length * ncol}" uniqueCount="${strings.length}">`
    + strings.map((s) => `<si><t xml:space="preserve">${xmlText(s)}</t></si>`).join('')
    + '</sst>'
  const stylesXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    + '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    + '<fonts count="2"><font><sz val="11"/><name val="맑은 고딕"/><family val="2"/></font><font><b/><sz val="11"/><name val="맑은 고딕"/><family val="2"/></font></fonts>'
    + '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    + '<fill><patternFill patternType="solid"><fgColor rgb="FFF2F4F6"/><bgColor indexed="64"/></patternFill></fill></fills>'
    + '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    + '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    + '<cellXfs count="3">'
    + '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    + '<xf numFmtId="49" fontId="1" fillId="2" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1"/>'
    + '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    + '</cellXfs>'
    + '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    + '</styleSheet>'
  const name = sheetName(sheet.name)
  const workbookXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    + '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    + `<sheets><sheet name="${xmlText(name)}" sheetId="1" r:id="rId1"/></sheets>`
    + `<definedNames><definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">'${xmlText(name.replace(/'/g, "''"))}'!$A$1:$${colName(ncol - 1)}$${all.length}</definedName></definedNames>`
    + '</workbook>'
  const iso = new Date(when.getTime() - (when.getTime() % 1000)).toISOString().replace(/\.\d{3}Z$/, 'Z')
  const files = [
    {
      name: '[Content_Types].xml',
      xml: '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        + '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        + '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        + '<Default Extension="xml" ContentType="application/xml"/>'
        + '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        + '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        + '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        + '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
        + '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        + '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
        + '</Types>',
    },
    {
      name: '_rels/.rels',
      xml: '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        + '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        + '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
        + '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
        + '</Relationships>',
    },
    {
      name: 'docProps/core.xml',
      xml: '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        + '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        + `<dc:title>${xmlText(name)}</dc:title><dc:creator>원라인</dc:creator>`
        + `<dcterms:created xsi:type="dcterms:W3CDTF">${iso}</dcterms:created><dcterms:modified xsi:type="dcterms:W3CDTF">${iso}</dcterms:modified>`
        + '</cp:coreProperties>',
    },
    {
      name: 'docProps/app.xml',
      xml: '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        + '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>Oneline</Application></Properties>',
    },
    {
      name: 'xl/workbook.xml',
      xml: workbookXml,
    },
    {
      name: 'xl/_rels/workbook.xml.rels',
      xml: '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        + '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        + '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        + '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>'
        + '</Relationships>',
    },
    { name: 'xl/worksheets/sheet1.xml', xml: sheetXml },
    { name: 'xl/styles.xml', xml: stylesXml },
    { name: 'xl/sharedStrings.xml', xml: sstXml },
  ]
  return zipStore(files.map((f) => ({ name: f.name, data: enc.encode(f.xml) })), when)
}

/** 엑셀·구글 시트가 붙여 넣을 때 숫자·날짜·참거짓으로 바꿔 버리는 꼴 — 0012 → 12 · 12-25 → 날짜 · 1e5 → 100000 · TRUE */
const SHEET_COERCE_RE = /^(?:[+-]?(?:\d[\d,]*(?:\.\d*)?|\.\d+)(?:e[+-]?\d+)?%?|\d{1,4}[-/.]\d{1,2}(?:[-/.]\d{1,4})?|true|false)$/i

/**
 * 표 복사용 글(탭 구분) — 앱 안에서 파일 저장이 안 될 때 엑셀·구글 시트에 그대로 붙여 넣는다.
 * 칸 안의 탭·줄바꿈은 띄어쓰기로. 앞에 ' 를 붙이는 칸(엑셀·시트가 ' 를 '글자로 둬라' 표지로 먹는다):
 *  · =·+·-·@ 로 시작(수식으로 읽히지 않게 — 붙여 넣기 수식 주입 방지)
 *  · 숫자·날짜·참거짓으로 읽히는 꼴(0012 · 12-25 · 3/4 · 1e5 · TRUE — 값이 바뀌지 않게, 10/20 적대 검증)
 * 아이디(영문으로 시작)·사람마다 비번(영문 섞임)·공통 비번(영문+숫자 규칙)은 이 꼴이 될 수 없다 — 붙는 건 이름·옛 값 정도.
 */
export function buildTsv(head: readonly string[], rows: ReadonlyArray<readonly string[]>): string {
  const cell = (v: string) => {
    const s = String(v ?? '').replace(/[\t\r\n]+/g, ' ')
    return /^[=+\-@]/.test(s) || SHEET_COERCE_RE.test(s.trim()) ? `'${s}` : s
  }
  return [head, ...rows].map((r) => r.map(cell).join('\t')).join('\n')
}

// ── 브라우저에서 내보내기(공유 시트 → 내려받기) ─────────────────────────────────

/**
 * 원라인 앱 안(WebView)인가 — 앱 판정 선례(lib/utils/haptics · liquor driver env): iOS 앱 = webkit.messageHandlers, 안드 앱 = window.Android.
 * 안드 시스템 WebView 표지(UA '; wv)')도 앱으로 본다. 앱 안에서는 a[download] 가 **조용히 씹힐 수 있다**(iOS 앱 = WKDownload 처리 없음,
 * 안드 앱 = DownloadListener 확인 못 함) → 내려받기를 '받음'으로 치지 않는다.
 */
export type AppShell = 'ios-app' | 'android-app' | 'browser'
type ShellWin = { webkit?: { messageHandlers?: unknown }; Android?: unknown; navigator?: { userAgent?: string } }
export function detectShell(w: ShellWin | null | undefined): AppShell {
  if (!w) return 'browser'
  const ua = String(w.navigator?.userAgent ?? '')
  if (w.webkit && w.webkit.messageHandlers) return 'ios-app'
  if (w.Android || (/Android/i.test(ua) && /;\s*wv\)/.test(ua))) return 'android-app'
  return 'browser'
}
export const appShell = (): AppShell => {
  try { return detectShell(typeof window === 'undefined' ? null : (window as unknown as ShellWin)) } catch { return 'browser' }
}

/**
 * shared = 공유 시트에서 사용자가 보냄·저장함(취소면 AbortError → cancelled)
 * downloaded = 브라우저(앱 밖)에서 내려받기 시작 — 브라우저는 내려받기를 안 씹는다
 * uncertain = 앱 안에서 내려받기 링크를 눌렀다 — 받아졌는지 웹은 모른다(부르는 쪽이 '받았어요'를 사람에게 묻는다)
 */
export type SaveOutcome = 'shared' | 'downloaded' | 'uncertain' | 'cancelled' | 'failed'

/**
 * 1) 손가락 기기(앱 WebView·폰 브라우저)면 공유 시트(navigator.share files) — iOS 앱은 다운로드 링크를 씹는다(WKDownload 처리 없음).
 * 2) 그 밖(PC)·공유 불가면 a[download] 내려받기 — 앱 안이면 uncertain.
 * 부르는 쪽은 '저장 완료'라고 말하지 않는다.
 */
export async function saveFile(bytes: Uint8Array, fileName: string, mime = XLSX_MIME, shell: AppShell = appShell()): Promise<SaveOutcome> {
  const blob = new Blob([bytes as BlobPart], { type: mime })
  const coarse = typeof window !== 'undefined' && typeof window.matchMedia === 'function' && window.matchMedia('(pointer: coarse)').matches
  if (coarse) {
    try {
      const file = new File([blob], fileName, { type: mime })
      if (typeof navigator !== 'undefined' && navigator.canShare && navigator.canShare({ files: [file] })) {
        await navigator.share({ files: [file], title: fileName })
        return 'shared'
      }
    } catch (e) {
      if ((e as Error)?.name === 'AbortError') return 'cancelled'
      // 공유가 막히면 내려받기로 넘어간다
    }
  }
  try {
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = fileName
    a.rel = 'noopener'
    document.body.appendChild(a)
    a.click()
    a.remove()
    setTimeout(() => URL.revokeObjectURL(url), 30_000)
    return shell === 'browser' ? 'downloaded' : 'uncertain'
  } catch {
    return 'failed'
  }
}

/** 클립보드 — navigator.clipboard 가 없거나 막힌 WebView 는 textarea + execCommand 로 */
export async function copyText(text: string): Promise<boolean> {
  try {
    if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text)
      return true
    }
  } catch { /* 아래로 */ }
  try {
    const ta = document.createElement('textarea')
    ta.value = text
    ta.setAttribute('readonly', '')
    ta.style.position = 'fixed'
    ta.style.top = '-1000px'
    ta.style.opacity = '0'
    document.body.appendChild(ta)
    ta.select()
    ta.setSelectionRange(0, text.length)
    const ok = document.execCommand('copy')
    ta.remove()
    return ok
  } catch {
    return false
  }
}
