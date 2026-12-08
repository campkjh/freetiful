/**
 * 사내 채팅 파일 미리보기 — 종류 판정·표지·문구·새 창 주소(가벼운 순수 TS). 말풍선·목록이 이것만 불러 쓰고, 무거운 해석기(file-preview · fflate)는 미리보기를 열 때만.
 */

// ── 종류 ────────────────────────────────────────────────────────────────────

export type PreviewKind = 'image' | 'video' | 'audio' | 'text' | 'csv' | 'pdf' | 'xlsx' | 'pptx' | 'docx' | 'hwpx' | 'card'

export const PREVIEW_MAX_BYTES = 30 * 1024 * 1024
export const TEXT_MAX_BYTES = 1024 * 1024
export const SHEET_MAX_ROWS = 1000
export const SHEET_MAX_COLS = 60
export const SHEET_MAX_SHEETS = 40
export const PDF_MAX_PAGES = 50
export const SLIDE_MAX = 200
export const DOC_MAX_BLOCKS = 3000
export const IMAGE_MAX_COUNT = 80
export const IMAGE_MAX_BYTES = 12 * 1024 * 1024

export function extOf(name: string): string {
  const m = /\.([A-Za-z0-9]{1,8})$/.exec(String(name ?? '').trim())
  return m ? m[1].toLowerCase() : ''
}

/** 사진 꼴(래스터만) — svg 는 넣지 않는다: 그림 안 스크립트가 도는 꼴이라 미리보기를 하지 않는다(리뷰: blob 주소 XSS) */
const IMG_EXT = new Set(['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'heif', 'bmp', 'avif', 'ico'])
const VIDEO_EXT = new Set(['mp4', 'mov', 'm4v', 'webm'])
const AUDIO_EXT = new Set(['m4a', 'mp3', 'wav', 'aac', 'ogg', 'oga', 'opus', 'flac', 'caf'])
const TEXT_EXT = new Set(['txt', 'json', 'md', 'markdown', 'log', 'xml', 'yml', 'yaml', 'ini', 'conf', 'cfg', 'sql', 'js', 'mjs', 'ts', 'tsx', 'jsx', 'css',
  'html', 'htm', 'py', 'java', 'kt', 'swift', 'sh', 'srt', 'vtt', 'env', 'toml', 'rtf', 'svgz'])
/** 화면에 그대로 띄우면(새 창) 스크립트가 도는 꼴 — 새 창 열기는 받기 주소(attachment)로 */
const ACTIVE_EXT = new Set(['html', 'htm', 'svg', 'svgz', 'xml', 'xhtml', 'js', 'mjs'])
/** 같은 뜻의 mime(이름은 .pdf 인데 종류가 text/html 처럼 적힌 첨부) — 첨부 이름·종류는 보낸 사람이 마음대로 적는다 */
const ACTIVE_MIME = /^(text\/html|application\/xhtml\+xml|image\/svg\+xml|text\/xml|application\/xml|[a-z]+\/[\w.+-]*\+xml|text\/javascript|application\/(x-)?javascript|application\/ecmascript|text\/ecmascript|multipart\/)/

export function previewKindOf(name: string, mime = ''): PreviewKind {
  const e = extOf(name)
  const m = String(mime ?? '').toLowerCase()
  if (e === 'pdf' || m === 'application/pdf') return 'pdf'
  if (['xlsx', 'xlsm', 'xltx', 'xltm'].includes(e)) return 'xlsx'
  if (['pptx', 'pptm', 'ppsx', 'ppsm', 'potx'].includes(e)) return 'pptx'
  if (['docx', 'docm', 'dotx'].includes(e)) return 'docx'
  if (e === 'hwpx') return 'hwpx'
  if (e === 'csv' || e === 'tsv' || m === 'text/csv') return 'csv'
  if (IMG_EXT.has(e) || (!e && m.startsWith('image/'))) return 'image'
  if (VIDEO_EXT.has(e) || (!e && m.startsWith('video/'))) return 'video'
  if (AUDIO_EXT.has(e) || (!e && m.startsWith('audio/'))) return 'audio'
  if (TEXT_EXT.has(e) || (!e && (m.startsWith('text/') || m === 'application/json'))) return 'text'
  return 'card'
}

/** 미리보기를 못 하는 까닭(카드 아래 한 줄) — 옛 형식은 따로 알려 준다 */
export function unsupportedReason(name: string): string {
  const e = extOf(name)
  if (e === 'xls') return '옛 엑셀 형식(.xls)은 미리보기를 지원하지 않아요'
  if (e === 'ppt' || e === 'pps') return '옛 파워포인트 형식(.ppt)은 미리보기를 지원하지 않아요'
  if (e === 'doc') return '옛 워드 형식(.doc)은 미리보기를 지원하지 않아요'
  if (e === 'hwp') return '한글(.hwp) 파일은 미리보기를 지원하지 않아요'
  if (e === 'svg' || e === 'svgz') return '그림(SVG) 파일은 미리보기를 지원하지 않아요'
  if (['zip', '7z', 'rar', 'tar', 'gz', 'alz', 'egg'].includes(e)) return '압축 파일은 미리보기를 지원하지 않아요'
  return '이 형식은 미리보기를 지원하지 않아요'
}

export type FileBadge = { text: string; color: string }

/** 카톡식 파일 표지(색 + 짧은 글자) */
export function fileBadgeOf(name: string, mime = ''): FileBadge {
  const e = extOf(name)
  const k = previewKindOf(name, mime)
  if (k === 'pdf') return { text: 'PDF', color: '#F04452' }
  if (k === 'xlsx' || e === 'xls' || e === 'csv' || e === 'tsv' || e === 'numbers') return { text: e === 'csv' || e === 'tsv' ? e.toUpperCase() : 'XLS', color: '#1F9D55' }
  if (k === 'pptx' || e === 'ppt' || e === 'pps' || e === 'key') return { text: e === 'key' ? 'KEY' : 'PPT', color: '#F06A2B' }
  if (k === 'docx' || e === 'doc' || e === 'pages' || e === 'rtf') return { text: 'DOC', color: '#2F6FE4' }
  if (k === 'hwpx' || e === 'hwp') return { text: 'HWP', color: '#1E9BD7' }
  if (['zip', '7z', 'rar', 'tar', 'gz', 'alz', 'egg'].includes(e)) return { text: 'ZIP', color: '#9A7B4F' }
  if (k === 'video') return { text: 'MOV', color: '#7C5CFF' }
  if (k === 'audio') return { text: 'AUD', color: '#E64980' }
  if (k === 'image') return { text: 'IMG', color: '#14B87A' }
  if (k === 'text') return { text: e && e.length <= 4 ? e.toUpperCase() : 'TXT', color: '#6B7684' }
  return { text: e && e.length <= 4 ? e.toUpperCase() : 'FILE', color: '#8B95A1' }
}

export function fileTypeLabel(name: string, mime = ''): string {
  const e = extOf(name)
  switch (previewKindOf(name, mime)) {
    case 'pdf': return 'PDF 문서'
    case 'xlsx': return 'Excel 통합 문서'
    case 'pptx': return 'PowerPoint 프레젠테이션'
    case 'docx': return 'Word 문서'
    case 'hwpx': return '한글 문서'
    case 'csv': return e === 'tsv' ? 'TSV 표' : 'CSV 표'
    case 'image': return '이미지'
    case 'video': return '동영상'
    case 'audio': return '음성 파일'
    case 'text': return '텍스트'
    default:
      if (e === 'xls') return 'Excel 97-2003 통합 문서'
      if (e === 'ppt') return 'PowerPoint 97-2003 프레젠테이션'
      if (e === 'doc') return 'Word 97-2003 문서'
      if (e === 'hwp') return '한글 문서'
      if (['zip', '7z', 'rar', 'tar', 'gz', 'alz', 'egg'].includes(e)) return '압축 파일'
      return e ? `${e.toUpperCase()} 파일` : '파일'
  }
}

/** 이 종류는 미리보기를 그리려면 파일 바이트가 필요한가(동영상·음성은 주소로 바로 튼다) */
export function needsBytes(kind: PreviewKind): boolean {
  return kind !== 'video' && kind !== 'audio' && kind !== 'card'
}

export type AppShell = 'ios-app' | 'android-app' | 'browser'

/** 'text/plain; charset=utf-8' → 'text/plain' */
export function baseMime(mime: string | null | undefined): string {
  return String(mime ?? '').split(';')[0].trim().toLowerCase()
}

/**
 * 파일 바이트 앞머리로 래스터 그림 종류를 알아낸다(PNG·JPEG·GIF·WebP·BMP·ICO·HEIC·AVIF) — 아니면 null.
 * 그림 blob 의 종류는 **이것만** 쓴다: 첨부에 적힌 mime(보낸 사람이 마음대로)이나 문서 안 확장자를 쓰면
 * text/html · image/svg+xml blob 이 우리 앱 주소(blob:https://앱)에서 '새 탭에서 이미지 열기'로 스크립트가 돈다(리뷰 고침).
 */
export function sniffImageMime(b: Uint8Array | null | undefined): string | null {
  if (!b || b.length < 4) return null
  const at = (i: number, sig: number[]) => sig.every((v, k) => b[i + k] === v)
  if (b.length >= 8 && at(0, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return 'image/png'
  if (at(0, [0xff, 0xd8, 0xff])) return 'image/jpeg'
  if (b.length >= 6 && (at(0, [0x47, 0x49, 0x46, 0x38, 0x37, 0x61]) || at(0, [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]))) return 'image/gif'
  if (b.length >= 12 && at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50])) return 'image/webp'
  if (b.length >= 14 && at(0, [0x42, 0x4d])) return 'image/bmp'
  if (b.length >= 6 && at(0, [0x00, 0x00, 0x01, 0x00]) && b[4] + b[5] > 0) return 'image/x-icon'
  // ISO-BMFF(HEIC·AVIF) — 4..8 = 'ftyp', 8..12 = 대표 브랜드
  if (b.length >= 12 && at(4, [0x66, 0x74, 0x79, 0x70])) {
    const brand = String.fromCharCode(b[8], b[9], b[10], b[11]).toLowerCase()
    if (brand === 'avif' || brand === 'avis') return 'image/avif'
    if (['heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'hevm', 'hevs', 'mif1', 'msf1'].includes(brand)) return 'image/heic'
  }
  return null
}

/**
 * 저장소 '바로 보기' 주소를 화면(새 창·사파리)에 그대로 띄워도 되는 종류인가 — 저장소에 적힌 Content-Type 기준(서버 file_url 이 판정, 리뷰 고침).
 * 스크립트가 돌 수 있는 꼴(html·svg·xml·js)은 빠진다. 모르면 false.
 */
export function inlineSafeMime(mime: string | null | undefined): boolean {
  const m = baseMime(mime)
  if (!m || ACTIVE_MIME.test(m)) return false
  return /^(application\/pdf|image\/(png|jpeg|pjpeg|gif|webp|heic|heif|bmp|x-ms-bmp|avif|x-icon|vnd\.microsoft\.icon)|video\/(mp4|quicktime|webm|x-m4v|3gpp)|audio\/(mpeg|mp3|mp4|x-m4a|m4a|aac|x-aac|wav|x-wav|wave|ogg|opus|flac|x-flac|webm|x-caf)|text\/(plain|csv|tab-separated-values)|application\/(octet-stream|zip|x-zip-compressed|json|msword|vnd\.ms-excel|vnd\.ms-powerpoint|x-hwp|haansofthwp|vnd\.hancom\.hwp|vnd\.hancom\.hwpx|hwp\+zip|x-hwpx|vnd\.openxmlformats-officedocument\.[a-z.]+|vnd\.ms-[a-z]+\.[a-z.]*macroenabled\.12|vnd\.apple\.(keynote|numbers|pages)))$/.test(m)
}

/**
 * 받은 파일 바이트로 만드는 Blob·File 의 종류 — 래스터 그림이면 앞머리로 알아낸 종류, 그 밖엔 안전한 종류일 때만 적힌 mime, 아니면 octet-stream.
 * (blob: 주소는 우리 앱 출처다 — 적힌 mime 이 text/html 이면 그 blob 을 새 탭으로 열 때 앱 출처에서 스크립트가 돈다)
 */
export function safeBlobType(mime: string | null | undefined, head: Uint8Array | null | undefined): string {
  const img = sniffImageMime(head)
  if (img) return img
  const m = baseMime(mime)
  if (m.startsWith('image/')) return 'application/octet-stream'
  return inlineSafeMime(m) ? m : 'application/octet-stream'
}

/** 안드 앱(WebView — window.open·공유가 없다) → 기본 브라우저로 여는 intent:// 주소. 앱 shouldOverrideUrlLoading 이 ACTION_VIEW+BROWSABLE 로 넘긴다(https 만) */
export function androidIntentUrl(url: string): string | null {
  try {
    const u = new URL(url)
    if (u.protocol !== 'https:' || !u.host) return null
    return `intent://${u.host}${u.pathname}${u.search}#Intent;scheme=https;action=android.intent.action.VIEW;category=android.intent.category.BROWSABLE;end`
  } catch {
    return null
  }
}

/**
 * '사파리에서 크게 보기'·'새 창에서 열기'에 쓸 주소 — inline(바로 보기) 또는 download(받기, attachment).
 *  · 스크립트가 도는 꼴(이름 html·svg·xml·js 또는 적힌 mime 이 그런 꼴)은 늘 받기 — 저장소 도메인에서라도 문서를 실행하지 않는다
 *  · inline 은 서버가 저장소에 적힌 종류를 보고 '띄워도 됨'(inlineOpen)이라 한 때만 — 이름·첨부 mime 은 보낸 사람이 마음대로 적는다(리뷰 고침)
 *  · iOS 앱(사파리) = 사파리가 바로 보여 주는 것(PDF·사진·동영상·음성·오피스 문서·글)은 inline, 나머지(hwp·zip …)는 받기(사파리 내려받기 창)
 *  · 브라우저·안드 앱 = 브라우저가 그리는 것(PDF·사진·동영상·음성·글)만 inline, 오피스·그 밖은 받기(한글 이름 그대로 받아짐)
 *  · 받기 주소가 없으면(오래돼 버림 등) 띄워도 되는 inline 으로 · 둘 다 없으면 null
 */
export function externalUrlFor(name: string, mime: string, shell: AppShell, links: { inline: string | null; download: string | null; inlineOpen?: boolean }): string | null {
  const e = extOf(name)
  const kind = previewKindOf(name, mime)
  if (ACTIVE_EXT.has(e) || ACTIVE_MIME.test(baseMime(mime))) return links.download ?? null
  const canInline = !!links.inline && links.inlineOpen === true
  const browserRenders = kind === 'pdf' || kind === 'image' || kind === 'video' || kind === 'audio' || kind === 'text'
  const safariRenders = browserRenders || kind === 'xlsx' || kind === 'pptx' || kind === 'docx' || kind === 'csv' || e === 'xls' || e === 'ppt' || e === 'doc' || e === 'key' || e === 'numbers' || e === 'pages'
  const preferInline = shell === 'ios-app' ? safariRenders : browserRenders
  if (preferInline && canInline) return links.inline
  if (links.download) return links.download
  return canInline ? links.inline : null
}
