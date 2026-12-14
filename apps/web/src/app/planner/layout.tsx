import type { Metadata } from 'next';

// 플래너 판매 제휴(261214) — 플래너 개인 견적 화면. 검색에 안 잡히게 · iOS 번호 자동 밑줄 끔
export const metadata: Metadata = {
  title: '프리티풀 플래너 견적',
  robots: { index: false, follow: false },
  formatDetection: { telephone: false },
};

export default function PlannerLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      <link rel="stylesheet" href="https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/dist/web/variable/pretendardvariable-dynamic-subset.min.css" />
      {children}
    </>
  );
}
