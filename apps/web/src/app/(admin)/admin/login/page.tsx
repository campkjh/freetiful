'use client';

import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import Image from 'next/image';
import { KakaoMark, NaverMark } from '@/components/icons/SocialMarks';
import { checkAdminAccess, useAdminAccess } from '@/lib/admin-access';
import { startOAuth } from '@/lib/auth/oauth';
import { useAuthStore } from '@/lib/store/auth.store';

/* 관리자 로그인(261226 사장) — 소셜 계정만. 최고 관리자가 사내 계정 관리에서 '어드민'을 켜 준 계정이면 바로 들어간다. */

export default function AdminLoginPage() {
  const router = useRouter();
  const hydrated = useAuthStore((s) => s.hasHydrated);
  const user = useAuthStore((s) => s.user);
  const access = useAdminAccess(hydrated);
  const [busy, setBusy] = useState(false);
  const [still, setStill] = useState('');

  useEffect(() => { if (access) router.replace('/admin'); }, [access, router]);

  const recheck = async () => {
    setBusy(true);
    const ok = await checkAdminAccess();
    setBusy(false);
    if (!ok) setStill(ok === null ? '연결이 불안정해요. 잠시 뒤 다시 눌러 주세요.' : '아직 켜지지 않았어요. 카카오 · 네이버로 로그인한 계정인지도 확인해 주세요.');
  };
  const go = (provider: 'kakao' | 'naver') => { setBusy(true); startOAuth(provider); window.setTimeout(() => setBusy(false), 6000); };

  const waiting = !hydrated || access === null || access;
  const denied = !waiting && !!user;

  return (
    <main className="ad3 ad3-login" data-no-natural-reveal="">
      <div className="card" aria-busy={waiting}>
        <div className="brand"><Image src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" width={110} height={32} priority /><span>관리자</span></div>
        {waiting ? <div className="wait"><div className="ad3-spin" aria-label="확인하는 중" /></div> : denied ? (
          <>
            <h1>아직 허락 전이에요</h1>
            <p><b>{user?.name || '이 계정'}</b>님은 어드민 허락을 받지 않았어요. 최고 관리자가 사내 계정 관리에서 ‘어드민’을 켜 주면 바로 들어올 수 있어요.</p>
            {still && <p className="still" role="status">{still}</p>}
            <div className="btns two">
              <button type="button" className="sub" disabled={busy} onClick={() => useAuthStore.getState().logout()}>다른 계정으로</button>
              <button type="button" className="main" disabled={busy} onClick={() => void recheck()}>{busy ? '확인하는 중' : '다시 확인'}</button>
            </div>
          </>
        ) : (
          <>
            <h1>쓰던 계정으로 들어가요</h1>
            <p>어드민 허락을 받은 계정만 들어올 수 있어요.</p>
            <div className="btns">
              <button type="button" className="kakao" disabled={busy} onClick={() => go('kakao')}><KakaoMark />카카오로 로그인</button>
              <button type="button" className="naver" disabled={busy} onClick={() => go('naver')}><NaverMark />네이버로 로그인</button>
            </div>
          </>
        )}
      </div>
    </main>
  );
}
