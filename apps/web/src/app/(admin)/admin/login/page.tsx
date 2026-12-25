'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import Image from 'next/image';
import { useForm } from 'react-hook-form';
import { z } from 'zod';
import { zodResolver } from '@hookform/resolvers/zod';
import toast from 'react-hot-toast';
import { isAdminUser } from '@/lib/admin-access';
import { authApi } from '@/lib/api/auth.api';
import { useAuthStore } from '@/lib/store/auth.store';
import { AdminCollapse } from '../_components/AdminCollapse';
import { failText } from '../_components/ad3/bits';
import { IcChevDown } from '../_components/ad3/icons';

/* 관리자 로그인 — 껍데기 밖. 견본의 '한가운데 떠 있는 카드' 그대로, 줄이 차례로 떠오른다. */

const schema = z.object({
  email: z.string().email('이메일 주소를 다시 확인해 주세요'),
  password: z.string().min(1, '비밀번호를 써 주세요'),
});
type FormData = z.infer<typeof schema>;

export default function AdminLoginPage() {
  const router = useRouter();
  const [busy, setBusy] = useState<'' | 'email' | 'key'>('');
  const [adminKey, setAdminKey] = useState('');
  const [keyOpen, setKeyOpen] = useState(false);
  const [show, setShow] = useState(false);
  const setAuth = useAuthStore((s) => s.setAuth);
  const { register, handleSubmit, formState: { errors } } = useForm<FormData>({ resolver: zodResolver(schema) });

  const withEmail = async (data: FormData) => {
    setBusy('email');
    try {
      const res = await authApi.emailLogin(data.email.trim().toLowerCase(), data.password);
      if (!isAdminUser(res.user)) { toast.error('관리자 권한이 없는 계정이에요'); return; }
      setAuth(res.user, res.tokens.accessToken, res.tokens.refreshToken);
      router.replace('/admin');
    } catch (e) {
      toast.error(failText(e, '로그인하지 못했어요. 이메일과 비밀번호를 확인해 주세요'));
    } finally {
      setBusy('');
    }
  };

  const withKey = async () => {
    const key = adminKey.trim();
    if (!key) { toast.error('관리자 키를 써 주세요'); return; }
    setBusy('key');
    try {
      const res = await fetch('/api/v1/admin/stats', { headers: { 'x-admin-key': key }, cache: 'no-store' });
      if (!res.ok) {
        const data = await res.json().catch(() => null);
        throw new Error(data?.message || '관리자 키를 다시 확인해 주세요');
      }
      localStorage.setItem('admin-key', key);
      window.dispatchEvent(new Event('freetiful:admin-key-changed'));
      router.replace('/admin');
    } catch (e) {
      toast.error((e as Error)?.message || '들어가지 못했어요');
    } finally {
      setBusy('');
    }
  };

  return (
    <main className="ad3 ad3-login" data-no-natural-reveal="">
      <div className="card">
        <div className="brand"><Image src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" width={110} height={32} priority /><span>관리자</span></div>
        <h1>운영 계정으로 들어가요</h1>
        <form onSubmit={handleSubmit(withEmail)} noValidate>
          <label>
            <span>이메일</span>
            <input {...register('email')} type="email" inputMode="email" autoComplete="email" autoFocus aria-invalid={!!errors.email} className={errors.email ? 'bad' : ''} />
            {errors.email && <em role="alert">{errors.email.message}</em>}
          </label>
          <label>
            <span>비밀번호</span>
            <div className="pw">
              <input {...register('password')} type={show ? 'text' : 'password'} autoComplete="current-password" aria-invalid={!!errors.password} className={errors.password ? 'bad' : ''} />
              <button type="button" aria-pressed={show} onClick={() => setShow((v) => !v)}>{show ? '숨기기' : '보기'}</button>
            </div>
            {errors.password && <em role="alert">{errors.password.message}</em>}
          </label>
          <button type="submit" className="go" disabled={!!busy}>{busy === 'email' ? '들어가는 중' : '로그인'}</button>
        </form>
        <button type="button" className="alt" aria-expanded={keyOpen} onClick={() => setKeyOpen((v) => !v)}>관리자 키로 들어가기<IcChevDown size={15} /></button>
        <AdminCollapse open={keyOpen}>
          <form className="key" onSubmit={(e) => { e.preventDefault(); void withKey(); }}>
            <input value={adminKey} onChange={(e) => setAdminKey(e.target.value)} type="password" autoComplete="off" aria-label="관리자 키" placeholder="관리자 키" />
            <button type="submit" disabled={!!busy}>{busy === 'key' ? '확인하는 중' : '들어가기'}</button>
          </form>
        </AdminCollapse>
      </div>
    </main>
  );
}
