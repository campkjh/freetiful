'use client';

import { useEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { useRouter } from 'next/navigation';
import { adminFetch } from '../adminFetch';
import { formatPhone } from '../adminEvent';
import { Avatar, num } from './bits';
import { canLeave } from './head';
import { jumpHere, useIsoLayoutEffect } from './hooks';
import { IcSearch } from './icons';
import { SCREENS } from './nav';

/* ─────────────────────────────────────────────────────────────
 * ⌘K 전체 찾기 — 화면 이름 · 회원 이름/번호 · 사회자 · 결제 를 한 칸에서.
 *  이미 있는 목록 API 의 search 만 쓴다(새 서버 길 없음). ↑↓ 옮기기 · Enter 열기 · Esc 닫기.
 *  · 회원 목록 API 는 이름 · 이메일만 찾는다 → 번호(숫자 4자리부터)는 플래너 배정이 쓰는 계정 찾기 API 로.
 *  · 다른 화면에서 openPalette('찾을 말') 로 열 수 있다.
 * ──────────────────────────────────────────────────────────── */

type Hit = { key: string; group: string; href: string; title: ReactNode; sub?: ReactNode; right?: ReactNode; photo?: string | null; name?: string; plain?: boolean };

const RECENT_KEY = 'ad3-recent-screens';
const readRecent = (): string[] => { try { return JSON.parse(localStorage.getItem(RECENT_KEY) || '[]'); } catch { return []; } };
export function rememberScreen(href: string) {
  try { localStorage.setItem(RECENT_KEY, JSON.stringify([href, ...readRecent().filter((h) => h !== href)].slice(0, 5))); } catch { /* 저장 못 해도 그만 */ }
}

const PAY_STATUS: Record<string, string> = { completed: '입금 완료', waiting_for_deposit: '입금 대기', pending: '진행 중', failed: '실패', refunded: '환불', escrowed: '보관 중', settled: '정산 완료' };
const squash = (s: string) => s.replace(/\s+/g, '').toLowerCase();

/** 전체 찾기 열기 — 찾을 말을 미리 넣어 둘 수 있다 */
export const openPalette = (q = '') => window.dispatchEvent(new CustomEvent('admin:palette', { detail: q }));

export function Palette({ open, seed = '', onClose }: { open: boolean; seed?: string; onClose: () => void }) {
  const router = useRouter();
  const [alive, setAlive] = useState(false);
  const [on, setOn] = useState(false);
  const [q, setQ] = useState('');
  const [hits, setHits] = useState<Hit[]>([]);
  const [busy, setBusy] = useState(false);
  const [cur, setCur] = useState(0);
  const input = useRef<HTMLInputElement>(null);
  const listEl = useRef<HTMLDivElement>(null);
  const seq = useRef(0);

  useEffect(() => {
    if (open) {
      setQ(seed); setHits([]); setCur(0); setBusy(false); setAlive(true);
      const raf = requestAnimationFrame(() => requestAnimationFrame(() => { setOn(true); input.current?.focus(); }));
      return () => cancelAnimationFrame(raf);
    }
    setOn(false);
    const t = window.setTimeout(() => setAlive(false), 220);
    return () => window.clearTimeout(t);
  }, [open, seed]);

  // 창이 그려지자마자 — ⌘K 바로 뒤에 친 첫 글자를 놓치지 않게
  useIsoLayoutEffect(() => { if (alive && open) input.current?.focus({ preventScroll: true }); }, [alive, open]);

  const screens = useMemo<Hit[]>(() => {
    const key = squash(q);
    if (!key) {
      const recent = readRecent();
      const seen = recent.map((h) => SCREENS.find((s) => s.href === h)).filter((s): s is (typeof SCREENS)[number] => !!s);
      const rest = SCREENS.filter((s) => !recent.includes(s.href)).slice(0, 9 - seen.length);
      return [...seen.map((s) => ({ s, g: '최근 본 화면' })), ...rest.map((s) => ({ s, g: '화면' }))]
        .map(({ s, g }) => ({ key: `s:${s.href}:${s.label}`, group: g, href: s.href, title: s.label, right: s.path, plain: true }));
    }
    return SCREENS.filter((s, i) => squash(s.keys).includes(key) && SCREENS.findIndex((x) => x.href === s.href && squash(x.keys).includes(key)) === i)
      .slice(0, 5)
      .map((s) => ({ key: `s:${s.href}:${s.label}`, group: '화면', href: s.href, title: s.label, right: s.path, plain: true }));
  }, [q]);

  useEffect(() => {
    if (!open) return;
    const term = q.trim();
    const my = ++seq.current;
    if (term.length < 2) { setHits([]); setBusy(false); return; }
    setBusy(true);
    const t = window.setTimeout(async () => {
      // 번호처럼 생겼으면(숫자 · - · 빈칸만) 저장된 모양대로 숫자만 보낸다
      const digits = /^[\d\s+-]+$/.test(term) ? term.replace(/\D/g, '') : '';
      const isPhone = digits.length >= 4;
      const enc = encodeURIComponent(isPhone ? digits : term);
      const [users, pros, pays] = await Promise.allSettled([
        isPhone ? adminFetch('GET', `/api/v1/admin/planner-sales/users?q=${enc}`) : adminFetch('GET', `/api/v1/admin/users?page=1&limit=6&search=${enc}`),
        adminFetch('GET', `/api/v1/admin/pros?page=1&limit=4&search=${enc}`),
        adminFetch('GET', `/api/v1/admin/payments?page=1&limit=5&search=${enc}`),
      ]);
      if (my !== seq.current) return;
      const list = (r: PromiseSettledResult<any>) => (r.status === 'fulfilled' ? (r.value?.data || (r.value?.users || []).slice(0, 6)) as any[] : []);
      setHits([
        ...list(users).map((u): Hit => ({ key: `u:${u.id}`, group: '회원', href: `/admin/users?open=${u.id}`, title: u.name || '이름 없음', sub: [formatPhone(u.phone), u.email].filter(Boolean).join(' · '), photo: u.profileImageUrl, name: u.name || '?' })),
        ...list(pros).map((p): Hit => ({ key: `p:${p.id}`, group: '사회자', href: `/admin/pros?open=${p.id}`, title: p.name || '이름 없음', sub: p.email, photo: p.image, name: p.name || '?' })),
        ...list(pays).map((p): Hit => ({ key: `m:${p.id}`, group: '결제', href: `/admin/payments?q=${enc}&open=${p.id}`, title: `${p.userName || '고객'} → ${p.proName || '사회자'}`, sub: [p.event?.title, p.event?.date].filter(Boolean).join(' · '), right: `${num(p.amount)}원 · ${PAY_STATUS[p.status] || p.status}`, name: p.userName || '?' })),
      ]);
      setBusy(false);
      setCur(0);
    }, 260);
    return () => window.clearTimeout(t);
  }, [q, open]);

  const all = useMemo(() => [...screens, ...hits], [screens, hits]);
  const at = Math.min(cur, Math.max(0, all.length - 1));

  const go = async (h: Hit) => {
    onClose();
    if (!(await canLeave())) return;
    if (!jumpHere(h.href)) router.push(h.href);
  };

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.isComposing) return;
      if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); onClose(); }
      else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        e.preventDefault();
        const next = Math.min(all.length - 1, Math.max(0, at + (e.key === 'ArrowDown' ? 1 : -1)));
        setCur(next);
        listEl.current?.querySelector(`[data-i="${next}"]`)?.scrollIntoView({ block: 'nearest' });
      } else if (e.key === 'Enter' && all[at]) { e.preventDefault(); void go(all[at]); }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, all, at]);

  if (!alive || typeof document === 'undefined') return null;
  let prevGroup = '';
  return createPortal(
    <div className={`ad3 ad3-pal-root ${on ? 'on' : ''}`}>
      <button type="button" className="ad3-dim" aria-label="닫기" tabIndex={-1} onClick={onClose} />
      <div className="ad3-pal" role="dialog" aria-modal="true" aria-label="전체 찾기">
        <label className="ad3-pal-in">
          <IcSearch size={20} />
          <input ref={input} value={q} onChange={(e) => setQ(e.target.value)} placeholder="회원 이름 · 번호, 결제, 화면 이름" aria-label="전체 찾기" autoComplete="off" spellCheck={false} />
          {busy && <span className="ad3-spin sm" aria-label="찾는 중" />}
        </label>
        <div ref={listEl} className="ad3-pal-list" role="listbox" aria-label="찾은 것">
          {all.map((h, i) => {
            const head = h.group !== prevGroup ? h.group : null;
            prevGroup = h.group;
            return (
              <div key={h.key}>
                {head && <p className="ad3-pal-t">{head}</p>}
                <button type="button" role="option" aria-selected={i === at} data-i={i} className={`ad3-pal-row ${i === at ? 'cur' : ''}`} style={{ ['--i' as string]: Math.min(i, 10) } as CSSProperties} onMouseMove={() => { if (i !== at) setCur(i); }} onClick={() => void go(h)}>
                  {!h.plain && <Avatar src={h.photo} name={h.name} size="sm" />}
                  <div><span className="ad3-c1">{h.title}</span>{h.sub && <span className="ad3-c2">{h.sub}</span>}</div>
                  {h.right && <span className="r">{h.right}</span>}
                </button>
              </div>
            );
          })}
          {!all.length && !busy && <div className="ad3-empty mini"><b>찾은 게 없어요</b><p>이름은 두 글자, 전화번호는 네 자리부터 찾아요</p></div>}
          {!all.length && busy && <div className="ad3-empty mini"><p>찾고 있어요</p></div>}
        </div>
        <div className="ad3-pal-foot"><span><kbd>↑↓</kbd>옮기기</span><span><kbd>Enter</kbd>열기</span><span><kbd>Esc</kbd>닫기</span></div>
      </div>
    </div>,
    document.body,
  );
}
