'use client'

/**
 * 대화상대 프로필(사내 채팅) — 1:1 대화(00390 · 2026-11-23 사장 "사내 채팅 이거 갠톡도 되게끔 해줘")의 두 번째·세 번째 입구.
 * 사내 채팅 **단체방** 서랍 '대화상대' 줄 · 말풍선 아바타를 누르면 뜬다(1:1·나와의 채팅·features.dm=false 면 안 뜬다 — 부르는 쪽이 거른다).
 * 261204 사장 화면녹화 "완전 똑같이" → 아래 시트를 걷고 카톡 친구 프로필 화면 그대로(KakaoProfile · 전체 화면 · 아래에서 올라옴).
 * 칸 = [1:1 채팅] · [멘션](onMention 이 있을 때만) · 이름 밑 = 로그인 아이디.
 */
import type { OfficeMember } from '@/office/lib/office-chat/contract'
import { KakaoProfile, type KakaoProfileAction } from './KakaoProfile'

export function ProfileSheet({ member, z = 170, onClose, onDm, onOpen, onMention }: {
  member: OfficeMember
  z?: number
  onClose: () => void
  /** 1:1 방 id 받기(만들거나 있던 방) — null = 못 열었다(알림은 부르는 쪽) 또는 더 나중 누름에 밀렸다 */
  onDm?: () => Promise<string | null>
  /** 받은 방 열기 — 화면이 내려간 뒤. **기다리는 동안 화면을 닫았으면(밀어 내림·X·뒤로·화면 떠남) 부르지 않는다** */
  onOpen?: (roomId: string) => void
  /** 멘션 넣기 — 화면을 닫은 뒤 부른다 */
  onMention?: () => void
}) {
  const name = member.name || member.login || '알 수 없음'
  const actions: KakaoProfileAction[] = []
  if (onDm && onOpen) {
    actions.push({
      key: 'dm', label: '1:1 채팅', icon: 'chat',
      run: async (close, alive) => {
        const id = await onDm()
        if (!alive() || !id) return
        close(() => onOpen(id))
      },
    })
  }
  if (onMention) actions.push({ key: 'mention', label: '멘션', icon: 'userPlus', run: (close) => close(() => window.setTimeout(onMention, 60)) })
  return <KakaoProfile name={name} seed={member.login || member.id} sub={member.login || null} actions={actions} z={z} onClose={onClose} />
}
