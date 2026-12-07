'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { usePathname } from 'next/navigation';
import { useAuthStore } from '@/lib/store/auth.store';
import { freshSavedAccountToken, rememberCurrentAccount, useAccountsStore } from '@/lib/store/accounts.store';
import { usersApi, type MergeGuestResult, type MergeGuestSummary } from '@/lib/api/users.api';
import { useBodyScrollLock } from '@/lib/hooks/useBodyScrollLock';

/* ─────────────────────────────────────────────────────────────
 * '같은 번호로 쓰던 계정이 있어요 — 합칠까요?'(261207 사장 '같은 전화번호일 때 병합하시겠냐 팝업 · 다른 계정들도').
 *  카카오·네이버로 로그인했는데 견적이 예전 비회원(퀵매칭 '고객XXXX') 계정으로 가던 문제(박초롱 고객 문의).
 *  본인 확인은 서버가 한다(account-merge.service) — 화면은 둘 중 하나로 연다.
 *   ① 기기: 계정 전환 목록(freetiful-accounts-v1)에 비회원 계정이 남아 있으면 → 그 토큰으로 바로 합치기.
 *   ② 번호: 설정에서 번호 저장이 409(다른 계정 번호)거나, 로그인한 채 퀵매칭에 다른 번호를 적었으면
 *      → 'freetiful:merge-phone' 이벤트 / sessionStorage 'freetiful-merge-phone' → 카카오 알림톡 인증번호 → 합치기.
 *  '다음에' 는 7일 동안 다시 안 묻는다.
 * ──────────────────────────────────────────────────────────── */

export const MERGE_PHONE_EVENT = 'freetiful:merge-phone';
export const MERGE_PHONE_HINT_KEY = 'freetiful-merge-phone';
const DISMISS_KEY = 'freetiful-merge-dismissed-v1';
const SCANNED_KEY = 'freetiful-merge-scanned';
const DISMISS_MS = 7 * 24 * 60 * 60 * 1000;

/** 다른 화면에서 '이 번호로 합칠 기록이 있나 물어봐' */
export function askMergeByPhone(phone: string) {
  const digits = phone.replace(/\D/g, '');
  if (!digits) return;
  window.dispatchEvent(new CustomEvent(MERGE_PHONE_EVENT, { detail: { phone: digits } }));
}

type Offer =
  | { kind: 'device'; accountId: string; guestToken: string; guest: MergeGuestSummary }
  | { kind: 'phone'; phone: string; masked: string | null; step: 'ask' | 'code' };

const readMap = (key: string, store: 'local' | 'session'): Record<string, number> => {
  try {
    const raw = (store === 'local' ? localStorage : sessionStorage).getItem(key);
    const v = raw ? JSON.parse(raw) : {};
    return v && typeof v === 'object' ? v : {};
  } catch {
    return {};
  }
};
const writeMap = (key: string, store: 'local' | 'session', map: Record<string, number>) => {
  try { (store === 'local' ? localStorage : sessionStorage).setItem(key, JSON.stringify(map)); } catch {}
};
const isDismissed = (key: string) => Date.now() - (readMap(DISMISS_KEY, 'local')[key] || 0) < DISMISS_MS;
const errText = (e: any, fallback: string) => {
  const m = e?.response?.data?.message;
  return typeof m === 'string' && m ? m : fallback;
};

function countLine(c: MergeGuestSummary['counts'] | MergeGuestResult['moved']) {
  return [
    c.requests ? `견적 요청 ${c.requests}건` : '',
    c.chats ? `채팅방 ${c.chats}개` : '',
    c.quotations ? `받은 견적서 ${c.quotations}개` : '',
    c.payments ? `결제 ${c.payments}건` : '',
  ].filter(Boolean);
}

export default function GuestMergePrompt() {
  const user = useAuthStore((s) => s.user);
  const accessToken = useAuthStore((s) => s.accessToken);
  const accounts = useAccountsStore((s) => s.accounts);
  const hydrated = useAccountsStore((s) => s.hasHydrated);
  const pathname = usePathname() || '';
  const [offer, setOffer] = useState<Offer | null>(null);
  const [done, setDone] = useState<MergeGuestResult | null>(null);
  const [closing, setClosing] = useState(false);
  const [busy, setBusy] = useState(false);
  const [code, setCode] = useState('');
  const [error, setError] = useState('');
  const scanning = useRef(false);
  const openRef = useRef(false);
  openRef.current = !!offer || !!done;

  const isMember = !!user?.id && !!accessToken && (user.role || 'general') === 'general';
  const blockedPath = pathname.startsWith('/auth') || pathname.startsWith('/admin') || pathname.startsWith('/email');

  useBodyScrollLock(!!offer || !!done);

  // ① 기기에 남은 비회원 계정 — 계정마다 이 탭에서 한 번만 묻는다
  useEffect(() => {
    if (!isMember || !hydrated || blockedPath || scanning.current || openRef.current) return;
    const me = user!.id;
    const scanned = readMap(SCANNED_KEY, 'session');
    const candidates = accounts.filter((a) =>
      a.id !== me && (a.user?.role || 'general') === 'general' && !scanned[`${a.id}>${me}`] && !isDismissed(`d:${a.id}>${me}`));
    if (!candidates.length) return;
    scanning.current = true;
    const timer = window.setTimeout(async () => {
      try {
        for (const a of candidates.slice(0, 7)) {
          const map = readMap(SCANNED_KEY, 'session');
          map[`${a.id}>${me}`] = Date.now();
          writeMap(SCANNED_KEY, 'session', map);
          const token = await freshSavedAccountToken(a.id).catch(() => null);
          if (!token || useAuthStore.getState().user?.id !== me) continue;
          const res = await usersApi.mergeGuestCheck(token).catch(() => null);
          if (res?.eligible && useAuthStore.getState().user?.id === me && !openRef.current) {
            setOffer({ kind: 'device', accountId: a.id, guestToken: token, guest: res.guest });
            break;
          }
        }
      } finally {
        scanning.current = false;
      }
    }, 1200);
    return () => { window.clearTimeout(timer); scanning.current = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isMember, hydrated, blockedPath, user?.id, accounts.length]);

  // ② 번호 — 설정 409 · 퀵매칭(로그인한 채 다른 번호) 신호
  const checkPhone = useCallback(async (phone: string) => {
    const me = useAuthStore.getState().user;
    if (!me?.id || (me.role || 'general') !== 'general' || openRef.current) return;
    if (isDismissed(`p:${phone}>${me.id}`)) return;
    const res = await usersApi.mergeGuestPhoneCandidate(phone).catch(() => null);
    if (res?.candidate && !openRef.current && useAuthStore.getState().user?.id === me.id) {
      setOffer({ kind: 'phone', phone, masked: res.phone, step: 'ask' });
    }
  }, []);

  useEffect(() => {
    const onAsk = (e: Event) => {
      const phone = String((e as CustomEvent).detail?.phone || '').replace(/\D/g, '');
      if (phone) checkPhone(phone);
    };
    window.addEventListener(MERGE_PHONE_EVENT, onAsk);
    return () => window.removeEventListener(MERGE_PHONE_EVENT, onAsk);
  }, [checkPhone]);

  useEffect(() => {
    if (!isMember || blockedPath) return;
    let hint = '';
    try {
      hint = sessionStorage.getItem(MERGE_PHONE_HINT_KEY) || '';
      if (hint) sessionStorage.removeItem(MERGE_PHONE_HINT_KEY);
    } catch {}
    if (hint) window.setTimeout(() => checkPhone(hint), 900);
  }, [isMember, blockedPath, pathname, checkPhone]);

  const close = useCallback((remember: boolean) => {
    const me = useAuthStore.getState().user?.id;
    if (remember && offer && me) {
      const map = readMap(DISMISS_KEY, 'local');
      map[offer.kind === 'device' ? `d:${offer.accountId}>${me}` : `p:${offer.phone}>${me}`] = Date.now();
      writeMap(DISMISS_KEY, 'local', map);
    }
    setClosing(true);
    window.setTimeout(() => {
      const wasDone = !!done;
      setClosing(false);
      setOffer(null);
      setDone(null);
      setCode('');
      setError('');
      setBusy(false);
      // 합친 뒤 = 화면마다 들고 있던 목록(채팅·견적)을 새로 받게 다시 연다
      if (wasDone) window.location.reload();
    }, 240);
  }, [offer, done]);

  const finish = (res: MergeGuestResult) => {
    const cur = useAuthStore.getState().user;
    if (res.user && cur) useAuthStore.getState().setUser({ ...cur, ...res.user });
    if (offer?.kind === 'device') useAccountsStore.getState().forget(offer.accountId);
    rememberCurrentAccount();
    setDone(res);
  };

  const mergeDevice = async () => {
    if (offer?.kind !== 'device' || busy) return;
    setBusy(true);
    setError('');
    try {
      finish(await usersApi.mergeGuest(offer.guestToken));
    } catch (e) {
      setError(errText(e, '합치지 못했어요. 잠시 뒤 다시 해 주세요'));
    } finally {
      setBusy(false);
    }
  };

  const sendCode = async () => {
    if (offer?.kind !== 'phone' || busy) return;
    setBusy(true);
    setError('');
    try {
      const res = await usersApi.mergeGuestPhoneSend(offer.phone);
      setOffer({ ...offer, masked: res.phone || offer.masked, step: 'code' });
      setCode('');
    } catch (e) {
      setError(errText(e, '인증번호를 보내지 못했어요'));
    } finally {
      setBusy(false);
    }
  };

  const verifyCode = async () => {
    if (offer?.kind !== 'phone' || busy || code.length !== 6) return;
    setBusy(true);
    setError('');
    try {
      finish(await usersApi.mergeGuestPhoneVerify(offer.phone, code));
    } catch (e) {
      setError(errText(e, '합치지 못했어요. 잠시 뒤 다시 해 주세요'));
    } finally {
      setBusy(false);
    }
  };

  if (!offer && !done) return null;

  const masked = offer?.kind === 'device' ? offer.guest.phone : offer?.masked;
  const lines = offer?.kind === 'device' ? countLine(offer.guest.counts) : [];
  const phoneWillMove = !!masked && !(user?.phone || '').trim();

  return (
    <div
      className={`ft-scrim ft-sheet-scrim${closing ? ' out' : ''}`}
      onClick={() => { if (!busy) close(!done); }}
    >
      <div className="ft-sheet" role="dialog" aria-modal="true" onClick={(e) => e.stopPropagation()}>
        <div className="ft-grab" aria-hidden="true" />
        {done ? (
          <>
            <h2 className="ft-title">합쳤어요</h2>
            <p className="ft-desc">
              {countLine(done.moved).length
                ? `${countLine(done.moved).join(' · ')}\n이제 이 계정에서 볼 수 있어요.`
                : '이제 이 계정에서 예전 기록을 볼 수 있어요.'}
              {done.phoneMoved ? '\n앞으로 알림톡도 이 계정으로 와요.' : ''}
            </p>
            <div className="ft-actions">
              <button type="button" className="ft-btn primary" onClick={() => close(false)}>확인</button>
            </div>
          </>
        ) : offer?.kind === 'device' ? (
          <>
            <h2 className="ft-title">같은 번호로 쓰던 계정이 있어요</h2>
            <p className="ft-desc">
              {masked ? `${masked} 번호로 ` : ''}로그인 없이 신청한 기록이에요.{'\n'}이 계정으로 합치면 견적·채팅을 여기서 볼 수 있어요.
            </p>
            {lines.length > 0 && (
              <ul className="mt-5 rounded-[17px] bg-[#F9FAFB] px-[18px] py-[6px]">
                {lines.map((l) => (
                  <li key={l} className="flex items-center gap-2 py-[9px] text-[15px] font-semibold tracking-[-0.2px] text-[#333D4B]">
                    <span className="h-[6px] w-[6px] shrink-0 rounded-full bg-[#3182F6]" aria-hidden="true" />
                    {l}
                  </li>
                ))}
              </ul>
            )}
            <p className="mt-3 text-[13px] leading-[1.5] tracking-[-0.1px] text-[#8B95A1]">
              {phoneWillMove ? '번호도 이 계정으로 옮겨요 · ' : ''}합친 뒤에는 되돌릴 수 없어요
            </p>
            {error && <p className="mt-3 text-[14px] font-medium text-[#F04452]">{error}</p>}
            <div className="ft-actions">
              <button type="button" className="ft-btn secondary" disabled={busy} onClick={() => close(true)}>다음에</button>
              <button type="button" className="ft-btn primary" disabled={busy} onClick={mergeDevice}>{busy ? '합치는 중…' : '합치기'}</button>
            </div>
          </>
        ) : offer?.step === 'ask' ? (
          <>
            <h2 className="ft-title">이 번호로 신청한 기록이 있어요</h2>
            <p className="ft-desc">
              {masked || '이'} 번호로 로그인 없이 신청한 견적·채팅이 있어요.{'\n'}카카오톡으로 본인 확인하고 이 계정으로 합칠까요?
            </p>
            {error && <p className="mt-3 text-[14px] font-medium text-[#F04452]">{error}</p>}
            <div className="ft-actions">
              <button type="button" className="ft-btn secondary" disabled={busy} onClick={() => close(true)}>다음에</button>
              <button type="button" className="ft-btn primary" disabled={busy} onClick={sendCode}>{busy ? '보내는 중…' : '인증번호 받기'}</button>
            </div>
          </>
        ) : (
          <>
            <h2 className="ft-title">인증번호를 보냈어요</h2>
            <p className="ft-desc">{masked || '그 번호'} 카카오톡 알림톡으로 온 6자리를 넣어 주세요.</p>
            <input
              className="ft-input mt-5 text-center tracking-[6px]"
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              placeholder="000000"
              value={code}
              autoFocus
              onChange={(e) => { setCode(e.target.value.replace(/\D/g, '').slice(0, 6)); setError(''); }}
              onKeyDown={(e) => { if (e.key === 'Enter') verifyCode(); }}
            />
            {error && <p className="mt-3 text-[14px] font-medium text-[#F04452]">{error}</p>}
            <p className="mt-3 text-[13px] leading-[1.5] tracking-[-0.1px] text-[#8B95A1]">
              {phoneWillMove ? '번호도 이 계정으로 옮겨요 · ' : ''}합친 뒤에는 되돌릴 수 없어요
            </p>
            <div className="ft-actions">
              <button type="button" className="ft-btn secondary" disabled={busy} onClick={sendCode}>다시 받기</button>
              <button type="button" className="ft-btn primary" disabled={busy || code.length !== 6} onClick={verifyCode}>{busy ? '합치는 중…' : '합치기'}</button>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
