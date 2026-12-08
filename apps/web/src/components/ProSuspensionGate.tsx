'use client';

/**
 * 거래 정지 안내 팝업(261208 사장 '노유재 사회자 정지 — 악의적인 직거래 이용으로 인한 거래정지 및 패널티 팝업').
 *  · 로그인한 사람의 /users/me/standing 을 보고 정지(pro_profiles.status = suspended)면 앱을 열 때마다 띄운다.
 *    (계정 차단 isBanned 는 로그인 자체가 막혀 팝업을 못 본다 — 그래서 정지는 '프로필 정지 + 사유(users.banReason)'로 한다)
 *  · 닫아도 30분 넘게 나갔다 돌아오면 다시 띄운다. 풀 수 있는 건 운영자(어드민 사회자 상태)뿐.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { apiClient } from '@/lib/api/client';
import { useAuthStore } from '@/lib/store/auth.store';
import { useBodyScrollLock } from '@/lib/hooks/useBodyScrollLock';

type Standing = { suspended: boolean; reason: string | null; since: string | null; blockedCount: number };

const RECHECK_MS = 30 * 60 * 1000;

const dateText = (v: string | null) => {
  if (!v) return null;
  const d = new Date(v);
  if (Number.isNaN(d.getTime())) return null;
  return `${d.getFullYear()}.${String(d.getMonth() + 1).padStart(2, '0')}.${String(d.getDate()).padStart(2, '0')}`;
};

export default function ProSuspensionGate() {
  const router = useRouter();
  const userId = useAuthStore((s) => s.user?.id || null);
  const [standing, setStanding] = useState<Standing | null>(null);
  const [open, setOpen] = useState(false);
  const [closing, setClosing] = useState(false);
  const lastCheck = useRef(0);
  useBodyScrollLock(open);

  const check = useCallback(async () => {
    if (!userId) return;
    lastCheck.current = Date.now();
    try {
      const { data } = await apiClient.get<Standing>('/api/v1/users/me/standing');
      setStanding(data);
      if (data?.suspended) { setClosing(false); setOpen(true); }
    } catch { /* 오프라인·옛 서버 — 다음에 다시 본다 */ }
  }, [userId]);

  useEffect(() => {
    setOpen(false);
    setStanding(null);
    // 일반 모드로 바꿔 쓰는 사회자도 있어 역할로 거르지 않는다(가벼운 조회 한 번)
    if (!userId) return;
    void check();
    const onVisible = () => {
      if (document.visibilityState === 'visible' && Date.now() - lastCheck.current > RECHECK_MS) void check();
    };
    document.addEventListener('visibilitychange', onVisible);
    return () => document.removeEventListener('visibilitychange', onVisible);
  }, [userId, check]);

  if (!open || !standing?.suspended) return null;
  const close = () => {
    setClosing(true);
    window.setTimeout(() => { setOpen(false); setClosing(false); }, 230);
  };
  const since = dateText(standing.since);
  const rows: Array<[string, string]> = [
    ['사유', standing.reason || '운영 정책 위반'],
    ...(since ? [['정지일', since] as [string, string]] : []),
    ['조치', '프로필 노출 중지 · 새 요청·견적·결제 중지 · 채팅 메시지 전송 중지'],
    ['패널티', '정지 해제 전까지 모든 거래 불가 · 직거래로 생긴 손해는 이용약관 제13조에 따라 배상 책임이 있을 수 있어요'],
  ];

  return (
    <div className={`ft-scrim ft-sheet-scrim${closing ? ' out' : ''}`} style={{ zIndex: 950 }}>
      <div className="ft-sheet" role="alertdialog" aria-modal="true" aria-labelledby="pro-suspend-title">
        <div className="ft-grab" />
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/icons/chat-notice/warning.svg" alt="" width={28} height={28} style={{ flex: 'none' }} />
          <h2 id="pro-suspend-title" className="ft-title">거래가 정지되었어요</h2>
        </div>
        <p className="ft-desc">이용약관 위반이 확인되어 프리티풀에서의 거래가 정지되었어요.</p>
        <div style={{ marginTop: 16, borderRadius: 16, background: '#F9FAFB', padding: '6px 16px' }}>
          {rows.map(([k, v], i) => (
            <div key={k} style={{ display: 'flex', gap: 12, padding: '10px 0', borderTop: i ? '1px solid #F2F4F6' : 0, fontSize: 14.5, lineHeight: 1.5, letterSpacing: '-0.2px' }}>
              <span style={{ flex: 'none', width: 44, color: '#8B95A1', fontWeight: 600 }}>{k}</span>
              <span style={{ flex: 1, minWidth: 0, color: k === '사유' || k === '패널티' ? '#E42939' : '#333D4B', fontWeight: k === '사유' ? 700 : 500, wordBreak: 'keep-all' }}>{v}</span>
            </div>
          ))}
        </div>
        <p style={{ margin: '12px 2px 0', fontSize: 13, lineHeight: 1.5, color: '#8B95A1', letterSpacing: '-0.2px', wordBreak: 'keep-all' }}>
          이용약관 제12조(금지행위) · 제13조(이용제한 및 손해배상). 이의가 있으면 고객센터로 소명해 주세요.
        </p>
        <div className="ft-actions" style={{ marginTop: 20 }}>
          <button type="button" className="ft-btn secondary" onClick={() => { close(); router.push('/my/support'); }}>고객센터 문의</button>
          <button type="button" className="ft-btn primary" onClick={close}>확인</button>
        </div>
      </div>
    </div>
  );
}
