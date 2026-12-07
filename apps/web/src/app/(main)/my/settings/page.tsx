'use client';

import { useState, useEffect, useRef } from 'react';
import { useRouter } from 'next/navigation';
import { ChevronLeft, Lock, Wallet, Camera } from 'lucide-react';
import { CameraIcon, LockIcon, AccountIcon } from '@/components/icons/mono';
import { askMergeByPhone } from '@/components/GuestMergePrompt';
import { useAuthStore } from '@/lib/store/auth.store';
import { usersApi } from '@/lib/api/users.api';
import toast from 'react-hot-toast';
import { MY_CARD, MyDetailHeader } from '../_components/detail-ui';
import { getProfileImageUrl } from '@/lib/default-profile';

// 소셜 로그인 아이콘
const KakaoIcon = () => (
  <svg width={18} height={18} viewBox="0 0 24 24" fill="none">
    <path d="M12 3C6.48 3 2 6.58 2 10.9c0 2.8 1.86 5.25 4.66 6.62l-1.2 4.38c-.1.37.32.66.64.45l5.1-3.39c.26.02.52.04.8.04 5.52 0 10-3.58 10-7.9C22 6.58 17.52 3 12 3z" fill="#191919"/>
  </svg>
);
const GoogleIcon = () => (
  <svg width={18} height={18} viewBox="0 0 24 24">
    <path d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92a5.06 5.06 0 01-2.2 3.32v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.1z" fill="#4285F4"/>
    <path d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z" fill="#34A853"/>
    <path d="M5.84 14.09A6.01 6.01 0 015.52 12c0-.72.12-1.42.32-2.09V7.07H2.18A10 10 0 001 12c0 1.61.39 3.14 1.18 4.93l3.66-2.84z" fill="#FBBC05"/>
    <path d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z" fill="#EA4335"/>
  </svg>
);
const AppleIcon = () => (
  <svg width={18} height={18} viewBox="0 0 24 24" fill="white">
    <path d="M17.05 20.28c-.98.95-2.05.88-3.08.4-1.09-.5-2.08-.48-3.24 0-1.44.62-2.2.44-3.06-.4C3.79 16.16 4.36 9.53 8.74 9.29c1.35.07 2.29.74 3.08.8 1.18-.24 2.31-.93 3.57-.84 1.51.12 2.65.72 3.4 1.8-3.12 1.87-2.38 5.98.48 7.13-.57 1.5-1.31 2.99-2.22 4.1zM12.03 9.25C11.88 7.02 13.69 5.18 15.8 5c.32 2.44-2.19 4.52-3.77 4.25z"/>
  </svg>
);
const NaverIcon = () => (
  <svg width={18} height={18} viewBox="0 0 24 24" fill="white">
    <path d="M16.27 12.99L7.44 1H1v22h6.73V12.01L16.56 23H23V1h-6.73v11.99z"/>
  </svg>
);

const SOCIAL_PROVIDERS = [
  { key: 'kakao', name: '카카오', bg: 'bg-[#FEE500]', icon: <KakaoIcon /> },
  { key: 'google', name: 'Google', bg: 'bg-white border border-gray-200', icon: <GoogleIcon /> },
  { key: 'apple', name: 'Apple', bg: 'bg-gray-900', icon: <AppleIcon /> },
  { key: 'naver', name: '네이버', bg: 'bg-[#03C75A]', icon: <NaverIcon /> },
];

export default function SettingsPage() {
  const router = useRouter();
  const authUser = useAuthStore((s) => s.user);
  const setUser = useAuthStore((s) => s.setUser);
  const fileInputRef = useRef<HTMLInputElement>(null);
  useEffect(() => { window.scrollTo(0, 0); }, []);
  useEffect(() => {
    if (authUser?.role === 'pro') {
      router.replace('/my/pro-edit');
    }
  }, [authUser?.role, router]);

  const [name, setName] = useState(() => authUser?.name || '');
  const [phone, setPhone] = useState(() => authUser?.phone || '');
  const [profileImage, setProfileImage] = useState(() => authUser?.profileImageUrl || '');
  const [selectedProfileImageFile, setSelectedProfileImageFile] = useState<File | null>(null);
  const [saving, setSaving] = useState(false);
  const [showWithdraw, setShowWithdraw] = useState(false);   // 회원탈퇴 확인 모달 (confirm() 대신)
  // 서버 기준값 — 바뀐 칸만 보낸다(261008: 예전엔 번호 없는 회원도 phone:'' 을 보내 UNIQUE 충돌로 저장이 늘 실패했고,
  // 저장된 로그인 정보의 옛 이름·사진을 그대로 다시 보내 다른 곳에서 바꾼 값을 되돌렸다)
  const baseRef = useRef({ name: authUser?.name || '', phone: (authUser?.phone || '').replace(/\D/g, '') });
  const editedRef = useRef(false);
  useEffect(() => {
    if (!authUser) return;
    let alive = true;
    usersApi.getProfile()
      .then((fresh: any) => {
        if (!alive || !fresh?.id) return;
        baseRef.current = { name: fresh.name || '', phone: (fresh.phone || '').replace(/\D/g, '') };
        if (!editedRef.current) {
          setName(fresh.name || '');
          setPhone(fresh.phone || '');
          if (!selectedProfileImageFile) setProfileImage(fresh.profileImageUrl || '');
        }
        setUser({ ...authUser, ...fresh });
      })
      .catch(() => {});
    return () => { alive = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [authUser?.id]);

  // 연결된 소셜 계정 감지 — email prefix 기반 (kakao_*, naver_*, google_*, apple_*)
  const [connectedProviders, setConnectedProviders] = useState<Set<string>>(new Set());
  useEffect(() => {
    const providers = new Set<string>();
    try {
      const stored = JSON.parse(localStorage.getItem('freetiful-user') || '{}');
      if (stored.provider) providers.add(stored.provider);
    } catch {}
    const email = authUser?.email || '';
    if (email.startsWith('kakao_')) providers.add('kakao');
    else if (email.startsWith('naver_')) providers.add('naver');
    else if (email.startsWith('google_')) providers.add('google');
    else if (email.startsWith('apple_')) providers.add('apple');
    setConnectedProviders(providers);
  }, [authUser]);

  // 연결 끊기 확인 모달
  const [disconnectTarget, setDisconnectTarget] = useState<string | null>(null);

  const executeDisconnect = () => {
    setDisconnectTarget(null);
    if (authUser) {
      usersApi.deleteAccount()
        .then(() => {
          useAuthStore.getState().logout();
          localStorage.clear();
          toast.success('계정이 삭제되었습니다');
          router.push('/');
        })
        .catch(() => toast.error('계정 삭제에 실패했습니다'));
    } else {
      localStorage.clear();
      toast.success('계정이 삭제되었습니다');
      router.push('/');
    }
  };

  // Refund account state
  const [showBankForm, setShowBankForm] = useState(false);
  const [bank, setBank] = useState('');
  const [accountNumber, setAccountNumber] = useState('');
  const [accountHolder, setAccountHolder] = useState('');
  const [savedAccount, setSavedAccount] = useState<{ bank: string; number: string; holder: string } | null>(null);

  const refundAccountKey = authUser ? `freetiful-refund-account-${authUser.id}` : 'freetiful-refund-account';
  useEffect(() => {
    try {
      const raw = localStorage.getItem(refundAccountKey);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (parsed?.bank && parsed?.number && parsed?.holder) setSavedAccount(parsed);
      }
    } catch {}
  }, [refundAccountKey]);

  // 프로필 사진 업로드
  const handleImageChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    if (file.size > 5 * 1024 * 1024) {
      toast.error('5MB 이하의 이미지만 업로드 가능합니다');
      return;
    }
    const reader = new FileReader();
    reader.onload = (ev) => {
      const url = ev.target?.result as string;
      setProfileImage(url);
      setSelectedProfileImageFile(file);
    };
    reader.readAsDataURL(file);
  };

  const handleSave = async () => {
    setSaving(true);
    try {
      // Save to localStorage
      try {
        const u = JSON.parse(localStorage.getItem('freetiful-user') || '{}');
        localStorage.setItem('freetiful-user', JSON.stringify({ ...u, name, phone }));
      } catch {}
      // Save to API
      if (authUser) {
        // 사진은 올리는 순간 서버에 저장된다(upload API) — 아래 저장이 실패해도 화면 값은 새 사진으로 맞춘다
        let uploadedProfileImageUrl: string | null = null;
        if (selectedProfileImageFile) {
          const uploaded = await usersApi.uploadProfileImage(selectedProfileImageFile);
          uploadedProfileImageUrl = uploaded.profileImageUrl || null;
          if (uploadedProfileImageUrl) {
            setUser({ ...useAuthStore.getState().user!, profileImageUrl: uploadedProfileImageUrl });
            setProfileImage(uploadedProfileImageUrl);
          }
          setSelectedProfileImageFile(null);
        }
        const digits = phone.replace(/\D/g, '');
        const payload: { name?: string; phone?: string } = {};
        if (name.trim() !== baseRef.current.name) payload.name = name.trim();
        if (digits !== baseRef.current.phone) payload.phone = digits;
        const updated = Object.keys(payload).length > 0
          ? await usersApi.updateProfile(payload)
          : { ...useAuthStore.getState().user!, ...(uploadedProfileImageUrl ? { profileImageUrl: uploadedProfileImageUrl } : {}) };
        baseRef.current = { name: updated.name || '', phone: (updated.phone || '').replace(/\D/g, '') };
        editedRef.current = false;
        setUser({ ...useAuthStore.getState().user!, ...updated });
        try {
          const u = JSON.parse(localStorage.getItem('freetiful-user') || '{}');
          localStorage.setItem('freetiful-user', JSON.stringify({
            ...u,
            name: updated.name,
            phone: updated.phone,
            profileImageUrl: updated.profileImageUrl,
          }));
        } catch {}
        if (updated.profileImageUrl) setProfileImage(updated.profileImageUrl);
      }
      toast.success('저장되었습니다');
    } catch (e: any) {
      // 409 = 다른 계정에 등록된 번호 — 서버 문구를 그대로 보여 준다.
      // 그 번호가 예전 비회원(퀵매칭) 계정이면 '합칠까요?' 팝업이 뜬다(GuestMergePrompt, 261207)
      toast.error(e?.response?.data?.message && e?.response?.status === 409 ? e.response.data.message : '저장에 실패했습니다');
      if (e?.response?.status === 409) askMergeByPhone(phone);
    } finally {
      setSaving(false);
    }
  };

  const formatPhone = (value: string) => {
    const digits = value.replace(/\D/g, '').slice(0, 11);
    if (digits.length <= 3) return digits;
    if (digits.length <= 7) return `${digits.slice(0, 3)}-${digits.slice(3)}`;
    return `${digits.slice(0, 3)}-${digits.slice(3, 7)}-${digits.slice(7)}`;
  };

  const profilePreviewImage = getProfileImageUrl(profileImage, authUser?.id || authUser?.email || name);

  return (
    <div className="mx-auto min-h-screen max-w-lg bg-white pb-10 lg:max-w-2xl" style={{ letterSpacing: '-0.02em' }}>
      <MyDetailHeader title="프로필 설정" sub="사진·이름·연락처를 바꿀 수 있어요" onBack={() => router.back()} />

      {/* ─── Profile Photo ──────────────────────────────────────────── */}
      <div className="qd-body space-y-3 px-6 pt-1">
      <div className={`flex justify-center py-8 ${MY_CARD}`}>
        <div className="relative">
          <div className="h-24 w-24 overflow-hidden rounded-full bg-[#F2F3F5]">
            <img
              src={profilePreviewImage}
              alt="프로필"
              className="w-full h-full object-cover"
              onError={(e) => { (e.currentTarget as HTMLImageElement).src = getProfileImageUrl(null, authUser?.id || authUser?.email || name); }}
            />
          </div>
          <button
            onClick={() => fileInputRef.current?.click()}
            className="absolute bottom-0 right-0 flex h-9 w-9 items-center justify-center rounded-full bg-[#3180F7] shadow-[0_4px_12px_rgba(49,128,247,0.35)] transition-transform active:scale-90"
          >
            <CameraIcon size={15} className="text-white" />
          </button>
          <input
            ref={fileInputRef}
            type="file"
            accept="image/*"
            onChange={handleImageChange}
            className="hidden"
          />
        </div>
      </div>

      {/* ─── Basic Info ──────────────────────────────────────────────── */}
      <div className={`space-y-4 p-5 ${MY_CARD}`}>
        <p className="text-[17px] font-semibold text-[#333D4B]">기본 정보</p>
        <div>
          <label className="mb-1.5 block text-[13px] font-semibold text-[#A4ABBA]">이름</label>
          <input type="text" value={name} onChange={(e) => { editedRef.current = true; setName(e.target.value); }} className="qd-input font-medium" placeholder="이름을 입력하세요" />
        </div>
        <div>
          <label className="mb-1.5 block text-[13px] font-semibold text-[#A4ABBA]">이메일</label>
          <input type="email" value={authUser?.email || ''} disabled className="qd-input cursor-not-allowed font-medium !bg-[#F7F8FA] !text-[#A4ABBA]" />
          <p className="mt-1.5 flex items-center gap-1 text-[12px] text-[#A4ABBA]"><LockIcon size={12} /> 이메일은 변경할 수 없습니다</p>
        </div>
        <div>
          <label className="mb-1.5 block text-[13px] font-semibold text-[#A4ABBA]">전화번호</label>
          <input
            type="tel"
            value={phone}
            onChange={(e) => { editedRef.current = true; setPhone(formatPhone(e.target.value)); }}
            className="qd-input font-medium"
            placeholder="010-0000-0000"
          />
        </div>
      </div>

      {/* ─── Refund Account ──────────────────────────────────────────── */}
      <div className={`space-y-3 p-5 ${MY_CARD}`}>
        <p className="flex items-center gap-1.5 text-[17px] font-semibold text-[#333D4B]"><AccountIcon size={16} className="text-[#A4ABBA]" /> 환불 계좌</p>
        {savedAccount ? (
          <div className="flex items-center justify-between rounded-[18px] bg-[#F7F8FA] p-4">
            <div>
              <p className="text-[15px] font-bold text-[#2B313D]">{savedAccount.bank}</p>
              <p className="mt-0.5 text-[13px] text-[#8B95A1]">{savedAccount.number} · {savedAccount.holder}</p>
            </div>
            <button
              onClick={() => {
                setSavedAccount(null);
                setShowBankForm(false);
                try { localStorage.removeItem(refundAccountKey); } catch {}
                toast.success('계좌가 삭제되었습니다');
              }}
              className="text-[13px] font-bold text-[#E5484D]"
            >
              삭제
            </button>
          </div>
        ) : showBankForm ? (
          <div className="space-y-3">
            <select value={bank} onChange={(e) => setBank(e.target.value)} className="qd-input font-medium">
              <option value="">은행 선택</option>
              {['국민은행','신한은행','하나은행','우리은행','IBK기업','NH농협','카카오뱅크','토스뱅크','케이뱅크'].map((b) => (
                <option key={b} value={b}>{b}</option>
              ))}
            </select>
            <input type="text" value={accountNumber} onChange={(e) => setAccountNumber(e.target.value)} placeholder="계좌번호" className="qd-input font-medium" />
            <input type="text" value={accountHolder} onChange={(e) => setAccountHolder(e.target.value)} placeholder="예금주명" className="qd-input font-medium" />
            <div className="flex gap-2">
              <button onClick={() => setShowBankForm(false)} className="qd-cta ghost flex-1">취소</button>
              <button
                onClick={() => {
                  if (!bank || !accountNumber || !accountHolder) {
                    toast.error('은행, 계좌번호, 예금주명을 모두 입력해주세요');
                    return;
                  }
                  const payload = { bank, number: accountNumber, holder: accountHolder };
                  setSavedAccount(payload);
                  try { localStorage.setItem(refundAccountKey, JSON.stringify(payload)); } catch {}
                  setBank(''); setAccountNumber(''); setAccountHolder('');
                  setShowBankForm(false);
                  toast.success('계좌가 등록되었습니다');
                }}
                className="qd-cta flex-1"
              >
                등록
              </button>
            </div>
          </div>
        ) : (
          <div className="rounded-[18px] bg-[#F7F8FA] p-4">
            <p className="text-[13px] text-[#A4ABBA]">등록된 환불 계좌가 없습니다</p>
            <button onClick={() => setShowBankForm(true)} className="mt-2 text-[13px] font-bold text-[#3180F7]">계좌 등록하기</button>
          </div>
        )}
      </div>

      {/* ─── Save ────────────────────────────────────────────────────── */}
      <div className="pt-2">
        <button
          onClick={handleSave}
          disabled={saving}
          className="qd-cta"
        >
          {saving ? '저장 중...' : '저장하기'}
        </button>
      </div>

      </div>

      <div className="px-6 pb-10 pt-4 text-center">
        <button
          type="button"
          onClick={() => setShowWithdraw(true)}
          className="text-[13px] font-medium text-[#E5484D]/70 transition-colors hover:text-[#E5484D]"
        >
          회원 탈퇴
        </button>
      </div>

      {/* 회원탈퇴 확인 모달 — confirm() 대신(네이티브 WKWebView 빌드 무관하게 동작) */}
      {showWithdraw && (
        <div className="ft-scrim" onClick={() => setShowWithdraw(false)}>
          <div className="ft-sheet" role="dialog" aria-modal="true" onClick={(e) => e.stopPropagation()}>
            <div className="ft-grab" aria-hidden="true" />
            <p className="ft-title">정말 탈퇴하시겠어요?</p>
            <p className="ft-desc">탈퇴 시 모든 데이터가 삭제되며<br />복구할 수 없습니다.</p>
            <div className="ft-actions">
              <button onClick={() => setShowWithdraw(false)} className="ft-btn secondary">아니오</button>
              <button
                onClick={() => {
                  setShowWithdraw(false);
                  if (authUser) {
                    usersApi.deleteAccount()
                      .then(() => { useAuthStore.getState().logout(); localStorage.clear(); toast.success('회원 탈퇴가 완료되었습니다'); router.push('/'); })
                      .catch(() => toast.error('탈퇴 처리에 실패했습니다'));
                  } else {
                    localStorage.clear(); toast.success('회원 탈퇴가 완료되었습니다'); router.push('/');
                  }
                }}
                className="ft-btn danger"
              >탈퇴하기</button>
            </div>
          </div>
        </div>
      )}

      {/* ─── 연결 끊기 확인 모달 ─────────────────────────────────────── */}
      {disconnectTarget && (
        <div
          className="ft-scrim"
          onClick={() => setDisconnectTarget(null)}
        >
          <div
            className="ft-sheet"
            role="dialog"
            aria-modal="true"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="ft-grab" aria-hidden="true" />
            <p className="ft-title">
              {disconnectTarget} 연결을 끊으시겠어요?
            </p>
            <p className="ft-desc">
              연결을 끊으면 계정을<br />삭제하셔야 합니다.
            </p>
            <div className="ft-actions">
              <button
                onClick={() => setDisconnectTarget(null)}
                className="ft-btn secondary"
              >
                아니오
              </button>
              <button
                onClick={executeDisconnect}
                className="ft-btn danger"
              >
                예
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
