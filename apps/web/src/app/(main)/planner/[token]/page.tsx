'use client';

/**
 * 플래너 초대(261214) — /planner/<초대 링크>. 어드민 › 플래너 판매 › 업체·플래너에서 플래너마다 복사해 업체에 보낸다.
 * 링크를 연 사람이 프리티풀에 로그인(카카오·네이버·이메일)하고 [이 계정으로 시작하기]를 누르면
 * 그 계정이 플래너(role planner)가 되고 /planner(빌지 쓰기)로 간다. 한 링크엔 계정 하나만 붙는다.
 */
import { useEffect, useState } from 'react';
import { useParams, useRouter } from 'next/navigation';
import { useAuthStore } from '@/lib/store/auth.store';
import { rememberAuthReturnTo } from '@/lib/auth/oauth';
import { errMsg, salesApi } from '@/lib/api/sales.api';
import { SalesStyles } from '@/components/sales/salesUi';

export default function PlannerInvitePage() {
  const { token } = useParams<{ token: string }>();
  const router = useRouter();
  const hydrated = useAuthStore((s) => s.hasHydrated);
  const authUser = useAuthStore((s) => s.user);
  const setUser = useAuthStore((s) => s.setUser);
  const [info, setInfo] = useState<{ plannerName: string; partnerName: string; linked: boolean } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    salesApi.invite(token).then(setInfo).catch((e) => setError(errMsg(e, '초대 링크를 다시 확인해 주세요')));
  }, [token]);

  const login = () => {
    rememberAuthReturnTo(`/planner/${token}`);
    window.dispatchEvent(new Event('freetiful:show-login'));
  };

  const claim = async () => {
    if (busy) return;
    setBusy(true);
    try {
      await salesApi.claim(token);
      if (authUser && authUser.role === 'general') setUser({ ...authUser, role: 'planner' } as any);
      router.replace('/planner');
    } catch (e) {
      setError(errMsg(e, '연결하지 못했어요'));
      setBusy(false);
    }
  };

  return (
    <div className="sl-root white">
      <SalesStyles />
      <div className="sl-page sl-center" style={{ paddingTop: 96 }}>
        {error && !info ? (
          <>
            <p className="sl-h1">초대 링크를 열 수 없어요</p>
            <p className="sl-sub">{error}<br />소속 업체나 프리티풀 담당자에게 링크를 다시 받아 주세요.</p>
          </>
        ) : !info || !hydrated ? (
          <p className="sl-sub">불러오는 중…</p>
        ) : (
          <div className="sl-rise">
            <p className="sl-eyebrow">{info.partnerName} · 프리티풀 플래너</p>
            <p className="sl-h1">{info.plannerName} 플래너님,<br />프리티풀 플래너로 초대됐어요</p>
            <p className="sl-sub">
              로그인한 계정이 플래너 계정이 돼요.<br />고객에게 말한 총액으로 빌지를 써서 프리티풀에 넘길 수 있어요.
            </p>
            <div style={{ height: 28 }} />
            {info.linked ? (
              authUser ? (
                <button type="button" className="sl-btn" onClick={claim} disabled={busy}>{busy ? '확인하는 중…' : '빌지 화면으로'}</button>
              ) : (
                <button type="button" className="sl-btn" onClick={login}>로그인하기</button>
              )
            ) : authUser ? (
              <>
                <button type="button" className="sl-btn" onClick={claim} disabled={busy}>{busy ? '연결하는 중…' : `${authUser.name || '이'} 계정으로 시작하기`}</button>
                <p className="sl-note" style={{ textAlign: 'left' }}>다른 계정으로 시작하려면 마이 › 로그아웃 뒤 이 링크를 다시 열어 주세요.</p>
              </>
            ) : (
              <button type="button" className="sl-btn" onClick={login}>로그인하고 시작하기</button>
            )}
            {error && <p className="sl-note" style={{ color: '#E42939', background: '#FFF5F5', textAlign: 'left' }}>{error}</p>}
          </div>
        )}
      </div>
    </div>
  );
}
