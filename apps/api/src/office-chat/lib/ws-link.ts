/**
 * 워크스페이스 바로가기 주소(사내 채팅 글 안) — 서버 알림(workspace-notify.ts)이 글 끝 줄에 넣고, 화면은 그 줄을 숨기고 [바로가기] 단추로 그린다.
 * 폰 알림 본문에서도 뺀다(mention-server). 웹 쪽 짝 = apps/web/src/office/lib/office-chat/ws-link.ts(같은 꼴).
 */
export const WS_LINK_RX = /https?:\/\/[^\s/]+\/chat\?office=workspace&[^\s]+/

/** 글에서 바로가기 주소를 뺀 글(남는 빈 줄 정리) */
export function stripWsLinks(text: string): string {
  return text.replace(new RegExp(WS_LINK_RX.source, 'g'), '').replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim()
}
