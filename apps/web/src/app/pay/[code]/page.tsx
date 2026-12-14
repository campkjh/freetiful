import { Suspense } from 'react';
import PayClient from './PayClient';

/** 고객 결제(플래너가 보낸 견적 링크, 261214) — 토스 클라이언트 키는 서버에서 넘긴다(일반 결제 /pros/[id]/checkout 과 같은 방식) */
export default function SalesPayPage({ params }: { params: { code: string } }) {
  return (
    <Suspense fallback={null}>
      <PayClient code={params.code} clientKey={process.env.NEXT_PUBLIC_TOSS_CLIENT_KEY || process.env.TOSS_CLIENT_KEY || ''} />
    </Suspense>
  );
}
