'use client';

import Link from 'next/link';
import { useState, type ButtonHTMLAttributes, type ReactNode } from 'react';
import { AdminCollapse } from '../AdminCollapse';
import { Sk } from './bits';

/* 날마다 막대 · 순위 줄 — 홈과 유입 분석이 같이 쓴다 */

export type Bar = { key: string; label: string; tip: string; v: number };

/** 막대(261005 사장 시안) — 연회색, 고른(올린) 막대만 파랑. 바깥에서 key 를 바꾸면 차례로 다시 자라 오른다 */
export function Bars({ bars, active, onActive, onLeave, short, btn }: {
  bars: Bar[];
  active: number | null;
  onActive: (i: number, el: HTMLButtonElement) => void;
  onLeave: () => void;
  /** 막대 위 짧은 값 */
  short: (v: number) => string;
  btn?: (i: number) => ButtonHTMLAttributes<HTMLButtonElement>;
}) {
  const max = Math.max(1, ...bars.map((b) => b.v));
  const step = Math.max(1, Math.ceil(bars.length / 14)); // 아래 글자는 열네 개쯤만
  const few = bars.length <= 16;
  return (
    <div className={`ad3-vbars ${few ? 'few' : ''}`} onMouseLeave={onLeave}>
      {bars.map((b, i) => {
        const on = i === active;
        return (
          <button key={b.key} type="button" className={`ad3-vbar ${on ? 'on' : ''}`} aria-label={`${b.tip} ${short(b.v)}`} onMouseEnter={(e) => onActive(i, e.currentTarget)} onFocus={(e) => onActive(i, e.currentTarget)} onClick={(e) => onActive(i, e.currentTarget)} {...btn?.(i)}>
            <span className="plot">
              <span className="col" style={{ height: `${Math.max(3, (b.v / max) * 100)}%`, animationDelay: `${Math.min(i, 30) * 0.03}s` }}>
                {(few || on) && <span className="val">{short(b.v)}</span>}
                <span className="fill" />
              </span>
            </span>
            <span className="lab" data-hide={i % step && !on ? '' : undefined}>{b.label}</span>
          </button>
        );
      })}
    </div>
  );
}

export type TopRow = {
  key: string;
  /** 순위 — 1~3등은 파랑 */
  no?: number;
  icon?: ReactNode;
  title: ReactNode;
  /** 이름 옆 이름표 */
  tag?: ReactNode;
  sub?: ReactNode;
  /** 비율 막대 0~1 */
  bar?: number;
  right: ReactNode;
  rightSub?: ReactNode;
  href?: string;
};
/** 순위 · 최근 줄 — 앞의 몇 줄만 보이고 나머지는 펼친다 */
export function TopRows({ rows, first = 5, unit }: { rows: TopRow[]; first?: number; unit: string }) {
  const [open, setOpen] = useState(false);
  const row = (r: TopRow, i: number) => {
    const inside = (
      <>
        {r.no != null && <span className={`no ${r.no <= 3 ? 'top' : ''}`}>{r.no}</span>}
        {r.icon}
        <span className="body">
          <span className="t"><b>{r.title}</b>{r.tag}</span>
          {r.sub && <span className="s">{r.sub}</span>}
          {r.bar != null && <span className="bar"><i style={{ width: `${Math.max(1, r.bar * 100)}%` }} /></span>}
        </span>
        <span className="r">{r.right}{r.rightSub && <small>{r.rightSub}</small>}</span>
      </>
    );
    const style = { animationDelay: `${i * 0.04}s` };
    return r.href ? <Link key={r.key} href={r.href} className="row" style={style}>{inside}</Link> : <div key={r.key} className="row" style={style}>{inside}</div>;
  };
  return (
    <div className="ad3-tops">
      {rows.slice(0, first).map(row)}
      {rows.length > first && (
        <>
          <AdminCollapse open={open}>{rows.slice(first).map(row)}</AdminCollapse>
          <button type="button" className="ad3-wide" style={{ marginTop: 8 }} aria-expanded={open} onClick={() => setOpen((v) => !v)}>{open ? '접기' : `${rows.length - first}${unit} 더 보기`}</button>
        </>
      )}
    </div>
  );
}
export const TopRowsSkeleton = ({ n = 5 }: { n?: number }) => <div style={{ display: 'grid', gap: 10 }}>{Array.from({ length: n }, (_, i) => <Sk key={i} h={46} style={{ borderRadius: 12 }} />)}</div>;
