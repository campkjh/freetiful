/**
 * 워크스페이스 바로가기 주소(사내 채팅 글 안) — 서버 알림(apps/api … workspace-notify.ts)이 글 끝 줄에 넣는다.
 * 말풍선은 그 줄을 숨기고 [바로가기] 단추로 그린다(MessageRow) · 누르면 앱 안에서 /chat?office=workspace&… 로(WorkspaceScreen 딥링크).
 * 서버 짝 = apps/api/src/office-chat/lib/ws-link.ts(같은 꼴).
 */
export const WS_LINK_RX = /https?:\/\/[^\s/]+\/chat\?office=workspace&[^\s]+/

/** 글 안 첫 바로가기 — { text: 주소 줄을 뺀 글, head: 그 첫 줄(누가 무엇을), rest: 나머지(경로), path: 앱 안 경로 } · 없으면 null */
export function wsLinkOf(body: string | null | undefined): { text: string; head: string; rest: string; path: string } | null {
  if (!body) return null
  const m = body.match(WS_LINK_RX)
  if (!m) return null
  let path: string
  try {
    const u = new URL(m[0])
    path = `${u.pathname}${u.search}`
  } catch {
    return null
  }
  const text = body.replace(new RegExp(WS_LINK_RX.source, 'g'), '').replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim()
  const cut = text.indexOf('\n')
  return { text, head: cut < 0 ? text : text.slice(0, cut), rest: cut < 0 ? '' : text.slice(cut + 1).trim(), path }
}
