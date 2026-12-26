/**
 * 어드민 출입(261226) — 소셜 계정으로 로그인했고, 최고 관리자가 사내 계정 관리에서 '어드민'을 켜 준 사람만.
 * 판정은 서버가 한다(API common/admin-access.ts). 화면은 서버가 알려 준 adminAccess 로 메뉴를 보일지만 정한다.
 */
import { useEffect, useState } from 'react';
import { usersApi } from '@/lib/api/users.api';
import { useAuthStore } from '@/lib/store/auth.store';

type Who = { id?: string | null; adminAccess?: boolean } | null | undefined;

export function isAdminUser(user: Who) {
  return user?.adminAccess === true;
}

/** 서버에 다시 물어 저장해 둔 사람 정보를 고친다 — 들어올 수 있으면 true, 못 물어봤으면 null */
export async function checkAdminAccess(): Promise<boolean | null> {
  const id = useAuthStore.getState().user?.id;
  if (!id) return false;
  try {
    const fresh = await usersApi.getProfile();
    const now = useAuthStore.getState().user;
    if (!fresh?.id || !now || now.id !== id) return null;
    const adminAccess = fresh.adminAccess === true;
    if (now.adminAccess !== adminAccess) useAuthStore.getState().setUser({ ...now, adminAccess });
    return adminAccess;
  } catch {
    return null;
  }
}

/** 지금 로그인한 사람이 어드민에 들어올 수 있나 — null = 확인하는 중 */
export function useAdminAccess(hydrated: boolean): boolean | null {
  const user = useAuthStore((s) => s.user);
  const [tries, setTries] = useState(0);
  const unknown = hydrated && !!user && user.adminAccess === undefined;
  useEffect(() => {
    if (!unknown) return;
    // 연결이 끊겨 못 물어본 것은 '허락 없음'이 아니다 — 확인하는 중으로 두고 다시 묻는다
    let stop = false;
    let timer = 0;
    void checkAdminAccess().then((ok) => { if (!stop && ok === null) timer = window.setTimeout(() => setTries((n) => n + 1), 3000); });
    return () => { stop = true; window.clearTimeout(timer); };
  }, [unknown, user?.id, tries]);
  if (!hydrated) return null;
  if (!user) return false;
  return user.adminAccess ?? null;
}
