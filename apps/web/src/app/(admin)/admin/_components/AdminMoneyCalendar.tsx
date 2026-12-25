'use client';

import { useMemo, useState } from 'react';
import { AdminCollapse } from './AdminCollapse';
import { IcChevDown } from './ad3/icons';

/* ─────────────────────────────────────────────────────────────
 * 날마다 수입 달력 — 이번 주(일~토) + ⌄ 로 이번 달(261004~05). 홈과 결제 조회가 같이 쓴다(261005 사장).
 *  onPick 을 주면 날짜 칸을 누를 수 있다(결제 조회: 그날 결제만) — 고른 날 = 짙은 테두리(견본의 '고른 칸').
 *  데이터 = 서버 money-summary(지난달 1일 ~ 오늘 KST, 날마다 수입·지출). 칸에는 수입(결제 완료)만.
 * ──────────────────────────────────────────────────────────── */
export type MoneyDay = { date: string; income: number; expense: number };
export type MoneySummary = { today: string; thisMonth: string; lastMonth: string; daily: MoneyDay[] };

const WEEK_KO = ['일', '월', '화', '수', '목', '금', '토'];
const won = (n: number) => Math.round(Math.abs(n)).toLocaleString('ko-KR');
const ymdUTC = (d: Date) => `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`;

export function AdminMoneyCalendar({ data, selected, onPick }: {
  data: MoneySummary;
  /** 고른 날(YYYY-MM-DD) — onPick 과 같이 */
  selected?: string | null;
  /** 날짜 칸 누름(오늘 뒤 날짜는 못 누름) */
  onPick?: (date: string) => void;
}) {
  const byDate = useMemo(() => new Map(data.daily.map((d) => [d.date, d])), [data]);
  const [ty, tm, td] = data.today.split('-').map(Number);

  // 이번 주(일~토) — 오늘이 든 주
  const todayUTC = Date.UTC(ty, tm - 1, td);
  const weekStart = todayUTC - new Date(todayUTC).getUTCDay() * 86400000;
  const week = Array.from({ length: 7 }, (_, i) => new Date(weekStart + i * 86400000));
  // 고른 날이 이번 주 밖이면 처음부터 한 달을 펼쳐 보여 준다
  const [open, setOpen] = useState(() => !!selected && selected.startsWith(data.thisMonth) && !week.some((d) => ymdUTC(d) === selected));
  // 이번 달 달력(⌄ 펼치면)
  const firstDow = new Date(Date.UTC(ty, tm - 1, 1)).getUTCDay();
  const daysIn = new Date(Date.UTC(ty, tm, 0)).getUTCDate();
  const monthCells = Array.from({ length: Math.ceil((firstDow + daysIn) / 7) * 7 }, (_, k) => {
    const day = k - firstDow + 1;
    return day >= 1 && day <= daysIn ? new Date(Date.UTC(ty, tm - 1, day)) : null;
  });

  const cell = (d: Date | null, i: number, showLabel?: boolean) => {
    if (!d) return <span key={`e${i}`} className="ad3-cal-d" />;
    const key = ymdUTC(d);
    const future = key > data.today;
    // 날마다 수입(결제 완료)만 — 지출은 뺐다(261005)
    const inc = byDate.get(key)?.income || 0;
    const cls = `ad3-cal-d ${key === data.today ? 'today' : ''} ${future ? 'future' : ''} ${selected === key ? 'pick' : ''}`;
    const inner = (
      <>
        {showLabel && <span className="wd">{WEEK_KO[d.getUTCDay()]}</span>}
        <span className="no">{d.getUTCDate()}</span>
        <span className="won">
          {!future && inc > 0 && (
            <>
              <span className="l">+{won(inc)}</span>
              {/* 좁으면 만원 단위로(+166만) */}
              <span className="s">{inc >= 10000 ? `+${Math.round(inc / 10000).toLocaleString('ko-KR')}만` : `+${won(inc)}`}</span>
            </>
          )}
        </span>
      </>
    );
    const style = { ['--i' as string]: i };
    if (!onPick) return <span key={key} className={cls} style={style}>{inner}</span>;
    return (
      <button
        key={key}
        type="button"
        className={cls}
        style={style}
        disabled={future}
        aria-pressed={selected === key}
        aria-label={`${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일 ${WEEK_KO[d.getUTCDay()]}요일 결제 ${won(inc)}원`}
        onClick={() => onPick(key)}
      >
        {inner}
      </button>
    );
  };

  return (
    <div className="ad3-cal">
      <AdminCollapse open={!open}>
        <div className="ad3-cal-row">{week.map((d, i) => cell(d, i, true))}</div>
      </AdminCollapse>
      <AdminCollapse open={open}>
        <div className="ad3-cal-row head">{WEEK_KO.map((w) => <span key={w} className="ad3-cal-d"><span className="wd">{w}</span></span>)}</div>
        {Array.from({ length: monthCells.length / 7 }, (_, r) => (
          <div key={r} className="ad3-cal-row mon">{monthCells.slice(r * 7, r * 7 + 7).map((d, i) => cell(d, r * 7 + i))}</div>
        ))}
      </AdminCollapse>
      <button type="button" className={`ad3-cal-more ${open ? 'on' : ''}`} onClick={() => setOpen((v) => !v)} aria-label={open ? '이번 주만 보기' : '이번 달 달력 보기'} aria-expanded={open}>
        <IcChevDown size={18} />
      </button>
    </div>
  );
}
