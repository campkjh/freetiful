'use client';

import { createContext, useCallback, useContext, useEffect, useRef, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { useRouter } from 'next/navigation';
import { adminConfirm } from '../adminDialog';
import { rewriteUrl } from './hooks';

/* ─────────────────────────────────────────────────────────────
 * 판 머리와 화면 사이의 길
 *  · <AdminHeadActions> … </AdminHeadActions> — 화면이 머리 오른쪽([나가기][저장하기] 자리)을 채운다
 *  · useAdminCrumb('홍길동') — 경로 끝에 이름을 하나 더 붙인다(회원 관리 › 사회자 › 홍길동)
 *  · useLeaveGuard(바뀐 게 있나) — 저장 안 하고 나가면 물어본다(메뉴 · 링크 · ⌘K · 뒤로가기 · 창 닫기)
 * ──────────────────────────────────────────────────────────── */

export type Crumb = { label: string; href?: string };
type HeadBridge = {
  slot: HTMLElement | null;
  setCrumb: (c: Crumb | null) => void;
};
export const HeadContext = createContext<HeadBridge>({ slot: null, setCrumb: () => {} });

export function AdminHeadActions({ children }: { children: ReactNode }) {
  const { slot } = useContext(HeadContext);
  return slot ? createPortal(children, slot) : null;
}

export function useAdminCrumb(label: string | null | undefined, href?: string) {
  const { setCrumb } = useContext(HeadContext);
  useEffect(() => {
    setCrumb(label ? { label, href } : null);
    return () => setCrumb(null);
  }, [label, href, setCrumb]);
}

/* ── 저장 안 한 것 지키기 ── */
let guard: (() => Promise<boolean>) | null = null;
/** 떠나도 되나 — 지킬 것이 없으면 바로 true */
export const canLeave = async () => (guard ? guard() : true);

const ask = () => adminConfirm({
  title: '저장하지 않고 나갈까요?',
  description: '바꾼 내용이 사라져요.',
  confirmText: '나가기',
  cancelText: '계속 고치기',
});

/** 끼워 둔 칸을 치운다 — 뒤로가기 한 번에 앞 화면으로 가게. 그 사이 바뀐 주소(고른 업체 등)는 지킨다 */
function dropGuard() {
  if (!window.history.state?.adGuard) return Promise.resolve();
  const { href, pathname } = window.location;
  return new Promise<void>((done) => {
    const land = () => {
      window.clearTimeout(late);
      window.removeEventListener('popstate', land, true);
      if (window.location.pathname === pathname && window.location.href !== href) rewriteUrl(href);
      done();
    };
    const late = window.setTimeout(land, 600);
    window.addEventListener('popstate', land, true);
    window.history.back();
  });
}

export function useLeaveGuard(dirty: boolean) {
  const router = useRouter();
  /** 나가기로 정했다 — 떠나는 사이 다시 그려져도 붙잡지 않는다 */
  const gone = useRef(false);
  const live = useRef(dirty);
  live.current = dirty && !gone.current;
  /** 다음 이동은 묻지 않고 보낸다(저장·삭제를 마친 뒤 · 나가기를 고른 뒤). 끼워 둔 칸까지 치우고 끝난다 */
  const letGo = useCallback(async () => {
    gone.current = true;
    live.current = false;
    await dropGuard();
  }, []);

  useEffect(() => {
    if (!dirty) return;
    gone.current = false;
    live.current = true;
    guard = async () => {
      if (!live.current) return true;
      const ok = await ask();
      if (ok) await letGo();
      return ok;
    };
    const onUnload = (e: BeforeUnloadEvent) => { if (live.current) { e.preventDefault(); e.returnValue = ''; } };
    // 화면 안 링크(메뉴 · 경로)는 여기서 붙잡아 물어본 뒤 옮긴다
    const onClick = (e: MouseEvent) => {
      if (!live.current || e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      const a = (e.target as HTMLElement).closest?.('a[href]') as HTMLAnchorElement | null;
      if (!a || a.target === '_blank' || a.hasAttribute('download') || a.origin !== window.location.origin) return;
      if (a.pathname === window.location.pathname) return;
      e.preventDefault();
      e.stopPropagation();
      void ask().then(async (ok) => { if (ok) { await letGo(); router.push(`${a.pathname}${a.search}`); } });
    };
    // 뒤로가기 — 한 칸을 끼워 두고, 누르면 물어본 뒤 진짜로 되돌린다
    window.history.pushState({ adGuard: true }, '', window.location.href);
    const onPop = () => {
      // 상세 판을 닫아 끼워 둔 칸으로 돌아온 것이면 아직 이 화면 안이다
      if (!live.current || window.history.state?.adGuard) return;
      window.history.pushState({ adGuard: true }, '', window.location.href);
      void ask().then((ok) => { if (ok) { gone.current = true; live.current = false; window.history.go(-2); } });
    };
    window.addEventListener('beforeunload', onUnload);
    document.addEventListener('click', onClick, true);
    window.addEventListener('popstate', onPop);
    return () => {
      guard = null;
      window.removeEventListener('beforeunload', onUnload);
      document.removeEventListener('click', onClick, true);
      window.removeEventListener('popstate', onPop);
      // 저장을 마쳐 지킬 게 없어졌으면 끼워 둔 칸도 치운다
      if (!live.current) void dropGuard();
    };
  }, [dirty, router, letGo]);

  return letGo;
}

/** ⌘S / Ctrl+S 로 저장 — 글자 칸 안에서도 듣는다 */
export function useSaveKey(save: () => void, enabled: boolean) {
  const ref = useRef(save);
  ref.current = save;
  useEffect(() => {
    const on = (e: KeyboardEvent) => {
      if (!(e.metaKey || e.ctrlKey) || e.key.toLowerCase() !== 's') return;
      e.preventDefault();
      if (enabled) ref.current();
    };
    window.addEventListener('keydown', on);
    return () => window.removeEventListener('keydown', on);
  }, [enabled]);
}
