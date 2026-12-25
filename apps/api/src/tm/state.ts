/* ─────────────────────────────────────────────────────────────
 * TM 서비스의 자료와 '바꾸는 일' — 원본 사이트(store.js)와 똑같이.
 *  · 알림톡 · 이메일은 alim 에 줄을 쌓는 것으로 나간다(실제 발송은 TM 서버가 맡는다). 한 줄이라도 다르면 손님이 다른 알림을 받는다.
 *  · 원본 사이트가 고쳐지면 여기도 같이 고칠 것.
 *  · 받은 모양에서 모르는 칸은 건드리지 않고 그대로 돌려 저장한다.
 * ──────────────────────────────────────────────────────────── */
import { DAY, dt, evWall, inShift, mdBefore, mdhm } from './kst';

export type Plan = 'standard' | 'premium';
export interface Msg { f: 'c' | 't' | 'm' | 'b'; x: string; t: number; by?: string; [k: string]: unknown }
export interface Room {
  id: number; name: string; phone: string; st: string; ev: string; region: string; plan: Plan; ts: number; tok: string;
  msgs: Msg[]; claimedBy?: string | null; claimTs?: number; closedAt?: number; closedBy?: string; stallSent?: number;
  venue?: string; area?: string; hall?: string; hallRoom?: string; time?: string; vibe?: string; scope?: string; gender?: string; lang?: string; event?: string; guests?: string; memo?: string;
  src2?: Record<string, string>; apps?: { mc: string; ts: number; kind: string }[]; log?: { t: number; x: string }[]; bot?: { st?: string; [k: string]: unknown } | null;
  pend?: { plan: Plan; method: string; ts: number } | null; [k: string]: unknown;
}
export interface Seat { name?: string; phone?: string; email?: string; start?: string; end?: string; h24?: boolean; on?: boolean; [k: string]: unknown }
export interface Alim { ts: number; to: string; kind: string; res: string; link?: string; ch?: string; tpl?: string; vars?: Record<string, unknown>; mail?: { from: string; subject: string; body: string; btn: string }; [k: string]: unknown }
/** [고객, 직원, 상품, 금액, 수단, 일시, 상태, 사회자, 행사, 환불, 때] */
export type Pay = [string, string, string, string, string, string, string, string?, string?, string?, number?];
export interface Settle { a: [string, string, string]; done: boolean; mc?: string; ev?: string; ts?: number; [k: string]: unknown }
export interface State {
  cfg: { mcCap?: number; feeRate?: number; botLevel?: number; time?: string; mailAdmins?: string[]; [k: string]: unknown };
  pays: Pay[]; setl: Settle[]; alim: Alim[]; ev: { k: string; kind: string; t: number }[]; seq: number; rooms: Room[];
  staff: Record<string, Seat>; admins: Record<string, Seat>; mcs?: Record<string, { name?: string; [k: string]: unknown }>; [k: string]: unknown;
}

/** TM 서버가 주는 모양(tm_load · tm_save) */
export interface Raw {
  data?: Partial<State> | null;
  rooms?: { ver: number; data: Room }[];
  ver?: number;
  me?: { email: string; role: 'admin' | 'tm'; must?: boolean } | null;
  members?: Member[];
}
export interface Member { email: string; must?: boolean; [k: string]: unknown }
export interface Patch { rooms?: { ver: number; data: Room }[]; del?: number[]; state?: { ver: number; data: Omit<State, 'rooms'> } }
/** 받아 온 그대로 + 충돌을 가릴 판 번호 */
export interface Snap { s: State; me: Raw['me']; members: Member[]; ver: number; roomVer: Record<string, number>; base: { rest: string; rooms: Record<string, string> } }

export const ADMIN = '관리자';
export const PLAN: Record<Plan, [string, number]> = { standard: ['스탠다드 사회자', 300000], premium: ['프리미엄 사회자', 400000] };
/** 배정 받는 사회자 자리 */
export const MCS = ['MC1', 'MC2', 'MC3'];
export const VIBES = ['격식 있고 품위 있게', '유쾌하고 재미있게', '감동적이고 따뜻하게'];
/** 상담원이 보낸 알림톡의 #{사회자명} 값(승인된 문구가 '… 사회자가' 로 이어진다) */
const TM_SENDER = '프리티풀 전문상담원';
const MAIL_ADMIN_DEFAULT = 'freetiful2025@gmail.com';
const DEPOSIT = 0.3;
const BALANCE_DAYS = 14;
const STALL_HOURS = 24;

const seedSeat = (): Seat => ({ name: '', phone: '', email: '', start: '09:00', end: '18:00', on: true });
const seedStaff = () => Object.fromEntries(['TM1', 'TM2', 'TM3'].map((id) => [id, seedSeat()]));
const seedAdmin = (): Seat => ({ name: '', phone: '', email: '', start: '09:00', end: '18:00', h24: true, on: true });

export const won = (n: number) => `${n.toLocaleString('ko-KR')}원`;
export const comma = (n: number) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
export const isAdm = (id?: string) => !!id && String(id).startsWith(ADMIN);
export const seat = (s: State, id: string): Seat | undefined => (isAdm(id) ? s.admins[id] : s.staff[id]);
export const seatIds = (s: State) => [...Object.keys(s.admins), ...Object.keys(s.staff)];
export const seatOf = (s: State, email?: string) => (email ? seatIds(s).find((id) => (seat(s, id)?.email || '').toLowerCase() === email.toLowerCase()) || '' : '');
export const label = (s: State, id?: string | null) => {
  if (!id) return '미배정';
  const p = seat(s, id);
  if (isAdm(id)) return p?.name ? `${p.name} (${id})` : id;
  return p?.name ? `${id} ${p.name}` : id;
};
export const onDuty = (s: State, now: number) => [
  ...Object.keys(s.admins).filter((id) => { const a = s.admins[id]; return a.on && (a.h24 || inShift(a, now)); }),
  ...Object.keys(s.staff).filter((id) => s.staff[id].on && inShift(s.staff[id], now)),
];
export const mailAdmins = (s: State) => s.cfg.mailAdmins || [MAIL_ADMIN_DEFAULT, ''];
export const evKnown = (r: Room) => !!r.ev && r.ev !== '날짜 미정';
export const dep = (p: Plan) => Math.round(PLAN[p][1] * DEPOSIT);
export const bal = (p: Plan) => PLAN[p][1] - dep(p);
export const balDate = (ev: string) => mdBefore(ev, BALANCE_DAYS) || '예식 2주 전';
export const linkTo = (r: Room, l: string) => (l === 'mc' ? `mc-card.html?room=${r.id}&k=${r.tok}` : `p.html?room=${r.id}&k=${r.tok}#${l}`);
export const mcLink = (r: Room, id: string) => `mc-card.html?id=${id}&room=${r.id}&k=${r.tok}`;
const chatLink = (r: Room) => `chat.html?room=${r.id}&k=${r.tok}`;
/** 마지막으로 답장한 직원 자리 */
export const lastBy = (r: Room) => [...r.msgs].reverse().find((m) => m.f === 't' && m.by)?.by || '';
/** 마지막 상담원 · 사회자 답장 뒤에 온 고객 말 수 — 읽어도 남고, 답장하거나 종료해야 사라진다 */
export const unread = (r: Room) => {
  if (r.st === '종료') return 0;
  let n = 0;
  for (let i = r.msgs.length - 1; i >= 0; i -= 1) { const { f } = r.msgs[i]; if (f === 't' || f === 'm') break; if (f === 'c') n += 1; }
  return n;
};

/* ── 받아서 펴기 · 바뀐 것만 고르기 ── */

const roomKeys = (s: State) => Object.fromEntries(s.rooms.map((r) => [r.id, JSON.stringify(r)]));
const restKey = (s: State) => JSON.stringify({ ...s, rooms: 0 });

export function open(o: Raw): Snap {
  const rs = o.rooms || [];
  const s = { cfg: {}, pays: [], setl: [], alim: [], ev: [], seq: 0, ...(o.data || {}), rooms: rs.map((x) => x.data) } as unknown as State & { admin?: Seat };
  if (!s.staff) s.staff = seedStaff();
  if (!s.admins) s.admins = s.admin ? { [ADMIN]: s.admin } : { [ADMIN]: seedAdmin() }; // 관리자가 한 명이던 옛 자료
  delete s.admin;
  const base = { rest: restKey(s), rooms: roomKeys(s) };
  s.seq = Math.max(s.seq || 0, ...s.rooms.map((r) => r.id)); // 고객이 만든 방 번호와 겹치지 않게
  return { s, me: o.me || null, members: o.members || [], ver: o.ver || 0, roomVer: Object.fromEntries(rs.map((x) => [x.data.id, x.ver])), base };
}

export function diff(snap: Snap, s: State): Patch | null {
  const p: Patch = {};
  const now = roomKeys(s);
  const changed = s.rooms.filter((r) => snap.base.rooms[r.id] !== now[r.id]).map((r) => ({ ver: snap.roomVer[r.id] || 0, data: r }));
  if (changed.length) p.rooms = changed;
  const del = Object.keys(snap.base.rooms).filter((id) => !(id in now)).map(Number);
  if (del.length) p.del = del;
  if (restKey(s) !== snap.base.rest) { const { rooms: _rooms, ...data } = s; p.state = { ver: snap.ver, data }; }
  return Object.keys(p).length ? p : null;
}

/* ── 바꾸는 일 ── */

const notify = (s: State, now: number, kind: string) => onDuty(s, now).map((i) => label(s, i)).forEach((to) => s.alim.unshift({ ts: now, to, kind, res: '도착', link: 'admin.html#chat' }));

/** 답장 */
export function reply(s: State, r: Room, text: string, by: string, now: number) {
  r.msgs = r.msgs.filter((m) => !(m.f === 'b' && m.t > now)); // 사람이 들어오면 봇이 예약해 둔 말은 취소
  r.msgs.push(by ? { f: 't', x: text, t: now, by } : { f: 't', x: text, t: now });
  if (r.st !== '계약') r.st = '응대중';
  s.alim.unshift({ ts: now, to: r.name, kind: '답변 도착', res: '도착', link: chatLink(r), tpl: '사회자 메시지 도착', vars: { 고객명: r.name, 사회자명: TM_SENDER, 예식일: r.ev } });
}

/** 상담 종료 — 이 방은 고객 · 상담원 · 봇 모두 더 못 쓴다 */
export function close(s: State, r: Room, by: string, now: number) {
  r.st = '종료';
  r.closedAt = now;
  r.closedBy = by || '';
  if (r.bot) r.bot.st = 'done';
  (r.log = r.log || []).push({ t: now, x: `상담 종료 · ${by ? label(s, by) : ''}` });
}

/** 상담 정보 고치기 — 직접 고친 칸은 '자동' 표시를 지운다 */
export function setInfo(r: Room, key: string, value: string) {
  r[key] = value;
  if (r.src2) delete r.src2[key];
}

/** 사회자 배정 — 지원한 사회자 모두에게 선정 · 미선정 */
export function assign(s: State, r: Room, mc: string, now: number) {
  r.claimedBy = mc;
  r.claimTs = now;
  (r.apps || []).forEach((a) => s.alim.unshift({ ts: now, to: `${a.mc} 사회자`, kind: a.mc === mc ? '사회자 · 선정' : '사회자 · 미선정', res: '도착', link: 'mc.html' }));
  s.alim.unshift({ ts: now, to: r.name, kind: '사회자 배정 완료', res: '도착', link: chatLink(r) });
}

/** 결제 확인 — 고객이 남긴 확인 요청(pend)을 완료로 바꾸고 예약을 확정한다 */
export function pay(s: State, r: Room, plan: Plan, method: string, now: number) {
  const nm = PLAN[plan][0];
  const amount = dep(plan);
  r.st = '계약';
  r.plan = plan;
  if (r.pend) { const { ts } = r.pend; s.pays = s.pays.filter((p) => p[10] !== ts); r.pend = null; }
  const ev = `${r.ev} · ${r.region}${r.venue ? ` ${r.venue}` : ''}`;
  const mc = r.claimedBy || '미배정';
  const by = lastBy(r) || '—';
  s.pays.unshift([r.name, by, `${nm} 계약금(30%)`, comma(amount), method, dt(now), '완료', mc, ev, '규정 적용', now]);
  s.pays.unshift([r.name, by, `${nm} 잔금 · ${balDate(r.ev)}까지`, comma(bal(plan)), '—', dt(now), '입금대기', mc, ev, '규정 적용', now]);
  s.setl.unshift({ a: [r.name, `${nm} 계약금`, comma(amount)], done: false, mc, ev, ts: now });
  r.msgs.push({ f: 'b', x: `계약금 ${won(amount)} 결제가 완료됐어요 ✅ ${r.ev} 예약이 확정됐습니다.\n잔금 ${won(bal(plan))}은 식 2주 전(${balDate(r.ev)})까지 입금해주세요. 그 전에 알림톡으로 한 번 더 안내드릴게요.\n이제 담당 매니저가 사회자 프로필과 사전 상담 일정을 안내드려요 😊`, t: now });
  s.alim.unshift({ ts: now, to: r.name, kind: '결제 완료', res: '도착', link: chatLink(r) });
  notify(s, now, 'TM알림 · 결제 완료');
}

export function addSeat(s: State, admin: boolean) {
  const [box, prefix, seed]: [Record<string, Seat>, string, Seat] = admin ? [s.admins, ADMIN, seedAdmin()] : [s.staff, 'TM', seedSeat()];
  let n = admin ? 2 : 1;
  while (box[prefix + n]) n += 1;
  box[prefix + n] = seed;
  return prefix + n;
}
/** 마지막 관리자는 못 지운다(false) */
export function delSeat(s: State, id: string) {
  if (!isAdm(id)) { delete s.staff[id]; return true; }
  if (Object.keys(s.admins).length < 2) return false;
  delete s.admins[id];
  return true;
}
export function setMcName(s: State, mc: string, name: string) {
  s.mcs = s.mcs || {};
  s.mcs[mc] = { ...s.mcs[mc], name: name.trim() };
}
export function setMailAdmin(s: State, i: number, email: string) {
  const m = [...mailAdmins(s)];
  s.cfg.mailAdmins = m;
  m[i] = email.trim();
}

/** 상담원 · 사회자가 마지막으로 말한 뒤 24시간 고객 답이 없는 방 — 한 번만 */
const stalled = (r: Room, now: number) => {
  const m = r.msgs[r.msgs.length - 1];
  return !!m && (m.f === 't' || m.f === 'm') && now - m.t >= STALL_HOURS * 3600000 && r.stallSent !== m.t && r.st !== '계약' && r.st !== '종료';
};
export const anyStalled = (s: State, now: number) => s.rooms.some((r) => stalled(r, now));
/** 그 방들에 '대화 멈춤(무응답)' 알림톡 */
export function sweep(s: State, now: number) {
  s.rooms.filter((r) => stalled(r, now)).forEach((r) => {
    const m = r.msgs[r.msgs.length - 1];
    r.stallSent = m.t;
    s.alim.unshift({ ts: now, to: r.name, kind: '대화 멈춤', res: '도착', link: chatLink(r), tpl: '대화 멈춤(무응답)', vars: { 고객명: r.name, 사회자명: m.f === 't' ? TM_SENDER : m.by || '사회자', 예식일: r.ev, 마지막메시지일시: mdhm(m.t) } });
  });
}

/** 전화번호에 하이픈 — 원본 직원 칸과 같은 셈 */
export const seatPhone = (v: string) => { const d = v.replace(/\D/g, '').slice(0, 11); return d.length > 7 ? d.replace(/(\d{3})(\d{3,4})(\d{0,4})/, '$1-$2-$3') : d; };

/** 예식 달('2027-04') — 못 읽으면 '미정' */
export const monthOf = (x: Settle) => (/^[0-9]{4}-[0-9]{2}/.exec(x.ev || '') || ['미정'])[0];
export { DAY, evWall };
