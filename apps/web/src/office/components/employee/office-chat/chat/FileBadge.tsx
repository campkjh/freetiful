'use client'

/** 카톡식 파일 표지(색 칸 + 짧은 글자 PDF·XLS·PPT·DOC·HWP·ZIP …) — 말풍선·모아 보기·채팅 정리·미리보기 카드 공용. 가벼운 file-kind 만 부른다. */
import { fileBadgeOf } from '@/office/lib/office-chat/file-kind'

export function FileBadge({ name, mime, size = 40, radius }: { name: string; mime?: string; size?: number; radius?: number }) {
  const b = fileBadgeOf(name, mime)
  return (
    <span aria-hidden style={{ width: size, height: size, borderRadius: radius ?? Math.round(size * 0.28), background: b.color, color: '#FFFFFF', flexShrink: 0, position: 'relative',
      display: 'flex', alignItems: 'flex-end', justifyContent: 'center', paddingBottom: Math.round(size * 0.16), overflow: 'hidden' }}>
      {/* 접힌 모서리 */}
      <span style={{ position: 'absolute', right: 0, top: 0, width: size * 0.3, height: size * 0.3, background: 'rgba(255,255,255,.32)', borderBottomLeftRadius: size * 0.1 }} />
      <span style={{ fontSize: Math.max(8, Math.round(size * (b.text.length > 3 ? 0.22 : 0.26))), fontWeight: 700, letterSpacing: 0, lineHeight: 1 }}>{b.text}</span>
    </span>
  )
}

