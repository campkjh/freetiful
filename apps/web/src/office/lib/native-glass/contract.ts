/**
 * 네이티브 유리(iOS 26 Liquid Glass) 머리줄·입력창·떠 있는 단추 — 웹 ↔ 원라인 iOS 앱 계약 (2026-11-16 사장 지시).
 *
 * 웹이 "무엇을 그릴지"만 보낸다(이 파일의 GlassSpec). 앱(OnelineApp-iOS NativeGlassChrome)은 웹뷰 **위**에 진짜 UIGlassEffect 로
 * 머리줄(top) · 입력창(composer, 네이티브 UITextView + 키보드 따라 올라감) · 떠 있는 단추(floating)를 그리고, 누름·입력·보내기를 웹에 돌려준다.
 * 웹 쪽 모양·동작(권한·전송·시트)은 그대로 웹 한 곳 — 앱은 그림과 손가락만 맡는다(네이티브 탭바 NativeNavigation 과 같은 방식).
 *
 * 통로
 *   웹 → 앱 : window.webkit.messageHandlers.onelineGlass.postMessage(GlassMessage)
 *   앱 → 웹 : window.__onelineGlass.dispatch(documentID, GlassEvent)   (첫 'ack' 를 받아야 웹이 자기 머리줄·입력창을 숨긴다)
 *   통로가 없으면(안드·브라우저·옛 앱) 웹이 같은 모양을 backdrop-filter 로 직접 그린다.
 *
 * 좌표 단위 = CSS px = iOS pt(웹뷰 배율 1). 아이콘 = 웹이 토스 mono SVG 를 72px PNG(3x)로 구워 data URL 로 보낸다.
 *
 * 키보드 유지 자리: 네이티브 입력창에 글을 쓰는 중 웹을 누르면 앱이 키보드를 내린다. 단 누른 자리가
 * `[data-glass-keep-focus]` 안이면(멘션 목록·카테고리 메뉴·'새 메시지/맨 아래로' 알약 — 입력과 한 몸인 웹 조각) 그대로 둔다.
 * 그 밖이라도 바로 내리지 않고 잠깐 기다렸다가, 그사이 웹이 새 focus{on:true}·setText 토큰을 보내면 취소한다.
 *
 * 머리 밑 유리 탭 줄(top.tabs · 261116 사장: '채팅 정리 탭이 네이티브 리퀴드 글래스 탭이 아니다 — 뒤 요소가 굴절되어 보이지 않음')
 *   웹은 칸 목록(GlassTabs)만 보낸다. 앱은 머리줄 알약(safe.top · 44) 아래 10pt 틈에 높이 36 유리 알약(칸마다 UIGlassEffect 한 장 · 사이 8 · 좌우 = 머리줄 여백)을
 *   가로로 밀리는 줄로 그리고, 누름 = tap{id}(앱은 고른 칸을 먼저 바꿔 보여 주지만 최종 진실은 웹이 다시 보낸 selected).
 *   능력 표시 = ack.caps: 새 앱(빌드 26+)은 늘 caps:['tabs'] 를 싣는다 → 웹은 자기 탭 줄을 안 그리고 layout.top(탭 알약 아래 끝) 밑에서 본문을 시작한다.
 *   layout.head = 웹뷰 위 끝 ~ 머리줄 알약 아래 끝(탭 줄 빼고) · top = 탭을 그리면 head + 10 + 36, 아니면 head 와 같음.
 *   옛 앱(24·25 · 스토어 26.10.25)은 caps·head 가 없고 tabs 칸을 모른다(디코더가 버림) → 웹은 head = top 으로 보고 자기 탭 줄을 그대로 그린다(예전과 똑같음).
 *   양쪽 정리 규칙(같아야 함): 칸 id 1~150자 · text 1~20자로 자름(비면 칸째 버림) · count ≤6자(비면 없음) · dot 은 GlassColor 꼴만 · 칸 ≤16(넘치면 뒤 버림) ·
 *   정리 뒤 0칸이면 tabs 없음 · selected 가 칸에 없으면 고른 칸 없음 · tint 틀리면 '#3182F6'. 웹 쪽 구현 = ./tabs.ts normalizeGlassTabs.
 *   여기 '자'(id·text·count 길이, 색 40자)는 모두 글자 묶음(grapheme) = 앱 Swift String.count·prefix 단위 — 웹도 Intl.Segmenter 로 같은 단위로 세고 자른다
 *   (코드포인트·UTF-16 으로 세면 국기·그림 문자가 반쪽으로 잘려 앱에 깨진 글자가 간다).
 */

export const GLASS_PROTOCOL_VERSION = 1

/** 유리 단추 하나. icon·text 둘 중 하나 이상. 한 묶음(leading/trailing)에 여럿이면 한 알약 안에 나란히, 하나뿐이고 아이콘만이면 동그라미. */
export interface GlassButton {
  id: string
  /** 접근성 이름(보이스오버). */
  label: string
  /** data:image/png;base64,… (72×72 = 24pt@3x). 웹 훅이 채운다. */
  icon?: string
  text?: string
  /** 빨간 점 숫자(최대 6자). */
  badge?: string
  /** 채운 단추(예: 보내기 파랑 '#3182F6'). 없으면 유리 그대로. */
  tint?: string
  /** 글자·아이콘 색(tint 위). 없으면 테마 기본. */
  foreground?: string
  enabled?: boolean
  selected?: boolean
}

/** 머리 밑 유리 탭 줄의 칸 하나(채팅 정리 '계정정보공유 12'). */
export interface GlassTab {
  /** 누르면 tap{id} 로 돌아온다(예: 'board.tab.account') · 1~150자 */
  id: string
  /** 칸 글 — 1~20자로 자름 · 비면 칸째 버림 */
  text: string
  /** 글 뒤 작은 숫자 — ≤6자 · 비면 없음 */
  count?: string
  /** 글 앞 7pt 색 점 — '#RRGGBB' 등 GlassColor 가 읽는 꼴(틀리면 점 없음) */
  dot?: string
}

export interface GlassTabs {
  /** ≤16칸(넘치면 뒤 버림) · 정리 뒤 0칸이면 tabs 자체가 없는 것 */
  items: GlassTab[]
  /** 고른 칸 id — items 에 없으면 고른 칸 없음 */
  selected?: string
  /** 고른 칸 유리 채움색 — 기본 '#3182F6'(틀리면 기본) */
  tint?: string
}

/** ack.caps 의 '탭 줄 그림' 능력 이름 */
export const GLASS_CAP_TABS = 'tabs'
/** ack.caps 의 '아래 나란히 동그라미 둘(floating.pair)' 능력 이름(빌드 28+) */
export const GLASS_CAP_FLOAT_PAIR = 'floatPair'
/** ack.caps 의 'composer.returnKey 를 안다' 능력 이름(빌드 32+) — 있으면 웹은 글 끝 줄바꿈을 보내기로 보지 않는다(앱 send 만 보낸다) */
export const GLASS_CAP_RETURN_KEY = 'returnKey'
/** ack.caps 의 '자주 쓰는 말 네이티브 판(composer.phrases)' 능력 이름(빌드 39+) */
export const GLASS_CAP_PHRASE_PANEL = 'phrasePanel'
/** ack.caps 의 '# 알약 판(composer.board)을 유리 입력창 안에 그린다' 능력 이름(빌드 41+) */
export const GLASS_CAP_HASH_BOARD = 'hashBoard'
/** ack.caps 의 '# 알약을 입력창 위에 떠 있는 유리 알약 줄로 그린다' 능력 이름(빌드 43+, 261201 사장 "딤 깔리고 위에 알약이 촤라락 · iOS 는 글래스")
 *  — 이 능력이 있는 앱에만 웹이 composer.board 를 보낸다(41·42 는 입력창 안에 품어서 → 안 보내고 웹이 알약을 그린다) */
export const GLASS_CAP_HASH_FLOAT = 'hashFloat'
/** ack.caps 의 '머리 검색칸(top.search)을 그린다' 능력 이름(빌드 51+) — 없으면 웹이 제 검색칸을 그린다 */
export const GLASS_CAP_SEARCH = 'search'
/**
 * 머리 검색칸(빌드 51+, 261204 사장 "검색 단추 누르면 '프리랜서' 가 없어지면서 인풋으로 · 네이티브 유리 인풋 + 닫기 버튼").
 * top.search 가 있으면 앱은 제목을 숨기고 왼쪽 단추 ~ 오른쪽 단추 사이를 유리 알약 글칸으로 채운다(닫기 = 웹이 trailing 에 넣는 단추).
 * 글 바뀜 = searchText{id,text} · 키보드 '검색' = searchSubmit{id,text}(키보드 내림). setText·focus 는 token 이 바뀔 때만.
 * 덮개(hidden)로 잠깐 숨는 동안 글은 남고, search 가 빠진 판이 오면 앱이 글칸을 비운다.
 */
export interface GlassSearch {
  id: string
  placeholder?: string
  setText?: { text: string; token: number }
  focus?: { on: boolean; token: number }
}
/** '#' 알약 한 개 — text = 요청 글 · sub = 올린 사람(옅게, mine 이면 파랑) · 누르면 tap 'composer.board.<id>' */
export interface GlassBoardChip { id: string; text: string; sub?: string; mine?: boolean }
/** 자주 쓰는 말 한 줄 — marks = 파란 칸(숫자·종목) [시작, 끝) UTF-16 위치(앱 NSString 범위와 같다) */
export interface GlassPhraseItem { text: string; marks?: Array<[number, number]> }
/** 자주 쓰는 말 묶음 — custom = 내가 추가한 말(앱이 밀어서 지우기 → phraseRemove) */
export interface GlassPhraseGroup { title: string; custom?: boolean; items: GlassPhraseItem[] }
/** 탭 줄 정리 한도·기본값(앱 NativeGlassModel 과 같은 값 · 길이 단위 = 글자 묶음) */
export const GLASS_TAB_MAX = 16
export const GLASS_TAB_ID_MAX = 150
export const GLASS_TAB_TEXT_MAX = 20
export const GLASS_TAB_COUNT_MAX = 6
export const GLASS_TAB_DEFAULT_TINT = '#3182F6'
/** 앱 그림 수치 — 머리줄 알약 아래 틈 · 탭 알약 높이(top = head + 둘의 합) */
export const GLASS_TAB_GAP = 10
export const GLASS_TAB_HEIGHT = 36

export interface GlassTop {
  /** 왼쪽 묶음 — 예: [뒤로(아이콘)+'464'(text)] 한 알약 / [X] 동그라미. */
  leading?: GlassButton[]
  /** 오른쪽 묶음 — 예: [검색, 메뉴] 한 알약 / [알림끄기, 즐겨찾기, 설정]. */
  trailing?: GlassButton[]
  title?: string
  /** 제목 옆 회색 숫자(채팅 인원) 등. */
  subtitle?: string
  /** 제목을 누를 수 있으면 그 id(누름 = tap 이벤트). */
  titleId?: string
  /** 제목 뒤 ⌄ (캘린더 '11월 ⌄'). */
  titleChevron?: boolean
  /** 'leading' = 왼쪽 묶음 바로 뒤(채팅방) · 'center' = 가운데(캘린더·설정). */
  align?: 'leading' | 'center'
  /** 머리줄 아래 그라데이션 그늘(내용이 밑으로 지나갈 때). 기본 true. */
  fade?: boolean
  /** 머리줄 밑 유리 탭 줄(새 앱만 그림 — ack.caps 에 'tabs'). 없거나 정리 뒤 0칸이면 안 그림. */
  tabs?: GlassTabs | null
  /**
   * 제목 자리 그림(빌드 49+, 261204 쩜오 홈 'ONELINE' 로고) — data:image/png;base64(3x · ≤720×180px · 글 ≤262144자).
   * 있으면 앱이 제목 글 대신 이 그림(높이 ≤30pt)을 그린다. 옛 앱은 버리고 title 글을 그린다 → title 도 같이 보낼 것.
   */
  titleImage?: string
  /** 머리 그늘(fade) 바탕색(빌드 49+) — 화면 바탕과 같은 색('rgb(…)'·'#RRGGBB'). 없거나 옛 앱이면 검정(다크)/흰색(라이트). */
  fadeTint?: string
  /** 제목 글자 크기 pt(빌드 50+, 261204 사장 "헤더 부분에 글씨 좀 24px 로 키워줘") — 13~30 · 20 이상 굵게. 없거나 옛 앱이면 17. */
  titleSize?: number
  /** 머리 검색칸(빌드 51+ · caps 'search') — 있으면 제목 대신 */
  search?: GlassSearch
}

export interface GlassComposer {
  placeholder: string
  /**
   * true = 지금 글이 투입 명령(골든타워 '소속 이름 종목 투입') — 앱이 입력 글자에 그라데이션을 흐르게 한다(웹 Composer glow 와 같은 띠).
   * 이 칸을 아는 앱(빌드 38+)은 ack.caps 에 'textGlow' 를 싣는다. 옛 앱은 버린다(글은 보통 색).
   */
  textGlow?: boolean
  /**
   * 자주 쓰는 말 네이티브 판(261128 사장 "ios는 네이티브로 하단에") — 있으면 trailing 'composer.emoji'(핀) 누름을 앱이 직접 받아
   * 키보드 자리에 판을 연다(tap 안 보냄). 줄 누름 = 앱이 글칸에 넣고 text 이벤트 · 머리 '+' = 앱 입력 알림창 → phraseAdd{text} ·
   * custom 줄 밀어서 지우기 → phraseRemove{text}. 이 칸을 아는 앱(빌드 39+)은 ack.caps 에 'phrasePanel'. 옛 앱은 버린다 → 핀 tap → 웹 판.
   */
  phrases?: { groups: GlassPhraseGroup[] }
  /** 답장 중이면 입력창 위칸(유리 안)에 'X에게 답장' + 원문 한 줄 + × (× = tap 'composer.reply.cancel'). */
  reply?: { title: string; body: string } | null
  /** 입력창 잠금(채팅방 설정) — 글 못 씀, placeholder 만. */
  locked?: boolean
  /** + 단추(왼쪽). 없으면(답장 중 — 녹화처럼 +·# 숨김) 왼쪽 단추 없음. */
  leading?: GlassButton
  /** 오른쪽 아이콘들(☺, #). 글이 있으면 마지막 것 대신 보내기 단추. */
  trailing: GlassButton[]
  /** 보내기 단추 채움색. */
  sendTint: string
  sendForeground?: string
  /** 키보드 위 도구줄(맞춤법·번역·AI) — tap 이벤트에 지금 글(text)이 같이 온다. */
  accessory?: GlassButton[]
  /** 웹이 입력 글을 바꾸고 싶을 때(맞춤법 적용·이모지 넣기·보낸 뒤 비우기). token 이 바뀔 때만 적용. */
  setText?: { text: string; token: number; append?: boolean }
  /** token 이 바뀌면 입력창에 커서(키보드 올림)/내림. */
  focus?: { on: boolean; token: number }
  /**
   * 'send' = 키보드 Enter 가 보내기(키보드 단추 '보내기' · 줄바꿈 안 넣고 send 이벤트) — 가게 채팅 옛 입력칸 그대로(261118 enterSends).
   * 없으면 줄바꿈(사내 채팅 · 연합 '/' 방).
   * 이 칸을 아는 앱(빌드 32+)은 ack.caps 에 'returnKey'(GLASS_CAP_RETURN_KEY)를 싣는다. 'send' 를 받으면 키보드에 보내기 키 · Return = 보내기 단추와 같은
   * send{text}(줄바꿈 안 넣음 · 한글 조합은 확정 뒤) → 앱이 글칸을 비우고 빈 text 를 보낸다. 빈 글·공백뿐인 Return 은 아무것도 안 함 · 0.25초 안 두 번째 send 는 앱이 버린다
   * (그 사이 친 글은 글칸에 남음). 여러 줄 붙여 넣기와 하드웨어 Shift+Return 은 줄바꿈 그대로 글에 들어온다 →
   * 웹은 그 앱이면 글 끝 줄바꿈을 **절대** 보내기로 보지 않는다(앱 send 만 보낸다). caps 에 없는 앱(31 이하)이나 'send' 가 아니면 예전처럼 Enter = 줄바꿈이라,
   * 그 앱에서만 웹이 글 끝 줄바꿈 하나를 보내기로 본다(office-chat/store/storeGlass.ts enterSendText · useStoreGlass).
   */
  returnKey?: 'send'
  /**
   * '#' 알약 판(골타 초이스 요청판 · 261201 카톡 '#' 녹화) — 빌드 41·42 = 유리 입력창이 **위로 자라** 글칸 위에 알약을 품는다(유리 한 장).
   * 빌드 43+(caps 'hashFloat') = 입력창 위에 떠 있는 유리 알약이 아래서부터 차례로 펼쳐진다(한 줄에 하나 · 글 전체 · 여러 줄 가능). 딤은 웹이 그린다.
   * 알약 누름 = tap 'composer.board.<id>'(키보드 유지). items 가 비면 empty 글 한 줄. 판이 없어지면 앱이 알약을 흐리며 접는다.
   * 이 칸을 아는 앱(빌드 41+)은 ack.caps 에 'hashBoard'. 옛 앱은 버린다 → 웹이 입력창 뒤에 같은 폭 판을 깐다(StoreChatRoom hashCard).
   */
  board?: { items: GlassBoardChip[]; empty?: string } | null
}

export interface GlassFloating {
  /** 화면 아래 가운데(캘린더 '오늘'). */
  center?: GlassButton
  /** 화면 아래 오른쪽 동그라미(캘린더 '+'). */
  trailing?: GlassButton
  /**
   * 화면 아래 가운데 나란히 둥근 유리 단추(최대 2 · 각자 동그라미, 사이 14) — 아이폰 앱 안 홈페이지 '뒤로·홈'(2026-11-18 사장).
   * 새 앱(빌드 28+, ack.caps 'floatPair')만 그린다 — 옛 앱은 이 칸을 버린다 → 웹이 제 단추를 그대로 그린다.
   */
  pair?: GlassButton[]
}

export interface GlassSpec {
  dark: boolean
  top?: GlassTop | null
  composer?: GlassComposer | null
  floating?: GlassFloating | null
  /**
   * 웹 위에 시트·메뉴가 떠서 네이티브 크롬을 어둡게(누름 막음).
   * ⚠ 입력창(composer)이 있는 판(채팅방)엔 쓰지 말 것 — 어둡게 해도 앱 입력창은 웹뷰 **위** 층이라 시트 아래쪽 위에 그대로 그려진다(261116 사장 신고).
   *   채팅방 덮개 = 평소 spec + hidden(규칙 = ./cover.ts).
   */
  dim?: boolean
  /** 웹이 전체 화면을 덮는 동안 네이티브 크롬 숨김. */
  hidden?: boolean
}

export interface GlassMessage extends GlassSpec {
  v: typeof GLASS_PROTOCOL_VERSION
  documentID: string
  revision: number
  /** true = 크롬 전부 거둠(화면 떠남). */
  clear?: boolean
}

/** 앱 → 웹. */
export type GlassEvent =
  /** caps = 앱 능력(새 앱은 늘 ['tabs'] · 옛 앱은 없음 → 웹은 자기 탭 줄 그대로). */
  | { type: 'ack'; revision: number; caps?: string[] }
  | { type: 'tap'; id: string; text?: string }
  /** 머리 검색칸 글 바뀜·키보드 검색(빌드 51+) */
  | { type: 'searchText'; id: string; text: string }
  | { type: 'searchSubmit'; id: string; text: string }
  | { type: 'send'; text: string }
  | { type: 'text'; text: string }
  | { type: 'focus'; focused: boolean }
  /** 자주 쓰는 말 추가·지우기(composer.phrases · 빌드 39+) */
  | { type: 'phraseAdd'; text: string }
  | { type: 'phraseRemove'; text: string }
  /**
   * 웹이 비워 둘 자리: top = 화면 위에서 머리줄(탭 줄을 그리면 탭 알약) 아래 끝까지 · bottom = 화면 아래에서 입력창/떠 있는 단추 위 끝까지(키보드 포함) · keyboard = 키보드 높이 ·
   * head = 화면 위에서 머리줄 알약 아래 끝까지(탭 줄 빼고 · 머리 없으면 0). 옛 앱은 head 가 없다 → 웹은 head = top.
   */
  | { type: 'layout'; top: number; bottom: number; keyboard: number; head?: number }
