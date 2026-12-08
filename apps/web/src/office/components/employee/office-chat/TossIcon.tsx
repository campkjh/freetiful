import type { CSSProperties } from 'react'
import { TOSS_ICONS, type TossIconName } from './tossIconData'

export type { TossIconName }

/** 사장 첨부 토스 mono 아이콘 — 색은 color(기본 currentColor). */
export function TossIcon({ name, size = 24, color, className, style, title }: {
  name: TossIconName; size?: number; color?: string; className?: string; style?: CSSProperties; title?: string
}) {
  const icon = TOSS_ICONS[name]
  return (
    <svg
      viewBox={icon.vb} width={size} height={size} fill="none" className={className}
      style={{ flexShrink: 0, display: 'block', color: color ?? 'currentColor', ...style }}
      aria-hidden={title ? undefined : true} role={title ? 'img' : undefined} aria-label={title}
      dangerouslySetInnerHTML={{ __html: icon.d }}
    />
  )
}

/** 네이티브 유리 단추용 — 색을 박은 단독 SVG 문자열(px 크기). */
export function tossIconSvg(name: TossIconName, color: string, px = 72): string {
  const icon = TOSS_ICONS[name]
  const body = icon.d.replace(/currentColor/g, color)
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="${icon.vb}" fill="none">${body}</svg>`
}

/**
 * 새 그룹 채팅 — 말풍선 + 오른쪽 위 '+'를 **한 장 SVG** 로(261202 톡방 머리 네이티브 유리: 인라인 유리는 단추 안 첫 svg 만 복제한다).
 * '+' 자리는 말풍선을 동그랗게 비워 둔다(마스크 · 같은 모양이라 id 가 겹쳐도 같다).
 */
export function TossChatPlusIcon({ size = 22 }: { size?: number }) {
  return (
    <svg viewBox="0 0 24 24" width={size} height={size} fill="none" aria-hidden style={{ flexShrink: 0, display: 'block' }}>
      <defs>
        <mask id="toss-chat-plus-cut" maskUnits="userSpaceOnUse" x="0" y="0" width="24" height="24">
          <rect width="24" height="24" fill="#fff" />
          <circle cx="19.2" cy="4.8" r="6" fill="#000" />
        </mask>
      </defs>
      <g mask="url(#toss-chat-plus-cut)"><g transform="translate(0 2.4) scale(0.86)" dangerouslySetInnerHTML={{ __html: TOSS_ICONS.chat.d }} /></g>
      <g transform="translate(13.63 -0.77) scale(0.46)" dangerouslySetInnerHTML={{ __html: TOSS_ICONS.plus.d }} />
    </svg>
  )
}
