/**
 * 채팅 정리 판(BoardPanel) 위 탭 줄 — 순수 함수(시험 = board-tabs.test.ts).
 * 칸 = 계정정보공유 · AI 이슈 · 파일 + 나머지 카테고리(건수). 웹 줄(.k-gtab)과 앱 유리 탭 줄(GlassTabs, 계약 = native-glass/contract.ts)이 같은 칸을 쓴다.
 * 앱 칸 id = 'board.tab.<key>' — 누르면 tap{id} 로 돌아와 boardTabFromId 로 되읽는다.
 */
import { GLASS_TAB_DEFAULT_TINT, type GlassTabs } from '../native-glass/contract'
import { normalizeGlassTabs } from '../native-glass/tabs'
import { OFFICE_CATEGORIES, OFFICE_CATEGORY_LABEL, type OfficeBoard, type OfficeCategory } from './contract'

export type BoardTab = OfficeCategory | 'issues' | 'files'

export const BOARD_TAB_PREFIX = 'board.tab.'

export interface BoardChip {
  key: BoardTab
  label: string
  n: number
  /** 점 색을 칠할 카테고리(AI 이슈·파일은 없음) */
  cat?: OfficeCategory
}

/**
 * 카테고리 점 색 — officeKit OFFICE_CSS 의 --oc-cat-*-dot 과 같은 값(앱은 CSS 변수를 못 읽어 #hex 로 보낸다).
 * 값이 어긋나면 board-tabs.test.ts 가 잡는다.
 */
export const CAT_DOT_HEX: Record<'light' | 'night', Record<OfficeCategory, string>> = {
  light: { bug: '#F04452', feature: '#3182F6', notice: '#FFA00A', free: '#8B95A1', meeting: '#03B26C', account: '#7C5CFF' },
  night: { bug: '#FF6E78', feature: '#5B9BF8', notice: '#FFC24D', free: '#959DAB', meeting: '#2FCB86', account: '#A58BFF' },
}

export const catDotHex = (c: OfficeCategory, dark: boolean): string => CAT_DOT_HEX[dark ? 'night' : 'light'][c]

const BOARD_TABS: readonly BoardTab[] = ['issues', 'files', ...OFFICE_CATEGORIES]

export const boardTabId = (key: BoardTab): string => BOARD_TAB_PREFIX + key

/** 앱 탭 누름 id → 탭(모르는 id 면 null) */
export function boardTabFromId(id: string): BoardTab | null {
  if (!id.startsWith(BOARD_TAB_PREFIX)) return null
  const key = id.slice(BOARD_TAB_PREFIX.length)
  return (BOARD_TABS as readonly string[]).includes(key) ? (key as BoardTab) : null
}

/** 탭 칸(순서 = 계정정보공유 · AI 이슈 · 파일 · 나머지 카테고리). board 를 아직 못 받았으면 건수 0 */
export function boardChips(board: Pick<OfficeBoard, 'counts' | 'folders' | 'files'> | null, openIssues: number): BoardChip[] {
  return [
    { key: 'account', label: OFFICE_CATEGORY_LABEL.account, n: board?.folders.reduce((a, f) => a + f.items.length, 0) ?? 0, cat: 'account' },
    { key: 'issues', label: '푸리링 이슈', n: openIssues },
    { key: 'files', label: '파일', n: board?.files.length ?? 0 },
    ...OFFICE_CATEGORIES.filter((c) => c !== 'account').map((c): BoardChip => ({ key: c, label: OFFICE_CATEGORY_LABEL[c], n: board?.counts[c] ?? 0, cat: c })),
  ]
}

/** 앱에 보낼 유리 탭 줄 — id 'board.tab.<key>' · count = 건수 글자 · dot = 테마 점 색(#hex) · selected = 지금 탭 · tint = 파랑 */
export function boardGlassTabs(chips: BoardChip[], selected: BoardTab, dark: boolean): GlassTabs | null {
  return normalizeGlassTabs({
    items: chips.map((c) => ({ id: boardTabId(c.key), text: c.label, count: String(c.n), ...(c.cat ? { dot: catDotHex(c.cat, dark) } : {}) })),
    selected: boardTabId(selected),
    tint: GLASS_TAB_DEFAULT_TINT,
  })
}
