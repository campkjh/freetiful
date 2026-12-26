'use client';

import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import Link from 'next/link';
import { createPortal } from 'react-dom';
import { useAuthStore } from '@/lib/store/auth.store';
import { forgetSavedAccount } from '@/lib/store/accounts.store';
import { isAdminUser } from '@/lib/admin-access';
import { AdminIssuePanel } from './_components/AdminIssuePanel';
import { AdminDailyBriefing } from './_components/AdminDailyBriefing';
import { AdminDialogHost } from './_components/adminDialog';
import { adminFetch } from './_components/adminFetch';
import { Help, PopMenu } from './_components/ad3/bits';
import { HeadContext, type Crumb } from './_components/ad3/head';
import { isTyping } from './_components/ad3/hooks';
import { IcBell, IcChev, IcHome, IcMenu, IcSearch, IcUser, IcX } from './_components/ad3/icons';
import { NAV, whereAmI, type NavTab } from './_components/ad3/nav';
import { Palette, rememberScreen } from './_components/ad3/palette';
import './ad3.css';

/* ─────────────────────────────────────────────────────────────
 * 어드민 3.0 껍데기(261225 사장 '토스 결제 화면 편집기 디자인·인터랙션 똑같이')
 *  · 왼쪽 메뉴(컬러 아이콘 + 이름 · 고른 줄 바탕이 미끄러짐) | 떠 있는 흰 판(머리 = 경로 · 탭 · 화면이 채우는 단추)
 *  · 화면은 본문만 그린다 — 조절 칸 | 표 | 상세 판은 _components/ad3/split.tsx
 *  · 새로고침 단추는 두지 않는다(261005 사장). 메뉴에 없는 옛 화면은 파일째 지웠다(261225 '안 쓰는 기능 소거').
 * ──────────────────────────────────────────────────────────── */

type Badge = { todayUsers: number; pendingPros: number; wrHeld: number };

/** 지금 어느 메뉴 · 탭인지 — 로그인 확인이 끝난 뒤 브라우저에서만 그려지는 조각에서만 부른다(빌드 때 주소 뒤 값을 읽을 수 없다) */
function useHere(pathname: string) {
  const search = useSearchParams();
  return useMemo(() => whereAmI(pathname, search), [pathname, search]);
}

function SideNav({ pathname, badge, onNavigate }: { pathname: string; badge: Badge; onNavigate?: () => void }) {
  const wrap = useRef<HTMLDivElement>(null);
  const activeHref = useHere(pathname)?.item.href || '';
  const [pill, setPill] = useState<{ y: number; h: number } | null>(null);
  // 고른 줄 바탕 — 줄 사이를 스르르(처음 그릴 땐 제자리에 바로)
  const first = useRef(true);
  useLayoutEffect(() => {
    const nav = wrap.current;
    if (!nav) return;
    const put = () => {
      const el = nav.querySelector<HTMLElement>(`[data-href="${activeHref}"]`);
      setPill((p) => (!el ? null : p?.y === el.offsetTop && p.h === el.offsetHeight ? p : { y: el.offsetTop, h: el.offsetHeight }));
    };
    put();
    const ro = new ResizeObserver(put); // 창 높이가 바뀌면 줄 사이가 달라진다
    ro.observe(nav);
    return () => ro.disconnect();
  }, [activeHref]);
  useEffect(() => { if (pill) first.current = false; }, [pill]);
  return (
    <nav ref={wrap} className="ad3-nav" aria-label="관리자 메뉴">
      {pill && <span className="ad3-nav-pill" aria-hidden style={{ transform: `translateY(${pill.y}px)`, height: pill.h, transition: first.current ? 'none' : undefined }} />}
      {NAV.map((section, si) => (
        <div key={section.label || si} className="ad3-nav-sec">
          {section.label && <p className="ad3-nav-label">{section.label}</p>}
          {section.items.map((item) => {
            const on = item.href === activeHref;
            return (
              <Link key={item.href} href={item.href} data-href={item.href} onClick={onNavigate} className={`ad3-nav-item ${on ? 'on' : ''}`} aria-current={on ? 'page' : undefined}>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <i className="ic" style={{ background: item.tint }}><img src={`/images/admin-menu/${item.icon}.svg`} alt="" width={18} height={18} /></i>
                <span>{item.label}</span>
                {item.href === '/admin/users' && badge.pendingPros > 0 && <span className="ad3-nav-badge warn">승인 {badge.pendingPros}</span>}
                {item.href === '/admin/users' && badge.pendingPros === 0 && badge.todayUsers > 0 && <span className="ad3-nav-badge">+{badge.todayUsers}</span>}
                {item.href === '/admin/wedding-run' && badge.wrHeld > 0 && <span className="ad3-nav-badge warn">보류 {badge.wrHeld}</span>}
              </Link>
            );
          })}
        </div>
      ))}
    </nav>
  );
}

/** 경로 끝 탭 — 고른 탭 바탕이 옆으로 미끄러진다 */
function HeadTabs({ tabs, activeHref }: { tabs: NavTab[]; activeHref: string }) {
  const wrap = useRef<HTMLDivElement>(null);
  const [ind, setInd] = useState<{ x: number; w: number } | null>(null);
  const first = useRef(true);
  useLayoutEffect(() => {
    const el = wrap.current?.querySelector<HTMLElement>(`[data-tab="${activeHref}"]`);
    setInd(el ? { x: el.offsetLeft, w: el.offsetWidth } : null);
    el?.scrollIntoView({ block: 'nearest', inline: 'center' });
  }, [activeHref, tabs]);
  useEffect(() => { if (ind) first.current = false; }, [ind]);
  return (
    <div ref={wrap} className="ad3-tabs" role="tablist">
      {ind && <span className="ad3-tab-line" aria-hidden style={{ transform: `translateX(${ind.x}px)`, width: ind.w, transition: first.current ? 'none' : undefined }} />}
      {tabs.map((t) => (
        <Link key={t.href} href={t.href} data-tab={t.href} data-label={t.label} role="tab" aria-selected={t.href === activeHref} className={`ad3-tab ${t.href === activeHref ? 'on' : ''}`}>{t.label}</Link>
      ))}
    </div>
  );
}

/** 판 머리 — 원라인 사규관리 머리와 같다(261226 사장): 제목 20 ⓘ + 밑줄 메뉴, 탭 밑의 상세면 메뉴 › 탭 › 이름 */
function PanelHead({ pathname, crumb, onMenu, setSlot, tools }: { pathname: string; crumb: Crumb | null; onMenu: () => void; setSlot: (el: HTMLElement | null) => void; tools: ReactNode }) {
  const here = useHere(pathname);
  const tab = here?.tab || null;
  const tabs = here && !here.under ? here.item.tabs : undefined;
  const title = here?.item.label || '관리자';
  const desc = tab?.desc || here?.item.desc;
  // 최근 본 화면으로 적어 둔다(⌘K 첫 목록)
  const seen = here && !here.under ? here.href : '';
  useEffect(() => { if (seen) rememberScreen(seen); }, [seen]);
  return (
    <header className={`ad3-head ${tabs ? 'tabs' : ''}`}>
      <button type="button" className="ad3-ib ad3-head-menu" aria-label="메뉴 열기" onClick={onMenu}><IcMenu size={20} /></button>
      <div className="ad3-crumb">
        {tabs ? (
          <><b className="ad3-crumb-cur">{title}</b>{desc && <Help label={tab?.label || title}>{desc}</Help>}</>
        ) : here?.under && tab ? (
          <>
            <span className="up">{title}</span><IcChev size={14} className="up" />
            <Link href={tab.href} className="up">{tab.label}</Link><IcChev size={14} className="up" />
            <b className="ad3-crumb-cur">{crumb?.label || tab.label}</b>
          </>
        ) : (
          <>
            <b className="ad3-crumb-cur">{crumb?.label || title}</b>
            {!crumb && desc && <Help label={title}>{desc}</Help>}
          </>
        )}
      </div>
      {tabs && <HeadTabs key={tabs[0].href} tabs={tabs} activeHref={here!.href} />}
      <div ref={setSlot} className="ad3-head-act" />
      <div className="ad3-head-ic">{tools}</div>
    </header>
  );
}

const AI_TEXT: Record<string, { title: string; body: string }> = {
  credits: { title: '푸리링(AI) 크레딧이 다 떨어졌어요.', body: '자동답변 · 답장 추천 · 리뷰 요약 · 웨딩숲 태그가 규칙으로만 돌고 있어요. 충전하면 다시 켜져요.' },
  nokey: { title: '푸리링(AI) 키가 없어요.', body: '자동답변 · 답장 추천 · 리뷰 요약 · 웨딩숲 태그가 규칙으로만 돌고 있어요. 서버의 Gemini 키 설정을 확인해 주세요.' },
  error: { title: '푸리링(AI) 연결에 문제가 있어요.', body: '자동답변 · 답장 추천 · 리뷰 요약 · 웨딩숲 태그가 규칙으로만 돌고 있어요. 서버의 Gemini 키 설정을 확인해 주세요.' },
};

export default function AdminLayout({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const pathname = usePathname() || '/admin';
  const authUser = useAuthStore((s) => s.user);
  const logout = useAuthStore((s) => s.logout);
  const [checked, setChecked] = useState(false);
  const [hydrated, setHydrated] = useState(false);
  const [hasAdminKey, setHasAdminKey] = useState(false);
  const [badge, setBadge] = useState<Badge>({ todayUsers: 0, pendingPros: 0, wrHeld: 0 });
  const [drawer, setDrawer] = useState<'closed' | 'closing' | 'open'>('closed');
  const [palette, setPalette] = useState(false);
  const [seed, setSeed] = useState('');
  // 운영 이슈 서랍(종) — 숫자 = 서랍을 마지막으로 닫은 뒤 새로 생긴 이슈
  const [issueOpen, setIssueOpen] = useState(false);
  const [issueCount, setIssueCount] = useState(0);
  // 화면이 채우는 머리 자리
  const [slot, setSlot] = useState<HTMLElement | null>(null);
  const [crumb, setCrumb] = useState<Crumb | null>(null);
  const bridge = useMemo(() => ({ slot, setCrumb }), [slot]);

  const isLoginPage = pathname === '/admin/login';

  useEffect(() => {
    const store: any = useAuthStore as any;
    if (store.persist?.hasHydrated?.()) { setHydrated(true); return; }
    const unsubscribe = store.persist?.onFinishHydration?.(() => setHydrated(true));
    const timeout = setTimeout(() => setHydrated(true), 250);
    return () => { unsubscribe?.(); clearTimeout(timeout); };
  }, []);

  useEffect(() => {
    const read = () => { try { setHasAdminKey(!!localStorage.getItem('admin-key')); } catch { setHasAdminKey(false); } };
    read();
    window.addEventListener('storage', read);
    window.addEventListener('freetiful:admin-key-changed', read);
    return () => { window.removeEventListener('storage', read); window.removeEventListener('freetiful:admin-key-changed', read); };
  }, [pathname]);

  useEffect(() => {
    if (!hydrated) return;
    if (isLoginPage || hasAdminKey) { setChecked(true); return; }
    if (!authUser || !isAdminUser(authUser)) { setChecked(false); router.replace('/admin/login'); return; }
    setChecked(true);
  }, [hydrated, authUser, router, isLoginPage, hasAdminKey]);

  const closeDrawer = useCallback(() => {
    setDrawer((d) => (d === 'open' ? 'closing' : d));
    window.setTimeout(() => setDrawer((d) => (d === 'closing' ? 'closed' : d)), 400);
  }, []);

  // 화면을 옮기면 서랍을 닫는다
  useEffect(() => { closeDrawer(); }, [pathname, closeDrawer]);

  // ⌘K(Ctrl+K) · / 로 전체 찾기
  useEffect(() => {
    if (!checked || isLoginPage) return;
    const on = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); setSeed(''); setPalette((v) => !v); }
      else if (e.key === '/' && !e.metaKey && !e.ctrlKey && !e.altKey && !isTyping(e.target)) { e.preventDefault(); setSeed(''); setPalette(true); }
    };
    const ask = (e: Event) => { setSeed(String((e as CustomEvent).detail || '')); setPalette(true); };
    window.addEventListener('keydown', on);
    window.addEventListener('admin:palette', ask);
    return () => { window.removeEventListener('keydown', on); window.removeEventListener('admin:palette', ask); };
  }, [checked, isLoginPage]);

  // 메뉴 숫자 — 오늘 신규 / 승인 대기 사회자 / 웨딩런 자동 보류
  useEffect(() => {
    if (!checked || isLoginPage) return;
    let stop = false;
    const load = async () => {
      try {
        const s: any = await adminFetch('GET', '/api/v1/admin/stats', undefined, { cache: false });
        if (stop) return;
        setBadge((b) => ({ ...b, todayUsers: Number(s?.newUsersToday || 0), pendingPros: Number(s?.pendingPros ?? s?.profiles?.proStatus?.pending ?? 0) }));
      } catch { /* 숫자만 안 보임 */ }
      try {
        const w: any = await adminFetch('GET', '/api/v1/game/wedding-run/admin/scores?hidden=auto&limit=1', undefined, { cache: false });
        if (stop) return;
        setBadge((b) => ({ ...b, wrHeld: Math.max(0, Number(w?.total) || 0) }));
      } catch { /* 숫자만 안 보임 */ }
    };
    void load();
    const t = setInterval(load, 60_000);
    // 승인 · 보류를 처리하면 화면이 바로 다시 세라고 알린다(recountBadges)
    window.addEventListener('admin:recount', load);
    return () => { stop = true; clearInterval(t); window.removeEventListener('admin:recount', load); };
  }, [checked, isLoginPage]);

  // AI(Gemini) 상태 — 크레딧 소진이면 모든 어드민 화면 위에 경고(261006 사장 '크레딧 떨어지면 어드민에서 확인, 유저는 못 보게')
  const [ai, setAi] = useState<{ status: string; code: number } | null>(null);
  const [aiBusy, setAiBusy] = useState(false);
  const loadAi = useCallback(async (force = false) => {
    try {
      const h: any = await adminFetch('GET', `/api/v1/admin/ai-health${force ? '?force=1' : ''}`, undefined, { cache: false });
      setAi({ status: String(h?.status || 'unknown'), code: Number(h?.probe?.code || h?.lastError?.code || 0) });
    } catch { /* 모르면 안 띄운다 */ }
  }, []);
  useEffect(() => {
    if (!checked || isLoginPage) return;
    void loadAi();
    const t = setInterval(() => void loadAi(), 10 * 60_000);
    const onFocus = () => void loadAi();
    window.addEventListener('focus', onFocus);
    return () => { clearInterval(t); window.removeEventListener('focus', onFocus); };
  }, [checked, isLoginPage, loadAi]);
  const aiAlert = ai && AI_TEXT[ai.status] ? { ...AI_TEXT[ai.status], status: ai.status, code: ai.code } : null;

  const closeIssues = useCallback(() => setIssueOpen(false), []);
  const closePalette = useCallback(() => setPalette(false), []);

  const handleLogout = async () => {
    try { localStorage.removeItem('admin-key'); } catch { /* 없어도 그만 */ }
    forgetSavedAccount(useAuthStore.getState().user?.id); // 계정 전환 목록에서도 뺀다
    try { await logout?.(); } catch { /* 서버 응답과 상관없이 나간다 */ }
    router.replace('/admin/login');
  };

  if (isLoginPage) return <>{children}</>;
  if (!checked) return <div className="ad3 ad3-boot"><div className="ad3-spin" aria-label="불러오는 중" /></div>;

  const tools = (
    <>
      <button type="button" className="ad3-ib" aria-label="전체 찾기" title="전체 찾기 ⌘K" onClick={() => { setSeed(''); setPalette(true); }}><IcSearch size={18} /></button>
      <button type="button" className="ad3-ib" aria-label={`운영 이슈${issueCount ? ` 새 이슈 ${issueCount}건` : ''}`} title="운영 이슈" onClick={() => setIssueOpen(true)}>
        <IcBell size={19} />
        {issueCount > 0 && <span className="ad3-ib-n">{issueCount > 99 ? '99+' : issueCount}</span>}
      </button>
    </>
  );
  const brand = (
    <Link href="/admin" className="ad3-brand" aria-label="프리티풀 관리자 홈">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" width={104} height={30} />
      <span>관리자</span>
    </Link>
  );
  const foot = (onNavigate?: () => void) => (
    <div className="ad3-side-foot">
      <Link href="/main" className="ad3-foot-item" onClick={onNavigate}><IcHome size={16} /><span>서비스 홈</span></Link>
      <PopMenu label="내 계정" align="left" className="ad3-foot-item" title={authUser?.email || (hasAdminKey ? '관리자 키로 들어왔어요' : undefined)} items={[{ key: 'out', label: '로그아웃', onClick: () => void handleLogout() }]}>
        <IcUser size={16} /><span>{authUser?.name || '관리자'}</span>
      </PopMenu>
    </div>
  );

  return (
    <HeadContext.Provider value={bridge}>
      <div className="ad3 ad3-shell" data-no-natural-reveal="">
        <aside className="ad3-side">
          <div className="ad3-side-top">{brand}<div className="ad3-side-ic">{tools}</div></div>
          <div className="ad3-side-scroll"><SideNav pathname={pathname} badge={badge} /></div>
          {foot()}
        </aside>

        <div className="ad3-main">
          <main className="ad3-panel">
            <PanelHead pathname={pathname} crumb={crumb} onMenu={() => setDrawer('open')} setSlot={setSlot} tools={tools} />
            {aiAlert && (
              <div className={`ad3-alert ${aiAlert.status}`} role="alert">
                <p><b>{aiAlert.title}</b> {aiAlert.body}{aiAlert.code ? ` (${aiAlert.code})` : ''}</p>
                {aiAlert.status === 'credits' && <a className="ad3-hb sm" href="https://aistudio.google.com/" target="_blank" rel="noreferrer">충전하러 가기</a>}
                <button type="button" className="ad3-hb sm" disabled={aiBusy} onClick={async () => { setAiBusy(true); await loadAi(true); setAiBusy(false); }}>{aiBusy ? '확인하는 중' : '다시 확인'}</button>
              </div>
            )}
            <div className="ad3-page" key={pathname}>{children}</div>
          </main>
        </div>
      </div>

      {drawer !== 'closed' && createPortal(
        <Drawer open={drawer === 'open'} onClose={closeDrawer} brand={brand}>
          <div className="ad3-side-scroll"><SideNav pathname={pathname} badge={badge} onNavigate={closeDrawer} /></div>
          {foot(closeDrawer)}
        </Drawer>,
        document.body,
      )}
      <AdminIssuePanel open={issueOpen} onClose={closeIssues} onUnseen={setIssueCount} />
      <AdminDailyBriefing hidden={issueOpen || drawer === 'open' || palette} />
      <Palette open={palette} seed={seed} onClose={closePalette} />
      <AdminDialogHost />
    </HeadContext.Provider>
  );
}

/** 좁은 폭 메뉴 서랍 */
function Drawer({ open, onClose, brand, children }: { open: boolean; onClose: () => void; brand: React.ReactNode; children: React.ReactNode }) {
  const [on, setOn] = useState(false);
  useEffect(() => {
    const raf = requestAnimationFrame(() => requestAnimationFrame(() => setOn(open)));
    return () => cancelAnimationFrame(raf);
  }, [open]);
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.preventDefault(); onClose(); } };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [onClose]);
  return (
    <div className={`ad3 ad3-drawer-root ${on ? 'on' : ''}`}>
      <button type="button" className="ad3-dim" aria-label="메뉴 닫기" tabIndex={-1} onClick={onClose} />
      <aside className="ad3-drawer" role="dialog" aria-modal="true" aria-label="관리자 메뉴">
        <div className="ad3-side-top">{brand}<button type="button" className="ad3-ib" aria-label="메뉴 닫기" onClick={onClose}><IcX size={19} /></button></div>
        {children}
      </aside>
    </div>
  );
}
