'use client'

import { useLayoutEffect } from 'react'
import { markScreen } from '@/office/lib/employee/capture-guard'

/** Full chat overlays may sit above a protected page without changing its URL. */
export function useChatSurface(active = true) {
  useLayoutEffect(() => active ? markScreen('chat') : undefined, [active])
}
