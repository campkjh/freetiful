import type { Metadata } from 'next';
import { Suspense } from 'react';
import LinkPay from './LinkPay';

const apiBase = () => (process.env.NEXT_PUBLIC_API_URL || process.env.API_URL || '').replace(/\/+$/, '').replace(/\/api\/v1$/, '').replace(/\/api$/, '');

/** 카톡 미리보기에 무엇을 얼마 결제하는지 보이게. 못 읽으면 그냥 '프리티풀 결제' */
export async function generateMetadata({ params }: { params: { code: string } }): Promise<Metadata> {
  let title = '프리티풀 결제', description = '프리티풀에서 보낸 결제 링크예요.';
  try {
    const res = await fetch(`${apiBase()}/api/v1/pay-links/${encodeURIComponent(params.code)}`, { cache: 'no-store', signal: AbortSignal.timeout(2500) });
    if (res.ok) {
      const l = await res.json();
      title = `${l.title} ${Number(l.amount).toLocaleString('ko-KR')}원`;
      if (l.state !== 'open') description = '프리티풀 결제 내역이에요.';
    }
  } catch { /* 미리보기만 못 만든다 */ }
  return { title, description, robots: { index: false, follow: false }, openGraph: { title, description, siteName: '프리티풀', locale: 'ko_KR', type: 'website' } };
}

/** 결제 링크(261226 사장 '수강료나 뭐 등등 이제 결제페이지를 만들 수 있게끔') — 어드민이 만들어 보낸 링크를 고객이 연다 */
export default function PayLinkPage({ params }: { params: { code: string } }) {
  return (
    <Suspense fallback={null}>
      <LinkPay code={params.code} clientKey={process.env.NEXT_PUBLIC_TOSS_CLIENT_KEY || process.env.TOSS_CLIENT_KEY || ''} />
    </Suspense>
  );
}
