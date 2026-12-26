/* TM 서비스(Supabase) 부르기 — 로그인 토큰 · 비밀번호는 여기를 지나가기만 한다. 로그 · 오류 글에 절대 넣지 말 것. */
import { HttpException } from '@nestjs/common';
import type { TmErrorCode } from './contract';

/* 원본 사이트가 브라우저에 그대로 내려주는 공개용 키다 — 이 키만으로는 아무 자료도 못 읽고, tm_* 함수가 로그인 토큰을 따로 본다 */
const URL_ = () => (process.env.TM_SB_URL || 'https://rnriptgazlugwycaohmj.supabase.co').replace(/\/+$/, '');
const KEY = () => process.env.TM_SB_KEY || 'sb_publishable_z4nDPORL_5SmaBSK4WdASw_zJ3_mnDU';
const WAIT = 10_000;

const STATUS: Record<TmErrorCode, number> = { tm_auth: 419, login: 422, bad: 422, denied: 422, gone: 422, closed: 422, already: 422, conflict: 409, unsure: 504, slow: 504, down: 502 };
export class TmError extends HttpException {
  constructor(readonly code: TmErrorCode, message: string) { super({ code, message }, STATUS[code]); }
}
export const bad = (message: string) => new TmError('bad', message);
export const signedOut = () => new TmError('tm_auth', 'TM 로그인이 끊겼어요. 다시 로그인해주세요');
/** 저장했을 수도, 아닐 수도 있을 때 */
const unsure = () => new TmError('unsure', '저장됐는지 확인하지 못했어요. 화면을 새로 받아 확인한 뒤 다시 눌러주세요');
/** 판이 겹침 — 부른 쪽이 새로 읽고 다시 한다 */
export class Conflict extends Error {}

type Read = 'tm_login' | 'tm_google' | 'tm_load' | 'tm_ping';
type Write = 'tm_save' | 'tm_invite' | 'tm_revoke' | 'tm_setpw';
const READS = new Set<string>(['tm_login', 'tm_google', 'tm_load', 'tm_ping']);

/** 구글 ID 토큰 → TM 서버의 짧은 출입표(원본 login.html 과 같은 길). 이걸로 tm_google 만 부르고 버린다 */
export async function googleSession(credential: string, nonce: string): Promise<string> {
  let res: Response;
  let body: any;
  try {
    res = await fetch(`${URL_()}/auth/v1/token?grant_type=id_token`, { method: 'POST', headers: { apikey: KEY(), 'Content-Type': 'application/json' }, body: JSON.stringify({ provider: 'google', id_token: credential, nonce }), signal: AbortSignal.timeout(WAIT) });
    body = await res.json().catch(() => null);
  } catch { throw new TmError('slow', 'TM 서버의 답이 늦어요. 잠시 뒤 다시 시도해주세요'); }
  if (typeof body?.access_token === 'string') return body.access_token;
  if (res.status >= 500) throw new TmError('down', 'TM 서버에 문제가 있어요. 잠시 뒤 다시 시도해주세요');
  throw new TmError('login', '구글 로그인을 확인하지 못했어요. 구글 버튼을 다시 눌러주세요');
}

export async function rpc<T>(fn: Read | Write, args: Record<string, unknown>, bearer?: string): Promise<T> {
  const read = READS.has(fn);
  let res: Response;
  let text: string;
  try {
    res = await fetch(`${URL_()}/rest/v1/rpc/${fn}`, { method: 'POST', headers: { apikey: KEY(), 'Content-Type': 'application/json', ...(bearer ? { Authorization: `Bearer ${bearer}` } : {}) }, body: JSON.stringify(args), signal: AbortSignal.timeout(WAIT) });
    text = await res.text();
  } catch (e) {
    const cause = (e as { cause?: { code?: string } }).cause?.code || '';
    if (['ECONNREFUSED', 'ENOTFOUND', 'EAI_AGAIN'].includes(cause)) throw new TmError('down', 'TM 서버에 연결하지 못했어요. 잠시 뒤 다시 시도해주세요'); // 닿지도 못함 = 저장 안 됨
    if (!read) throw unsure();
    throw new TmError('slow', 'TM 서버의 답이 늦어요. 잠시 뒤 다시 시도해주세요');
  }
  let body: any;
  try { body = text ? JSON.parse(text) : null; } catch { body = undefined; }
  if (res.ok && body !== undefined) return body as T;
  const said = body?.message;
  if (said === 'auth') throw signedOut();
  if (said === 'conflict') throw new Conflict('conflict');
  if (said === 'short') throw bad('8자 이상으로 정해주세요');
  // 함수가 스스로 멈췄으면(까닭이 적혀 옴) 저장 안 된 것. 사이의 문(게이트웨이)이 끊었으면 모르는 것
  if (!read && typeof said !== 'string') throw unsure();
  throw new TmError('down', read ? 'TM 서버에 문제가 있어요. 잠시 뒤 다시 시도해주세요' : '저장하지 못했어요. 다시 시도해주세요');
}
