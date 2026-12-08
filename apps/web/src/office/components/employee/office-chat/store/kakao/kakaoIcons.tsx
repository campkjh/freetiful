'use client'

/**
 * 카톡 아이폰판 아이콘 자리(말풍선 메뉴 오른쪽 · 서랍 · 설정 머리).
 * 261204 사장 "너가 그린건데 그리지말고 토스 흑백 아이콘으로 대체해줘" → 직접 그린 선 아이콘을 걷고 **토스 mono(TossIcon)** 로만 그린다.
 * 부르는 쪽 이름(KIconName)은 그대로 두고 여기서 토스 이름으로 바꾼다(stroke 는 이제 안 씀 — 예전 호출 그대로 받기만).
 */
import type { CSSProperties } from 'react'
import { TossIcon, type TossIconName } from '../../TossIcon'

export type KIconName =
  | 'copy' | 'reply' | 'notice' | 'trash' | 'edit' | 'close' | 'back' | 'search' | 'menu' | 'bell' | 'bellOff' | 'gear' | 'plus' | 'person'
  | 'check' | 'camera' | 'chevron' | 'photo' | 'note' | 'lock' | 'exit' | 'emojiPlus'

const TOSS_OF: Record<KIconName, TossIconName> = {
  copy: 'copy', reply: 'enterRight', notice: 'loudspeaker', trash: 'bin', edit: 'pencil', close: 'close', back: 'back', search: 'search',
  menu: 'menu', bell: 'alarm', bellOff: 'alarmOff', gear: 'setting', plus: 'plus', person: 'user', check: 'check', camera: 'camera',
  chevron: 'arrowRight', photo: 'picture', note: 'memo', lock: 'lock', exit: 'exit', emojiPlus: 'emoji',
}

// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function KIcon({ name, size = 22, stroke, style }: { name: KIconName; size?: number; stroke?: number; style?: CSSProperties }) {
  return <TossIcon name={TOSS_OF[name]} size={size} style={style} />
}
