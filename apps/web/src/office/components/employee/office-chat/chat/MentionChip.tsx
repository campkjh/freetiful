'use client'

/**
 * 사내 채팅 **태그(언급)** 화면 조각 — 채팅방(ChatRoom)·방 목록(ChatList)이 한 줄씩 부른다. 규칙 = lib/office-chat/mentions.ts.
 * (2026-11-16 사장 "태그(언급) 기능도 추가해줘" — 카톡처럼)
 *  · MentionChip — 입력창 위 떠 있는 유리 알약 '@ 나를 언급한 메시지 N'(‘새 메시지/맨 아래로’ 알약 옆 · 그 칸이 data-glass-keep-focus 라 앱 키보드가 안 내려간다).
 *    누르면 가장 옛 안 읽은 멘션으로(jumpTo) · 다시 누르면 다음 것 · 다 보면 사라진다.
 *  · useMentionHits — 서버가 방을 열 때 준 안 읽은 멘션 + 보는 동안 아래에 쌓인 새 멘션 − 이미 본 것(화면에 들어온 말풍선 = IntersectionObserver · 알약으로 간 것) − 지운 글.
 *    새 멘션은 **따로 모은다**(addFreshMentionHits) — unseen 은 '새 메시지'·맨 아래로에서 바로 비워져 멘션을 보기도 전에 알약이 사라졌다(리뷰).
 *  · MENTION_CHIP_PAD — 알약이 떠 있는 동안 글 목록 아래 여백에 더할 높이(맨 아래에서도 마지막 말풍선·시각을 덮지 않게, 리뷰).
 *  · MENTION_ROW_CLASS — 나를 언급한 남의 말풍선 줄: 왼쪽 파랑 선 + 옅은 파랑 바탕(라이트·나이트 따로).
 *  · MentionBadge — 방 목록 안 읽은 수 옆 '@'.
 */
import { useCallback, useEffect, useMemo, useState, type RefObject } from 'react'
import { addFreshMentionHits, mentionSendFields, pendingMentionHits, type MentionHit } from '@/office/lib/office-chat/mentions'
import { getStoredPlayerId } from '@/office/lib/utils/onesignal'
import type { Msg } from './useRoomFeed'

export const MENTION_ROW_CLASS = 'k-mention-me'
/** 알약 높이(40) + 떠 있는 칸 사이(8) — 알약이 보이는 동안 글 목록 paddingBottom 에 더한다 */
export const MENTION_CHIP_PAD = 48

const MENTION_CSS = `
.ock { --k-mention-tint: rgba(49,130,246,.075); --k-mention-bar: rgba(49,130,246,.6); }
.ock.oc-night { --k-mention-tint: rgba(74,157,255,.11); --k-mention-bar: rgba(74,157,255,.7); }
.ock .${MENTION_ROW_CLASS} { background-image: linear-gradient(90deg, var(--k-mention-tint) 0, var(--k-mention-tint) 45%, rgba(0,0,0,0) 95%); box-shadow: inset 3px 0 0 var(--k-mention-bar); }
`

/**
 * 보낼 때 같이 보낼 칸 — 멘션 id · @전체(mention_all) · 이 기기 OneSignal id(자기 기기만 알림에서 뺀다). 멘션이 없으면 null.
 * room = 대화상대 수·1:1 — 2명 방·1:1 은 mention_all 을 싣지 않고 1:1 은 멘션도 없다(mentions.mentionSendFields · 안 넘기면 종전 그대로).
 */
export function mentionSendExtras(text: string, others: ReadonlyArray<{ id: string; name: string }>, room?: { memberCount?: number; isDm?: boolean }): { mentions: string[]; mention_all?: true; device_onesignal_id?: string } | null {
  const f = mentionSendFields(text, others, room)
  if (!f.mentions.length && !f.mention_all) return null
  let device: string | null = null
  try { device = getStoredPlayerId() } catch { /* 없어도 그만 */ }
  return device ? { ...f, device_onesignal_id: device } : f
}

/** 방 안 안 읽은 멘션(맨 위 주석) */
export function useMentionHits({ serverHits, unseen, me, listRef, loaded, messages, insetTop, insetBottom }: {
  serverHits: readonly MentionHit[]
  /** 아래에 있지 않을 때 새로 온 남의 글(ChatRoom unseen) */
  unseen: readonly Msg[]
  me: string
  listRef: RefObject<HTMLDivElement | null>
  loaded: boolean
  messages: readonly Msg[]
  /** 머리·입력창이 덮는 위·아래 높이 — 그 밑에 깔린 말풍선은 '본 것'이 아니다 */
  insetTop: number
  insetBottom: number
}): { hits: MentionHit[]; consume: (id: string) => void } {
  const [seen, setSeen] = useState<ReadonlySet<string>>(() => new Set())
  // 새 멘션 모으기 — unseen 이 바뀔 때마다 더하기만(비워져도 빼지 않는다). 그리는 중 상태 맞추기(React 권장 꼴 — 효과 없이)
  const [freshAcc, setFreshAcc] = useState<readonly MentionHit[]>([])
  const [lastUnseen, setLastUnseen] = useState<readonly Msg[] | null>(null)
  if (unseen !== lastUnseen) {
    setLastUnseen(unseen)
    const next = addFreshMentionHits(freshAcc, unseen, me)
    if (next !== freshAcc) setFreshAcc(next)
  }
  const fresh = useMemo(() => addFreshMentionHits(freshAcc, unseen, me), [freshAcc, unseen, me])
  // 지운 글은 알약에서 뺀다(서버 hits·모은 것 모두)
  const goneKey = messages.filter((m) => m.deleted).map((m) => m.id).join(',')
  const skip = useMemo(() => (goneKey ? new Set([...seen, ...goneKey.split(',')]) : seen), [seen, goneKey])
  const hits = useMemo(() => pendingMentionHits(serverHits, fresh, skip), [serverHits, fresh, skip])
  const consume = useCallback((id: string) => setSeen((prev) => (prev.has(id) ? prev : new Set(prev).add(id))), [])
  const hitKey = hits.map((h) => h.id).join(',')
  // 글 목록이 바뀔 때(옛 글을 받아 그 글이 새로 그려짐)만 다시 단다 — 폴마다 새 배열이라 배열 자체로 걸면 3초마다 떼고 단다
  const domKey = `${messages.length}:${messages[0]?.id ?? ''}:${messages[messages.length - 1]?.id ?? ''}`
  useEffect(() => {
    const root = listRef.current
    if (!root || !loaded || !hitKey || typeof IntersectionObserver === 'undefined') return
    const io = new IntersectionObserver((entries) => {
      const ids = entries
        .filter((e) => e.isIntersecting && (e.intersectionRatio >= 0.5 || e.intersectionRect.height >= 120))
        .map((e) => (e.target as HTMLElement).dataset.mid)
        .filter((x): x is string => !!x)
      if (ids.length) setSeen((prev) => { const next = new Set(prev); for (const id of ids) next.add(id); return next })
    }, { root, // 아래는 알약 자리까지 덮인 칸으로 친다(알약 밑에 깔린 말풍선은 본 것이 아니다)
 rootMargin: `-${Math.max(0, Math.round(insetTop))}px 0px -${Math.max(0, Math.round(insetBottom)) + MENTION_CHIP_PAD}px 0px`, threshold: [0, 0.25, 0.5, 1] })
    for (const id of hitKey.split(',')) {
      const el = root.querySelector<HTMLElement>(`[data-mid="${id}"]`)
      if (el) io.observe(el)
    }
    return () => io.disconnect()
  }, [hitKey, loaded, domKey, insetTop, insetBottom, listRef])
  return { hits, consume }
}

/** 입력창 위 '@ 나를 언급한 메시지 N' 알약 — 스타일(줄 칠하기)은 늘 그린다 */
export function MentionChip({ count, onJump }: { count: number; onJump: () => void }) {
  return (
    <>
      <style>{MENTION_CSS}</style>
      {count > 0 && (
        <button type="button" className="k-glass k-pop k-press" data-office-mention-chip onClick={onJump} aria-label={`나를 언급한 메시지 ${count}개 — 누르면 그 글로 가요`}
          style={{ pointerEvents: 'auto', maxWidth: '100%', height: 40, borderRadius: 20, border: 0, padding: '0 14px 0 7px', display: 'flex', alignItems: 'center', gap: 8, color: 'var(--k-t1)', cursor: 'pointer' }}>
          <span aria-hidden style={{ width: 26, height: 26, borderRadius: 13, background: 'var(--k-blue)', color: '#FFFFFF', fontSize: 14, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, lineHeight: 1 }}>@</span>
          <span style={{ fontSize: 13.5, fontWeight: 600, whiteSpace: 'nowrap' }}>나를 언급한 메시지</span>
          <span style={{ fontSize: 13.5, fontWeight: 700, color: 'var(--k-blue)', letterSpacing: 0 }}>{count > 99 ? '99+' : count}</span>
        </button>
      )}
    </>
  )
}

/** 방 목록 — 안 읽은 멘션이 있으면 안 읽은 수 옆 '@'(알림 끈 방도 파랑 — 멘션은 알림 끔을 지나간다) */
export function MentionBadge({ n }: { n?: number }) {
  if (!n || n <= 0) return null
  return (
    <span className="k-pop" data-office-mention-badge aria-label={`나를 언급한 글 ${n}개`}
      style={{ width: 20, height: 20, borderRadius: 10, background: 'var(--k-blue)', color: '#FFFFFF', fontSize: 12.5, fontWeight: 700,
        display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, lineHeight: 1 }}>@</span>
  )
}
