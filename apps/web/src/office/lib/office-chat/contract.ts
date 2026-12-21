/**
 * 원라인 **사내 채팅·캘린더** — 서버·화면이 같이 쓰는 계약 (00368, 2026-11-15 사장 지시). 순수 TS(클라이언트 번들에도 들어간다).
 *
 * 사장 원문(요약): "사내 채팅 — 초톡처럼, 보낼 때 카테고리(버그제보·추가개발·공지·자유·미팅일정공유·계정정보공유) · 기본 자유, AI 가 알아서 · 햄버거 = 카테고리별 정리
 *   (계정공유는 중복 병합·어떤 계정인지 폴더링 — '세미 회사웹') · 파일 올리고 받기 · 미팅일정·'다음주중 끝날 듯' 같은 것도 캘린더에 · 채팅을 원라인 기능과 맞춰
 *   '이런 기능이 문제인 것 같다' 설명 → 맞다면 바로 클로드 작업, 아니면 설명 보강해 작업 · 이미지 분석 · 캘린더가 중요".
 *
 * API = POST /api/office-chat  body { action, employee_id, session_token, … }  (직원앱 플랫폼 마스터 세션 — 판정은 lib/office-chat/access.ts 한 곳)
 *   QA 보드(서랍 '노션' 탭 · 00387): qa_list · qa_get · qa_save · qa_move · qa_delete · qa_comment · qa_comment_delete · qa_handoff(사장만) — 계약은 ./qa.ts
 *   채팅:   list{after?, before?} · send{text, category, category_source, client_id?, attachment?} · suggest{text} · delete{id}
 *           upload_url{name, size, mime} · file_url{id, inline?, mode?} · reanalyze{id} · gifs{kind?, q?, offset?}(GIPHY — 바방 서버 경유, 아래 GIPHY 주석)
 *           file_url → { url(받기 · attachment · 5분), name, mime, size, kind } · inline:true 면 url = 재생용 1시간 서명(받기 이름 없음 · 동영상 주소 갈아 끼우기)
 *           mode:'preview' 면 + { download_url, inline_url(바로 보기 · 1시간), inline_safe, *_expires_in }
 *           (inline_safe = 저장소에 적힌 Content-Type 이 화면에 띄워도 되는 꼴 — false 면 화면은 inline_url 을 새 창·사파리로 열지 않는다)
 *           (파일 미리보기 = chat/FilePreview · 판정은 받기와 같다 — 남의 나와의 채팅·지운 글·아직 안 보이는 예약 글은 404)
 *   정리:   board{} (카테고리별 묶음 + 계정 폴더) · reveal{id} (계정 비번 하나 보기)
 *   이슈:   issues{} · handoff{id, edited?} (사장만 — dev-inbox 제출) · dismiss_issue{id}
 *   캘린더: events{from, to, open_todos?} · event_save{event} · event_delete{id} · todo_done{id, done, date?} · event_search{q} · event_staff{}
 *           (00370 칸 — 할 일·끝 시각·장소·참석자·알림·반복·카테고리·색. 미적용이면 예전 칸만 · 할 일 저장은 503 NOT_READY_370)
 *   응답 503 { code:'NOT_READY' } = 00368 미적용(화면은 '준비 중').
 */

import { isVideoAttachment } from './video'

export const OFFICE_CATEGORIES = ['bug', 'feature', 'notice', 'free', 'meeting', 'account'] as const
export type OfficeCategory = (typeof OFFICE_CATEGORIES)[number]

export const OFFICE_CATEGORY_LABEL: Record<OfficeCategory, string> = {
  bug: '버그제보',
  feature: '추가개발',
  notice: '공지',
  free: '자유',
  meeting: '미팅일정공유',
  account: '계정정보공유',
}

/** 칩 색(라이트 기준 — 화면은 CSS 변수로 나이트를 덮는다) */
export const OFFICE_CATEGORY_TONE: Record<OfficeCategory, { bg: string; fg: string }> = {
  bug: { bg: 'rgba(240,68,82,.12)', fg: '#D22030' },
  feature: { bg: 'rgba(49,130,246,.12)', fg: '#1B64DA' },
  notice: { bg: 'rgba(255,176,32,.16)', fg: '#B86E00' },
  free: { bg: 'rgba(139,149,161,.14)', fg: '#4E5968' },
  meeting: { bg: 'rgba(3,178,108,.13)', fg: '#038A57' },
  account: { bg: 'rgba(124,92,255,.13)', fg: '#6A45E8' },
}

export function isOfficeCategory(v: unknown): v is OfficeCategory {
  return typeof v === 'string' && (OFFICE_CATEGORIES as readonly string[]).includes(v)
}

/** 카테고리를 누가 정했나 — user(사람이 칩에서 고름) · ai · rule(AI 없을 때 규칙) · default(자유 그대로) */
export type OfficeCategorySource = 'user' | 'ai' | 'rule' | 'default'

export type OfficeAttachment = {
  /** 저장소 경로(사진·파일) · GIF 는 'giphy:<id>'(저장소에 없다 — 서명·받기·AI 분석 대상 아님) */
  path: string
  name: string
  size: number
  mime: string
  /** gif = GIPHY 움짤(261116 사장: 이모티콘 판 → GIPHY) */
  kind: 'image' | 'file' | 'gif'
  /** 사진 픽셀 크기(올릴 때 화면이 잰 값) — 말풍선이 처음부터 그 비율로 자리를 잡아 사진이 '뚝' 커지며 목록을 밀지 않게(261116). 옛 글엔 없다. GIF 는 늘 있다(격자 크기 200w) */
  w?: number
  h?: number
  /** 동영상(kind 'file' + mime video/* 또는 .mp4·.mov … — lib/office-chat/video.ts)만 — 길이(초, 올릴 때 화면이 잰 값 · 0 초과 24시간 이하). w·h 도 동영상엔 화면 크기. 옛 글엔 없다(261116) */
  dur?: number
  /** GIF 만 — GIPHY 미디어 https 주소(*.giphy.com). 서버가 보낼 때·읽을 때 둘 다 검사한다 */
  url?: string
}

// ── GIPHY(261116 사장: 채팅 이모티콘 판 = GIPHY · 키는 바방 서버를 거쳐 쓴다 — 이 프로젝트엔 키가 없다) ─────────────
/*
 * action gifs{kind?: 'gifs'|'stickers', q?: string(≤50), offset?: 0..4999} → { items: OfficeGif[], next: number|null, provider: 'GIPHY' }
 *   서버가 바방 공개 API(/api/editor/gifs)를 대신 부르고, 항목마다 id·주소(https · *.giphy.com · 계정정보 없음)·크기(1~4096 정수)를 다시 본다.
 * send 에 attachment {kind:'gif', path:'giphy:<id>', url, w, h} — 글 없이 · 카테고리 자유 · AI 분석 없음.
 */
export type OfficeGif = { id: string; preview: string; url: string; width: number; height: number }
export const OFFICE_GIF_KINDS = ['gifs', 'stickers'] as const
export type OfficeGifKind = (typeof OFFICE_GIF_KINDS)[number]
export const OFFICE_GIF_ID_RX = /^[A-Za-z0-9_-]{1,100}$/
export const OFFICE_GIF_PATH_PREFIX = 'giphy:'
/** GIF 크기 상한(픽셀) */
export const OFFICE_GIF_DIM_MAX = 4096
export const OFFICE_GIF_Q_MAX = 50
export const OFFICE_GIF_OFFSET_MAX = 4999

/** GIPHY 미디어 주소인가 — https · 계정정보(user:pass@) 없음 · 포트 없음 · 호스트가 '.giphy.com' 으로 끝남(giphy.com.evil.com·evil-giphy.com 거절) */
export function isGiphyMediaUrl(v: unknown): v is string {
  if (typeof v !== 'string' || !v || v.length > 1000) return false
  try {
    const u = new URL(v)
    return u.protocol === 'https:' && !u.username && !u.password && !u.port && u.hostname.toLowerCase().endsWith('.giphy.com')
  } catch {
    return false
  }
}

/** GIF 크기 — 1~4096 정수만 */
export function gifDim(v: unknown): number | null {
  const n = typeof v === 'string' && /^\d+$/.test(v) ? Number(v) : v
  return typeof n === 'number' && Number.isInteger(n) && n >= 1 && n <= OFFICE_GIF_DIM_MAX ? n : null
}

/**
 * 같은 GIPHY 폴더의 다른 크기 — 예 '200w.webp'(폭 200 움짤 webp · 같은 200w.gif 의 ⅓ 무게). GIPHY 는 한 움짤의 크기들을 한 폴더에 둔다.
 * 꼴이 다르면 null(부르는 쪽은 원래 주소를 쓴다 · 그림이 안 뜨면 원래 주소로 되돌아간다).
 */
export function giphySibling(url: string | null | undefined, file: string): string | null {
  if (!url || !isGiphyMediaUrl(url)) return null
  try {
    const u = new URL(url)
    const i = u.pathname.lastIndexOf('/')
    if (i <= 0 || !/^[\w.-]+\.(gif|webp)$/i.test(u.pathname.slice(i + 1))) return null
    u.pathname = u.pathname.slice(0, i + 1) + file
    return u.href
  } catch {
    return null
  }
}

/** 첨부 한 줄 이름 — 답장 원문·공유·삭제 확인 등(글이 없을 때) */
export function attachmentLabel(a: (Pick<OfficeAttachment, 'kind' | 'name'> & { mime?: string }) | null | undefined): string {
  if (!a) return ''
  return a.kind === 'image' ? '사진' : a.kind === 'gif' ? 'GIF' : isVideoAttachment(a) ? '동영상' : a.name
}

export type OfficeMessage = {
  id: string
  room_id: string
  sender_id: string
  sender_login: string
  sender_name: string
  body: string
  category: OfficeCategory
  category_source: OfficeCategorySource
  attachment: OfficeAttachment | null
  /** 서명된 짧은 주소(5분) — 이미지 인라인·받기 */
  attachment_url: string | null
  image_summary: string | null
  ai_status: 'pending' | 'done' | 'failed' | 'skipped'
  created_at: string
  client_id: string | null
  /** 00372 자동응답(김정훈 말투)이 사장 계정으로 보낸 글 — 화면 '자동응답' 표시 */
  auto_reply?: boolean
}

export type OfficeCredential = {
  id: string
  folder: string
  login: string
  /** 목록엔 가린 값만(••••) — 진짜 값은 reveal 로 하나씩 */
  secret_masked: string
  url: string | null
  note: string | null
  folder_source: 'ai' | 'rule'
  count: number
  first_seen: string
  last_seen: string
}

export type OfficeIssue = {
  id: string
  message_id: string
  category: OfficeCategory
  title: string
  explanation: string
  features: string[]
  prompt: string
  status: 'new' | 'submitted' | 'dismissed'
  dev_inbox_item_id: string | null
  dev_inbox_status: string | null
  submitted_by_login: string | null
  submitted_at: string | null
  created_at: string
  ai: boolean
}

export type OfficeEventKind = 'meeting' | 'eta' | 'manual'
/** 00370 — 할 일도 같은 표 */
export type OfficeItemType = 'event' | 'todo'
export const OFFICE_EVENT_CATEGORIES = ['meeting', 'dev', 'deploy', 'off', 'etc'] as const
export type OfficeEventCategory = (typeof OFFICE_EVENT_CATEGORIES)[number]
export const OFFICE_EVENT_CATEGORY_LABEL: Record<OfficeEventCategory, string> = { meeting: '미팅', dev: '개발', deploy: '배포', off: '휴무', etc: '기타' }
export type OfficeEventRepeat = 'none' | 'daily' | 'weekly' | 'monthly' | 'yearly'
export type OfficeAttendee = { id: string; name: string }
/** 참석자로 고를 수 있는 사내 계정 */
export type OfficeStaff = { id: string; login: string; name: string }

export type OfficeEvent = {
  id: string
  title: string
  note: string | null
  kind: OfficeEventKind
  /** KST 날짜 YYYY-MM-DD */
  start_date: string
  end_date: string
  /** KST HH:MM · null = 종일 */
  start_time: string | null
  approximate: boolean
  /** sheet = 워크스페이스 구글 시트의 날짜 줄(261221 — 고치기는 워크스페이스에서, 캘린더는 보기만) */
  source: 'ai' | 'rule' | 'manual' | 'sheet'
  source_message_id: string | null
  /** source 'sheet' 면 그 줄 — 눌러서 워크스페이스로(/chat?office=workspace&ws_file=…&ws_sheet=…&ws_r=…) */
  ws?: { file_id: string; sheet: string; r: number; role: string } | null
  created_by_login: string | null
  created_at: string
  updated_at: string
  // ── 00370 (미적용이면 기본값) ──
  item_type: OfficeItemType
  /** 할 일 완료(반복 없는 것) */
  done: boolean
  /** 반복 할 일의 그 날만 완료 */
  done_dates: string[]
  /** KST HH:MM · null = 끝 시각 없음 */
  end_time: string | null
  location: string | null
  attendees: OfficeAttendee[]
  /** 분 전 · null = 알림 없음 · 0 = 정시 */
  remind_minutes: number | null
  repeat: OfficeEventRepeat
  category: OfficeEventCategory | null
  /** '#RRGGBB' · null = 종류 기본색 */
  color: string | null
}

export type OfficeBoard = {
  counts: Record<OfficeCategory, number>
  recent: Record<OfficeCategory, OfficeMessage[]>
  folders: Array<{ folder: string; items: OfficeCredential[] }>
  files: OfficeMessage[]
}

export const OFFICE_ROOM_DEFAULT = '00000000-0000-0000-0000-0000000000c1'
export const OFFICE_TEXT_MAX = 4000
/** 맞춤법·번역에 넘길 수 있는 길이(넘으면 TOO_LONG — 잘라서 적용하면 뒤가 지워진다) */
export const OFFICE_AI_TEXT_MAX = 2000
export const OFFICE_FILE_MAX_BYTES = 50 * 1024 * 1024
export const OFFICE_BUCKET = 'office-chat'

// ── 2단계(00369, 2026-11-16 카톡형 채팅방) ───────────────────────────────────────────
/*
 * 사장 "채팅방 디자인은 내가 보내줬는데 이거 프레임단위로 다 분석해서 기능이랑 디자인 완벽하게" — iOS 26 카톡 녹화.
 * 방 여럿(사내 채팅 권한이 있는 사람 = 모든 방의 대화상대) · 나와의 채팅(private_owner) · 답장 · 공감 · 멘션 · 공지 · 책갈피 · 예약 메시지 · 읽음 숫자.
 * 00369 가 없으면 서버가 features.v2=false 를 주고 화면은 2단계 기능(공감·답장·예약·새 방 …)만 숨긴다 — 1단계 채팅은 그대로.
 *
 * 추가 action (모두 room_id 생략 = 기본 방):
 *   방:   rooms{} (+members) · room{room_id} · room_create{name} · room_update{room_id, name?, notice_message_id?(null=공지 내림)} · room_delete{room_id}
 *         prefs{room_id, muted?, favorite?, input_locked?, wallpaper?, left?} · read{room_id} · days{room_id} · export{room_id}
 *   글:   list{room_id, after?, before?, from?, mark_read?} (+reads·room_rev · mark_read 면 mention_hits = 읽음 전 안 읽은 멘션 글 [{id, at}])
 *         send{room_id, …, reply_to_id?, mentions?, mention_all?(@전체 — 서버가 펼침), device_onesignal_id?(새 글·멘션 알림 자기 기기 제외 — client officeCall 이 send 마다 싣는다), scheduled_at?}
 *         react{id, emoji} · bookmark{room_id, id, on} · bookmarks{room_id} · search{room_id, q} · media{room_id, kind:'image'|'file'|'link', video?: true(동영상을 사진 칸으로 · 파일 칸에서 뺌)}
 *         scheduled{room_id} · schedule_update{id, text?, scheduled_at?} · schedule_cancel{id} · memo{id}(나와의 채팅으로 보내기)
 *   AI:   ask_ai{id} · summarize{room_id} · spell{text} · translate{text}
 *
 * 1:1 대화(갠톡, 00390 · 2026-11-23 사장 "사내 채팅 이거 갠톡도 되게끔 해줘"):
 *   dm_open{member_id} → {room_id, created} — 같은 두 사람 = 늘 같은 방(없으면 만든다) · 나 자신·사내 채팅 못 쓰는 계정 = 400/404 · 내 '나가기' 표지를 지운다.
 *   00390 전이면 503 NOT_READY_DM(features.dm=false). 방 목록·방 정보는 1:1 이면 is_dm · dm_peer · name(상대 이름) · member_count 2 · members = 두 사람.
 *   1:1 은 두 사람만 본다(남은 목록·글·검색·파일·공감·나에게·묻기 전부 404) · 이름 바꾸기·모두에게서 지우기·초대 거부·자동응답·@전체 없음 ·
 *   AI 분석(계정·일정·이슈 카드) 안 함(나와의 채팅과 같음) · 새 글 알림 = 상대 한 명(알림 끔 존중) · 아직 글이 없는 1:1 은 만든 사람에게만 보인다.
 */

/** 공감 — 길게 눌러 뜨는 줄(녹화 순서). 그 밖의 이모지도 하나는 받는다(＋). 한 사람은 글마다 하나. */
export const OFFICE_REACTIONS = ['❤️', '👍', '✅', '😝', '😮', '😢'] as const // 261208 원라인 이모지 그림 빠른 줄(YM_QUICK_REACTIONS)과 같게 — 😊·😲 은 그림이 없다
/** 이모지 하나(서버 검사) — 그림 글자 1~4개 + 변형·잇기 */
export const OFFICE_EMOJI_RX = /^(?:\p{Extended_Pictographic}|\p{Regional_Indicator}|‍|️|⃣|[\u{1F3FB}-\u{1F3FF}]|[#*0-9]){1,12}$/u

export type OfficeReactions = Record<string, string[]>

export type OfficeReplyRef = {
  id: string
  sender_id: string
  sender_name: string
  /** 원문 앞부분(지운 글이면 '') */
  body: string
  kind: 'text' | 'image' | 'file' | 'gif'
  /** 원문 첨부가 동영상(kind 'file')이면 true — 답장 칸 '동영상'(261116) */
  video?: boolean
  deleted?: boolean
}

/** 2단계 칸이 붙은 글(1단계 서버면 비어 있다) */
export type OfficeMessageV2 = OfficeMessage & {
  reply_to?: OfficeReplyRef | null
  reactions?: OfficeReactions
  mentions?: string[]
  /** 예약 글이면 예약 시각(= created_at 으로도 내려온다 — 화면 시각은 실제로 보인 시각) */
  scheduled_at?: string | null
}

export type OfficeMember = { id: string; login: string; name: string }

export type OfficeRoomPrefs = {
  muted: boolean
  favorite: boolean
  input_locked: boolean
  wallpaper: string | null
  bookmarks: string[]
}

export const OFFICE_DEFAULT_PREFS: OfficeRoomPrefs = { muted: false, favorite: false, input_locked: false, wallpaper: null, bookmarks: [] }

export type OfficeRoomSummary = {
  id: string
  name: string
  is_default: boolean
  /** 나와의 채팅(나만 보는 방) */
  is_memo: boolean
  /** 1:1 대화(갠톡, 00390) — 두 사람만 보는 방. name = 상대 이름(보는 사람 기준) · member_count = 2. 옛 서버엔 없다 */
  is_dm?: boolean
  /** 1:1 상대(보는 사람 기준) — is_dm 일 때만 */
  dm_peer?: OfficeMember | null
  member_count: number
  /** video = 마지막 글 첨부가 동영상(kind 'file') — 목록 '동영상을 보냈습니다.'(261116) */
  last: { body: string; kind: 'text' | 'image' | 'file' | 'gif'; video?: boolean; sender_name: string; at: string } | null
  unread: number
  /** 안 읽은 글 중 나를 언급한 글 수(@전체 포함 · 목록 '@' 표시) — 옛 서버엔 없다 */
  mention_unread?: number
  favorite: boolean
  muted: boolean
  created_at: string
  created_by_name: string | null
  /** 방 정보(이름·공지)가 바뀐 시각 — 화면이 방 정보를 다시 읽을지 */
  rev: string
}

export type OfficeRoomDetail = OfficeRoomSummary & {
  notice: OfficeMessageV2 | null
  members: OfficeMember[]
  /** 계정 id → 마지막으로 읽은 시각(없으면 null = 아직 안 읽음) */
  reads: Record<string, string | null>
  prefs: OfficeRoomPrefs
  /** 이 방 첨부 크기 합(바이트) */
  data_bytes: number
  /** 첫 글 시각(‘N월 N일에 대화를 시작했어요’) */
  first_at: string | null
  /** 지울 수 있나(만든 사람·사장 — 기본 방은 아무도) */
  can_delete: boolean
  can_rename: boolean
  /** 00372 자동응답 켜짐(이 방) · 켜고 끌 수 있나(사장 계정 · 나와의 채팅 아님 · 00372 적용) */
  auto_reply?: boolean
  can_auto_reply?: boolean
}

/** dm = 1:1 대화(00390) 적용 — false 면 화면이 1:1 입구를 숨긴다 */
export type OfficeFeatures = { v2: boolean; dm?: boolean }

export type OfficeSpellEdit = { from: string; to: string; type: 'spell' | 'space' | 'style' }
export type OfficeSpellResult = { original: string; corrected: string; edits: OfficeSpellEdit[]; ai: boolean }

export type OfficeMediaItem = OfficeMessageV2 & { links?: string[] }

/** 배경화면 고르기(값은 화면이 칠한다 — 서버는 id 만 저장) */
export const OFFICE_WALLPAPERS = ['default', 'slate', 'forest', 'plum', 'sand', 'ocean'] as const
export type OfficeWallpaper = (typeof OFFICE_WALLPAPERS)[number]

export const OFFICE_ROOM_NAME_MAX = 60
export const OFFICE_MEMO_ROOM_NAME = '나와의 채팅'
/** 1:1 방에 저장하는 이름(화면엔 안 씀 — 보는 사람 기준 상대 이름을 서버가 매번 채운다). 상대 계정이 없어졌을 때만 보인다 */
export const OFFICE_DM_ROOM_NAME = '1:1 채팅'
/** 예약 — 지금부터 1분 뒤 ~ 1년 안 */
export const OFFICE_SCHEDULE_MIN_MS = 60_000
export const OFFICE_SCHEDULE_MAX_MS = 366 * 86_400_000
