/**
 * 앱 → 웹 ack·layout 을 훅 상태(GlassLayout)로 접는 순수 함수 — useNativeGlass 가 쓴다(시험 = office-chat/board-tabs.test.ts).
 * 상태는 문서 한 벌(모듈) — 여러 화면이 같이 본다. caps(앱 능력)는 ack 에 실려 올 때만 바뀌고 clear 에도 남는다(같은 앱).
 */
import { GLASS_CAP_FLOAT_PAIR, GLASS_CAP_HASH_BOARD, GLASS_CAP_HASH_FLOAT, GLASS_CAP_SEARCH, GLASS_CAP_PHRASE_PANEL, GLASS_CAP_RETURN_KEY, GLASS_CAP_TABS, GLASS_TAB_GAP, GLASS_TAB_HEIGHT, type GlassEvent, type GlassMessage } from './contract'

export interface GlassCaps {
  /** 앱이 머리 밑 유리 탭 줄을 그린다(ack.caps 에 'tabs' · 새 앱 빌드 26+) */
  tabs: boolean
  /** 앱이 아래 나란히 동그라미 둘(floating.pair)을 그린다(ack.caps 에 'floatPair' · 빌드 28+) */
  floatPair?: boolean
  /** 앱이 composer.returnKey 'send' 를 안다(ack.caps 에 'returnKey' · 빌드 32+) — Return 은 send · 붙여 넣기·Shift+Return 은 줄바꿈 */
  returnKey?: boolean
  /** 앱이 자주 쓰는 말 판을 네이티브로 연다(ack.caps 에 'phrasePanel' · 빌드 39+) */
  phrasePanel?: boolean
  /** 앱이 '#' 알약 판(composer.board)을 유리 입력창 안에 그린다(ack.caps 에 'hashBoard' · 빌드 41+) */
  hashBoard?: boolean
  /** 앱이 '#' 알약을 입력창 위 떠 있는 유리 알약 줄로 그린다(ack.caps 에 'hashFloat' · 빌드 43+) */
  hashFloat?: boolean
  /** 앱이 머리 검색칸(top.search)을 그린다(ack.caps 에 'search' · 빌드 51+) */
  search?: boolean
}

export interface GlassLayout {
  active: boolean
  /** 웹뷰 위 끝 ~ 앱이 그린 맨 아래 위 크롬(탭 줄을 그리면 탭 알약) 아래 끝 */
  top: number
  /** 웹뷰 위 끝 ~ 머리줄 알약 아래 끝(탭 줄 빼고) — 옛 앱은 top 과 같다 */
  head: number
  bottom: number
  keyboard: number
  caps: GlassCaps
}

export const NO_GLASS_CAPS: GlassCaps = Object.freeze({ tabs: false, floatPair: false, returnKey: false, phrasePanel: false, hashBoard: false, hashFloat: false, search: false })
export const EMPTY_GLASS_LAYOUT: GlassLayout = Object.freeze({ active: false, top: 0, head: 0, bottom: 0, keyboard: 0, caps: NO_GLASS_CAPS })

type LayoutEvent = Extract<GlassEvent, { type: 'layout' }>

/** ack.caps → 능력. 실려 오지 않으면(옛 앱) 앞 값 그대로 */
export function capsFromAck(prev: GlassCaps, caps: unknown): GlassCaps {
  if (!Array.isArray(caps)) return prev
  const tabs = caps.includes(GLASS_CAP_TABS)
  const floatPair = caps.includes(GLASS_CAP_FLOAT_PAIR)
  const returnKey = caps.includes(GLASS_CAP_RETURN_KEY)
  const phrasePanel = caps.includes(GLASS_CAP_PHRASE_PANEL)
  const hashBoard = caps.includes(GLASS_CAP_HASH_BOARD)
  const hashFloat = caps.includes(GLASS_CAP_HASH_FLOAT)
  const search = caps.includes(GLASS_CAP_SEARCH)
  return tabs === prev.tabs && floatPair === !!prev.floatPair && returnKey === !!prev.returnKey && phrasePanel === !!prev.phrasePanel && hashBoard === !!prev.hashBoard && hashFloat === !!prev.hashFloat && search === !!prev.search
    ? prev : { tabs, floatPair, returnKey, phrasePanel, hashBoard, hashFloat, search }
}

/** ack — 판 묶음을 그렸으면(live) active 를 켠다(끄지는 않는다) · caps 기억. 바뀐 게 없으면 prev 그대로 */
export function reduceAck(prev: GlassLayout, caps: unknown, live: boolean): GlassLayout {
  const nextCaps = capsFromAck(prev.caps, caps)
  const active = prev.active || live
  return active === prev.active && nextCaps === prev.caps ? prev : { ...prev, active, caps: nextCaps }
}

/**
 * layout — spec = 지금 앱에 간 맨 위 spec. 그 spec 이 그 칸을 안 그리는데(맨몸 덮개 = 머리 없음 · KPage·덮개 = 입력창·떠 있는 단추 없음) 앱이 0 을 보내면
 * 앞 값 그대로(head 도 top 과 함께). head 가 없으면(옛 앱) top 과 같게 · top 보다 클 수 없다. 바뀐 게 없으면 prev 그대로.
 */
export function reduceLayout(prev: GlassLayout, e: Pick<LayoutEvent, 'top' | 'bottom' | 'keyboard' | 'head'>, spec: GlassMessage | null | undefined, live: boolean): GlassLayout {
  const noTop = !!spec && !!spec.hidden && !spec.top
  const noBottom = !!spec && !spec.composer && !(spec.floating && (spec.floating.center || spec.floating.trailing || spec.floating.pair?.length))
  const keepTop = noTop && e.top === 0
  const top = keepTop ? prev.top : Math.max(0, e.top)
  const head = keepTop ? prev.head : typeof e.head === 'number' && Number.isFinite(e.head) ? Math.min(top, Math.max(0, e.head)) : top
  const next: GlassLayout = {
    active: live,
    top,
    head,
    bottom: noBottom && e.bottom === 0 ? prev.bottom : Math.max(0, e.bottom),
    keyboard: Math.max(0, e.keyboard),
    caps: prev.caps,
  }
  const same = next.active === prev.active && next.top === prev.top && next.head === prev.head && next.bottom === prev.bottom && next.keyboard === prev.keyboard
  return same ? prev : next
}

/**
 * 이 화면이 비울 위 자리.
 *  · 탭을 안 보낸 화면 = head(머리줄 아래 끝) — 탭 없는 판만 있으면 head = top 이라 예전과 같고, 위에 탭 판이 떠 있어도 밑 화면(채팅방)이 들썩이지 않는다.
 *  · 탭을 보낸 화면 + 옛 앱 = top(탭 안 그림 → 웹 줄).
 *  · 탭을 보낸 화면 + 새 앱 = 탭 알약 아래 끝. 앱이 아직 탭을 안 그렸거나(판을 막 연 첫 왕복) 탭 없는 덮개가 위에 있으면 head + 10 + 36 으로 본다(본문이 튀지 않게).
 */
export function glassTopFor(l: GlassLayout, ownTabs: boolean): number {
  if (!ownTabs) return l.head
  if (!l.caps.tabs || l.top > l.head) return l.top
  return l.head > 0 ? l.head + GLASS_TAB_GAP + GLASS_TAB_HEIGHT : l.top
}
