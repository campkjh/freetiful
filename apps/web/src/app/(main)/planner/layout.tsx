import type { Metadata } from 'next';

// 플래너(제휴 웨딩플래너 계정, 261214) — 견적서 쓰기 · 초대 링크. 검색에 안 잡히게 · iOS 번호 자동 밑줄 끔
export const metadata: Metadata = {
  title: '프리티풀 플래너',
  robots: { index: false, follow: false },
  formatDetection: { telephone: false },
};

export default function PlannerLayout({ children }: { children: React.ReactNode }) {
  return children;
}
