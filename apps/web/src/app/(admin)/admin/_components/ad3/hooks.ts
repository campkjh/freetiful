'use client';

import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { usePathname, useSearchParams } from 'next/navigation';
import { extractAdminError, type AdminErrorInfo } from '../ErrorPanel';

/* ─────────────────────────────────────────────────────────────
 * 어드민 3.0 공용 훅
 *  · useUrlState  — 고른 거르기를 주소에 남긴다(새로고침 · 뒤로가기에 그대로)
 *  · useAdList    — 목록 불러오기(거르기가 바뀌면 처음부터, 앞 응답이 늦게 와도 안 섞임, 이어 불러오기)
 *  · useWidth     — 폭 단계(넓음 1256↑ / 중간 700~1255 / 좁음 699↓)
 *  · useAdKeys    — 글자 칸·창이 떠 있을 땐 쉬는 단축키
 * ──────────────────────────────────────────────────────────── */

export const useIsoLayoutEffect = typeof window === 'undefined' ? useEffect : useLayoutEffect;

type UrlShape = Record<string, string>;

function readUrl<T extends UrlShape>(defaults: T, from: URLSearchParams | null): T {
  const out: UrlShape = { ...defaults };
  for (const k of Object.keys(defaults)) {
    const v = from?.get(k);
    if (v != null) out[k] = v;
  }
  return out as T;
}
const hereParams = () => new URLSearchParams(window.location.search);

function urlOf(defaults: UrlShape, state: UrlShape) {
  const sp = hereParams();
  for (const k of Object.keys(defaults)) {
    if (state[k] && state[k] !== defaults[k]) sp.set(k, state[k]);
    else sp.delete(k);
  }
  const q = sp.toString();
  return `${window.location.pathname}${q ? `?${q}` : ''}${window.location.hash}`;
}

/**
 * 주소(?status=pending&q=…)와 짝인 상태. 기본값과 같은 값은 주소에 안 남긴다.
 *  · set(바꿀 것) 은 지금 주소 칸을 고쳐 쓰고, set(바꿀 것, 'push') 는 뒤로가기 한 칸을 만든다(상세 판 열기).
 *  · 처음 값은 useSearchParams 로 읽는다 — 메뉴로 옮겨 온 첫 그림에선 window.location 이 아직 앞 화면 주소다.
 *    (어드민 틀은 로그인 확인이 끝난 뒤 브라우저에서만 화면을 그려서, 빌드 때 이 훅이 서버에서 불릴 일이 없다)
 *  · 뒤로가기·⌘K 로 주소만 바뀌면 그 값으로 따라간다(늦게 온 앞 값에 밀리지 않게 진짜 주소를 다시 읽는다).
 */
export function useUrlState<T extends UrlShape>(defaults: T) {
  const base = useRef(defaults);
  const params = useSearchParams();
  const [state, setState] = useState<T>(() => readUrl(defaults, params as unknown as URLSearchParams));
  const live = useRef(state);
  const path = useRef('');
  path.current = usePathname() || '';

  const follow = useCallback(() => {
    if (window.location.pathname !== path.current) return; // 다른 화면으로 떠나는 중
    const next = readUrl(base.current, hereParams());
    if (Object.keys(next).every((k) => next[k] === live.current[k])) return;
    live.current = next;
    setState(next);
  }, []);
  useEffect(() => { follow(); }, [params, follow]);
  useEffect(() => {
    window.addEventListener('popstate', follow);
    return () => window.removeEventListener('popstate', follow);
  }, [follow]);

  const set = useCallback((patch: Partial<T>, how: 'replace' | 'push' = 'replace') => {
    const next = { ...live.current, ...patch } as T;
    if (Object.keys(next).every((k) => next[k] === live.current[k])) return;
    live.current = next;
    setState(next);
    const url = urlOf(base.current, next);
    // Next(14.1+) 가 자기 값(__NA 등)을 스스로 옮겨 붙인다 — 우리 표시만 넘긴다
    if (how === 'push') window.history.pushState({ adPushed: true }, '', url);
    else window.history.replaceState({ adPushed: !!window.history.state?.adPushed }, '', url);
  }, []);

  return [state, set] as const;
}

/** 상세 판을 닫는다 — 열 때 만든 뒤로가기 칸이 있으면 그 칸을 되돌리고, 없으면 주소만 지운다 */
export function closePushed(clear: () => void) {
  if (window.history.state?.adPushed) window.history.back();
  else clear();
}

/** 폭 단계 — 조절 칸을 늘 펴 둘지(wide) · 단추로 펼칠지(mid) · 아래 시트로 낼지(slim) */
export type AdWidth = 'wide' | 'mid' | 'slim';
const widthNow = (): AdWidth => {
  if (typeof window === 'undefined') return 'wide';
  if (window.matchMedia('(min-width: 1256px)').matches) return 'wide';
  return window.matchMedia('(min-width: 700px)').matches ? 'mid' : 'slim';
};
export function useWidth(): AdWidth {
  const [w, setW] = useState<AdWidth>(widthNow);
  useEffect(() => {
    const on = () => setW(widthNow());
    const a = window.matchMedia('(min-width: 1256px)');
    const b = window.matchMedia('(min-width: 700px)');
    on();
    a.addEventListener('change', on);
    b.addEventListener('change', on);
    return () => { a.removeEventListener('change', on); b.removeEventListener('change', on); };
  }, []);
  return w;
}

/** 창·시트·찾기·알림창이 떠 있나 — 떠 있으면 목록 단축키를 쉰다 */
export const adBusyOverlay = () =>
  !!document.querySelector('.ad3-modal-root, .adm-modal-root, .adm-dlg-root, .ad3-pal-root, .ad3-sheet-root.on, .ad3-drawer-root.on, .adm-photo-viewer, .ad3-pop, .adm-datepop, .adm-pi-zoom');

export function isTyping(t: EventTarget | null) {
  const el = t as HTMLElement | null;
  if (!el || !el.tagName) return false;
  return /^(INPUT|TEXTAREA|SELECT)$/.test(el.tagName) || el.isContentEditable;
}

/** 창 전체 단축키 — 글자 치는 중이거나 창이 떠 있으면 안 부른다 */
export function useAdKeys(fn: (e: KeyboardEvent) => void, enabled = true) {
  const ref = useRef(fn);
  ref.current = fn;
  useEffect(() => {
    if (!enabled) return;
    const on = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing || isTyping(e.target) || adBusyOverlay()) return;
      ref.current(e);
    };
    window.addEventListener('keydown', on);
    return () => window.removeEventListener('keydown', on);
  }, [enabled]);
}

export type AdPage<T, X> = { rows: T[]; total?: number; hasMore?: boolean; extra?: X };

/**
 * 목록 — key(거르기 묶음)가 바뀌면 처음부터 다시 받는다.
 *  · 처음엔 뼈대(loading), 거르기를 바꾸면 앞 목록을 옅게 남긴 채(stale) 새 줄로 갈아 끼운다.
 *  · 늦게 온 앞 응답은 버린다(번호표).
 */
export function useAdList<T, X = undefined>({ key, limit = 30, load, getId, enabled = true }: {
  key: string;
  limit?: number;
  load: (page: number, limit: number) => Promise<AdPage<T, X>>;
  getId: (row: T) => string;
  enabled?: boolean;
}) {
  const [rows, setRows] = useState<T[]>([]);
  const [total, setTotal] = useState(0);
  const [extra, setExtra] = useState<X | undefined>(undefined);
  const [hasMore, setHasMore] = useState(false);
  const [loading, setLoading] = useState(true);
  const [stale, setStale] = useState(false);
  const [moreLoading, setMoreLoading] = useState(false);
  const [error, setError] = useState<AdminErrorInfo | null>(null);
  /** 거르기가 바뀌어 새로 받은 횟수 — 표가 줄을 다시 떠오르게 하는 열쇠 */
  const [round, setRound] = useState(0);

  const seq = useRef(0);
  const page = useRef(1);
  const busyMore = useRef(false);
  const loadRef = useRef(load);
  loadRef.current = load;
  const idRef = useRef(getId);
  idRef.current = getId;
  const rowsRef = useRef<T[]>([]);
  rowsRef.current = rows;

  const settle = (res: AdPage<T, X>, count: number) => {
    setTotal(res.total ?? count);
    if (res.extra !== undefined) setExtra(res.extra);
    setHasMore(res.hasMore ?? (typeof res.total === 'number' ? count < res.total && res.rows.length > 0 : res.rows.length >= limit));
  };

  const first = useCallback(async (quiet: boolean) => {
    const my = ++seq.current;
    busyMore.current = false;
    setMoreLoading(false);
    if (!quiet) {
      if (rowsRef.current.length) setStale(true);
      else setLoading(true);
    }
    try {
      const res = await loadRef.current(1, limit);
      if (my !== seq.current) return;
      setError(null);
      if (quiet && page.current > 1) {
        // 조용히 다시 받기 — 이미 펼친 뒤쪽 줄은 두고 앞쪽만 새 값으로
        const fresh = new Map(res.rows.map((r) => [idRef.current(r), r]));
        const kept = rowsRef.current.slice(limit).filter((r) => !fresh.has(idRef.current(r)));
        const merged = [...res.rows, ...kept];
        setRows(merged);
        settle(res, merged.length);
      } else {
        page.current = 1;
        setRows(res.rows);
        settle(res, res.rows.length);
        if (!quiet) setRound((n) => n + 1);
      }
    } catch (e) {
      if (my !== seq.current) return;
      setError(extractAdminError(e));
      if (!quiet) { setRows([]); setTotal(0); setHasMore(false); }
    } finally {
      if (my === seq.current) { setLoading(false); setStale(false); }
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [limit]);

  useEffect(() => {
    if (!enabled) return;
    page.current = 1;
    void first(false);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, enabled]);

  useEffect(() => () => { seq.current += 1; }, []);

  const more = useCallback(async () => {
    if (busyMore.current) return;
    busyMore.current = true;
    const my = seq.current;
    setMoreLoading(true);
    try {
      const next = page.current + 1;
      const res = await loadRef.current(next, limit);
      if (my !== seq.current) return;
      page.current = next;
      const seen = new Set(rowsRef.current.map((r) => idRef.current(r)));
      const merged = [...rowsRef.current, ...res.rows.filter((r) => !seen.has(idRef.current(r)))];
      setRows(merged);
      settle(res, merged.length);
    } catch (e) {
      if (my === seq.current) { setError(extractAdminError(e)); setHasMore(false); }
    } finally {
      if (my === seq.current) { setMoreLoading(false); busyMore.current = false; }
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [limit]);

  const patch = useCallback((id: string, p: Partial<T> | ((row: T) => T)) => {
    setRows((list) => list.map((r) => (idRef.current(r) === id ? (typeof p === 'function' ? p(r) : { ...r, ...p }) : r)));
  }, []);
  const remove = useCallback((ids: string | string[]) => {
    const dead = new Set(Array.isArray(ids) ? ids : [ids]);
    setRows((list) => list.filter((r) => !dead.has(idRef.current(r))));
    setTotal((n) => Math.max(0, n - dead.size));
  }, []);

  return {
    rows, setRows, total, setTotal, extra, setExtra, hasMore, loading, stale, moreLoading, error, setError, round,
    more, patch, remove,
    /** 조용히 다시 받기(줄은 그대로 두고 값만) */
    refresh: useCallback(() => first(true), [first]),
    /** 처음부터 다시 받기 */
    reload: useCallback(() => first(false), [first]),
  };
}
export type AdList<T, X = undefined> = ReturnType<typeof useAdList<T, X>>;

/** 값이 멈춘 뒤 ms 지나면 따라가는 값(미리보기 칸 글자 등) */
export function useDebounced<T>(value: T, ms = 300) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = window.setTimeout(() => setV(value), ms);
    return () => window.clearTimeout(t);
  }, [value, ms]);
  return v;
}
