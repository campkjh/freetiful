/**
 * 입력창 Enter 판정(사내·가게 채팅 공용 Composer) — 시험 = ./composerKeys.test.ts
 */

/** 한글 조합 중 Enter — isComposing 이 꺼진 채 오는 브라우저(사파리·안드 일부)는 keyCode 229 로 온다(옛 일반바 입력칸 판정) */
export function isImeEnter(e: { isComposing?: boolean; keyCode?: number }): boolean {
  return !!e.isComposing || e.keyCode === 229
}

/**
 * 이 Enter 가 보내기인가 — Shift+Enter = 줄바꿈 · 조합 중 무시.
 * always(가게 채팅 enterSends — 261118 옛 입력칸 그대로) = 폰에서도 보내기 · 아니면 마우스가 있는 화면(PC)만(사내 채팅 — 폰은 줄바꿈).
 */
export function enterSendsNow(
  e: { key: string; shiftKey: boolean; nativeEvent: { isComposing?: boolean; keyCode?: number } },
  always: boolean,
  hover: () => boolean = () => window.matchMedia('(hover: hover)').matches,
): boolean {
  if (e.key !== 'Enter' || e.shiftKey || isImeEnter(e.nativeEvent)) return false
  return always || hover()
}
