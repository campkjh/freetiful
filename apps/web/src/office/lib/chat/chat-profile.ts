/**
 * 채팅 내 프로필(00419 chat_profiles · 261204 사장 카톡 '내 프로필 → 프로필 편집' 화면녹화 "완전 UI 100% 동일하게").
 * 서버·화면이 같이 쓰는 모양·검사·상수. 서버는 저장 전에 늘 sanitizeChatProfile 을 거친다(화면이 보낸 값을 믿지 않는다).
 *
 *  · name   = 프로필 화면에만 보이는 이름(빈 값 = 직원 예명). 예명(employees.nickname)은 안 바꾼다 — 명령 파서·투입 이름 맞춤이 예명을 읽는다
 *  · status = 상태메시지(60자) · photo = 프로필 사진(우리 버킷 · 본인 폴더 주소만)
 *  · bg     = 배경 — 기본 · 색상 25가지 · 일러스트 20장(우리가 그린 것) · 앨범 사진
 *  · effect = 배경효과(반짝반짝·눈·하트·비눗방울·없음)
 *  · deco   = 꾸미기 — 스티커(이모지) · 글 · 디데이. 자리는 화면 비율(0~1)이라 폰 크기가 달라도 같은 자리
 * 카톡 고유 그림(프렌즈 캐릭터 스티커·일러스트)·카카오 글꼴·음악·이모티콘·AI·커스텀 프로필·게시물은 쓰지 않는다(남의 저작물·우리에게 없는 기능).
 */

export const PROFILE_NAME_MAX = 20
export const PROFILE_STATUS_MAX = 60
export const DECO_TEXT_MAX = 60
export const DECO_MAX = 40

/** 배경 색상(영상 '색상' 탭 25칸 · 화면에서 뽑은 값) */
export const BG_COLORS = [
  '#ECA252', '#E8AEC1', '#E1898D', '#E36B6F', '#AF9DE8', '#CBBFA2',
  '#ACACAC', '#B8A4A9', '#C5A1A2', '#B8A393', '#9CA698', '#58AAC2',
  '#7DA1D0', '#48A881', '#9FA386', '#8F84B2', '#457AD6', '#788293',
  '#7C7D7C', '#4F4F4F', '#444F6E', '#333059', '#3F322E', '#2C2C2C',
  '#272C3B',
] as const

/** 글 꾸미기 색(영상 글 편집 팔레트 · 6칸 줄) */
export const TEXT_COLORS = [
  '#FFFFFF', '#8E8E8E', '#5B5E5F', '#000000', '#E43637', '#11ACC5',
  '#22A4FE', '#4A3DFC', '#5E00ED', '#106FF4', '#26B74F', '#E76628',
  '#DD37AD', '#8D1EE5', '#62BEC8', '#8DADF0', '#DE928B', '#D59ED1',
  '#8379EA', '#73C582', '#78BCE3', '#EAAA6E', '#E991A7', '#AD78C4',
  '#DEF2FA', '#EBFFE2', '#FCF6E4', '#FDEAEB', '#F3E9F9',
] as const

/** 일러스트 배경(우리가 그린 SVG — 그림은 화면 profileArt.tsx) */
export const ILLUST_IDS = [
  'plane', 'moon', 'cloud', 'aurora', 'sea',
  'mint', 'lagoon', 'snowfield', 'grass', 'leaf',
  'blossom', 'pinkhill', 'yellowflower', 'flowers', 'sunset',
  'night', 'peach', 'lavender', 'forest', 'rain',
] as const
export type IllustId = typeof ILLUST_IDS[number]

export const EFFECTS = ['sparkle', 'snow', 'heart', 'bubble', 'none'] as const
export type ProfileEffect = typeof EFFECTS[number]
export const EFFECT_LABEL: Record<ProfileEffect, string> = { sparkle: '반짝반짝', snow: '눈', heart: '하트', bubble: '비눗방울', none: '없음' }

/** 스티커 = 이모지(카톡 프렌즈 그림 대신 — 기기 글꼴로 그린다). 탭 이름은 영상 순서, '프렌즈' 자리는 '표정' */
export const STICKER_TABS: ReadonlyArray<{ key: string; label: string; items: readonly string[] }> = [
  { key: 'season', label: '시즈널', items: ['🍢', '🍠', '🍡', '🍙', '☕', '🍊', '☃️', '⛄', '❄️', '🌨️', '🎄', '🎅', '🦌', '🧣', '🧤', '🎁', '🔥', '🏂', '⛷️', '🍲'] },
  { key: 'face', label: '표정', items: ['😀', '😂', '🥹', '😍', '🥰', '😎', '🤔', '😴', '🤗', '😭', '😡', '🥳', '🤩', '😇', '🙃', '😋', '🫠', '🤭', '😮‍💨', '🫡'] },
  { key: 'love', label: '사랑', items: ['❤️', '🧡', '💛', '💚', '💙', '💜', '🤍', '🖤', '💕', '💞', '💓', '💗', '💖', '💘', '💝', '💌', '💋', '😘', '🫶', '💐'] },
  { key: 'activity', label: '활동', items: ['✈️', '🚗', '🚴', '🏃', '🧘', '🏊', '⛺', '🎣', '🎨', '🎤', '🎧', '📚', '🎮', '🛍️', '🍽️', '🍺', '🍷', '📸', '🎬', '💼'] },
  { key: 'sports', label: '스포츠', items: ['⚽', '⚾', '🏀', '🏐', '🏈', '🎾', '🏸', '🏓', '⛳', '🥊', '🏋️', '🤸', '⛸️', '🎿', '🏆', '🥇', '🎳', '🏒', '🚵', '🤾'] },
  { key: 'animal', label: '동물', items: ['🐶', '🐱', '🐰', '🐻', '🐼', '🐨', '🐯', '🦁', '🐮', '🐷', '🐸', '🐵', '🐔', '🐧', '🐥', '🦊', '🐹', '🐳', '🦄', '🦋'] },
  { key: 'trend', label: '트렌드', items: ['✨', '🔥', '💯', '🎉', '🎊', '👑', '💎', '🌈', '⭐', '🌙', '☀️', '🍀', '🌸', '🌷', '🫧', '💫', '⚡', '🎀', '🧸', '🪩'] },
]
const STICKER_SET = new Set(STICKER_TABS.flatMap((t) => t.items))

/** 글 꾸미기 글꼴 — 카카오 글꼴 대신 앱 글꼴(Pretendard)의 굵기 · 명조 */
export const TEXT_FONTS = [
  { key: 'base', label: '기본 글씨체' },
  { key: 'thin', label: '얇은 글씨체' },
  { key: 'bold', label: '굵은 글씨체' },
  { key: 'serif', label: '명조체' },
] as const
export type TextFont = typeof TEXT_FONTS[number]['key']
export type TextAlign = 'center' | 'left' | 'right'
/** 0 = 글만 · 1 = 글 색 바탕에 흰/검 글 · 2 = 반투명 바탕 */
export type TextFill = 0 | 1 | 2

export const DDAY_STYLE_COUNT = 12

export type ProfileBg =
  | { kind: 'default' }
  | { kind: 'color'; color: string }
  | { kind: 'illust'; id: IllustId }
  | { kind: 'photo'; url: string }

type DecoBase = { id: string; x: number; y: number; s: number; r: number }
export type DecoSticker = DecoBase & { kind: 'sticker'; v: string }
export type DecoText = DecoBase & { kind: 'text'; text: string; color: string; fill: TextFill; align: TextAlign; font: TextFont }
export type DecoDday = DecoBase & { kind: 'dday'; style: number; date: string }
export type Deco = DecoSticker | DecoText | DecoDday

export type ChatProfile = {
  name: string | null
  status: string | null
  photo: string | null
  bg: ProfileBg
  effect: ProfileEffect
  deco: Deco[]
}

export const DEFAULT_PROFILE: ChatProfile = { name: null, status: null, photo: null, bg: { kind: 'default' }, effect: 'none', deco: [] }

const str = (v: unknown): string | null => (typeof v === 'string' ? v : null)
const num = (v: unknown, lo: number, hi: number, dflt: number): number => {
  const n = typeof v === 'number' && Number.isFinite(v) ? v : dflt
  return Math.min(hi, Math.max(lo, n))
}
/** 한 줄 글 — 줄바꿈·제어 문자 빼고 앞뒤 공백 걷고 글자 수(코드 포인트)로 자른다. 빈 값 = null */
export function cleanLine(v: unknown, max: number): string | null {
  const s = str(v)
  if (s === null) return null
  const t = s.replace(/[\u0000-\u001F\u007F]+/g, ' ').replace(/\s+/g, ' ').trim()
  if (!t) return null
  return [...t].slice(0, max).join('')
}
/** 여러 줄 글(꾸미기 글) — 줄바꿈은 3줄까지 */
function cleanText(v: unknown, max: number): string | null {
  const s = str(v)
  if (s === null) return null
  const lines = s.replace(/\r/g, '').replace(/[\u0000-\u0009\u000B-\u001F\u007F]+/g, ' ').split('\n').map((l) => l.replace(/\s+/g, ' ').trim())
  const t = lines.slice(0, 3).join('\n').trim()
  if (!t) return null
  return [...t].slice(0, max).join('')
}
const isDate = (v: unknown): v is string => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`))

/**
 * 저장 전 검사 — 모르는 값은 버리거나 기본값으로. photoOk = 이 사람 폴더의 우리 버킷 주소인가(서버가 정한다).
 * 화면에서도 같은 함수로 받아 온 값을 다듬는다(옛 줄·깨진 줄이 와도 그림이 안 깨지게).
 */
export function sanitizeChatProfile(raw: unknown, photoOk: (url: string) => boolean): ChatProfile {
  const o = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>
  const photo = str(o.photo)
  const bgRaw = (o.bg && typeof o.bg === 'object' ? o.bg : {}) as Record<string, unknown>
  let bg: ProfileBg = { kind: 'default' }
  if (bgRaw.kind === 'color' && typeof bgRaw.color === 'string' && (BG_COLORS as readonly string[]).includes(bgRaw.color)) bg = { kind: 'color', color: bgRaw.color }
  else if (bgRaw.kind === 'illust' && typeof bgRaw.id === 'string' && (ILLUST_IDS as readonly string[]).includes(bgRaw.id)) bg = { kind: 'illust', id: bgRaw.id as IllustId }
  else if (bgRaw.kind === 'photo' && typeof bgRaw.url === 'string' && photoOk(bgRaw.url)) bg = { kind: 'photo', url: bgRaw.url }
  const effect = (EFFECTS as readonly string[]).includes(String(o.effect)) ? (o.effect as ProfileEffect) : DEFAULT_PROFILE.effect
  const deco: Deco[] = []
  const seen = new Set<string>()
  for (const d of Array.isArray(o.deco) ? o.deco : []) {
    if (deco.length >= DECO_MAX) break
    if (!d || typeof d !== 'object') continue
    const r = d as Record<string, unknown>
    const id = typeof r.id === 'string' && /^[a-z0-9]{1,24}$/.test(r.id) && !seen.has(r.id) ? r.id : null
    if (!id) continue
    const base = { id, x: num(r.x, 0, 1, 0.5), y: num(r.y, 0, 1, 0.3), s: num(r.s, 0.3, 4, 1), r: num(r.r, -180, 180, 0) }
    if (r.kind === 'sticker' && typeof r.v === 'string' && STICKER_SET.has(r.v)) deco.push({ ...base, kind: 'sticker', v: r.v })
    else if (r.kind === 'text') {
      const text = cleanText(r.text, DECO_TEXT_MAX)
      if (!text) continue
      const color = typeof r.color === 'string' && (TEXT_COLORS as readonly string[]).includes(r.color) ? r.color : '#FFFFFF'
      const fill: TextFill = r.fill === 1 || r.fill === 2 ? r.fill : 0
      const align: TextAlign = r.align === 'left' || r.align === 'right' ? r.align : 'center'
      const font: TextFont = TEXT_FONTS.some((f) => f.key === r.font) ? (r.font as TextFont) : 'base'
      deco.push({ ...base, kind: 'text', text, color, fill, align, font })
    } else if (r.kind === 'dday' && isDate(r.date)) {
      const style = Number.isInteger(r.style) && (r.style as number) >= 0 && (r.style as number) < DDAY_STYLE_COUNT ? (r.style as number) : 0
      deco.push({ ...base, kind: 'dday', style, date: r.date })
    } else continue
    seen.add(id)
  }
  return {
    name: cleanLine(o.name, PROFILE_NAME_MAX),
    status: cleanLine(o.status, PROFILE_STATUS_MAX),
    photo: photo && photoOk(photo) ? photo : null,
    bg,
    effect,
    deco,
  }
}

/** 디데이 글 — 그날까지 남은 날 'D-12' · 당일 'D-DAY' · 지난 날 'D+3'(기기 날짜 기준) */
export function ddayLabel(date: string, today: Date = new Date()): string {
  const [y, m, d] = date.split('-').map(Number)
  const target = Date.UTC(y, m - 1, d)
  const now = Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())
  const diff = Math.round((target - now) / 86400000)
  if (diff === 0) return 'D-DAY'
  return diff > 0 ? `D-${diff}` : `D+${-diff}`
}

/** 'YYYY-MM-DD' → 'YYYY.MM.DD' */
export const dotDate = (date: string): string => date.replace(/-/g, '.')

/** 오늘 + n 일('YYYY-MM-DD', 기기 날짜) */
export function dayFromToday(n: number, today: Date = new Date()): string {
  const t = new Date(today.getFullYear(), today.getMonth(), today.getDate() + n)
  return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`
}

/** 꾸미기 id(짧은 무작위) */
export function decoId(): string {
  return Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4)
}

/** 같은 프로필인가(편집 취소 물을 때) */
export function sameProfile(a: ChatProfile, b: ChatProfile): boolean {
  return JSON.stringify(a) === JSON.stringify(b)
}
