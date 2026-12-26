'use client';

import { useEffect, useState } from 'react';
import { SettlementBillActions, SettlementBillCard, type SettlementBillData } from '@/components/settlement/SettlementBill';
import { adminFetch } from './adminFetch';
import { Empty, Modal, Sk } from './ad3/bits';

/** 정산 명세서(빌지) 창 — '정산하기' 뒤 바로 뜨고, 줄의 '빌지'로 다시 연다(261005 사장 '빌지 형태 · 카톡으로 이미지 공유').
 *  사회자도 같은 명세서를 정산 완료 푸시로 받는다(누르면 /my/settlement/:id). */
export function AdminBillModal({ id, fresh, onClose }: { id: string | null; fresh?: boolean; onClose: () => void }) {
  const [bill, setBill] = useState<SettlementBillData | null>(null);
  const [error, setError] = useState(false);

  useEffect(() => {
    if (!id) return;
    let alive = true;
    setBill(null);
    setError(false);
    adminFetch('GET', `/api/v1/admin/settlements/${id}/bill`, undefined, { cache: false })
      .then((d: SettlementBillData) => { if (alive) setBill(d); })
      .catch(() => { if (alive) setError(true); });
    return () => { alive = false; };
  }, [id]);

  return (
    <Modal
      open={!!id}
      onClose={onClose}
      title="정산 명세서"
      sub={fresh ? '정산 완료로 바꿨어요. 사회자에게 알림도 보냈어요' : '이미지로 카카오톡에 보낼 수 있어요'}
      foot={bill && <SettlementBillActions bill={bill} admin />}
    >
      <div className="ad3-bill">
        {error ? <Empty mini plain title="명세서를 불러오지 못했어요" desc="잠시 뒤 다시 열어 주세요" /> : !bill ? <Sk h={480} style={{ maxWidth: 360, margin: '0 auto', borderRadius: 24, background: '#fff' }} /> : <SettlementBillCard bill={bill} />}
      </div>
      {bill?.note && <p className="ad3-c2" style={{ whiteSpace: 'normal' }}>관리자 메모 · {bill.note}</p>}
    </Modal>
  );
}
