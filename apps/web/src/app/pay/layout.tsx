import type { Metadata } from 'next';

// 플래너 판매 제휴(261214) — 고객 결제 화면(플래너가 보낸 견적 링크). 검색에 안 잡히게 · iOS 번호 자동 밑줄 끔
export const metadata: Metadata = {
  title: '프리티풀 결혼식 사회자 견적서',
  description: '웨딩플래너가 보내 드린 프리티풀 전문사회자 견적이에요.',
  robots: { index: false, follow: false },
  formatDetection: { telephone: false },
};

export default function PayLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      <link rel="stylesheet" href="https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/dist/web/variable/pretendardvariable-dynamic-subset.min.css" />
      {children}
    </>
  );
}
