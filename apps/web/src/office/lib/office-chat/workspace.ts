/**
 * 사내 워크스페이스(261221 사장 — "업무용 구글 드라이브랑 사내채팅 연동 · 스케줄 옆에 워크스페이스 · 이사진별로 조작 가능한
 * 워크스페이스를 모바일로 · 서로 연동 · 간편한 UI · CTO 는 전부 다 볼 수 있게 · 캘린더에도 시트 내용이 알아서").
 *
 * 화면 ↔ 서버 약속(서버 = apps/api/src/office-chat/workspace-server.ts, 같은 /api/v1/office-chat 에 action 으로).
 *  · 구글 쪽 = 업무용 계정에 붙인 Apps Script 웹 앱('다리') — 그 계정 드라이브의 구글 시트를 읽고 고친다(서버만 부른다).
 *  · 이사 = office_members.exec_role(CEO·COO·CSO·CTO·CMO·CPO·CFO·본부장). 내 직함 워크스페이스만 보고 고친다.
 *    CEO · CTO · 사내 루트 = 전부(can_all) · 연결 설정(can_setup)은 CTO · 루트만.
 *  · '서로 연동' = 다른 이사 시트의 담당자 칸에 내 이름·직함이 있으면 내 워크스페이스 '나에게 온 업무'에 뜨고 그 줄은 나도 고칠 수 있다.
 *  · 캘린더 = 시트의 날짜 칸이 있는 줄은 사내 캘린더에 저절로(source 'sheet' · 그 시트를 볼 수 있는 사람에게만).
 *
 * 칸 번호(col)는 0부터 · 줄 번호(r)는 시트의 실제 줄(1부터 — 구글 시트 왼쪽 숫자와 같다).
 */
import { officeCall, type OfficeCallResult } from './client'

/** 이사 직함 순서(칩 순서) */
export const WS_ROLES = ['CEO', 'COO', 'CSO', 'CTO', 'CMO', 'CPO', 'CFO', '본부장'] as const

/** 칸 뜻(머리글로 짐작) — 화면은 title 을 카드 제목, status 를 알약, date/end_date 를 날짜로 그린다 */
export type WsColKind = 'title' | 'date' | 'end_date' | 'time' | 'status' | 'owner' | 'priority' | 'notes' | 'location' | 'amount' | 'text'

/**
 * 칸의 쓰임 — 어떤 입력으로 고칠 칸인지(서버 workspace-use.ts 가 머리글과 적힌 값으로 정한다 · 화면은 이것만 보고 그린다)
 *  check = 눌러서 켜고 끄기 · choice = 쓰던 값에서 고르기 · day = 날짜(그 칸에 적던 모양) · phone · link · auto = 순번 · none = 머리글도 값도 없는 칸
 */
export type WsUse =
  | { use: 'check'; on: string; off: string }
  | { use: 'choice'; options: string[] }
  | { use: 'day'; fmt: string }
  | { use: 'phone' } | { use: 'link' } | { use: 'auto' } | { use: 'none' }
/** 홈 목록의 체크 하나(대본 전달 …) — v = 지금 적힌 글 */
export type WsStep = { c: number; label: string; v: string; done: boolean; on: string; off: string }

export type WsMe = {
  exec_role: string | null
  /** 표시 이름(닉네임) */
  name: string
  /** 모든 이사 워크스페이스를 보고 고침(CTO · 루트) */
  can_all: boolean
  /** 구글 연결 · 폴더 등록(CTO · 루트) */
  can_setup: boolean
}

export type WsBridge = {
  connected: boolean
  /** 연결된 구글 계정(다리가 알려 준 값) */
  email: string | null
  checked_at: string | null
  /** 마지막 오류(사람이 읽을 말) */
  error: string | null
}

export type WsRoleCard = {
  role: string
  /** 이 직함 멤버 닉네임들 */
  names: string[]
  /** 연결된 시트 수 */
  files: number
  /** 내가 볼 수 있나 */
  can_view: boolean
}

export type WsHome = {
  me: WsMe
  bridge: WsBridge
  /** WS_ROLES 순서 + 멤버가 있는 다른 직함 · can_view 아닌 것도 이름은 보인다(칩 회색) */
  roles: WsRoleCard[]
}

export type WsSource = {
  id: string
  role: string
  /** media = 사진첩(드라이브 폴더 안 사진·영상을 앱에서 본다 · 시트 찾기·캘린더와는 따로) */
  kind: 'folder' | 'sheet' | 'media'
  drive_id: string
  title: string
  url: string
  added_at: string
}

export type WsFile = {
  id: string
  title: string
  url: string
  role: string
  /** 폴더에서 찾은 시트면 그 폴더 이름(경로) */
  folder: string | null
  /** 구글이 알려 준 마지막 수정 */
  updated_at: string | null
  /** 서버가 마지막으로 읽은 때 · 못 읽었으면 null */
  fetched_at: string | null
  error: string | null
}

/** 다른 화면(역할 홈 · 캘린더)이 한 줄을 가리킬 때 */
export type WsRowRef = {
  file_id: string
  file_title: string
  role: string
  sheet: string
  r: number
  title: string
  date: string | null
  time: string | null
  status: string | null
  owner: string | null
  /** 이 줄의 체크들 · 걸 번호 · 장소(옛 서버면 없다) */
  steps?: WsStep[]
  phone?: string | null
  place?: string | null
}

export type WsRoleView = {
  role: string
  names: string[]
  sources: WsSource[]
  files: WsFile[]
  /** 오늘부터 45일 안 날짜가 있는 줄(날짜순, 최대 40) */
  upcoming: WsRowRef[]
  /** 다른 이사 시트에서 담당자가 나(이 직함)인 줄 — 서로 연동 */
  assigned: WsRowRef[]
  /** 지난 날짜인데 상태가 끝남이 아닌 줄(최대 30) */
  overdue: WsRowRef[]
  /** 서버가 뒤에서 구글과 맞춰 보는 중 — 몇 초 뒤 조용히 다시 묻는다 */
  checking?: boolean
}

export type WsRow = {
  r: number
  cells: string[]
  /** 날짜 칸 = 'YYYY-MM-DD'(시각 있으면 'YYYY-MM-DDTHH:mm') · 칸 번호 → 값 */
  d?: Record<number, string>
}

export type WsSheet = {
  name: string
  /** 머리글 줄(실제 줄 번호) · 0 = 머리글 못 찾음(칸 이름 = A, B, C …) */
  header_row: number
  headers: string[]
  kinds: Record<number, WsColKind>
  uses?: Record<number, WsUse>
  rows: WsRow[]
  /** 수식 칸(고치면 안 됨) — "r,col" */
  formulas: string[]
  /** 상태 칸에 쓰인 값들(고르기 목록) */
  statuses: string[]
  /** 줄이 너무 많아 잘렸나 */
  truncated: boolean
  /** 내가 고칠 수 있나(역할이 맞거나 can_all) · false 면 assigned 줄만 고칠 수 있다 */
  can_edit: boolean
}

export type WsFileView = {
  file: WsFile
  sheets: WsSheet[]
  /** 내 담당 줄만 받았다(줄 넣기 · 지우기는 못 한다) */
  limited?: boolean
  /** 서버가 뒤에서 구글과 맞춰 보는 중 — 몇 초 뒤 조용히 다시 묻는다 */
  checking?: boolean
}

/** 캘린더 [+] › 구글 시트 일정 — 내가 줄을 넣을 수 있고 날짜 칸이 있는 시트(탭) */
export type WsCalTarget = {
  file_id: string; title: string; url: string; folder: string | null; roles: string[]; updated_at: string | null
  sheets: Array<{ name: string; rows: number; date_head: string }>
}

export type WsBrowseItem = { id: string; title: string; kind: 'folder' | 'sheet' | 'excel' | 'other'; url: string; updated_at: string | null }
export type WsBrowse = { folder: { id: string; title: string; url: string } | null; items: WsBrowseItem[] }

/** 사진첩 요약(직함 홈 줄) — 바로 아래 사진·영상·폴더 수 · 표지 4장(구글 그림 서버 주소) */
export type WsMediaAlbum = { source_id: string; images: number; videos: number; folders: number; covers: string[]; more: boolean; error: string | null }
export type WsMediaItem = {
  id: string; name: string; kind: 'image' | 'video'; mime: string; size: number; at: string | null
  /** 영상 길이(초) */
  dur: number | null
  /** 격자용 작은 그림(구글 그림 서버 · 없으면 null) */
  thumb: string | null
  /** 크게 보기(사진 = 큰 그림 · 영상 = 표지) */
  view: string | null
  /** 원본(영상 재생 · Range) — 서버 서명 주소 */
  src: string
  /** 내려받기 */
  dl: string
  /** 작은 그림 대리(구글 그림이 안 뜰 때) */
  tp: string
}
export type WsMediaFolder = { id: string; name: string; ft: string }
export type WsMediaPage = {
  source: { id: string; role: string; title: string; url: string; drive_id?: string }
  folder_id: string
  /** 하위 폴더를 열었으면 그 폴더 이름(첫 쪽만) */
  folder_name?: string | null
  folders: WsMediaFolder[]
  items: WsMediaItem[]
  next: string | null
}

export type WsSetup = {
  bridge: WsBridge
  /** Apps Script 에 붙여 넣을 코드(비밀값 들어 있음 — can_setup 에게만) */
  script: string
  sources: WsSource[]
}

/** 고친 칸 — 고치기 전 값(expect)이 시트와 다르면 CONFLICT(누가 먼저 고침) */
export type WsCellEdit = { c: number; v: string; expect: string }

type R<T> = Promise<OfficeCallResult<T>>
const call = <T>(action: string, params: Record<string, unknown> = {}, ms = 30_000): R<T> => officeCall<T>('', action, params, ms)

export const wsApi = {
  home: () => call<WsHome>('ws_home', {}, 15_000),
  role: (role: string, refresh = false) => call<WsRoleView>('ws_role', { role, refresh }, 45_000),
  file: (file_id: string, refresh = false) => call<WsFileView>('ws_file', { file_id, refresh }, 45_000),
  row: (file_id: string, sheet: string, r: number) => call<{ file: WsFile; sheet: WsSheet; limited: boolean }>('ws_row', { file_id, sheet, r }, 20_000),
  rowSave: (file_id: string, sheet: string, r: number, cells: WsCellEdit[]) =>
    call<{ row: WsRow; current?: string[] }>('ws_row_save', { file_id, sheet, r, cells }, 45_000),
  rowAdd: (file_id: string, sheet: string, cells: Array<{ c: number; v: string }>) =>
    call<{ row: WsRow }>('ws_row_add', { file_id, sheet, cells }, 45_000),
  rowDelete: (file_id: string, sheet: string, r: number, expect: string[]) =>
    call<{ current?: string[] }>('ws_row_delete', { file_id, sheet, r, expect }, 45_000),
  setup: () => call<WsSetup>('ws_setup', {}, 15_000),
  connect: (url: string) => call<{ bridge: WsBridge }>('ws_connect', { url }, 45_000),
  browse: (folder_id?: string) => call<WsBrowse>('ws_browse', folder_id ? { folder_id } : {}, 45_000),
  sourceAdd: (role: string, id_or_url: string, kind?: 'media') => call<{ source: WsSource }>('ws_source_add', kind ? { role, id_or_url, kind } : { role, id_or_url }, 45_000),
  calTargets: () => call<{ targets: WsCalTarget[] }>('ws_cal_targets', {}, 30_000),
  media: (role: string) => call<{ role: string; albums: WsMediaAlbum[] }>('ws_media', { role }, 45_000),
  mediaList: (source_id: string, folder?: { id: string; ft: string } | null, cursor?: string | null) =>
    call<WsMediaPage>('ws_media_list', { source_id, ...(folder ? { folder_id: folder.id, ft: folder.ft } : {}), ...(cursor ? { cursor } : {}) }, 45_000),
  sourceRemove: (id: string) => call<Record<string, never>>('ws_source_remove', { id }, 15_000),
  /** 20초 안에 끝나면 숫자 · 아니면 running(뒤에서 계속) */
  sync: () => call<{ files: number; events: number; running?: boolean }>('ws_sync', {}, 60_000),
}

/** 끝난 상태로 치는 말(달력 할 일 완료 · 지난 일 빼기) */
/** 서버 workspace-parse.ts isDone 과 같게 — '결제완료'·체크박스 TRUE·✅·O 도 끝 · '배정 확정'·'운영 중'·'완료 예정'·'미완료' 는 아님 */
export const WS_DONE_WORDS = ['완료', '종료', '취소', '보류', '중단', 'done', 'closed', 'cancel', 'complete', 'finished']
export const wsIsDone = (s: string | null | undefined) => {
  const t = String(s ?? '').trim().toLowerCase()
  if (!t) return false
  if (/^(true|y|yes|o|v|끝|완|✓|✔|✔️|✅|☑|☑️)$/.test(t)) return true
  if (/미완|예정|전$|필요|대기|false|불가|못/.test(t)) return false
  return WS_DONE_WORDS.some((w) => t.includes(w))
}
