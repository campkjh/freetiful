'use client'

/**
 * 인라인 네이티브 유리(InlineGlass · 앱 다리 onelineInlineGlass)가 있는지 — iOS 앱이면 true(원라인 lib/native-glass/inline.ts 그대로).
 * 웹 단추 모양을 앱 유리 자리에 맞출 때만 쓴다(예: 스케줄 머리 알약 묶음 → 유리 동그라미 셋). 실제로 앱이 그릴지는 다리가 ack 한 뒤 정한다(옛 앱은 웹 단추 그대로).
 */
import { useSyncExternalStore } from 'react'

const subscribe = () => () => {}
const snapshot = () => !!(window as Window & { webkit?: { messageHandlers?: { onelineInlineGlass?: unknown } } }).webkit?.messageHandlers?.onelineInlineGlass
const serverSnapshot = () => false

export function useInlineGlassBridge(): boolean {
  return useSyncExternalStore(subscribe, snapshot, serverSnapshot)
}
