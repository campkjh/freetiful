import { Suspense } from 'react';
import type { Viewport } from 'next';

/**
 * 어드민 묶음 서버 레이아웃 — viewport 만 따로 준다(admin/layout.tsx 는 'use client' 라 거기선 export 못 함).
 * theme-color = 어드민 바탕색(#F9F9FA, 261225 어드민 3.0 · 261005 사장 '모바일은 헤더를 백그라운드 색상으로') —
 * 루트엔 theme-color 메타가 없어(루트 metadata.themeColor 는 Next 14 가 무시한다) 아이폰 사파리 상태바·아래 툴바가
 * 파랗게(manifest theme_color #3180F7) 칠해져 옅은 머리 위에 파란 띠가 졌다. 나머지 viewport 값(width·viewportFit 등)은 루트 것을 물려받는다.
 */
export const viewport: Viewport = {
  themeColor: '#F9F9FA',
};

/**
 * 어드민은 고른 거르기 · 열어 둔 상세(?open=)를 useSearchParams 로 읽는다 → 정적 빌드에는 Suspense 경계가 꼭 있어야 한다
 * (없으면 개발 서버 · 타입 검사는 멀쩡한데 next build 만 'missing-suspense-with-csr-bailout' 로 실패한다).
 * 어드민 내용은 어차피 로그인한 브라우저에서만 그려지니 처음 화면은 바탕색만 보낸다.
 */
export default function AdminGroupLayout({ children }: { children: React.ReactNode }) {
  return <Suspense fallback={<div style={{ minHeight: '100dvh', background: '#F9F9FA' }} />}>{children}</Suspense>;
}
