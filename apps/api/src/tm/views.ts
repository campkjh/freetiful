/* TM 상담 화면별 계산 — 원본 관리자 화면(admin.html)의 숫자 · 글 · 순서 그대로. 여기서는 아무것도 바꾸지 않는다. */
import type { TmChat, TmCustomer, TmCustomers, TmHelper, TmHome, TmLoadQuery, TmData, TmMcCard, TmMcDetail, TmMcs, TmMcStat, TmMsg, TmPayment, TmPayments, TmRoom, TmSeat, TmSettlement, TmSettlements, TmStaff, TmAlimtalk, TmBot, TmTag, TmTone, TmView } from './contract';
import { DAY, dday, dt, evAt, md, mdw, monthStart, sameDay, t12, wall, ymdw } from './kst';
import { PEOPLE, type TmPerson } from './people';
import { fill, findPhrases, LINK_NAME, PHRASES, QUESTIONS, type Phrase } from './phrases';
import { evKnown, isAdm, label, lastBy, linkTo, mailAdmins, MCS, mcLink, monthOf, onDuty, PLAN, seatOf, unread, VIBES, type Alim, type Member, type Pay, type Room, type Settle, type State } from './state';
import { BOT_STEPS, EMPATHY, LEVEL_DESC, LEVELS, RULES, SAMPLE, TEMPLATES, TIPS, WHY } from './texts';

/** 고객 · 사회자가 받는 링크는 원본 사이트 주소다(자료에는 뒷부분만 들어 있다) */
export const SITE = 'https://freetiful-creator.vercel.app';
export interface Ctx { s: State; members: Member[]; email: string; now: number; q: TmLoadQuery }

const tag = (text: string, tone: TmTone): TmTag => ({ text, tone });
const STATUS: Record<string, TmTone> = { 신규: 'orange', 응대중: 'blue', 답변대기: 'gray', 계약: 'green', 종료: 'gray' };
const statusTag = (st: string) => tag(st, STATUS[st] || 'gray');
const money = (v: unknown) => +String(v ?? '').replace(/,/g, '') || 0;
const sum = <T>(a: T[], f: (x: T) => number) => a.reduce((t, x) => t + f(x), 0);
const feeOf = (s: State) => s.cfg.feeRate ?? 0.3;
const net = (x: Settle, fee: number) => Math.round(money(x.a[2]) * (1 - fee));
const assigned = (mc?: string | null) => (mc && mc !== '미배정' ? mc : '');
const lastCustomer = (r: Room) => [...r.msgs].reverse().find((m) => m.f === 'c');
const greeted = (r: Room) => r.msgs.some((m) => m.f === 't');
const answeredBy = (s: State, r: Room) => (lastBy(r) ? label(s, lastBy(r)) : '');

const toMsgs = (s: State, r: Room): TmMsg[] => {
  const n: Record<string, number> = {};
  return r.msgs.map((m) => {
    const key = `${m.t}${m.f}`;
    n[key] = (n[key] || 0) + 1;
    const [from, by]: [TmMsg['from'], string] = m.f === 'c' ? ['customer', '고객'] : m.f === 'b' ? ['bot', '봇'] : m.f === 'm' ? ['mc', `${m.by || ''} 사회자`.trim()] : ['staff', m.by ? label(s, m.by) : '상담원'];
    return { id: n[key] > 1 ? `${key}${n[key]}` : key, from, by, text: String(m.x ?? ''), at: m.t };
  });
};

/* ── 홈 ── */

const home = ({ s, now }: Ctx): TmHome => {
  const visits = (k: string, kind: string) => s.ev.filter((e) => e.k === k && e.kind === kind).length;
  const st = (v: string) => s.rooms.filter((r) => r.st === v).length;
  const waiting = s.setl.filter((x) => !x.done);
  const fee = feeOf(s);
  // 앞의 숫자(812 …)는 원본 사이트가 더해 보여 주는 기준값
  const pages = ([['/ (랜딩)', 'landing', '메인', 812, 42], ['/p (상품 안내)', 'p', '서브', 640, 51], ['/chat (임시 채팅)', 'chat', '마이너', 70, 38], ['/mc (사회자 DB)', 'mc', '서브', 60, 0]] as const).map(([page, k, kind, v, a]) => {
    const views = v + visits(k, 'view');
    const applies = a + visits(k, 'apply');
    return { page, kind, visits: views, applies, rate: (applies / views) * 100 };
  });
  const days: [string, number][] = [['12.5', 121], ['12.6', 110], ['12.7', 120], ['12.8', 122], ['12.9', 83], ['12.10', 65], ['12.11', 46 + s.ev.filter((e) => e.kind === 'view' && sameDay(e.t, now)).length]];
  return {
    today: s.rooms.filter((r) => sameDay(r.ts, now)).length,
    total: s.rooms.length,
    waiting: st('신규'),
    sales: sum(s.pays.filter((p) => !p[2].startsWith('DB') && p[6] === '완료'), (p) => money(p[3])),
    settle: { count: waiting.length, amount: sum(waiting, (x) => net(x, fee)) },
    todo: { waiting: st('신규'), noAnswer: st('답변대기'), toAssign: s.rooms.filter((r) => r.st === '계약' && !r.claimedBy).length, payWaiting: s.pays.filter((p) => ['입금대기', '실패'].includes(p[6])).length },
    funnel: { landing: pages[0].visits, applied: s.rooms.length, answered: s.rooms.filter(greeted).length, contracted: st('계약') },
    traffic: { visits: sum(pages, (p) => p.visits), applied: s.rooms.length, landingRate: pages[0].rate, mobileRate: 72, days: days.map(([d, count]) => ({ label: d, count })), pages },
  };
};

/* ── 상담 채팅 ── */

const BRIEF: [string, string, string[]?][] = [['ev', '예식 날짜'], ['area', '상세 지역'], ['hall', '웨딩홀'], ['hallRoom', '홀 이름'], ['time', '예식 시간'], ['vibe', '선호 분위기', VIBES], ['scope', '진행 범위', ['1부만', '1부 + 2부']], ['gender', '사회자 성별', ['여성 사회자', '남성 사회자', '상관없음']], ['lang', '외국어 진행', ['필요 없음', '영어', '중국어', '일본어', '기타']], ['event', '이벤트·퀴즈', ['없음', '있음', '미정']], ['guests', '하객 수']];
/** 고칠 수 있는 칸 → 고르기 칸이면 고를 수 있는 값 */
export const BRIEF_KEYS = new Map<string, string[] | undefined>([...BRIEF.map(([k, , o]) => [k, o] as [string, string[] | undefined]), ['memo', undefined]]);

const evText = (r: Room) => (evKnown(r) ? md(r.ev) || r.ev : '');
/** 첫 인사 — 신청 내용을 확인해 주고, 모르는 것 딱 하나만 묻는다 */
const greeting = (r: Room) => {
  const when = [evText(r), t12(r.time)].filter(Boolean).join(' ');
  const g = r.gender ? `${r.gender.replace(/\s*사회자$/, '')} ` : '';
  const miss = QUESTIONS.find((q) => !q[1](r) && !q[3]);
  return `안녕하세요 ${r.name}님, 프리티풀입니다 😊\n${when ? `${when} ` : ''}${r.region} 예식 ${g}사회자 문의 주셨죠? 가능한 분 바로 확인해드릴게요.${miss ? `\n${miss[2]}` : ''}`;
};
const FIRST = '첫 인사';
const DEFAULT_TIP = '고객 말에 먼저 공감 한 줄 → 답 → 궁금한 것 하나만 물어보기.';
const pack = (v: string) => v.replace(/\s/g, '');

function helper(r: Room): TmHelper {
  const last = r.msgs.filter((m) => m.f !== 'b').slice(-1)[0];
  const c = lastCustomer(r);
  const found = findPhrases(c ? c.x : '');
  const tipOf = found.find((p) => TIPS[p.t]);
  const list = PHRASES.filter((p) => p.t !== FIRST);
  const suggest = (found.length ? found : ['사회자 소개', '가격 안내'].map((t) => PHRASES.find((p) => p.t === t) as Phrase)).filter((p) => p.t !== FIRST).slice(0, 4);
  return {
    stage: !greeted(r) ? 1 : last && last.f === 'c' ? 3 : 2,
    greeted: greeted(r),
    greeting: greeting(r),
    questions: QUESTIONS.map((q) => ({ label: q[0], value: q[1](r) || '', ask: q[2] })),
    lastCustomer: c ? c.x.slice(0, 40) : '',
    tip: tipOf ? TIPS[tipOf.t] : DEFAULT_TIP,
    empathy: EMPATHY,
    phrases: list.map((p) => {
      const text = fill(p, r);
      return { title: p.t, text, ...(p.l ? { link: { label: `${LINK_NAME[p.l]} 링크 넣기`, text: linkTo(r, p.l) } } : {}), hay: pack(p.t + p.k.join('') + text), keys: p.k, ...(p.re ? { re: p.re.source } : {}) };
    }),
    suggest: suggest.map((p) => list.indexOf(p)),
    mcs: PEOPLE.map((m) => ({ id: m.id, name: m.name, hay: pack(m.name + m.area + m.tags.join('') + m.line), text: `${m.name} 사회자님 정보 전달드려요.\n${m.line}. 자세한 내용은 아래 링크에서 확인해보세요^^\n${mcLink(r, m.id)}` })),
    rules: RULES.map(([title, text]) => ({ title, text })),
  };
}

function room(s: State, r: Room, now: number): TmRoom {
  const auto = (k: string) => (r.src2?.[k] === '자동' ? { auto: true } : {});
  const ev = evText(r);
  const d = ev ? dday(r.ev, now) : '';
  const more: [string, string | undefined][] = [['웨딩홀', [r.hall || r.venue, r.hallRoom].filter(Boolean).join(' ')], ['상세 지역', r.area], ['1부·2부', r.scope], ['분위기', r.vibe], ['외국어', r.lang], ['이벤트', r.event], ['하객', r.guests]];
  const answers = new Map<string, number>();
  r.msgs.filter((m) => m.f === 't').forEach((m) => { const k = m.by ? label(s, m.by) : '상담원(기록 전)'; answers.set(k, (answers.get(k) || 0) + 1); });
  return {
    id: r.id,
    name: r.name,
    phone: r.phone,
    status: statusTag(r.st),
    closed: r.st === '종료' ? { at: r.closedAt || 0, by: r.closedBy ? label(s, r.closedBy) : '' } : null,
    info: [
      { label: '예식 날짜', value: ev, ...(d ? { badge: d } : {}), ...auto('ev') },
      { label: '예식 시간', value: t12(r.time), ...auto('time') },
      { label: '지역', value: r.region || '' },
      { label: '사회자 성별', value: r.gender || '상관없음', ...auto('gender') },
      ...more.filter(([, v]) => v).map(([l, v]) => ({ label: l, value: v as string })),
    ],
    msgs: toMsgs(s, r),
    answers: [...answers].map(([l, count]) => ({ label: l, count })),
    log: (r.log || []).map((l) => ({ at: l.t, text: l.x })),
    brief: BRIEF.map(([key, l, options]) => ({ key, label: l, value: String(r[key] || ''), ...(options ? { options: ['', ...options] } : {}), from: (r.src2?.[key] || '') as '' | '자동' | '신청서' })),
    memo: r.memo || '',
    helper: r.st === '종료' ? null : helper(r),
  };
}

const chat = ({ s, now, q }: Ctx): TmChat => {
  const r = s.rooms.find((x) => x.id === q.room) || s.rooms[0];
  return {
    rooms: s.rooms.map((x) => ({ id: x.id, name: x.name, status: statusTag(x.st), unread: unread(x), lastBy: answeredBy(s, x), at: x.ts, lastText: String([...x.msgs].reverse().find((m) => m.t <= now)?.x || '').replace(/\s+/g, ' ').slice(0, 80) })),
    room: r ? room(s, r, now) : null,
  };
};

/* ── 고객 ── */

const card = (m: TmPerson): TmMcCard => ({ id: m.id, name: m.name, photo: m.photos[0] || '', area: m.area, years: m.yrs, rate: m.rate, reviews: m.rev, tags: m.tags });

/** 연락처 기준으로 묶은 고객 — 첫 신청이 최근인 순서 */
function people(s: State) {
  const m = new Map<string, { phone: string; name: string; ts: number; n: number; paid: number; last: Room }>();
  [...s.rooms].sort((a, b) => a.ts - b.ts || a.id - b.id).forEach((r) => {
    const c = m.get(r.phone) || { phone: r.phone, name: r.name, ts: r.ts, n: 0, paid: 0, last: r };
    c.n += 1;
    c.last = r;
    c.name = r.name;
    if (r.st === '계약') c.paid += 1;
    m.set(r.phone, c);
  });
  return [...m.values()].sort((a, b) => b.ts - a.ts);
}
const RESULT: Record<string, TmTone> = { 도착: 'green', '확인 중': 'orange' };
const alimTag = (res: string) => tag(res, RESULT[res] || (res.startsWith('대기') ? 'orange' : 'red'));
const PAY_TONE: Record<string, TmTone> = { 완료: 'green', 입금대기: 'orange', 대기: 'orange', 실패: 'red', 환불: 'gray' };
const payTag = (st: string) => tag(st === '입금대기' ? '입금 대기' : st, PAY_TONE[st] || 'gray');

function customer(s: State, phone: string): TmCustomer | null {
  const c = people(s).find((x) => x.phone === phone);
  if (!c) return null;
  const rooms = s.rooms.filter((r) => r.phone === phone).sort((a, b) => b.ts - a.ts);
  const names = new Set(rooms.map((r) => r.name)); // 결제 · 알림톡 기록에는 연락처가 없어 이름으로 잇는다
  const pays = s.pays.filter((p) => names.has(p[0]));
  const [last] = rooms;
  return {
    phone, name: c.name, count: c.n, paid: c.paid, firstAt: c.ts,
    paidAmount: sum(pays.filter((p) => p[6] === '완료'), (p) => money(p[3])),
    rooms: rooms.map((r) => ({ room: r.id, at: r.ts, when: `${r.ev}${r.time ? ` ${r.time}` : ''}`, place: `${r.region}${r.gender ? ` · ${r.gender}` : ''}`, lastBy: answeredBy(s, r), status: statusTag(r.st), mc: r.claimedBy || '' })),
    pays: pays.map((p) => ({ product: p[2], amount: `${p[3]}원`, method: p[4], when: p[5], status: payTag(p[6]) })),
    alims: s.alim.filter((a) => names.has(a.to)).slice(0, 6).map((a) => ({ at: a.ts, kind: a.kind, result: alimTag(a.res) })),
    chat: { room: last.id, ev: last.ev, region: last.region, msgs: toMsgs(s, last).slice(-12) },
  };
}
const customers = ({ s, q }: Ctx): TmCustomers => ({
  customers: people(s).map((c) => ({ phone: c.phone, name: c.name, count: c.n, paid: c.paid, firstAt: c.ts, last: { room: c.last.id, ev: c.last.ev, region: c.last.region, status: statusTag(c.last.st), lastBy: answeredBy(s, c.last) } })),
  mcs: PEOPLE.map(card),
  detail: q.open ? customer(s, q.open) : null,
});

/* ── 결제 ── */

const doneTag = (done: boolean) => (done ? tag('정산 완료', 'green') : tag('정산 대기', 'orange'));
const payments = ({ s, now }: Ctx): TmPayments => {
  const at = (p: Pay) => p[10] || 0;
  const done = s.pays.filter((p) => p[6] === '완료' && at(p) >= monthStart(now));
  // 번호 = 시각 + 같은 시각 안에서 오래된 순서. 다른 결제가 늘거나 빠져도 열어 둔 결제의 번호가 밀리지 않는다
  const seen = new Map<number, number>();
  const ids = s.pays.reduceRight<string[]>((out, p) => { const n = (seen.get(at(p)) || 0) + 1; seen.set(at(p), n); return [`${at(p)}-${n}`, ...out]; }, []);
  return {
    month: { label: `${wall(now).getUTCMonth() + 1}월`, amount: sum(done, (p) => money(p[3])), count: done.length },
    waiting: s.pays.filter((p) => p[6] === '입금대기').length,
    refunded: s.pays.filter((p) => p[6] === '환불').length,
    rows: s.pays.map((p, i) => {
      const x = s.setl.find((z) => z.a[0] === p[0] && z.a[2] === p[3] && z.ts === at(p));
      const r = ['대기', '입금대기'].includes(p[6]) ? s.rooms.find((q) => q.pend && q.pend.ts === at(p)) : undefined;
      return {
        id: ids[i], customer: p[0], staff: p[1], mc: assigned(p[7]), event: p[8] || '', product: p[2], amount: money(p[3]), method: p[4], at: at(p), when: p[5], refund: p[9] || '규정 적용',
        status: p[6] as TmPayment['status'], tag: payTag(p[6]),
        confirm: r ? { room: r.id, ts: at(p), label: `${p[4] === '카드' ? '결제' : '입금'} 확인` } : null,
        settle: x ? doneTag(x.done) : null,
      };
    }),
  };
};

/* ── 정산 ── */

const settleRow = (s: State, x: Settle, fee: number): TmSettlement => {
  const gross = money(x.a[2]);
  return { id: `${x.ts || 0}-${s.setl.length - s.setl.indexOf(x)}`, customer: x.a[0], mc: assigned(x.mc), event: x.ev || '', at: x.ts || 0, when: x.ts ? dt(x.ts) : '', gross, fee: gross - net(x, fee), net: net(x, fee), done: !!x.done };
};
const settlements = ({ s }: Ctx): TmSettlements => {
  const fee = feeOf(s);
  const rows = s.setl.map((x) => settleRow(s, x, fee));
  const group = (list: TmSettlement[]) => ({ count: list.length, amount: sum(list, (x) => x.net) });
  const mine = s.setl.filter((x) => assigned(x.mc));
  return {
    fee, fees: [0.1, 0.2, 0.3],
    waiting: group(rows.filter((x) => !x.done)),
    done: group(rows.filter((x) => x.done)),
    months: [...new Set(mine.map(monthOf))].sort().map((key) => {
      const by = new Map<string, TmSettlement[]>();
      mine.filter((x) => monthOf(x) === key).forEach((x) => by.set(x.mc as string, [...(by.get(x.mc as string) || []), settleRow(s, x, fee)]));
      return {
        key,
        label: key === '미정' ? '날짜 미정' : `${key.slice(0, 4)}년 ${+key.slice(5)}월`,
        people: [...by].map(([mc, list]) => ({
          mc, count: list.length, gross: sum(list, (x) => x.gross), fee: sum(list, (x) => x.fee), net: sum(list, (x) => x.net), rows: list,
          state: list.every((x) => x.done) ? tag('정산 완료', 'green') : list.some((x) => x.done) ? tag('일부 완료', 'blue') : tag('정산 대기', 'orange'),
        })).sort((a, b) => b.net - a.net),
      };
    }),
    rows,
  };
};

/* ── 직원 ── */

export const memberOf = (members: Member[], email?: string) => members.find((m) => m.email === (email || '').toLowerCase());
const staff = ({ s, members, email, now }: Ctx): TmStaff => {
  const duty = onDuty(s, now);
  const mine = seatOf(s, email);
  const seats = (box: State['staff']): TmSeat[] => Object.entries(box).map(([id, p]) => {
    const m = memberOf(members, p.email);
    return {
      id, name: p.name || '', phone: p.phone || '', email: p.email || '', start: p.start || '09:00', end: p.end || '09:00', h24: isAdm(id) && !!p.h24, on: !!p.on, duty: duty.includes(id),
      account: id === mine ? 'mine' : !p.email ? 'empty' : !m ? 'none' : m.must ? 'first' : 'ok',
    };
  });
  const admins = seats(s.admins);
  const tms = seats(s.staff);
  const on = [...admins, ...tms].filter((p) => p.on);
  return { phones: on.filter((p) => p.phone).length, mails: on.filter((p) => p.email).length, admins, tms };
};

/* ── 알림톡 ── */

const audience = (kind: string) => TEMPLATES.find((t) => t.kind === kind || t.k === kind)?.to || (kind.startsWith('TM') ? 'TM' : kind.startsWith('사회자 ·') ? '사회자' : '고객');
const TO_TONE: Record<string, TmTone> = { 고객: 'blue', TM: 'orange', 사회자: 'green' };
const alimtalk = ({ s, q }: Ctx): TmAlimtalk => {
  const all = s.alim.filter((a) => a.ch !== 'email');
  const ok = (a: Alim) => a.res === '도착';
  const bad = (a: Alim) => a.res.startsWith('못');
  const group = (list: Alim[], key: (a: Alim) => string) => {
    const m = new Map<string, { k: string; n: number; ok: number; bad: number }>();
    list.forEach((a) => { const k = key(a); const o = m.get(k) || { k, n: 0, ok: 0, bad: 0 }; o.n += 1; if (ok(a)) o.ok += 1; if (bad(a)) o.bad += 1; m.set(k, o); });
    return [...m.values()].sort((x, y) => y.n - x.n);
  };
  const nOk = all.filter(ok).length;
  const nBad = all.filter(bad).length;
  const from = all.length ? mdw(all[all.length - 1].ts) : '';
  const to = all.length ? mdw(all[0].ts) : '';
  const mark = (list: Alim[]) => { const n: Record<number, number> = {}; return list.map((a) => { n[a.ts] = (n[a.ts] || 0) + 1; return `${a.ts}-${n[a.ts]}`; }); };
  const log = (q.kind ? all.filter((a) => a.kind === q.kind) : all).slice(0, 60);
  const mails = s.alim.filter((a) => a.ch === 'email').slice(0, 40);
  const [logIds, mailIds] = [mark(log), mark(mails)];
  const own = mailAdmins(s);
  return {
    sent: all.length, ok: nOk, bad: nBad, waiting: all.length - nOk - nBad, rate: Math.round((nOk / Math.max(1, all.length)) * 100),
    range: !all.length ? '기록 없음' : from === to ? `${to} 하루` : `${from} ~ ${to}`,
    kinds: group(all, (a) => a.kind).map((x) => ({ kind: x.k, to: audience(x.k), count: x.n, ok: x.ok, bad: x.bad })),
    reasons: group(all.filter(bad), (a) => (/[(]([^)]*)[)]/.exec(a.res) || ['', '기타'])[1]).map((x) => { const [title, help] = WHY[x.k] || [x.k, '대행사가 알려 준 사유예요']; return { title, help, count: x.n, percent: `${((x.n / all.length) * 100).toFixed(1)}%` }; }),
    log: log.map((a, i) => { const toChat = !!a.link?.startsWith('admin.html'); return { id: logIds[i], at: a.ts, to: a.to, kind: a.kind, result: alimTag(a.res), url: a.link && !toChat ? `${SITE}/${a.link}` : '', chat: toChat }; }),
    mails: mails.map((a, i) => ({ id: mailIds[i], at: a.ts, to: a.to, kind: a.kind.replace('이메일 · ', ''), subject: a.mail?.subject || '', body: a.mail?.body || '', result: tag(a.res, ok(a) ? 'green' : bad(a) ? 'red' : 'orange') })),
    mailFrom: 'freetiful2025@gmail.com',
    mailAdmins: [own[0] || '', own[1] || ''],
    templates: TEMPLATES.map((t) => ({
      name: t.k, to: t.to, toTone: TO_TONE[t.to] || 'gray', when: t.when, review: t.ok ? '승인' : t.rv ? '심사중' : '미등록', used: !t.off, linked: !!t.kind, sent: t.kind ? s.alim.filter((a) => a.kind === t.kind).length : 0,
      id: t.id, title: t.et, subtitle: t.es, body: t.body, vars: t.vars.map((name) => ({ name, sample: SAMPLE[name] || `#{${name}}` })), button: t.btn, note: t.note || '',
    })),
  };
};

/* ── 챗봇 ── */

const bot = ({ s }: Ctx): TmBot => ({
  level: s.cfg.botLevel || 1,
  levels: [1, 2, 3].map((value) => ({ value, label: LEVELS[value], desc: LEVEL_DESC[value] })),
  time: (s.cfg.time || 'auto') as TmBot['time'],
  times: [{ value: 'auto', label: '현재 시각' }, { value: 'day', label: '상담시간으로 가정' }, { value: 'night', label: '심야로 가정' }],
  steps: BOT_STEPS.map(([title, text]) => ({ title, text })),
  never: '가격 조정 · "곧 마감돼요" 같은 압박 · 고객이 원하기 전 결제 링크 · "그날 가능해요" 같은 확인 안 된 약속 · 환불 세부 판단(상담원에게 넘김)',
  quiet: '두 번까지만 먼저 말을 걸어요: ① "편하실 때 답해주셔도 돼요" ② 지금까지 상담 정리본. 재촉하지 않아요. (시연은 40초 간격)',
});

/* ── 사회자 ── */

/** 배정 자리 → 등록 사회자 이름 */
const MC_NAME: Record<string, string> = { MC1: '권도현', MC2: '이우영', MC3: '문정은' };
const mcName = (x?: string | null) => (x ? MC_NAME[x] || x : '');
/* 원본 사이트가 더해 보여 주는 기준값 — 누적 지원 · 선정 횟수와 지난 행사 이력 */
const BASE = (i: number) => ({ apps: 8 + ((i * 5) % 13), wins: 2 + ((i * 3) % 6) });
const PAST_NAMES = ['김민준', '이서연', '박지호', '최수아', '정도윤', '한예린', '오시우', '서하은', '윤지안', '강태오', '임소율', '신우진'];
const PAST_HALLS = ['더채플앳청담', '빌라드지디', '아펠가모 선릉', '라움아트센터', '슈슈몽드', '천안 더포레', '대전 라루체', '부산 아시아드'];

function mcStat(s: State, m: TmPerson, i: number) {
  const fee = feeOf(s);
  const apps = s.rooms.filter((r) => (r.apps || []).some((a) => mcName(a.mc) === m.name));
  const wins = s.rooms.filter((r) => mcName(r.claimedBy) === m.name);
  const setl = s.setl.filter((x) => mcName(x.mc) === m.name);
  const group = (list: Settle[]) => ({ count: list.length, amount: sum(list, (x) => net(x, fee)) });
  const applied = BASE(i).apps + apps.length;
  const won = Math.max(BASE(i).wins, setl.length) + wins.length;
  const stat: TmMcStat = { ...card(m), applied, won, winRate: applied ? Math.round((won / applied) * 100) : 0, pending: group(setl.filter((x) => !x.done)), done: group(setl.filter((x) => x.done)) };
  return { stat, setl };
}
function mcDetail(s: State, id: string, now: number): TmMcDetail | null {
  const i = PEOPLE.findIndex((x) => x.id === id);
  if (i < 0) return null;
  const m = PEOPLE[i];
  const fee = feeOf(s);
  const { stat, setl } = mcStat(s, m, i);
  const history = setl.map((x) => {
    const t = evAt((x.ev || '').slice(0, 10));
    return { at: Number.isNaN(t) ? x.ts || 0 : t, event: x.ev || '—', customer: x.a[0], amount: net(x, fee), soon: !Number.isNaN(t) && t > now, done: !!x.done };
  });
  for (let j = 0; j < Math.max(BASE(i).wins, setl.length) - setl.length; j += 1) {
    const at = now - (30 + j * 23 + i * 3) * DAY;
    history.push({ at, event: `${ymdw(at)} ${12 + ((i + j) % 5)}:00 · ${PAST_HALLS[(i * 3 + j) % PAST_HALLS.length]}`, customer: PAST_NAMES[(i * 5 + j) % PAST_NAMES.length], amount: [210000, 280000][(i + j) % 2], soon: false, done: true });
  }
  const live = s.rooms.filter((r) => (r.apps || []).some((a) => mcName(a.mc) === m.name) || mcName(r.claimedBy) === m.name).sort((a, b) => b.ts - a.ts);
  return {
    ...stat, line: m.line, intro: m.intro, career: m.career, photos: m.photos, videos: m.vids.map((v) => ({ title: v.t, url: v.u })), cardUrl: `${SITE}/mc-card.html?id=${m.id}`,
    running: live.filter((r) => !r.claimedBy).length,
    feePercent: Math.round(fee * 100),
    history: history.sort((a, b) => b.at - a.at).map((h) => ({ event: h.event, customer: h.customer, amount: h.amount, run: h.soon ? tag('진행 예정', 'blue') : tag('진행 완료', 'green'), state: doneTag(h.done) })),
    live: live.map((r) => ({ name: r.name, ev: r.ev, region: r.region, result: !r.claimedBy ? tag('지원 중', 'orange') : mcName(r.claimedBy) === m.name ? tag('선정', 'green') : tag('미선정', 'gray') })),
    settlements: setl.map((x) => settleRow(s, x, fee)),
  };
}
const mcs = ({ s, now, q }: Ctx): TmMcs => {
  const cap = s.cfg.mcCap || 3;
  const apps = (r: Room) => (r.apps || []).map((a) => a.mc);
  const paid = s.rooms.filter((r) => r.st === '계약');
  const before = s.rooms.filter((r) => r.st !== '계약');
  return {
    desk: {
      toAssign: paid.filter((r) => !r.claimedBy).length, open: before.filter((r) => apps(r).length < cap).length, full: before.filter((r) => apps(r).length >= cap).length, assigned: paid.filter((r) => r.claimedBy).length,
      cap, caps: [3, 4, 5], pageUrl: `${SITE}/mc.html`,
      names: MCS.map((mc) => ({ mc, name: s.mcs?.[mc]?.name || '' })),
      paid: paid.map((r) => ({ room: r.id, name: r.name, region: r.region, ev: r.ev, place: [r.area, r.hall, r.hallRoom, r.time].filter(Boolean).join(' · ') || r.venue || '확인 중', claimedBy: r.claimedBy || '', apps: apps(r) })),
      before: [...before].sort((a, b) => b.ts - a.ts).map((r) => ({ room: r.id, name: r.name, product: PLAN[r.plan]?.[0] || '', region: r.region, ev: r.ev, at: r.ts, apps: apps(r) })),
    },
    people: PEOPLE.map((m, i) => mcStat(s, m, i).stat),
    detail: q.open ? mcDetail(s, q.open, now) : null,
  };
};

export const VIEWS: { [V in TmView]: (c: Ctx) => TmData[V] } = { home, chat, customers, payments, settlements, staff, alimtalk, bot, mcs };
