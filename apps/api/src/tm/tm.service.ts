import { createHash } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import type { TmDone, TmInvite, TmLoad, TmLoaded, TmLoadQuery, TmLoginResult, TmMe, TmPing, TmView } from './contract';
import { googleSession, bad, Conflict, rpc, signedOut, TmError } from './rpc';
import { addSeat, ADMIN, anyStalled, assign, close, delSeat, diff, isAdm, label, onDuty, open, pay, reply, seat, seatIds, seatOf, seatPhone, setInfo, setMailAdmin, setMcName, sweep, type Raw, type Room, type Snap, type State } from './state';
import { BRIEF_KEYS, memberOf, SITE, VIEWS } from './views';

const VIEW_NAMES = Object.keys(VIEWS) as TmView[];
const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
/** 상담원(TM) 자리가 할 수 있는 일 — 원본에서도 채팅 화면만 열린다 */
const DESK = ['reply', 'close', 'info'];
/** 고를 수 있는 설정 값 */
const CONFIG = new Map<unknown, [string, unknown[]]>([['botLevel', ['챗봇 단계', [1, 2, 3]]], ['time', ['상담시간', ['auto', 'day', 'night']]], ['mcCap', ['응대 정원', [3, 4, 5]]], ['feeRate', ['수수료율', [0.1, 0.2, 0.3]]]]);
/** 다시 읽고 다시 저장하는 데 쓰는 시간 — 넘으면 멈춘다(앱이 25초까지 기다린다) */
const RETRY_MS = 12_000;

type Body = Record<string, unknown>;
const text = (v: unknown, max: number, name: string) => {
  if (typeof v !== 'string') throw bad(`${name}을(를) 확인해주세요`);
  if (v.length > max) throw bad(`${name}은(는) ${max.toLocaleString('ko-KR')}자까지 쓸 수 있어요`);
  return v;
};
const oneOf = <T>(v: unknown, list: readonly T[], name: string) => { if (!list.includes(v as T)) throw bad(`${name} 값을 확인해주세요`); return v as T; };

/** 우리 서버는 아무것도 기억하지 않는다 — 부를 때마다 읽고, 바꾸고, 바뀐 것만 저장한다(원본 사이트의 mut 와 같다). */
@Injectable()
export class TmService {
  /* ── 로그인 ── */

  async login(body: Body): Promise<TmLoginResult> {
    if (body?.google !== undefined) return this.google(body.google, body.nonce);
    const { email, password } = body || {};
    if (typeof email !== 'string' || typeof password !== 'string' || !email.trim() || !password) throw bad('이메일과 비밀번호를 입력해주세요');
    const o = await rpc<{ tok?: string } | null>('tm_login', { p_email: email.trim(), p_pw: password });
    if (!o?.tok) throw new TmError('login', '이메일 또는 비밀번호가 맞지 않아요');
    return { token: o.tok, me: this.me(await this.claimFirstSeat(o.tok, await this.read(o.tok))) };
  }

  /** 구글로 — TM 직원 관리에 등록된 이메일인지는 TM 서버(tm_google)가 본다 */
  private async google(credential: unknown, nonce: unknown): Promise<TmLoginResult> {
    if (typeof credential !== 'string' || typeof nonce !== 'string' || !nonce || nonce.length > 200 || !/^[\w-]+\.[\w-]+\.[\w-]+$/.test(credential) || credential.length > 8000) throw bad('구글 로그인을 다시 해주세요');
    const o = await rpc<{ tok?: string; email?: string } | null>('tm_google', {}, await googleSession(credential, nonce));
    if (!o?.tok) throw new TmError('login', `${o?.email ? `${o.email} 은(는)` : '이 구글 계정은'} TM 직원으로 등록돼 있지 않아요. TM 직원 관리에 등록된 구글 계정으로 다시 눌러주세요`);
    return { token: o.tok, me: this.me(await this.claimFirstSeat(o.tok, await this.read(o.tok))) };
  }

  /* ── 한 길 ── */

  async run(token: string | undefined, body: Body): Promise<TmLoad | TmDone | TmPing> {
    if (!token || !/^[\x21-\x7e]{1,500}$/.test(token)) throw signedOut();
    const action = body?.action;
    if (action === 'load') return this.load(token, body as Partial<TmLoadQuery>);
    if (action === 'ping') return this.ping(token, body);
    if (typeof action !== 'string') throw bad('무엇을 할지 알 수 없어요');
    const then = body.then && typeof body.then === 'object' ? (body.then as Partial<TmLoadQuery>) : null;
    const { snap, ...done } = await this.act(token, action, body);
    if (!then) return { ok: true, ...done };
    // 저장은 끝났다 — 새 화면을 못 만들었다고 실패로 답하면 다시 누르게 된다
    const fresh = await this.show(token, snap || (await this.read(token)), then).catch(() => undefined);
    return { ok: true, ...done, ...(fresh ? { fresh } : {}) };
  }

  private async ping(token: string, b: Body): Promise<TmPing> {
    const who = text(b.who, 40, '자리');
    if (!who) return { online: [] };
    const list = await rpc<{ who: string; room: number }[] | null>('tm_ping', { p_tok: token, p_who: who, p_room: Number(b.room) || 0, p_off: b.off === true });
    return { online: (list || []).filter((o) => o.who !== who).map((o) => ({ who: o.who, room: o.room || 0 })) };
  }

  /* ── 읽기 ── */

  private async read(token: string): Promise<Snap> {
    const raw = await rpc<Raw | null>('tm_load', { p_tok: token });
    if (!raw?.me) throw signedOut();
    // 원본은 자료가 비어 있으면 시연용 가짜 자료를 채워 넣는다. 운영 자료를 잘못 읽은 때일 수도 있어 여기서는 멈춘다.
    if (!raw.data) throw new TmError('down', 'TM 서비스에 자료가 아직 없어요. TM 서비스 사이트에 한 번 로그인한 뒤 다시 열어주세요');
    return open(raw);
  }

  private async load(token: string, q: Partial<TmLoadQuery>): Promise<TmLoad> {
    const query = this.query(q);
    let snap = await this.read(token);
    if (query.seen && this.build(snap, query).seen === query.seen) return { same: true };
    snap = await this.claimFirstSeat(token, snap);
    return this.show(token, snap, query);
  }

  /** 화면을 새로 그릴 때 — 원본도 그릴 때마다 24시간 답 없는 손님을 훑는다 */
  private async show(token: string, first: Snap, q: Partial<TmLoadQuery>): Promise<TmLoaded> {
    let snap = first;
    if (!snap.me?.must && anyStalled(snap.s, Date.now())) {
      try { snap = (await this.save(token, (s) => sweep(s, Date.now()), snap)).snap; } catch (e) { if (e instanceof TmError && e.code === 'tm_auth') throw e; } // 훑기가 안 됐다고 화면까지 막지 않는다. 다음에 다시 훑는다
    }
    return this.build(snap, this.query(q));
  }

  private query(q: Partial<TmLoadQuery>): TmLoadQuery {
    return {
      view: oneOf(q.view, VIEW_NAMES, '화면'),
      ...(Number.isInteger(q.room) ? { room: q.room } : {}),
      ...(typeof q.open === 'string' && q.open ? { open: q.open.slice(0, 100) } : {}),
      ...(typeof q.kind === 'string' && q.kind ? { kind: q.kind.slice(0, 100) } : {}),
      ...(typeof q.seen === 'string' ? { seen: q.seen } : {}),
    };
  }

  private build(snap: Snap, q: TmLoadQuery): TmLoaded {
    const { s } = snap;
    const now = Date.now();
    const me = this.me(snap);
    const can = !me.must && !!me.seat && (me.admin || q.view === 'chat');
    const out: Omit<TmLoaded, 'seen'> = {
      same: false, view: q.view, me,
      seats: seatIds(s).map((id) => ({ id, label: label(s, id) })),
      duty: onDuty(s, now),
      latest: { count: s.rooms.length, name: s.rooms[0]?.name || '' },
      data: can ? VIEWS[q.view]({ s, members: snap.members, email: me.email, now, q }) : null,
    };
    // 자료의 판 번호도 넣는다 — 이 화면에 안 보이는 변화에도 원본처럼 다시 그린다(그때 무응답 훑기가 돈다)
    const seen = createHash('sha1').update(JSON.stringify([snap.ver, snap.roomVer, out])).digest('base64url');
    return { ...out, seen } as TmLoaded;
  }

  private me({ s, me }: Snap): TmMe {
    const email = me?.email || '';
    const mine = seatOf(s, email) || (me?.role === 'admin' ? Object.keys(s.admins)[0] || '' : '');
    return { email, role: me?.role === 'admin' ? 'admin' : 'tm', must: !!me?.must, seat: mine, label: mine ? label(s, mine) : '', name: (mine && seat(s, mine)?.name) || '', admin: isAdm(mine) };
  }

  /** 처음 만든 관리자 계정은 이메일이 빈 '관리자' 자리에 연결한다 */
  private async claimFirstSeat(token: string, snap: Snap): Promise<Snap> {
    const { me } = snap;
    const free = (s: State) => me?.role === 'admin' && !seatOf(s, me.email) && s.admins[ADMIN] && !s.admins[ADMIN].email;
    if (!free(snap.s)) return snap;
    return (await this.save(token, (s) => { if (free(s) && me) s.admins[ADMIN].email = me.email; }, snap)).snap;
  }

  /* ── 저장 ── */

  /** 최신 자료에 fn 을 해 보고 바뀐 것만 저장. 그사이 누가 먼저 저장했으면 새로 읽어 다시 한다(5번) */
  private async save<T>(token: string, fn: (s: State, snap: Snap) => T, first?: Snap): Promise<{ out: T; snap: Snap }> {
    let snap = first || (await this.read(token));
    const began = Date.now();
    for (let i = 0; i < 5; i += 1) {
      const s = JSON.parse(JSON.stringify(snap.s)) as State;
      const out = fn(s, snap);
      const p = diff(snap, s);
      if (!p) return { out, snap };
      try {
        const raw = await rpc<Raw | null>('tm_save', { p_tok: token, p });
        return { out, snap: open({ ...raw, me: raw?.me ?? snap.me, members: raw?.members ?? snap.members }) };
      } catch (e) {
        if (!(e instanceof Conflict)) throw e;
        if (Date.now() - began > RETRY_MS) break;
        snap = await this.read(token);
      }
    }
    throw new TmError('conflict', '저장이 계속 겹쳐요. 잠시 뒤 다시 눌러주세요');
  }

  /* ── 바꾸는 일 ── */

  private async act(token: string, action: string, b: Body): Promise<Omit<TmDone, 'ok' | 'fresh'> & { snap?: Snap }> {
    if (action === 'password') {
      const pw = b.password;
      if (typeof pw !== 'string' || pw.length < 8) throw bad('8자 이상으로 정해주세요');
      await rpc('tm_setpw', { p_tok: token, p_pw: pw });
      return {};
    }
    /** 할 수 있는 사람인지는 저장 직전의 자료로 본다 */
    const allow = (snap: Snap) => {
      const me = this.me(snap);
      if (me.must) throw new TmError('denied', '새 비밀번호를 먼저 정해주세요');
      if (!me.seat) throw new TmError('denied', '연결된 직원 자리가 없어요. 관리자에게 직원 화면에서 이메일을 등록해달라고 요청해주세요');
      if (!me.admin && !DESK.includes(action)) throw new TmError('denied', '관리자만 할 수 있어요');
      return me;
    };
    const change = async <T>(fn: (s: State, me: TmMe) => T) => this.save(token, (s, snap) => fn(s, allow(snap)));
    const roomOf = (s: State): Room => {
      const r = s.rooms.find((x) => x.id === Number(b.room));
      if (!r) throw new TmError('gone', '이 상담을 찾지 못했어요. 화면을 새로 받아주세요');
      return r;
    };
    const seatIdOf = (s: State) => {
      const id = String(b.id || '');
      if (!seatIds(s).includes(id)) throw new TmError('gone', '이 자리가 이제 없어요. 화면을 새로 받아주세요');
      return id;
    };

    switch (action) {
      case 'reply': {
        const x = text(b.text, 5000, '답장').trim();
        if (!x) throw bad('보낼 말을 입력해주세요');
        const { snap } = await change((s, me) => {
          const r = roomOf(s);
          if (r.st === '종료') throw new TmError('closed', '종료된 상담이에요');
          reply(s, r, x, me.seat, Date.now());
        });
        return { snap };
      }
      case 'close': {
        const { snap } = await change((s, me) => { const r = roomOf(s); if (r.st !== '종료') close(s, r, me.seat, Date.now()); });
        return { snap };
      }
      case 'info': {
        const key = String(b.key || '');
        if (!BRIEF_KEYS.has(key)) throw bad('고칠 수 없는 칸이에요');
        const value = text(b.value, 3000, '내용');
        const options = BRIEF_KEYS.get(key);
        const { snap } = await change((s) => {
          const r = roomOf(s);
          if (String(r[key] || '') === value) return;
          if (options) oneOf(value, ['', ...options], '고른');
          setInfo(r, key, value);
        });
        return { snap };
      }
      case 'payConfirm': {
        const { snap } = await change((s) => {
          const r = roomOf(s);
          if (!r.pend || r.pend.ts !== Number(b.ts)) throw new TmError('already', '이미 확인된 결제예요');
          pay(s, r, r.pend.plan, r.pend.method, Date.now());
        });
        return { snap };
      }
      case 'assign': {
        const { snap } = await change((s) => {
          const r = roomOf(s);
          const mc = String(b.mc || '');
          if (r.claimedBy) throw new TmError('already', `이미 ${r.claimedBy} 사회자가 배정됐어요`);
          if (r.st !== '계약' || !(r.apps || []).some((a) => a.mc === mc)) throw bad('이 고객에게 지원한 사회자가 아니에요');
          assign(s, r, mc, Date.now());
        });
        return { snap };
      }
      case 'config': {
        const [name, list] = CONFIG.get(b.key) || ['설정', []];
        const value = oneOf(b.value, list, name);
        const { snap } = await change((s) => { s.cfg[b.key as string] = value; });
        return { snap };
      }
      case 'mcName': {
        const name = text(b.name, 20, '사회자 이름');
        const { snap } = await change((s) => setMcName(s, oneOf(b.mc, ['MC1', 'MC2', 'MC3'], '사회자'), name));
        return { snap };
      }
      case 'mailAdmin': {
        const email = text(b.email, 200, '이메일').trim();
        const { snap } = await change((s) => setMailAdmin(s, oneOf(b.index, [0, 1], '칸'), email));
        return { snap, ...(email && !EMAIL.test(email) ? { notice: '이메일 형식을 확인해주세요' } : {}) };
      }
      case 'staffAdd': {
        const { out, snap } = await change((s) => addSeat(s, b.admin === true));
        return { snap, seat: out };
      }
      case 'staffSet': {
        const key = oneOf(b.key, ['name', 'phone', 'start', 'end', 'h24', 'on'] as const, '칸');
        let value: string | boolean;
        if (key === 'h24' || key === 'on') { if (typeof b.value !== 'boolean') throw bad('켬 · 끔 값을 확인해주세요'); value = b.value; } else value = text(b.value, 100, '내용');
        if (key === 'phone') value = seatPhone(value as string);
        if ((key === 'start' || key === 'end') && !/^([01]\d|2[0-3]):[0-5]\d$/.test(value as string)) throw bad('시각을 확인해주세요');
        const { snap } = await change((s) => {
          const id = seatIdOf(s);
          if (key === 'h24' && !isAdm(id)) throw bad('24시간은 관리자만 켤 수 있어요');
          (seat(s, id) as Record<string, unknown>)[key] = value;
        });
        const odd = key === 'phone' && value && !/^01[016789]-\d{3,4}-\d{4}$/.test(value as string);
        return { snap, ...(key === 'phone' ? { value: value as string } : {}), ...(odd ? { notice: '전화번호를 010-0000-0000 형식으로 입력해주세요' } : {}) };
      }
      case 'staffDel': {
        const { out: email, snap } = await change((s, me) => {
          const id = seatIdOf(s);
          if (id === seatOf(s, me.email)) throw bad('내 자리는 지울 수 없어요');
          const e = seat(s, id)?.email;
          if (!delSeat(s, id)) throw bad('관리자는 최소 1명 있어야 해요');
          return e;
        });
        if (!memberOf(snap.members, email)) return { snap };
        // 로그인 계정도 같이 지운다. 자리는 이미 지웠으니 실패로 답하지 않고 알리기만 한다
        const notice = await rpc('tm_revoke', { p_tok: token, p_email: email }).then(() => '', () => '자리는 지웠지만 로그인 계정을 지우지 못했어요. 같은 이메일로 자리를 다시 만들어 한 번 더 지워주세요');
        return notice ? { notice } : {};
      }
      case 'staffEmail': return this.setEmail(token, allow, seatIdOf, text(b.email, 200, '이메일').trim().toLowerCase());
      case 'staffReissue': {
        const snap = await this.read(token);
        allow(snap);
        const id = seatIdOf(snap.s);
        const email = seat(snap.s, id)?.email;
        if (!email) throw bad('이메일을 먼저 넣어주세요');
        if (id === seatOf(snap.s, this.me(snap).email)) throw bad('내 비밀번호는 비밀번호 바꾸기에서 바꿔주세요');
        return { invite: await this.invite(token, snap.s, id, email) };
      }
      default: throw bad('모르는 동작이에요. 앱을 새 버전으로 바꿔주세요');
    }
  }

  /** 이메일 = 로그인 계정. 앞 계정을 지우고 → 자리에 적고 → 새 계정을 만든다 */
  private async setEmail(token: string, allow: (snap: Snap) => TmMe, seatIdOf: (s: State) => string, email: string) {
    const snap = await this.read(token);
    allow(snap);
    const id = seatIdOf(snap.s);
    const old = (seat(snap.s, id)?.email || '').toLowerCase();
    if (email === old) return { snap };
    if (id === seatOf(snap.s, this.me(snap).email)) throw bad('내 계정 이메일은 바꿀 수 없어요');
    if (email && !EMAIL.test(email)) throw bad('이메일 형식을 확인해주세요');
    const taken = seatOf(snap.s, email);
    if (taken) throw bad(`이미 ${taken}에 등록된 이메일이에요`);
    if (old && memberOf(snap.members, old)) await rpc('tm_revoke', { p_tok: token, p_email: old });
    const { snap: saved } = await this.save(token, (s) => { const p = seat(s, seatIdOf(s)); if (p) p.email = email; }, snap);
    if (!email) return {};
    try {
      return { invite: await this.invite(token, saved.s, id, email) };
    } catch (e) {
      if (e instanceof TmError && e.code === 'tm_auth') throw e;
      return { notice: '이메일은 저장했지만 로그인 계정을 만들지 못했어요. 이메일 아래 버튼으로 다시 만들어주세요' };
    }
  }

  private async invite(token: string, s: State, id: string, email: string): Promise<TmInvite> {
    const password = await rpc<string>('tm_invite', { p_tok: token, p_email: email, p_role: isAdm(id) ? 'admin' : 'tm' });
    const url = `${SITE}/admin`;
    return { label: label(s, id), url, email, password, message: `[프리티풀 TM 서비스] 로그인 안내\n주소: ${url}\n이메일: ${email}\n임시 비밀번호: ${password}\n처음 로그인하면 본인 비밀번호로 바꿔주세요.` };
  }
}
