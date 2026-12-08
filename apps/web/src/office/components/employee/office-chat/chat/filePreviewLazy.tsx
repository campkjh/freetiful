'use client'

/**
 * 파일 미리보기 판을 **누를 때만** 받는다 — 해석기(fflate · 엑셀/PPT/워드)·pdf.js 가 채팅방 첫 번들에 섞이지 않게.
 * 받는 동안은 아무것도 안 그린다(곧 KPage 가 밀려 들어온다).
 */
import { lazy, Suspense, type ComponentProps } from 'react'

const Inner = lazy(() => import('./FilePreview').then((m) => ({ default: m.FilePreview })))

export function FilePreview(props: ComponentProps<typeof Inner>) {
  return <Suspense fallback={null}><Inner {...props} /></Suspense>
}
