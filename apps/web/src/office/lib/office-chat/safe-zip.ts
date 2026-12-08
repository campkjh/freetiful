/**
 * 사내 채팅 파일 미리보기 — 올린 문서(xlsx·pptx·docx = zip)를 **믿지 않고** 여는 작은 zip 읽개(브라우저·노드 공용, 순수 TS).
 *
 * zip 폭탄 막기:
 *  1) 끝의 디렉터리(central directory)만 먼저 읽는다 — 항목 수 상한 · 암호 걸린 항목 · 모르는 압축 방식 · zip64 는 거절.
 *  2) 풀기 전에 디렉터리에 적힌 '풀린 크기'를 본다 — 항목 하나 상한(maxEntry) · 지금까지 푼 양 + 이번 것 ≤ 전체 상한(maxTotal) ·
 *     압축률이 deflate 가 낼 수 없는 값(1:1100 넘음)이면 거절.
 *  3) 풀 때도 적힌 크기를 믿지 않는다 — 16KB 씩 밀어 넣으며(fflate Inflate 스트림) 나온 양을 세다가 적힌 크기를 넘으면 그 자리에서 멈춘다.
 * 필요한 항목만 푼다(엑셀 = 통합문서·공유 문자열·시트, 파워포인트 = 슬라이드·그림 …).
 */
import { Inflate } from 'fflate'

export class ZipError extends Error {
  /** limit = 상한 넘음(폭탄 의심 포함) · format = zip 이 아니거나 깨짐 · unsupported = 암호·zip64·모르는 압축 */
  constructor(readonly code: 'limit' | 'format' | 'unsupported', message: string) {
    super(message)
    this.name = 'ZipError'
  }
}

export type ZipLimits = { maxEntries: number; maxEntry: number; maxTotal: number }

/** 기본 상한 — 항목 4000개 · 한 항목 40MB · 한 파일에서 푸는 양 합 60MB */
export const ZIP_LIMITS: ZipLimits = { maxEntries: 4000, maxEntry: 40 * 1024 * 1024, maxTotal: 60 * 1024 * 1024 }

/** deflate 가 낼 수 있는 최대 압축률은 약 1032:1 — 그보다 크게 적혀 있으면 거짓 크기다 */
const MAX_RATIO = 1100
const CHUNK = 16 * 1024

type Entry = { name: string; method: number; flags: number; csize: number; usize: number; offset: number }

const u16 = (b: Uint8Array, o: number) => b[o] | (b[o + 1] << 8)
const u32 = (b: Uint8Array, o: number) => (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0

const utf8 = new TextDecoder('utf-8')
const latin1 = new TextDecoder('latin1')

export type SafeZip = {
  /** 항목 이름(디렉터리 빼고) */
  names(): string[]
  has(name: string): boolean
  /** 디렉터리에 적힌 풀린 크기(없으면 -1) */
  sizeOf(name: string): number
  /** 풀어서 바이트 — 없으면 null · 상한 넘으면 ZipError('limit') */
  read(name: string): Uint8Array | null
  /** UTF-8 글(BOM 뗌) — 없으면 null */
  text(name: string): string | null
  /** 지금까지 푼 양 */
  inflated(): number
}

/** OLE 복합 문서(옛 xls·ppt·doc · 암호 걸린 새 오피스 문서)인가 — D0 CF 11 E0 A1 B1 1A E1 */
export function isOleCompound(b: Uint8Array): boolean {
  return b.length >= 8 && b[0] === 0xd0 && b[1] === 0xcf && b[2] === 0x11 && b[3] === 0xe0 && b[4] === 0xa1 && b[5] === 0xb1 && b[6] === 0x1a && b[7] === 0xe1
}

export function openZip(bytes: Uint8Array, limits: ZipLimits = ZIP_LIMITS): SafeZip {
  const n = bytes.length
  if (n < 22) throw new ZipError('format', 'zip 이 아니에요')
  // 끝 표지(EOCD) — 주석(최대 65535)까지 거슬러 찾는다
  let eocd = -1
  for (let i = n - 22; i >= Math.max(0, n - 22 - 65535); i--) {
    if (bytes[i] === 0x50 && bytes[i + 1] === 0x4b && bytes[i + 2] === 0x05 && bytes[i + 3] === 0x06) { eocd = i; break }
  }
  if (eocd < 0) throw new ZipError('format', 'zip 이 아니에요')
  const count = u16(bytes, eocd + 10)
  const cdSize = u32(bytes, eocd + 12)
  const cdOff = u32(bytes, eocd + 16)
  if (count === 0xffff || cdSize === 0xffffffff || cdOff === 0xffffffff) throw new ZipError('unsupported', 'zip64 는 지원하지 않아요')
  if (count > limits.maxEntries) throw new ZipError('limit', '항목이 너무 많아요')
  if (cdOff + cdSize > n) throw new ZipError('format', 'zip 이 깨졌어요')

  const map = new Map<string, Entry>()
  const lower = new Map<string, Entry>()
  let p = cdOff
  for (let k = 0; k < count; k++) {
    if (p + 46 > n || u32(bytes, p) !== 0x02014b50) throw new ZipError('format', 'zip 디렉터리가 깨졌어요')
    const flags = u16(bytes, p + 8)
    const method = u16(bytes, p + 10)
    const csize = u32(bytes, p + 20)
    const usize = u32(bytes, p + 24)
    const nl = u16(bytes, p + 28)
    const xl = u16(bytes, p + 30)
    const cl = u16(bytes, p + 32)
    const offset = u32(bytes, p + 42)
    if (p + 46 + nl > n) throw new ZipError('format', 'zip 디렉터리가 깨졌어요')
    const raw = bytes.subarray(p + 46, p + 46 + nl)
    const name = (flags & 0x800 ? utf8 : isAscii(raw) ? utf8 : latin1).decode(raw).replace(/\\/g, '/').replace(/^\/+/, '')
    p += 46 + nl + xl + cl
    if (!name || name.endsWith('/')) continue
    if (csize === 0xffffffff || usize === 0xffffffff || offset === 0xffffffff) throw new ZipError('unsupported', 'zip64 는 지원하지 않아요')
    const e: Entry = { name, method, flags, csize, usize, offset }
    if (!map.has(name)) map.set(name, e)
    const lk = name.toLowerCase()
    if (!lower.has(lk)) lower.set(lk, e)
  }

  let used = 0
  const find = (name: string) => map.get(name.replace(/^\/+/, '')) ?? lower.get(name.replace(/^\/+/, '').toLowerCase()) ?? null

  const read = (name: string): Uint8Array | null => {
    const e = find(name)
    if (!e) return null
    if (e.flags & 0x1) throw new ZipError('unsupported', '암호가 걸린 항목이에요')
    if (e.method !== 0 && e.method !== 8) throw new ZipError('unsupported', '모르는 압축 방식이에요')
    // 풀기 전에 — 적힌 크기로 상한 검사
    if (e.usize > limits.maxEntry) throw new ZipError('limit', '항목이 너무 커요')
    if (used + e.usize > limits.maxTotal) throw new ZipError('limit', '풀어야 할 양이 너무 많아요')
    if (e.method === 8 && e.csize > 0 && e.usize / e.csize > MAX_RATIO) throw new ZipError('limit', '압축률이 비정상이에요')
    if (e.offset + 30 > n || u32(bytes, e.offset) !== 0x04034b50) throw new ZipError('format', 'zip 항목이 깨졌어요')
    const start = e.offset + 30 + u16(bytes, e.offset + 26) + u16(bytes, e.offset + 28)
    if (start + e.csize > n) throw new ZipError('format', 'zip 항목이 잘렸어요')
    const data = bytes.subarray(start, start + e.csize)
    let out: Uint8Array
    if (e.method === 0) {
      if (e.csize !== e.usize) throw new ZipError('format', 'zip 항목 크기가 이상해요')
      out = data.slice()
    } else {
      out = inflateBounded(data, e.usize)
    }
    used += out.length
    return out
  }

  return {
    names: () => [...map.keys()],
    has: (name) => !!find(name),
    sizeOf: (name) => find(name)?.usize ?? -1,
    read,
    text: (name) => {
      const b = read(name)
      if (!b) return null
      const t = utf8.decode(b)
      return t.charCodeAt(0) === 0xfeff ? t.slice(1) : t
    },
    inflated: () => used,
  }
}

/** 적힌 크기(limit)를 넘는 순간 멈추는 풀기 — 거짓 크기를 적은 폭탄도 limit 바이트 + 한 조각까지만 만든다 */
export function inflateBounded(data: Uint8Array, limit: number): Uint8Array {
  const parts: Uint8Array[] = []
  let total = 0
  let over = false
  const inf = new Inflate((chunk) => {
    if (over) return
    total += chunk.length
    if (total > limit) { over = true; return }
    parts.push(chunk)
  })
  try {
    for (let i = 0; i < data.length; i += CHUNK) {
      const last = i + CHUNK >= data.length
      inf.push(data.subarray(i, Math.min(data.length, i + CHUNK)), last)
      if (over) break
    }
    if (data.length === 0) inf.push(new Uint8Array(0), true)
  } catch {
    throw new ZipError('format', '압축을 풀 수 없어요')
  }
  if (over) throw new ZipError('limit', '적힌 크기보다 크게 풀려요')
  const out = new Uint8Array(total)
  let o = 0
  for (const c of parts) { out.set(c, o); o += c.length }
  return out
}

function isAscii(b: Uint8Array): boolean {
  for (let i = 0; i < b.length; i++) if (b[i] > 0x7f) return false
  return true
}

/** 'xl/worksheets/sheet1.xml' 기준 상대 경로('../media/a.png' · '/xl/x.xml')를 zip 안 경로로 */
export function resolvePart(fromPart: string, target: string): string {
  const t = target.replace(/\\/g, '/')
  const base = t.startsWith('/') ? [] : fromPart.split('/').slice(0, -1)
  for (const seg of t.split('/')) {
    if (!seg || seg === '.') continue
    if (seg === '..') base.pop()
    else base.push(seg)
  }
  return base.join('/')
}
