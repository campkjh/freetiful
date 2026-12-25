'use client';

import { useEffect, useRef, useState, type KeyboardEvent, type ReactNode } from 'react';
import toast from 'react-hot-toast';
import { AdminDatePop } from '../AdminDatePop';
import { Help } from './bits';
import { IcCheck, IcCheckSm, IcChev, IcExcel, IcMinus, IcSearch, IcX } from './icons';

/* ─────────────────────────────────────────────────────────────
 * 조절 칸 조각 — 견본(토스 결제 화면 편집기)의 왼쪽 278 칸 그대로.
 *  묶음 이름 14/600 · 두 칸 고르기 · 줄 고르기(✓) · 체크 목록 · 입력 묶음 · 넓은 회색 단추
 *  바꾸는 즉시 오른쪽이 반응한다 — '적용' 단추를 두지 않는다.
 * ──────────────────────────────────────────────────────────── */

export type Opt<T extends string> = { value: T; label: ReactNode; n?: ReactNode; /** 표 칸의 접히는 순서(보일 칸 목록만) */ p?: number };

/** 묶음 */
export function Ctl({ title, help, more, children }: { title?: ReactNode; help?: string; /** 제목 오른쪽 작은 글자 단추 */ more?: { label: string; onClick: () => void } | false | null; children: ReactNode }) {
  return (
    <section className="ad3-grp">
      {title != null && (
        <h3 className="ad3-grp-t">
          {title}
          {help && typeof title === 'string' && <Help label={title}>{help}</Help>}
          {more && <button type="button" className="more" onClick={more.onClick}>{more.label}</button>}
        </h3>
      )}
      {children}
    </section>
  );
}

function useRadioKeys<T extends string>(value: T, options: Opt<T>[], onChange: (v: T) => void) {
  const box = useRef<HTMLDivElement>(null);
  const onKeyDown = (e: KeyboardEvent<HTMLDivElement>) => {
    const step = e.key === 'ArrowRight' || e.key === 'ArrowDown' ? 1 : e.key === 'ArrowLeft' || e.key === 'ArrowUp' ? -1 : 0;
    if (!step) return;
    e.preventDefault();
    e.stopPropagation();
    const i = Math.max(0, options.findIndex((o) => o.value === value));
    const next = options[(i + step + options.length) % options.length];
    onChange(next.value);
    requestAnimationFrame(() => box.current?.querySelector<HTMLButtonElement>(`[data-v="${next.value}"]`)?.focus());
  };
  return { box, onKeyDown };
}

/** 두 칸(세 칸) 고르기 — 고른 칸에 ✓ + 짙은 테두리 */
export function CtlSeg<T extends string>({ value, options, onChange, label }: { value: T; options: Opt<T>[]; onChange: (v: T) => void; label: string }) {
  const { box, onKeyDown } = useRadioKeys(value, options, onChange);
  return (
    <div ref={box} className="ad3-seg" role="radiogroup" aria-label={label} onKeyDown={onKeyDown}>
      {options.map((o) => {
        const on = o.value === value;
        return (
          <button key={o.value} type="button" role="radio" aria-checked={on} tabIndex={on ? 0 : -1} data-v={o.value} className={on ? 'on' : ''} onClick={() => { if (!on) onChange(o.value); }}>
            <IcCheck size={14} />
            {o.label}
          </button>
        );
      })}
    </div>
  );
}

/** 줄 고르기 — 하나만(왼쪽 ✓ · 오른쪽 숫자) */
export function CtlRows<T extends string>({ value, options, onChange, label }: { value: T; options: Opt<T>[]; onChange: (v: T) => void; label: string }) {
  const { box, onKeyDown } = useRadioKeys(value, options, onChange);
  return (
    <div ref={box} className="ad3-rows" role="radiogroup" aria-label={label} onKeyDown={onKeyDown}>
      {options.map((o) => {
        const on = o.value === value;
        return (
          <button key={o.value} type="button" role="radio" aria-checked={on} tabIndex={on ? 0 : -1} data-v={o.value} className={`ad3-row ${on ? 'on' : ''}`} onClick={() => { if (!on) onChange(o.value); }}>
            <IcCheck size={14} />
            <span>{o.label}</span>
            {o.n != null && <em>{o.n}</em>}
          </button>
        );
      })}
    </div>
  );
}

/** 네모 체크 하나 */
export function CheckBox({ on, some, onChange, label }: { on: boolean; some?: boolean; onChange: (e: { shift: boolean }) => void; label: string }) {
  return (
    <button type="button" role="checkbox" aria-checked={some && !on ? 'mixed' : on} aria-label={label} className={`ad3-cb ${on ? 'on' : some ? 'some' : ''}`} onClick={(e) => { e.stopPropagation(); onChange({ shift: e.shiftKey }); }}>
      {some && !on ? <IcMinus size={13} /> : <IcCheckSm size={13} />}
    </button>
  );
}

/** 체크 목록 — 여러 개 켜고 끄기 */
export function CtlChecks<T extends string>({ values, options, onChange, label }: { values: readonly T[]; options: Opt<T>[]; onChange: (v: T[]) => void; label: string }) {
  return (
    <div className="ad3-checks" role="group" aria-label={label}>
      {options.map((o) => {
        const on = values.includes(o.value);
        return (
          <button key={o.value} type="button" role="checkbox" aria-checked={on} className="ad3-check" data-p={o.p} onClick={() => onChange(on ? values.filter((v) => v !== o.value) : [...values, o.value])}>
            <span className={`ad3-cb ${on ? 'on' : ''}`} style={{ flex: 'none' }}><IcCheckSm size={13} /></span>
            <span>{o.label}</span>
            {o.n != null && <em>{o.n}</em>}
          </button>
        );
      })}
    </div>
  );
}

/** 입력 묶음 상자(1px · r20) */
export function CtlBox({ children }: { children: ReactNode }) {
  return <div className="ad3-boxed">{children}</div>;
}

/**
 * 찾기 칸 — 치면 바로(0.45초 뒤) 찾고 Enter 는 즉시, Esc·✕ 는 비우기.
 * 한글을 조합하는 동안에는 기다린다.
 */
export function CtlSearch({ value, onSearch, placeholder, live = true }: { value: string; onSearch: (v: string) => void; placeholder: string; live?: boolean }) {
  const [text, setText] = useState(value);
  const composing = useRef(false);
  const timer = useRef(0);
  const sent = useRef(value);
  const cb = useRef(onSearch);
  cb.current = onSearch;

  // 밖에서 바뀌면(뒤로가기 · 모두 지우기) 따라간다
  useEffect(() => { if (value !== sent.current) { sent.current = value; setText(value); } }, [value]);
  useEffect(() => () => window.clearTimeout(timer.current), []);

  const send = (v: string) => {
    window.clearTimeout(timer.current);
    const q = v.trim();
    if (q === sent.current) return;
    sent.current = q;
    cb.current(q);
  };
  const later = (v: string) => {
    window.clearTimeout(timer.current);
    if (live) timer.current = window.setTimeout(() => { if (!composing.current) send(v); }, 450);
  };

  return (
    <span className="ad3-in">
      <IcSearch size={16} />
      <input
        type="search"
        enterKeyHint="search"
        value={text}
        placeholder={placeholder}
        aria-label={placeholder}
        onCompositionStart={() => { composing.current = true; }}
        onCompositionEnd={(e) => { composing.current = false; later(e.currentTarget.value); }}
        onChange={(e) => { setText(e.target.value); later(e.target.value); }}
        onKeyDown={(e) => {
          if (e.key === 'Enter' && !e.nativeEvent.isComposing) send(e.currentTarget.value);
          if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); if (text) { setText(''); send(''); } else e.currentTarget.blur(); }
        }}
      />
      {text && <button type="button" className="ad3-in-x" aria-label="찾는 말 지우기" onClick={() => { setText(''); send(''); }}><IcX size={12} strokeWidth={2.6} /></button>}
    </span>
  );
}

/* ── 기간 ────────────────────────────────────────────────── */

export type Range = { from: string; to: string };
const pad = (n: number) => String(n).padStart(2, '0');
const ymd = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const back = (n: number) => { const d = new Date(); d.setDate(d.getDate() - n); return d; };

export type Preset = { key: string; label: string; range: () => Range };
export const PRESET: Record<'all' | 'today' | 'yesterday' | 'd7' | 'd30' | 'lastMonth' | 'thisMonth', Preset> = {
  all: { key: 'all', label: '전체', range: () => ({ from: '', to: '' }) },
  today: { key: 'today', label: '오늘', range: () => ({ from: ymd(new Date()), to: ymd(new Date()) }) },
  yesterday: { key: 'yesterday', label: '어제', range: () => ({ from: ymd(back(1)), to: ymd(back(1)) }) },
  d7: { key: 'd7', label: '최근 7일', range: () => ({ from: ymd(back(6)), to: ymd(new Date()) }) },
  d30: { key: 'd30', label: '최근 30일', range: () => ({ from: ymd(back(29)), to: ymd(new Date()) }) },
  lastMonth: { key: 'lastMonth', label: '지난달', range: () => { const n = new Date(); return { from: ymd(new Date(n.getFullYear(), n.getMonth() - 1, 1)), to: ymd(new Date(n.getFullYear(), n.getMonth(), 0)) }; } },
  thisMonth: { key: 'thisMonth', label: '이번 달', range: () => { const n = new Date(); return { from: ymd(new Date(n.getFullYear(), n.getMonth(), 1)), to: ymd(n) }; } },
};
export const LIST_PRESETS: Preset[] = [PRESET.all, PRESET.yesterday, PRESET.d7, PRESET.lastMonth, PRESET.thisMonth];

const md = (s: string) => { const [y, m, d] = s.split('-').map(Number); return `${y !== new Date().getFullYear() ? `${String(y).slice(2)}.` : ''}${m}.${d}`; };
/** 칩·건수 줄에 적는 기간 글('이번 달' · '12.1~12.25') — 전체면 '' */
export function rangeText(r: Range, presets: Preset[] = LIST_PRESETS) {
  if (!r.from && !r.to) return '';
  const p = presets.find((x) => { const v = x.range(); return v.from === r.from && v.to === r.to; });
  if (p) return p.label;
  if (r.from && r.from === r.to) return md(r.from);
  return `${r.from ? md(r.from) : ''}~${r.to ? md(r.to) : ''}`;
}

/** 기간 — 바로가기 칩 + 시작·끝 날짜(그 자리 달력). 고르는 즉시 반영하고, 앞뒤가 뒤집히면 바로잡는다 */
export function CtlRange({ value, onChange, presets = LIST_PRESETS, withDates = true }: { value: Range; onChange: (r: Range) => void; presets?: Preset[]; withDates?: boolean }) {
  const active = presets.find((p) => { const r = p.range(); return r.from === value.from && r.to === value.to; })?.key;
  const put = (r: Range) => onChange(r.from && r.to && r.from > r.to ? { from: r.to, to: r.from } : r);
  return (
    <>
      <div className="ad3-pres" role="group" aria-label="기간 바로가기">
        {presets.map((p) => (
          <button key={p.key} type="button" className={`ad3-pre ${active === p.key ? 'on' : ''}`} aria-pressed={active === p.key} onClick={() => onChange(p.range())}>{p.label}</button>
        ))}
      </div>
      {withDates && (
        <div className="ad3-range">
          <AdminDatePop value={value.from} onChange={(v) => put({ ...value, from: v })} placeholder="시작일" short ariaLabel="시작일" rangeStart={value.from} rangeEnd={value.to} />
          <AdminDatePop value={value.to} onChange={(v) => put({ ...value, to: v })} placeholder="종료일" short ariaLabel="종료일" rangeStart={value.from} rangeEnd={value.to} />
        </div>
      )}
    </>
  );
}

/* 기본 기간이 있는 화면(유입 분석) — 바로가기는 r=d30 으로, 직접 고른 날은 from · to 로 주소에 남긴다 */
export const D90: Preset = { key: 'd90', label: '최근 90일', range: () => ({ from: ymd(back(89)), to: ymd(new Date()) }) };
/** 하루만 고르면 그날 하루 */
export const rangeOf = (u: { r: string; from: string; to: string }, presets: Preset[]): Range => (u.from || u.to ? { from: u.from || u.to, to: u.to || u.from } : (presets.find((p) => p.key === u.r) || presets[0]).range());
export const rangePatch = (v: Range, presets: Preset[]) => {
  const p = presets.find((x) => { const r = x.range(); return r.from === v.from && r.to === v.to; });
  return p ? { r: p.key, from: '', to: '' } : { from: v.from, to: v.to };
};
/** 서버에 보낼 기간(한국 날짜 경계) — 오늘까지면 끝은 안 보낸다(지금까지) */
export function rangeQuery(v: Range) {
  const sp = new URLSearchParams();
  const today = new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 10);
  if (v.from) sp.set('from', new Date(`${v.from}T00:00:00+09:00`).toISOString());
  if (v.to && v.to < today) sp.set('to', new Date(`${v.to}T23:59:59.999+09:00`).toISOString());
  return sp;
}

/** 달 고르기 — ‹ 2026년 12월 › (값 = 2026-12) */
export const thisMonth = () => new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 7);
export const monthText = (m: string) => `${Number(m.slice(0, 4))}년 ${Number(m.slice(5, 7))}월`;
export function CtlMonth({ value, onChange }: { value: string; onChange: (m: string) => void }) {
  const go = (d: number) => { const [y, m] = value.split('-').map(Number); onChange(new Date(Date.UTC(y, m - 1 + d, 1)).toISOString().slice(0, 7)); };
  return (
    <div className="ad3-month" role="group" aria-label="달 고르기">
      <button type="button" aria-label="이전 달" onClick={() => go(-1)}><IcChev size={16} style={{ transform: 'rotate(180deg)' }} /></button>
      <span key={value} className="ad3-num" aria-live="polite">{monthText(value)}</span>
      <button type="button" aria-label="다음 달" disabled={value >= thisMonth()} onClick={() => go(1)}><IcChev size={16} /></button>
    </div>
  );
}

/** 켜고 끄는 줄 */
export function CtlSwitch({ label, help, children }: { label: string; help?: string; children: ReactNode }) {
  return (
    <div className="ad3-sw">
      <span>{label}{help && <Help label={label}>{help}</Help>}</span>
      {children}
    </div>
  );
}

/** 엑셀 내려받기(초록) — 지금 거르기 그대로 모두 */
export function CtlExcel({ run, disabled }: { run: () => Promise<number | void>; disabled?: boolean }) {
  const [busy, setBusy] = useState(false);
  return (
    <button
      type="button"
      className="ad3-wide xls"
      disabled={busy || disabled}
      onClick={async () => {
        setBusy(true);
        try {
          const n = await run();
          if (typeof n === 'number') toast.success(n ? `${n.toLocaleString('ko-KR')}건을 엑셀로 받았어요` : '받을 줄이 없어요');
        } catch {
          toast.error('엑셀로 받지 못했어요. 잠시 뒤 다시 시도해 주세요');
        } finally {
          setBusy(false);
        }
      }}
    >
      {busy ? <span className="ad3-spin sm" aria-hidden="true" /> : <IcExcel />}
      {busy ? '모으는 중' : '엑셀 내려받기'}
    </button>
  );
}

/** 넓은 회색 단추 */
export function CtlWide({ onClick, children, disabled, tone }: { onClick: () => void; children: ReactNode; disabled?: boolean; tone?: 'blue' }) {
  return <button type="button" className={`ad3-wide ${tone || ''}`} disabled={disabled} onClick={onClick}>{children}</button>;
}
