'use client';

/* TM 상담 — 로그인 토큰과 읽기 · 바꾸기 한곳(261226).
 *  · 우리 관리자면 로그인 없이 — 서버가 갖고 있는 연결(SHARED)을 함께 쓴다. 아직 연결 전이거나 끊겼을 때만 연결 카드.
 *  · 내 TM 계정으로 따로 들어가면 그 토큰은 이 브라우저에만. 끊기면(tm_auth) 지우고 함께 쓰는 연결로.
 *  · 화면이 보일 때만 몇 초마다 새로 받고, 바뀐 게 없으면 서버가 { same } 만 준다.
 *  · 바꾸는 요청은 끝날 때까지 하나씩. 그사이 떠난 읽기 응답은 버린다(앞 화면이 새 화면을 덮지 않게). */
import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { usePathname } from 'next/navigation';
import toast from 'react-hot-toast';
import { extractAdminError, type AdminErrorInfo } from '../adminError';
import { adminFetch } from '../adminFetch';
import { failText } from '../ad3/bits';
import type { TmAct, TmData, TmDone, TmErrorCode, TmLoad, TmLoaded, TmLoadQuery, TmLoginResult, TmMe, TmPing, TmView } from '../../../../../../../api/src/tm/contract';

export type * from '../../../../../../../api/src/tm/contract';

const KEY = 'ft-admin-tm';
const PATH = '/api/v1/admin/tm';
/** 저장은 읽기 + 저장이라 20초까지 걸릴 수 있다 */
const WAIT = 25_000;
/** 서버가 갖고 있는 연결을 쓴다는 표시 — 진짜 토큰이 아니다(api tm.shared.ts) */
const SHARED = 'freetiful-shared';
const readToken = () => { try { return localStorage.getItem(KEY) || SHARED; } catch { return SHARED; } };
const writeToken = (t: string) => { try { if (t) localStorage.setItem(KEY, t); else localStorage.removeItem(KEY); } catch { /* 저장이 막힌 브라우저 — 이번에만 */ } };
export const tmCode = (e: unknown) => (e as { response?: { data?: { code?: TmErrorCode } } })?.response?.data?.code;

type Meta = Pick<TmLoaded, 'me' | 'seats' | 'duty' | 'latest'>;
type Store = {
  token: string;
  me: TmMe | null;
  duty: string[];
  online: TmPing['online'];
  label: (seat: string) => string;
  /** 로그인이 끊긴 까닭(로그인 카드에 보인다) */
  why: string;
  send: <T>(body: object) => Promise<T>;
  take: (res: TmLoaded) => void;
  /** share = 우리 관리자 모두가 로그인 없이 쓰게 연결한다 */
  login: (by: { google: string; nonce: string } | { email: string; password: string }, share: boolean) => Promise<void>;
  /** 다른 TM 계정으로 — 로그인 카드를 연다 */
  signOut: () => void;
  /** 스스로 로그인 카드를 연 상태 */
  switching: boolean;
  /** 함께 쓰는 연결로 */
  join: () => void;
  /** 함께 쓰는 연결로 보고 있다(비밀번호는 못 바꾼다) */
  common: boolean;
  /** 새 비밀번호를 정했다 — 토큰은 그대로라 바로 이어서 쓴다 */
  passed: () => void;
  /** 지금 보고 있는 상담(없으면 0) — 다른 상담원에게 '보는 중'으로 보인다 */
  watch: (room: number) => void;
};
const Ctx = createContext<Store | null>(null);
export const useTmStore = () => useContext(Ctx) as Store;

/** 앞에 받은 화면 — 다시 들어오면 바로 보여 주고 새 값으로 갈아 끼운다 */
const cache = new Map<string, TmLoaded>();

export function TmProvider({ children }: { children: ReactNode }) {
  const [token, setToken] = useState(readToken);
  const [why, setWhy] = useState('');
  const [switching, setSwitching] = useState(false);
  const [meta, setMeta] = useState<Meta | null>(null);
  const [online, setOnline] = useState<TmPing['online']>([]);
  const live = useRef(token);
  live.current = token;
  const room = useRef(0);
  const seatRef = useRef('');
  seatRef.current = meta?.me.seat || '';
  const count = useRef<number | null>(null);

  const drop = useCallback((next: string, reason = '') => {
    cache.clear();
    count.current = null;
    setMeta(null);
    setOnline([]);
    setWhy(reason);
    setSwitching(false);
    setToken(next);
  }, []);
  // 다른 탭에서 로그인 · 로그아웃하면 따라간다
  useEffect(() => {
    const on = (e: StorageEvent) => { if (e.key === KEY && (e.newValue || SHARED) !== live.current) drop(e.newValue || SHARED); };
    window.addEventListener('storage', on);
    return () => window.removeEventListener('storage', on);
  }, [drop]);

  const send = useCallback(async <T,>(body: object): Promise<T> => {
    const mine = live.current;
    try {
      return await adminFetch('POST', PATH, body, { headers: { 'x-tm-token': mine }, timeout: WAIT, keepCache: true });
    } catch (e) {
      if (tmCode(e) === 'tm_auth' && live.current === mine) {
        writeToken('');
        if (mine === SHARED) drop('', failText(e, '')); else drop(SHARED); // 내 토큰이 끊기면 함께 쓰는 연결로
      }
      throw e;
    }
  }, [drop]);

  const take = useCallback((res: TmLoaded) => {
    setMeta({ me: res.me, seats: res.seats, duty: res.duty, latest: res.latest });
    if (count.current != null && res.latest.count > count.current) toast.success(`새 신청이 들어왔어요 · ${res.latest.name}`);
    count.current = res.latest.count;
  }, []);

  const login = useCallback(async (by: { google: string; nonce: string } | { email: string; password: string }, share: boolean) => {
    const r: TmLoginResult = await adminFetch('POST', `${PATH}/login`, { ...by, share }, { timeout: WAIT, keepCache: true });
    drop(r.shared ? SHARED : r.token);
    writeToken(r.shared ? '' : r.token);
    if (share && !r.shared) toast(r.me.admin ? '이 브라우저에서만 로그인했어요' : 'TM 관리자 자리가 아니라 이 브라우저에서만 로그인했어요');
    setMeta({ me: r.me, seats: [{ id: r.me.seat, label: r.me.label }], duty: [], latest: { count: 0, name: '' } });
  }, [drop]);

  const signOut = useCallback(() => {
    if (seatRef.current) void send({ action: 'ping', who: seatRef.current, off: true }).catch(() => undefined);
    writeToken('');
    drop('');
    setSwitching(true);
  }, [drop, send]);
  const join = useCallback(() => drop(SHARED), [drop]);

  const passed = useCallback(() => setMeta((m) => m && { ...m, me: { ...m.me, must: false } }), []);

  // 접속 표시 — TM 화면을 열어 둔 동안 3초마다. 나가면 바로 끈다
  const seat = meta?.me.seat || '';
  const can = !!token && !!seat && !meta?.me.must;
  const beat = useRef<() => void>(() => undefined);
  useEffect(() => {
    if (!can) return;
    let busy = false;
    beat.current = () => {
      if (busy) return;
      busy = true;
      send<TmPing>({ action: 'ping', who: seat, room: room.current })
        .then((r) => setOnline((was) => (JSON.stringify(was) === JSON.stringify(r.online) ? was : r.online)))
        .catch(() => undefined)
        .finally(() => { busy = false; });
    };
    beat.current();
    const t = window.setInterval(() => beat.current(), 3000);
    return () => {
      window.clearInterval(t);
      beat.current = () => undefined;
      if (live.current) void send({ action: 'ping', who: seat, off: true }).catch(() => undefined);
    };
  }, [can, seat, send]);
  const watch = useCallback((id: number) => { if (room.current !== id) { room.current = id; beat.current(); } }, []);

  const label = useCallback((id: string) => meta?.seats.find((s) => s.id === id)?.label || id, [meta]);
  const store = useMemo<Store>(() => ({ token, me: meta?.me || null, duty: meta?.duty || [], online, label, why, send, take, login, signOut, switching, join, common: token === SHARED, passed, watch }), [token, meta, online, label, why, send, take, login, signOut, switching, join, passed, watch]);
  return <Ctx.Provider value={store}>{children}</Ctx.Provider>;
}

/** 바꾼 결과 — 실패하면 null(까닭은 이미 알림으로 보였다) */
export type Act = (body: TmAct, how?: { /** 되면 띄울 글 */ ok?: string; /** 알림을 부르는 쪽이 맡는다 */ quiet?: (e: unknown) => void }) => Promise<TmDone | null>;

/**
 * 화면 하나 읽기 — q 가 바뀌면 새로 받고, every 마다(창이 보일 때만) 바뀐 게 있나 묻는다.
 * data 는 다음 것이 올 때까지 앞의 것을 보여 준다. fresh = 지금 q 의 것이 맞는지.
 */
export function useTm<V extends TmView>(q: { view: V } & Omit<TmLoadQuery, 'view' | 'seen'>, every = 6000) {
  const { send, take } = useTmStore();
  const path = usePathname();
  const key = JSON.stringify([q.view, q.room || 0, q.open || '', q.kind || '']);
  const [hit, setHit] = useState<{ key: string; res: TmLoaded } | null>(() => { const res = cache.get(key); return res ? { key, res } : null; });
  const [error, setError] = useState<AdminErrorInfo | null>(null);
  const [acting, setActing] = useState(0);
  const now = useRef({ key, q });
  now.current = { key, q };
  const seq = useRef(0);
  const gone = useRef(false);
  const misses = useRef(0);

  const put = useCallback((k: string, res: TmLoaded) => {
    cache.set(k, res);
    if (cache.size > 40) cache.delete(cache.keys().next().value as string);
    take(res);
    if (now.current.key === k) setHit({ key: k, res });
  }, [take]);

  const pull = useCallback(async () => {
    const my = ++seq.current;
    const { key: k, q: ask } = now.current;
    try {
      const r = await send<TmLoad>({ action: 'load', ...ask, seen: cache.get(k)?.seen });
      if (gone.current || my !== seq.current) return;
      misses.current = 0;
      setError(null);
      if (!('seen' in r)) { const res = cache.get(k); if (res) setHit((h) => (h?.res === res ? h : { key: k, res })); } else put(k, r);
    } catch (e) {
      if (gone.current || my !== seq.current) return;
      misses.current += 1;
      // 잠깐 끊긴 건 다음 번에 저절로 낫는다 — 보던 게 있으면 세 번 이어 안 될 때만 알린다
      if (!cache.has(k) || misses.current >= 3) setError(extractAdminError(e));
    }
  }, [put, send]);

  useEffect(() => {
    gone.current = false;
    let t = 0;
    let stop = false;
    const loop = async () => {
      window.clearTimeout(t);
      if (document.visibilityState === 'visible') await pull();
      if (!stop) t = window.setTimeout(() => void loop(), every);
    };
    const res = cache.get(key);
    if (res) setHit({ key, res });
    void loop();
    const seen = () => { if (document.visibilityState === 'visible') void loop(); };
    document.addEventListener('visibilitychange', seen);
    return () => { stop = true; gone.current = true; window.clearTimeout(t); document.removeEventListener('visibilitychange', seen); };
  }, [key, every, pull, path]);

  const act: Act = useCallback(async (body, how = {}) => {
    const { key: k, q: ask } = now.current;
    seq.current += 1;
    setActing((n) => n + 1);
    try {
      const r = await send<TmDone>({ ...body, then: ask });
      seq.current += 1;
      if (r.fresh) put(k, r.fresh); else void pull();
      if (r.notice) toast(r.notice); else if (how.ok) toast.success(how.ok);
      return r;
    } catch (e) {
      seq.current += 1;
      const code = tmCode(e);
      if (how.quiet) how.quiet(e); else if (code !== 'tm_auth') toast.error(failText(e, '바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요'));
      if (code !== 'tm_auth' && code !== 'bad') void pull(); // 그사이 바뀌었거나 됐는지 모르는 때 — 지금 값으로 맞춘다
      return null;
    } finally {
      setActing((n) => n - 1);
    }
  }, [pull, put, send]);

  const res = hit && (hit.res.view === q.view ? hit.res : null);
  return { data: (res?.data || null) as TmData[V] | null, fresh: hit?.key === key, error, act, busy: acting > 0, reload: pull };
}
