'use client';

import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { usePathname, useSearchParams } from 'next/navigation';
import { extractAdminError, type AdminErrorInfo } from '../adminError';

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
/** 지금 기록 칸의 우리 표시(상세 판이 만든 칸 · 저장 지킴이 끼워 둔 칸)를 지키며 주소만 고쳐 쓴다 */
export function rewriteUrl(url: string, sameJump = false) {
  const s = window.history.state;
  window.history.replaceState({ adPushed: !!s?.adPushed, adGuard: !!s?.adGuard, adJump: sameJump && !!s?.adJump }, '', url);
}

/**
 * 지금 화면 안의 주소(?open= 등)면 서버를 다녀오지 않고 바로 연다. 다른 화면이면 false.
 * adJump = 건너뛰어 연 판 — 닫으면(또는 뒤로가기) 보던 거르기 그대로 돌아온다.
 */
export function jumpHere(href: string) {
  const to = new URL(href, window.location.href);
  if (to.pathname !== window.location.pathname) return false;
  const url = `${to.pathname}${to.search}`;
  const s = window.history.state;
  const mark = to.searchParams.has('open') ? { adPushed: true, adJump: true } : {};
  if (s?.adPushed) window.history.replaceState({ ...mark, adGuard: !!s.adGuard }, '', url);
  else window.history.pushState(mark, '', url);
  return true;
}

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
  /** 뒤로가기로 판을 닫는 중 — 도착한 주소에 다시 적을 값 */
  const landing = useRef<T | null>(null);
  const path = useRef('');
  path.current = usePathname() || '';

  const follow = useCallback(() => {
    if (window.location.pathname !== path.current) return; // 다른 화면으로 떠나는 중
    if (landing.current) {
      // 판을 연 뒤 바꾼 거르기는 그대로 두고 판만 닫는다
      const keep = landing.current;
      landing.current = null;
      rewriteUrl(urlOf(base.current, keep));
      return;
    }
    const next = readUrl(base.current, hereParams());
    if (Object.keys(next).every((k) => next[k] === live.current[k])) return;
    live.current = next;
    setState(next);
  }, []);
  useEffect(() => { if (!landing.current) follow(); }, [params, follow]);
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
    else rewriteUrl(url, Object.keys(patch).every((k) => k === 'open')); // 줄만 옮기면 건너뛴 표시를 지킨다
  }, []);

  /** 상세 판 닫기 — 열 때 만든 뒤로가기 칸이 있으면 그 칸을 되돌리고, 없으면 주소만 지운다 */
  const shut = useCallback((patch: Partial<T>) => {
    if (!window.history.state?.adPushed) { set(patch); return; }
    if (window.history.state.adJump) { window.history.back(); return; } // 건너뛰기 앞의 거르기로
    const next = { ...live.current, ...patch } as T;
    live.current = next;
    setState(next);
    landing.current = next;
    window.history.back();
  }, [set]);

  return [state, set, shut] as const;
}

/**
 * 주소의 open=ID 와 짝인 상세 판 — 줄을 누르면 열고(뒤로가기 한 칸), ↑↓ 는 그 칸 안에서 옮긴다.
 * 거르기를 바꾸거나 지워서 목록에 없어진 줄이면 저절로 닫힌다.
 * loose = 목록에 없는 ID 도 연다(⌘K 로 찾아온 회원 등 — 상세를 따로 불러오는 화면만). 지운 뒤에는 직접 close 를 부를 것.
 */
export function useOpenRow<T, U extends UrlShape & { open: string }>(
  list: { rows: T[]; loading: boolean; stale: boolean },
  getId: (row: T) => string,
  [url, set, shut]: readonly [U, (patch: Partial<U>, how?: 'replace' | 'push') => void, (patch: Partial<U>) => void],
  loose = false,
) {
  const { rows, loading, stale } = list;
  const id = url.open;
  const i = id ? rows.findIndex((r) => getId(r) === id) : -1;
  useEffect(() => {
    if (!loose && id && !loading && !stale && i < 0) set({ open: '' } as Partial<U>);
  }, [loose, id, i, loading, stale, set]);
  const open = (row: T) => set({ open: getId(row) } as Partial<U>, id ? 'replace' : 'push');
  return {
    id: i >= 0 || loose ? id : '',
    row: i >= 0 ? rows[i] : null,
    open,
    close: () => shut({ open: '' } as Partial<U>),
    onPrev: i > 0 ? () => open(rows[i - 1]) : null,
    onNext: i >= 0 && i < rows.length - 1 ? () => open(rows[i + 1]) : null,
  };
}

/**
 * 하나 불러오기(상세 판 · 고치는 화면) — key 가 바뀌면 새로 받는다. ↑↓ 로 빠르게 넘기면 마지막 것만 부른다.
 * key 가 null 이면 쉰다. reload() 는 지금 값을 둔 채 조용히 다시 받는다.
 * keep = 다음 값이 올 때까지 앞 값을 보여 준다(달·기간을 바꿀 때 숫자가 0 으로 떨어졌다 오르지 않게).
 */
export function useAdOne<T>(key: string | null | undefined, load: (key: string) => Promise<T>, keep = false) {
  const [got, setGot] = useState<{ key: string; v: T } | null>(null);
  const [fail, setFail] = useState<{ key: string; e: AdminErrorInfo } | null>(null);
  const seq = useRef(0);
  const loadRef = useRef(load);
  loadRef.current = load;
  const gotRef = useRef(got);
  gotRef.current = got;

  const run = useCallback(async (k: string) => {
    const my = ++seq.current;
    try {
      const v = await loadRef.current(k);
      if (my !== seq.current) return;
      setGot({ key: k, v });
      setFail(null);
    } catch (e) {
      if (my === seq.current) setFail({ key: k, e: extractAdminError(e) });
    }
  }, []);
  useEffect(() => {
    if (!key) { seq.current += 1; return; }
    if (gotRef.current?.key === key) return;
    const t = window.setTimeout(() => void run(key), gotRef.current ? 110 : 0);
    return () => window.clearTimeout(t);
  }, [key, run]);
  useEffect(() => () => { seq.current += 1; }, []);

  const fresh = !!got && got.key === key;
  const data = got && (fresh || (keep && !!key)) ? got.v : null;
  const error = fail && fail.key === key ? fail.e : null;
  return {
    data,
    error,
    loading: !!key && !fresh && !error,
    reload: useCallback(async () => { if (key) await run(key); }, [key, run]),
    /** 저장 응답 등으로 값을 바로 갈아 끼운다 */
    put: useCallback((v: T) => { if (key) { seq.current += 1; setGot({ key, v }); setFail(null); } }, [key]),
  };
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
  !!document.querySelector('.ad3-modal-root, .ad3-dlg-root, .ad3-pal-root, .ad3-sheet-root.on, .ad3-drawer-root.on, .ad3-viewer, .ad3-pop, .ad3-datepop');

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

/**
 * 한 번에 다 받는 짧은 목록 — 거르기는 화면에서 바로 하고, key(거르기 묶음)가 바뀔 때마다 줄이 다시 떠오르게 한다.
 * 돌려주는 값을 그대로 <Table list> · useOpenRow 에 넣는다.
 */
export function useAdView<T, X>(list: AdList<T, X>, key: string, keep: (row: T) => boolean) {
  const turn = useRef({ key, n: 0 });
  if (turn.current.key !== key) turn.current = { key, n: turn.current.n + 1 };
  const rows = list.rows.filter(keep);
  return { ...list, rows, total: rows.length, round: list.round * 1000 + turn.current.n };
}

/** 메뉴 뱃지(승인 n · 보류 n)를 바로 다시 세게 한다 */
export const recountBadges = () => window.dispatchEvent(new Event('admin:recount'));

/** 값이 멈춘 뒤 ms 지나면 따라가는 값(미리보기 칸 글자 등) */
export function useDebounced<T>(value: T, ms = 300) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = window.setTimeout(() => setV(value), ms);
    return () => window.clearTimeout(t);
  }, [value, ms]);
  return v;
}
