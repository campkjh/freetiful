'use client';

/**
 * 거래 정지 안내 팝업(261208 사장 '노유재 사회자 정지 — 악의적인 직거래 이용으로 인한 거래정지 및 패널티 팝업').
 *  · 로그인한 사람의 /users/me/standing 을 보고 정지(pro_profiles.status = suspended)면 앱을 열 때마다 띄운다.
 *    (계정 차단 isBanned 는 로그인 자체가 막혀 팝업을 못 본다 — 그래서 정지는 '프로필 정지 + 사유(users.banReason)'로 한다)
 *  · 닫아도 30분 넘게 나갔다 돌아오면 다시 띄운다. 풀 수 있는 건 운영자(어드민 사회자 상태)뿐.
 *  · 경고(261208 사장 '정지 풀어 주는데 경고문 알럿은 확실하게'): 정지가 풀린 뒤 standing.warning 이 오면 경고 팝업.
 *    바깥을 눌러도 안 닫히고, '확인했어요' 체크 → 버튼으로만 닫힌다. 확인은 서버(pro.warn.ack)에 남아 그때까지 앱을 열 때마다 뜬다.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { apiClient } from '@/lib/api/client';
import { useAuthStore } from '@/lib/store/auth.store';
import { useBodyScrollLock } from '@/lib/hooks/useBodyScrollLock';

type Warning = { id: string; reason: string; since: string; suspendedAt: string | null; count: number };
type Standing = { suspended: boolean; reason: string | null; since: string | null; blockedCount: number; warning?: Warning | null };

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
  const [agree, setAgree] = useState(false);
  const [acking, setAcking] = useState(false);
  const acked = useRef<string | null>(null);
  const lastCheck = useRef(0);
  useBodyScrollLock(open);

  const check = useCallback(async () => {
    if (!userId) return;
    lastCheck.current = Date.now();
    try {
      const { data } = await apiClient.get<Standing>('/api/v1/users/me/standing');
      setStanding(data);
      if (data?.suspended) { setClosing(false); setOpen(true); }
      else if (data?.warning && acked.current !== data.warning.id) { setClosing(false); setAgree(false); setOpen(true); }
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

  const warning = !standing?.suspended ? standing?.warning ?? null : null;
  if (!open || (!standing?.suspended && !warning)) return null;
  const close = () => {
    setClosing(true);
    window.setTimeout(() => { setOpen(false); setClosing(false); }, 230);
  };

  if (warning) {
    const ack = async () => {
      if (!agree || acking) return;
      setAcking(true);
      try {
        await apiClient.post('/api/v1/users/me/standing/ack-warning');
        acked.current = warning.id;
        close();
      } catch {
        // 기록이 안 남았으면 닫지 않는다 — 확인이 서버에 남아야 다음에 안 뜬다
      } finally { setAcking(false); }
    };
    const suspendedAt = dateText(warning.suspendedAt);
    const warnRows: Array<[string, string]> = [
      ['사유', warning.reason],
      ...(suspendedAt ? [['조치', `${suspendedAt} 거래 정지 → 운영 검토 후 해제`] as [string, string]] : []),
      ['경고', `경고 ${warning.count}회 · 계정에 기록으로 남아요`],
      ['금지', '전화번호·SNS·카톡 아이디 공유, 외부 연락·직거래 유도, 개인 계좌 안내'],
      ['다시 하면', '경고 없이 영구 거래 정지 · 직거래로 생긴 손해는 이용약관 제13조에 따라 배상 청구'],
    ];
    return (
      <div className={`ft-scrim ft-sheet-scrim${closing ? ' out' : ''}`} style={{ zIndex: 950 }}>
        <div className="ft-sheet" role="alertdialog" aria-modal="true" aria-labelledby="pro-warn-title" aria-describedby="pro-warn-desc">
          <div className="ft-grab" />
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/icons/chat-notice/warning.svg" alt="" width={28} height={28} style={{ flex: 'none' }} />
            <h2 id="pro-warn-title" className="ft-title">마지막 경고예요</h2>
          </div>
          <p id="pro-warn-desc" className="ft-desc">거래 정지는 풀렸지만, 같은 일이 다시 확인되면 바로 영구 정지돼요.</p>
          <div style={{ marginTop: 16, borderRadius: 16, background: '#FFF4F4', padding: '6px 16px' }}>
            {warnRows.map(([k, v], i) => (
              <div key={k} style={{ display: 'flex', gap: 12, padding: '10px 0', borderTop: i ? '1px solid #FBE3E4' : 0, fontSize: 14.5, lineHeight: 1.5, letterSpacing: '-0.2px' }}>
                <span style={{ flex: 'none', width: 58, color: '#B4373E', fontWeight: 600 }}>{k}</span>
                <span style={{ flex: 1, minWidth: 0, color: k === '사유' || k === '다시 하면' ? '#C9252D' : '#333D4B', fontWeight: k === '사유' || k === '다시 하면' ? 700 : 500, wordBreak: 'keep-all' }}>{v}</span>
              </div>
            ))}
          </div>
          <label style={{ marginTop: 14, display: 'flex', alignItems: 'flex-start', gap: 10, padding: '12px 14px', borderRadius: 14, background: '#F9FAFB', cursor: 'pointer' }}>
            <input type="checkbox" checked={agree} onChange={(e) => setAgree(e.target.checked)} style={{ flex: 'none', width: 22, height: 22, marginTop: 1, accentColor: '#C9252D' }} />
            <span style={{ fontSize: 14.5, lineHeight: 1.5, color: '#191F28', fontWeight: 600, letterSpacing: '-0.2px', wordBreak: 'keep-all' }}>
              경고 내용을 확인했고, 다시 어기면 영구 정지된다는 데 동의해요
            </span>
          </label>
          <div className="ft-actions" style={{ marginTop: 16 }}>
            <button type="button" className="ft-btn primary" onClick={ack} disabled={!agree || acking} style={!agree || acking ? { opacity: 0.4 } : undefined}>
              {acking ? '기록하는 중…' : '확인했어요'}
            </button>
          </div>
        </div>
      </div>
    );
  }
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
