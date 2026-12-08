/**
 * 직원 라운지 클라이언트 공용 — 타입 · 카테고리 · 서버 호출 · 시간 표기 · 사진 압축 (2026-10-20 유앤미 라운지 웨딩숲 이식).
 *
 * 라운지 규칙(메모 onelinesolution-lounge-global): 전 회사 공용 익명 피드 — 회사 격리 없음, 서버는 작성자 정보를
 * `mine` 불리언 외엔 절대 내리지 않는다(댓글은 '글쓴이'/'익명N' 라벨만). 이 모듈도 작성자를 다루지 않는다.
 *
 * 지금은 유앤미 라운지(ym/_components/YmLounge*)만 쓴다. 표준 직원앱 라운지(employee/lounge/page.tsx)와 일반바(BarLounge.tsx)는
 * 같은 함수를 아직 자기 파일 안에 한 벌씩 들고 있다 — 영업 중 다른 매장 화면을 건드리지 않으려고 이번엔 그대로 뒀다(값·동작이 같다).
 * 서버 = /api/employee-data 의 lounge_* 액션(무변경).
 */
import { employeeDataHeaders } from '@/office/lib/employee/employee-data-header'

export interface LoungePost {
  id: string
  content: string
  created_at: string
  /** 내 글인가 — 작성자 정보 대신 서버가 주는 유일한 값 */
  mine: boolean
  likes: number
  liked: boolean
  comments: number
  image_urls: string[]
  category?: string
}

export interface LoungeComment {
  id: string
  content: string
  created_at: string
  /** '글쓴이' 또는 '익명N'(글 안에서 처음 나온 순서) */
  label: string
  mine: boolean
}

/** 라운지 카테고리 — key 는 서버 허용 목록(route.ts loungeCategory)과 같아야 한다 */
export const LOUNGE_TABS = [
  { key: 'free', label: '자유', placeholder: '익명으로 자유롭게 이야기해보세요' },
  { key: 'brag', label: '자랑', placeholder: '오늘 자랑할 일 있으세요?' },
  { key: 'market', label: '중고장터', placeholder: '팔거나 구하는 물건을 올려보세요' },
  { key: 'legal', label: '법률자문', placeholder: '법률·노무 관련해 궁금한 걸 물어보세요' },
] as const
export type LoungeCategory = (typeof LOUNGE_TABS)[number]['key']

/** 서버 한도(route.ts lounge_post · lounge_comment · lounge_upload_image) */
export const LOUNGE_MAX_IMAGES = 10
export const LOUNGE_POST_MAX = 2000
export const LOUNGE_COMMENT_MAX = 1000

export function loungeCategoryLabel(key: string | undefined | null): string {
  return LOUNGE_TABS.find((t) => t.key === key)?.label ?? '자유'
}

/** 응답 본문 — 서버가 error 문자열을 주거나, 본문이 JSON 이 아니면(게이트웨이 오류 등) error 를 채워 돌려준다 */
export type LoungeResult = { error?: string } & Record<string, unknown>

export async function loungeApi(companyId: string, action: string, params: Record<string, unknown>): Promise<LoungeResult> {
  try {
    const res = await fetch('/api/employee-data', {
      method: 'POST',
      headers: employeeDataHeaders(),
      body: JSON.stringify({ company_id: companyId, action, params }),
    })
    const data = (await res.json().catch(() => null)) as LoungeResult | null
    if (data === null || typeof data !== 'object') return { error: '잠시 후 다시 시도해 주세요' }
    return data
  } catch {
    return { error: '네트워크 연결을 확인해 주세요' }
  }
}

/** 옛 라운지 시간 표기(방금 · N분 전 · N시간 전 · N일 전) — 표준 라운지와 같다 */
export function loungeTimeAgo(iso: string, now: number = Date.now()): string {
  const s = Math.floor((now - new Date(iso).getTime()) / 1000)
  if (s < 60) return '방금'
  if (s < 3600) return `${Math.floor(s / 60)}분 전`
  if (s < 86400) return `${Math.floor(s / 3600)}시간 전`
  return `${Math.floor(s / 86400)}일 전`
}

/** 업로드 전 캔버스 압축 — 최대 1600px JPEG 0.85 (Vercel 요청 바디 한도·피드 성능 대비). 실패(HEIC 미지원 등)면 원본 */
export async function compressLoungeImage(file: File): Promise<{ base64: string; name: string }> {
  const dataUrl: string = await new Promise((res, rej) => {
    const r = new FileReader()
    r.onload = () => res(r.result as string)
    r.onerror = rej
    r.readAsDataURL(file)
  })
  try {
    const img = document.createElement('img')
    await new Promise((res, rej) => { img.onload = res; img.onerror = rej; img.src = dataUrl })
    const MAX = 1600
    const scale = Math.min(1, MAX / Math.max(img.width, img.height))
    const canvas = document.createElement('canvas')
    canvas.width = Math.max(1, Math.round(img.width * scale))
    canvas.height = Math.max(1, Math.round(img.height * scale))
    const ctx = canvas.getContext('2d')
    if (!ctx) throw new Error('no-ctx')
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
    const out = canvas.toDataURL('image/jpeg', 0.85)
    return { base64: out.split(',')[1], name: file.name.replace(/\.[^.]+$/, '') + '.jpg' }
  } catch {
    return { base64: dataUrl.split(',')[1], name: file.name }
  }
}

/** 사진 한 장 올리기 → 공개 주소. 실패면 error */
export async function uploadLoungeImage(companyId: string, file: File): Promise<{ url: string } | { error: string }> {
  if (!file.type.startsWith('image/')) return { error: '사진 파일만 올릴 수 있어요' }
  const { base64, name } = await compressLoungeImage(file)
  const d = await loungeApi(companyId, 'lounge_upload_image', { image_base64: base64, file_name: name })
  const url = (d.data as { url?: unknown } | undefined)?.url
  if (typeof url === 'string' && url !== '') return { url }
  return { error: typeof d.error === 'string' && d.error !== '' ? d.error : '사진을 올리지 못했어요' }
}
