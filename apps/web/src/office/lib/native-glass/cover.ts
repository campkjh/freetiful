/**
 * 채팅 입력칸 덮개 규칙 — 채팅방 위에 덮개가 **하나라도** 떠 있으면 입력칸을 숨긴다(261116 사장: "채팅 부분에 모달이 나올 때 채팅인풋이 사라져야 하는데").
 * 순수 함수(시험 = ./cover.test.ts). 채팅방은 덮개 상태를 세어 여기 한 곳에 묻는다 — 덮개마다 따로 땜질하지 않는다.
 *
 * 덮개 = 아래에서 올라오는 시트(KSheet: + · 파일 · AI 묻기 · AI 정리 · 날짜 · 공감 · 책갈피 · 잠금 풀기 · 새 방 · 삭제 확인 · 캡처 미리보기)
 *      · 전체 화면 판(KPage: 서랍 · 채팅 정리 · 메시지 예약 · 예약 목록 · 선택 복사 · 파일 미리보기) · 길게 누르기 메뉴 · 사진/동영상 크게 보기.
 * 덮개가 아닌 것 = 입력칸과 한 몸인 조각(키보드 자리 판 GIPHY·맞춤법·번역 · '#' 카테고리 메뉴 · '@' 멘션 목록) — 입력칸이 있어야 쓰는 것들이다.
 * 검색·캡처 고르기는 웹이 입력 줄 자리를 제 줄로 바꿔 그리는 것(webOverride)이라 역시 덮개가 아니다.
 *
 * 앱(iOS 유리 — 계약 ./contract.ts): 네이티브 입력창은 웹뷰 **위** 층이라, 웹 시트의 z-index 가 아무리 높아도 덮지 못한다.
 *   예전엔 시트·메뉴 동안 dim(45% 어둡게)만 보내, 자기 유리 spec 이 없는 KSheet·메뉴 위에 입력창이 어둡게 그대로 그려졌다(이번 신고).
 *   → 방 판 = **평소 spec + hidden**(W1 — 앱이 hidden 판에서도 '보였다면 그릴 자리'를 layout 으로 알려 줘 닫히는 프레임에 여백이 맞다).
 *   앱은 hidden 이면 입력창을 거두고 키보드를 내리되 글·답장 칸은 그대로 둔다(NativeGlassChrome apply · GlassComposerView setShown) → 닫히면 쓰던 글 그대로.
 *   hidden 동안엔 setText·focus 토큰을 싣지 않는다 — 앱이 숨긴 채 토큰을 '본 것'으로 써 버리면 닫힌 뒤 글 넣기·키보드 올림이 먹지 않는다(리뷰 O).
 *   KPage·사진 보기처럼 제 유리 판을 쌓는 덮개는 그 판이 맨 위라 이 값이 앱에 가지 않지만, 판이 구워지는 사이·닫히는 사이에도 입력창이 비치지 않게 같이 숨긴다.
 * 웹(안드·PC·사파리): 입력 줄을 투명 + 누름 없음 + aria-hidden 으로(자리는 그대로 — 목록 아래 여백이 들썩이지 않게). display·visibility 로 숨기지 않는다 —
 *   시트가 닫히는 중(스르르 280ms)에 '툴바 써보기'·서랍 '@멘션'·메뉴 '답장'이 입력칸에 focus() 를 거는데 visibility:hidden 칸은 포커스를 못 받는다.
 *   키보드 자리 판(GIPHY·맞춤법·번역)은 숨기지 않는다 — 판(화면 아래 최대 58%)까지 걷으면 그 자리가 빈 배경으로 남았다(검토). 판은 덮개 막 아래라 눌리지 않는다.
 *   덮개가 열리는 **순간** 방 안 포커스(입력칸·검색칸)를 한 번 내린다 — 안드 WebView 는 키보드가 떠도 뷰포트가 안 줄어 fixed 시트 아래가 키보드 뒤로 숨는다.
 *   키보드가 내려가면 판·목록 여백이 바뀌어 말풍선이 내려간다 → 말풍선에 붙어 뜨는 꾹 메뉴는 그 자리를 따라 다시 잰다(followAnchor · 바 단체방은 판 크기 효과).
 */

/** 열린 덮개 수 — 값이 있으면(참이면) 하나 */
export function countChatCovers(covers: readonly unknown[]): number {
  let n = 0
  for (const c of covers) if (c) n += 1
  return n
}

export interface ChatComposerChrome {
  /** 덮개가 하나 이상 떠 있다 */
  covered: boolean
  /** 앱에 보낼 방 판에 hidden 을 얹는다(덮개 또는 웹이 입력 줄을 대신 그리는 판) */
  glassHidden: boolean
  /** 앱 판에 setText·focus 토큰을 실어도 된다(앱 입력창이 보일 때만) */
  tokens: boolean
  /** 웹 입력 줄(입력칸·도구줄·카테고리/멘션 목록)을 투명·누름 없음으로 — 키보드 자리 판(GIPHY·맞춤법·번역)은 그대로 둔다 */
  webHidden: boolean
}

/**
 * 덮개 수 + 웹이 입력 줄을 대신 그리는가(검색·이모지/맞춤법/번역 판·캡처 고르기) → 입력칸을 어떻게 그릴지.
 * dim 은 더 쓰지 않는다 — 어둡게 한 입력창도 시트 위에 그려지기는 마찬가지라서(이번 신고).
 */
export function chatComposerChrome(coverCount: number, webOverride: boolean): ChatComposerChrome {
  const covered = coverCount > 0
  return {
    covered,
    glassHidden: covered || webOverride,
    tokens: !covered && !webOverride,
    webHidden: covered,
  }
}

/**
 * 덮개가 열리는 순간 방 안 포커스를 내린다 — root(채팅방 판) 안에 있는 것만(입력칸·검색칸). 덮개는 body 포털이라 덮개 안 입력칸
 * (새 방 이름 autoFocus 등)은 root 밖 → 건드리지 않는다. 내렸으면 true.
 */
export function blurInside(root: { contains(n: unknown): boolean } | null | undefined, active: unknown): boolean {
  if (!root || !active || typeof (active as { blur?: unknown }).blur !== 'function') return false
  if (!root.contains(active)) return false
  ;(active as { blur(): void }).blur()
  return true
}

/** 웹 입력 줄 숨김 스타일(자리 유지 · 누름 없음 · 짧게 스르르) — 펼치는 곳에서 그대로 쓴다 */
export function coveredComposerStyle(webHidden: boolean): { opacity: number; pointerEvents: 'none' | undefined; transition: string } {
  return { opacity: webHidden ? 0 : 1, pointerEvents: webHidden ? 'none' : undefined, transition: 'opacity .16s ease' }
}

/** followAnchor 가 쓰는 창 — 시험에서 가짜를 넣는다(기본 = window) */
export interface AnchorEnv {
  requestAnimationFrame(cb: () => void): number
  cancelAnimationFrame(id: number): void
  addEventListener(type: 'resize', cb: () => void): void
  removeEventListener(type: 'resize', cb: () => void): void
  visualViewport?: {
    addEventListener(type: 'resize' | 'scroll', cb: () => void): void
    removeEventListener(type: 'resize' | 'scroll', cb: () => void): void
  } | null
  ResizeObserver?: new (cb: () => void) => { observe(el: Element): void; disconnect(): void }
}
interface AnchorEl { readonly isConnected: boolean; getBoundingClientRect(): { top: number; left: number; bottom: number; right: number } }
interface AnchorScroller {
  addEventListener(type: 'scroll', cb: () => void, opts?: { passive?: boolean }): void
  removeEventListener(type: 'scroll', cb: () => void): void
}

/**
 * 덮개(꾹 메뉴)가 떠 있는 동안 누른 말풍선 자리를 따라간다 — 덮개가 열리며 키보드를 내리면(blurInside) 목록 아래 여백·판 높이가 바뀌어
 * 말풍선이 키보드 높이만큼 내려가는데, 메뉴는 연 순간 잰 손가락 자리에 남아 말풍선과 떨어졌다(261116 검토 — 연합 메시지).
 * 창·보이는 칸(visualViewport)·목록 크기(ResizeObserver)·목록 스크롤(높이가 늘면 scrollTop 이 줄며 scroll 이 온다)이 바뀔 때마다
 * 한 프레임에 한 번 다시 재고, 자리가 바뀌었으면 onMove(지금 자리) 를 부른다. 처음 한 번은 바로 잰다(연 사이 이미 움직였을 수 있다).
 * 끊기 함수를 돌려준다(메뉴가 닫히면 부를 것). 말풍선이 DOM 에서 빠지면(방 바뀜) 더 부르지 않는다.
 */
export function followAnchor(
  el: AnchorEl,
  scroller: AnchorScroller | null | undefined,
  onMove: (rect: { top: number; left: number; bottom: number; right: number }) => void,
  env: AnchorEnv | undefined = typeof window === 'undefined' ? undefined : (window as unknown as AnchorEnv),
): () => void {
  if (!env) return () => {}
  let raf = 0
  let lastTop = Number.NaN
  let lastLeft = Number.NaN
  let stopped = false
  const check = () => {
    raf = 0
    if (stopped || !el.isConnected) return
    const r = el.getBoundingClientRect()
    if (Math.abs(r.top - lastTop) < 0.5 && Math.abs(r.left - lastLeft) < 0.5) return
    lastTop = r.top
    lastLeft = r.left
    onMove(r)
  }
  const kick = () => { if (!raf && !stopped) raf = env.requestAnimationFrame(check) }
  const vv = env.visualViewport ?? null
  env.addEventListener('resize', kick)
  vv?.addEventListener('resize', kick)
  vv?.addEventListener('scroll', kick)
  scroller?.addEventListener('scroll', kick, { passive: true })
  const ro = env.ResizeObserver ? new env.ResizeObserver(kick) : null
  if (ro && scroller) ro.observe(scroller as unknown as Element)
  check()
  return () => {
    stopped = true
    if (raf) env.cancelAnimationFrame(raf)
    raf = 0
    env.removeEventListener('resize', kick)
    vv?.removeEventListener('resize', kick)
    vv?.removeEventListener('scroll', kick)
    scroller?.removeEventListener('scroll', kick)
    ro?.disconnect()
  }
}
