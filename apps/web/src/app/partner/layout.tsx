import type { Metadata } from 'next';

// 플래너 판매 제휴(261214) — 제휴 업체 관리자 판매 현황(읽기만). 검색에 안 잡히게
export const metadata: Metadata = {
  title: '프리티풀 제휴 판매 현황',
  robots: { index: false, follow: false },
  formatDetection: { telephone: false },
};

export default function PartnerLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      <link rel="stylesheet" href="https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/dist/web/variable/pretendardvariable-dynamic-subset.min.css" />
      {children}
    </>
  );
}
