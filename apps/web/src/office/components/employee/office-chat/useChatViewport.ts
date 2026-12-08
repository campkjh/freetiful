'use client'

/**
 * 키보드가 뜬 동안 채팅 판을 '보이는 칸'에 맞춘다 — 일반바 단체방(src/app/(bar)/_components/BarChat.tsx useChatViewport)과 **같은 셈**을 옮겼다
 * (그 파일은 내보내지 않아서 — 고칠 땐 둘 다). 요점:
 *  · 키보드 여부 = '이 폭에서 가장 컸던 높이 − vv.height' (offsetTop 을 빼지 않는다 — iOS WKWebView 는 보이는 칸을 아래로 민다)
 *  · 떠 있으면 판을 fixed top = vv.offsetTop · height = vv.height 로 → 입력 줄이 키보드에 붙고 머리가 보인다
 *  · 하드웨어 키보드 보조 막대(offsetTop > 0, 40px 넘게 줄어듦)도 키보드로 본다 · 손가락 확대(scale) 중엔 아니다
 *  · vv 이벤트 안에서 flushSync 로 바로 그린다(한 프레임 늦으면 머리가 깜빡이고 판이 튄다)
 */
import { useEffect, useState } from 'react'
import { flushSync } from 'react-dom'

export type ChatViewport = { kb: boolean; top: number; height: number }

export function useChatViewport(): ChatViewport {
  const [vp, setVp] = useState<ChatViewport>({ kb: false, top: 0, height: 0 })
  useEffect(() => {
    const vv = window.visualViewport
    if (!vv) return
    let base = 0
    let baseW = 0
    const read = (now: boolean) => {
      const w = Math.round(window.innerWidth)
      if (w !== baseW) { baseW = w; base = 0 }
      base = Math.max(base, window.innerHeight, document.documentElement.clientHeight)
      const shrink = base - vv.height
      const kb = vv.scale < 1.05 && (shrink > 120 || (shrink > 40 && vv.offsetTop > 0))
      const top = kb ? Math.max(0, vv.offsetTop) : 0
      const height = kb ? vv.height : 0
      const next = (p: ChatViewport) => (p.kb === kb && Math.abs(p.top - top) < 0.5 && Math.abs(p.height - height) < 0.5 ? p : { kb, top, height })
      if (now) flushSync(() => setVp(next))
      else setVp(next)
    }
    const onChange = () => read(true)
    const first = requestAnimationFrame(() => read(false))
    vv.addEventListener('resize', onChange)
    vv.addEventListener('scroll', onChange)
    window.addEventListener('resize', onChange)
    return () => {
      cancelAnimationFrame(first)
      vv.removeEventListener('resize', onChange)
      vv.removeEventListener('scroll', onChange)
      window.removeEventListener('resize', onChange)
    }
  }, [])
  return vp
}
