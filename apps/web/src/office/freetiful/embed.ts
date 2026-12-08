/**
 * 프리티풀 채팅 탭 안 사내 목록·스케줄은 칩 줄([채팅 | 사내 채팅 | 스케줄]) **아래에 끼워져** 있다 — 원라인처럼 화면 맨 위부터가 아니다.
 * 앱 머리 유리(onelineGlass top · floating)는 늘 상태바 바로 밑·화면 아래에 그려지므로 쓰면 칩 줄을 덮는다(261208).
 * 그래서 이 두 화면은 웹 머리·단추를 그대로 그리고, iOS 앱이면 InlineGlass(onelineInlineGlass)가 그 단추 **제자리에** 네이티브 유리를 얹는다.
 * 화면 맨 위부터 덮는 판(채팅방 · 서랍 하위 판 · 일정 폼 …)은 원라인 그대로 머리 유리를 쓴다.
 */
export const OFFICE_EMBEDDED_UNDER_CHIPS = true
