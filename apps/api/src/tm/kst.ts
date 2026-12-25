/* 한국 시각 — 원본은 한국 브라우저에서 돌고 우리 서버는 다른 시간대일 수 있다. 손님 알림에 들어가는 날짜라 어디서 돌려도 같아야 한다. */

const KST = 9 * 3600000;
export const DAY = 86400000;
const p2 = (n: number) => String(n).padStart(2, '0');
const WD = '일월화수목금토';

/** 그 순간의 한국 벽시계 — getUTC… 로 읽는다 */
export const wall = (t: number) => new Date(t + KST);
/** 그날 0시(한국) */
export const dayStart = (t: number) => Math.floor((t + KST) / DAY) * DAY - KST;
export const sameDay = (a: number, b: number) => dayStart(a) === dayStart(b);
export const monthStart = (t: number) => { const d = wall(t); return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1) - KST; };

export const hm = (t: number) => { const d = wall(t); return `${p2(d.getUTCHours())}:${p2(d.getUTCMinutes())}`; };
/** 12.25 14:30 */
export const dt = (t: number) => { const d = wall(t); return `${d.getUTCMonth() + 1}.${d.getUTCDate()} ${hm(t)}`; };
/** 12월 25일 오후 2:30 — 알림톡에 들어가는 모양 */
export const mdhm = (t: number) => { const d = wall(t); const h = d.getUTCHours(); return `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일 ${h < 12 ? '오전' : '오후'} ${h % 12 || 12}:${p2(d.getUTCMinutes())}`; };
/** 12.25 (금) */
export const mdw = (t: number) => { const d = wall(t); return `${p2(d.getUTCMonth() + 1)}.${p2(d.getUTCDate())} (${WD[d.getUTCDay()]})`; };
/** 2026-12-25(금) */
export const ymdw = (t: number) => { const d = wall(t); return `${d.getUTCFullYear()}-${p2(d.getUTCMonth() + 1)}-${p2(d.getUTCDate())}(${WD[d.getUTCDay()]})`; };

/**
 * 손님이 적은 예식일을 브라우저처럼 읽은 한국 벽시계(getUTC… 로 읽는다). 못 읽으면 null.
 * '2027-04-17' 처럼 날짜만 있거나 시간대가 붙은 글은 정해진 순간이고, 나머지는 적힌 그대로가 벽시계다.
 */
export function evWall(ev: unknown): Date | null {
  const s = String(ev ?? '');
  const d = new Date(s);
  if (Number.isNaN(d.getTime())) return null;
  const fixed = /^\s*\d{4}(-\d{2}(-\d{2})?)?\s*$/.test(s) || /(Z|GMT|UTC|[+-]\d{2}:?\d{2})\s*$/i.test(s.replace(/^\s*\d{4}-\d{2}(-\d{2})?/, ''));
  return fixed ? wall(d.getTime()) : new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate(), d.getHours(), d.getMinutes(), d.getSeconds()));
}
/** 4월 17일(토) */
export const md = (ev: unknown) => { const d = evWall(ev); return d ? `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일(${WD[d.getUTCDay()]})` : ''; };
/** 예식 n일 전 — '4월 3일' */
export const mdBefore = (ev: unknown, days: number) => { const d = evWall(ev); if (!d) return ''; const b = new Date(d.getTime() - days * DAY); return `${b.getUTCMonth() + 1}월 ${b.getUTCDate()}일`; };
export const dday = (ev: unknown, now: number) => { const d = evWall(ev); if (!d) return ''; const n = Math.round((d.getTime() - KST - dayStart(now)) / DAY); return n > 0 ? `D-${n}` : n === 0 ? 'D-day' : ''; };
/** 예식일의 실제 순간(이력 정렬용) */
export const evAt = (ev: string) => { const d = evWall(ev); return d ? d.getTime() - KST : NaN; };

const toMin = (t?: string) => { const [h, m] = (t || '0:0').split(':'); return +h * 60 + +m; };
/** 근무시간 안인가 — 22:00~06:00 처럼 자정을 넘어도 된다 */
export const inShift = (p: { start?: string; end?: string }, now: number) => {
  const d = wall(now);
  const n = d.getUTCHours() * 60 + d.getUTCMinutes();
  const a = toMin(p.start);
  const b = toMin(p.end);
  return a <= b ? n >= a && n < b : n >= a || n < b;
};
/** 13:00 → 오후 1시 */
export const t12 = (t?: string) => { const m = /^(\d{1,2}):(\d{2})$/.exec(t || ''); if (!m) return t || ''; const h = +m[1]; return `${h < 12 ? '오전 ' : '오후 '}${h % 12 || 12}시${+m[2] ? ` ${m[2]}분` : ''}`; };
