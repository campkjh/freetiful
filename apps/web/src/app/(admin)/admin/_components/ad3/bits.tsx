'use client';

import {
  useCallback, useEffect, useId, useLayoutEffect, useRef, useState,
  type ButtonHTMLAttributes, type CSSProperties, type InputHTMLAttributes, type ReactNode, type TextareaHTMLAttributes,
} from 'react';
import Link from 'next/link';
import { createPortal } from 'react-dom';
import toast from 'react-hot-toast';
import { handleAppLinkClick } from '@/components/AppLinkSheet';
import { AdminHelpTooltip } from '../AdminHelpTooltip';
import { RollingNumber } from '../AdminNumber';
import { formatPhone } from '../adminEvent';
import type { AdminErrorInfo } from '../adminError';
import { IcX } from './icons';

/* ── 이름표 · 숫자 · 빈 칸 ───────────────────────────────── */

export type Tone = 'gray' | 'blue' | 'green' | 'red' | 'orange' | 'dark';

export function Tag({ tone = 'gray', sm, children, title }: { tone?: Tone; sm?: boolean; children: ReactNode; title?: string }) {
  return <span className={`ad3-tag ${tone} ${sm ? 'sm' : ''}`} title={title}>{children}</span>;
}

/** 제목 옆 ⓘ — 설명은 대놓고 깔지 않고 여기로 */
export function Help({ label, children }: { label: string; children: string }) {
  return <AdminHelpTooltip label={label} description={children} />;
}

export type StatItem = {
  key?: string;
  label: string;
  /** null = 아직 모름(—) */
  value: number | null;
  unit?: string;
  decimals?: number;
  /** 누르면 그 화면으로 */
  href?: string;
  /** 앞에 붙는 글자(₩ 등) */
  pre?: string;
  sub?: ReactNode;
  help?: string;
  tone?: 'blue' | 'red' | 'green' | 'orange';
};
/** 숫자 한 줄 — 박스 없이, 자리마다 굴러가 멈춘다. grid = 여섯 칸을 줄 맞춰 */
export function Stats({ items, loading, grid }: { items: StatItem[]; loading?: boolean; grid?: boolean }) {
  return (
    <div className={`ad3-stats ${grid ? 'grid' : ''}`} aria-busy={loading || undefined}>
      {items.map((s) => {
        const inside = (
          <>
            <p className="ad3-stat-l">{s.label}{s.help && <Help label={s.label}>{s.help}</Help>}</p>
            <p className={`ad3-stat-v ${s.tone || ''}`}>
              {s.value == null ? <span className="wait">—</span> : <>{s.pre}<RollingNumber value={s.value} decimals={s.decimals} />{s.unit && <small>{s.unit}</small>}</>}
            </p>
            {s.sub != null && s.sub !== '' && <p className="ad3-stat-s">{s.sub}</p>}
          </>
        );
        return s.href ? <Link key={s.key || s.label} href={s.href} className="ad3-stat">{inside}</Link> : <div key={s.key || s.label} className="ad3-stat">{inside}</div>;
      })}
    </div>
  );
}

/** 빈 화면 그림(261226 사장) — 종이가 날아와 한 장으로 펴지고 잠깐 쉰다. 앱 · 맥의 FTPaper 와 같은 그림 */
export function PaperArt({ size = 96 }: { size?: number }) {
  return (
    <picture className="paper" aria-hidden="true">
      <source media="(prefers-reduced-motion: reduce)" srcSet="/empty/paper-still.webp" />
      {/* eslint-disable-next-line @next/next/no-img-element -- 움직이는 webp 는 next/image 를 거치면 첫 장만 남는다 */}
      <img src="/empty/paper.webp" alt="" width={size} height={size} draggable={false} />
    </picture>
  );
}

/** plain = 비어 있는 게 아니라 못 불러왔거나 먼저 할 일이 있을 때 — 그림 없이 글만 */
export function Empty({ title, desc, action, onAction, mini, plain }: { title: string; desc?: string; action?: string; onAction?: () => void; mini?: boolean; plain?: boolean }) {
  return (
    <div className={`ad3-empty ${mini ? 'mini' : ''}`}>
      {!plain && <PaperArt size={mini ? 64 : 96} />}
      <b>{title}</b>
      {desc && <p>{desc}</p>}
      {action && onAction && <button type="button" className="ad3-hb" onClick={onAction}>{action}</button>}
    </div>
  );
}

/** 불러오지 못했을 때 — 무엇이 안 됐고 무엇을 하면 되는지 */
export function ErrorNote({ error, what, onRetry }: { error: AdminErrorInfo | null; what: string; onRetry?: () => void }) {
  if (!error) return null;
  const why = error.status === 401
    ? '로그인이 끝났어요. 다시 로그인하면 이어서 볼 수 있어요.'
    : error.status === 403
      ? '이 화면을 볼 권한이 없는 계정이에요. 관리자 계정으로 다시 로그인해 주세요.'
      : /[가-힣]/.test(error.message || '') ? error.message : '잠시 뒤 다시 시도해 주세요.';
  return (
    <div className="ad3-err" role="alert">
      <b>{what} 불러오지 못했어요{error.status ? ` (${error.status})` : ''}</b>
      <p>{why}</p>
      <div className="row">
        {onRetry && <button type="button" className="ad3-hb sm" onClick={onRetry}>다시 시도</button>}
        {(error.status === 401 || error.status === 403) && <a className="ad3-hb sm" href="/admin/login">로그인 화면으로</a>}
      </div>
    </div>
  );
}

/* ── 사람 · 전화 · 글자 ──────────────────────────────────── */

export function Avatar({ src, name, size = 'md' }: { src?: string | null; name?: string | null; size?: 'sm' | 'md' | 'lg' }) {
  const [bad, setBad] = useState<string | null>(null);
  const cls = `ad3-ava ${size === 'md' ? '' : size}`;
  // eslint-disable-next-line @next/next/no-img-element
  if (src && bad !== src) return <img className={cls} src={src} alt="" loading="lazy" onError={() => setBad(src)} />;
  return <span className={cls} aria-hidden="true">{(name || '?').trim()[0] || '?'}</span>;
}

/** 사람 칸 — 사진 + 이름 / 아래 회색 한 줄 */
export function Who({ src, name, sub, right, size }: { src?: string | null; name: ReactNode; sub?: ReactNode; right?: ReactNode; size?: 'sm' | 'md' | 'lg' }) {
  return (
    <div className="ad3-who">
      <Avatar src={src} name={typeof name === 'string' ? name : ''} size={size} />
      <div>
        <span className="ad3-c1 b">{name}</span>
        {sub != null && sub !== '' && <span className="ad3-c2">{sub}</span>}
      </div>
      {right}
    </div>
  );
}

/** 두 줄 칸 */
export function Cell({ main, sub, bold, sm }: { main: ReactNode; sub?: ReactNode; bold?: boolean; /** 좁은 폭에서만 덧붙는 한 줄 */ sm?: ReactNode }) {
  return (
    <>
      <span className={`ad3-c1 ${bold ? 'b' : ''}`}>{main}</span>
      {sub != null && sub !== '' && <span className="ad3-c2">{sub}</span>}
      {sm != null && sm !== '' && <span className="ad3-only"><span className="ad3-c2">{sm}</span></span>}
    </>
  );
}

/** 전화 링크 — 안드로이드 앱에서 tel: 이 오류 화면이 되지 않게 시트로 */
export function Tel({ phone, children }: { phone?: string | null; children?: ReactNode }) {
  if (!phone) return <>{children ?? '—'}</>;
  return (
    <a href={`tel:${phone}`} className="ad3-link ad3-num" onClick={(e) => { e.stopPropagation(); handleAppLinkClick(e); }}>
      {children ?? formatPhone(phone)}
    </a>
  );
}

/* ── 단추 · 스위치 ───────────────────────────────────────── */

export function Hb({ tone, size, icon, busy, children, className = '', ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { tone?: 'dark' | 'line' | 'blue'; size?: 'sm'; icon?: boolean; busy?: boolean }) {
  return (
    <button type="button" {...rest} disabled={rest.disabled || busy} className={`ad3-hb ${tone || ''} ${size || ''} ${icon ? 'icon' : ''} ${className}`}>
      {busy && <span className="ad3-spin sm" aria-hidden="true" />}
      {children}
    </button>
  );
}

export function Switch({ on, onChange, label, disabled, busy }: { on: boolean; onChange: (v: boolean) => void; label: string; disabled?: boolean; busy?: boolean }) {
  return (
    <button
      type="button"
      role="switch"
      className="ad3-switch"
      aria-checked={on}
      aria-label={label}
      aria-disabled={busy || undefined}
      disabled={disabled}
      onClick={(e) => { e.stopPropagation(); if (!busy) onChange(!on); }}
    />
  );
}

/** 창·시트·상세 판 아래 단추(사장 견본 48 · r14 · 17/600 · 사이 8) */
export function Foot({ children }: { children: ReactNode }) {
  return <div className="ad3-foot">{children}</div>;
}

/* ── 입력 ────────────────────────────────────────────────── */

export function Field({ label, help, count, required, children, as = 'label' }: { label?: ReactNode; help?: string; count?: ReactNode; required?: boolean; children: ReactNode; as?: 'label' | 'div' }) {
  const Box = as;
  return (
    <Box className="ad3-f">
      {label != null && (
        <span className="ad3-f-l">
          {label}
          {required && <span className="req" aria-label="꼭 필요해요">*</span>}
          {help && typeof label === 'string' && <Help label={label}>{help}</Help>}
          {count != null && <span className="cnt">{count}</span>}
        </span>
      )}
      {children}
    </Box>
  );
}

export function Input({ unit, bad, before, className = '', ...rest }: InputHTMLAttributes<HTMLInputElement> & { unit?: string; bad?: boolean; before?: ReactNode }) {
  return (
    <span className={`ad3-in ${bad ? 'bad' : ''} ${className}`}>
      {before}
      <input {...rest} />
      {unit && <span className="unit">{unit}</span>}
    </span>
  );
}

/** 글 칸 — 쓰는 만큼 저절로 길어진다 */
export function Area({ minRows = 3, bad, ...rest }: TextareaHTMLAttributes<HTMLTextAreaElement> & { minRows?: number; bad?: boolean }) {
  const ref = useRef<HTMLTextAreaElement>(null);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.max(el.scrollHeight, minRows * 22)}px`;
  }, [rest.value, minRows]);
  return <span className={`ad3-in area ${bad ? 'bad' : ''}`}><textarea ref={ref} rows={minRows} {...rest} /></span>;
}

export function Select<T extends string>({ value, options, onChange, ariaLabel, disabled }: { value: T; options: Array<{ value: T; label: string }>; onChange: (v: T) => void; ariaLabel?: string; disabled?: boolean }) {
  return (
    <span className="ad3-in sel">
      <select value={value} aria-label={ariaLabel} disabled={disabled} onChange={(e) => onChange(e.target.value as T)}>
        {options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
      </select>
    </span>
  );
}

/* ── 상세 판 안 조각 ─────────────────────────────────────── */

export function Sec({ title, n, help, right, children }: { title?: ReactNode; n?: ReactNode; help?: string; right?: ReactNode; children: ReactNode }) {
  return (
    <section className="ad3-sec">
      {title != null && (
        <h3 className="ad3-sec-t">
          {title}
          {n != null && <span className="n">{n}</span>}
          {help && typeof title === 'string' && <Help label={title}>{help}</Help>}
          {right && <span className="r">{right}</span>}
        </h3>
      )}
      {children}
    </section>
  );
}

/** 이름 — 값 줄들. 값이 비면(null·'') 그 줄은 뺀다 */
export function Info({ rows }: { rows: Array<[ReactNode, ReactNode] | null | false | undefined> }) {
  const list = rows.filter((r): r is [ReactNode, ReactNode] => !!r && r[1] != null && r[1] !== '' && r[1] !== false);
  return (
    <dl className="ad3-info">
      {list.map(([k, v], i) => <div key={typeof k === 'string' ? k : i}><dt>{k}</dt><dd>{v}</dd></div>)}
    </dl>
  );
}

/** 뼈대 한 조각 */
export function Sk({ w, h = 14, round, style }: { w?: number | string; h?: number; round?: boolean; style?: CSSProperties }) {
  return <span className={`ad3-sk ${round ? 'round' : ''}`} style={{ width: w ?? '100%', height: h, ...style }} aria-hidden="true" />;
}
export function DetailSkeleton() {
  return (
    <div aria-label="불러오는 중">
      <div className="ad3-hero"><Sk w={56} h={56} round /><div style={{ display: 'grid', gap: 8 }}><Sk w="46%" h={18} /><Sk w="66%" h={13} /></div></div>
      {[0, 1, 2, 3, 4, 5].map((i) => (
        <div key={i} style={{ display: 'grid', gridTemplateColumns: '92px 1fr', gap: 12, padding: '7px 0', animation: 'ad3In .4s both', animationDelay: `${i * 60}ms` }}>
          <Sk w="70%" /><Sk w={`${72 - (i % 3) * 16}%`} />
        </div>
      ))}
    </div>
  );
}

/* ── 창 ──────────────────────────────────────────────────── */

/**
 * 가운데 창 — 바깥·Esc 로 닫힘, 열리면 첫 입력 칸에 커서.
 * foot = 아래 단추 줄(<Foot> 안에 단추) — 사장 견본 단추만 쓴다.
 */
export function Modal({ open, onClose, title, sub, foot, children, size, busy }: {
  open: boolean;
  onClose: () => void;
  title: ReactNode;
  sub?: ReactNode;
  foot?: ReactNode;
  children: ReactNode;
  size?: 'lg';
  /** 저장 중이면 바깥·Esc 로 안 닫힌다 */
  busy?: boolean;
}) {
  const [alive, setAlive] = useState(open);
  const [on, setOn] = useState(false);
  const box = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const closeRef = useRef(onClose);
  closeRef.current = onClose;
  const busyRef = useRef(busy);
  busyRef.current = busy;

  useEffect(() => {
    if (open) {
      setAlive(true);
      const raf = requestAnimationFrame(() => requestAnimationFrame(() => setOn(true)));
      return () => cancelAnimationFrame(raf);
    }
    setOn(false);
    const t = window.setTimeout(() => setAlive(false), 260);
    return () => window.clearTimeout(t);
  }, [open]);

  useEffect(() => {
    if (!open) return;
    const prev = document.activeElement as HTMLElement | null;
    const t = window.setTimeout(() => {
      const el = box.current;
      if (!el || el.contains(document.activeElement)) return;
      const first = el.querySelector<HTMLElement>('[data-autofocus], .ad3-modal-body input:not([type=hidden]):not([type=file]), .ad3-modal-body textarea');
      (first || el).focus({ preventScroll: true });
    }, 60);
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== 'Escape' || e.defaultPrevented) return;
      // 위에 알림창·달력이 떠 있으면 그쪽이 먼저
      if (document.querySelector('.ad3-dlg-root, .ad3-datepop')) return;
      e.preventDefault();
      if (!busyRef.current) closeRef.current();
    };
    window.addEventListener('keydown', onKey);
    return () => { window.clearTimeout(t); window.removeEventListener('keydown', onKey); prev?.focus?.({ preventScroll: true }); };
  }, [open]);

  if (!alive || typeof document === 'undefined') return null;
  return createPortal(
    <div className={`ad3 ad3-modal-root ${on ? 'on' : ''}`}>
      <button type="button" className="ad3-dim" aria-label="닫기" tabIndex={-1} onClick={() => { if (!busy) onClose(); }} />
      <div ref={box} className={`ad3-modal ${size || ''}`} role="dialog" aria-modal="true" aria-labelledby={titleId} tabIndex={-1} style={{ outline: 'none' }}>
        <div className="ad3-modal-head">
          <h2 id={titleId}>{title}{sub && <p>{sub}</p>}</h2>
          <button type="button" className="ad3-ib" aria-label="닫기" onClick={onClose} disabled={busy}><IcX size={20} /></button>
        </div>
        <div className="ad3-modal-body">{children}</div>
        {foot && <div className="ad3-modal-foot">{foot}</div>}
      </div>
    </div>,
    document.body,
  );
}

/* ── 조각 메뉴(⋯ · 내 계정) ─────────────────────────────── */

export type PopItem = { key: string; label: ReactNode; hint?: ReactNode; onClick: () => void; disabled?: boolean; on?: boolean } | false | null | undefined;

/** 누르면 그 자리에 뜨는 조각 메뉴 — ↑↓ 로 옮기고 Esc·바깥으로 닫힘 */
export function PopMenu({ items, title, children, align = 'right', className = 'ad3-ib', label }: {
  items: PopItem[];
  title?: ReactNode;
  children: ReactNode;
  align?: 'left' | 'right';
  className?: string;
  label: string;
}) {
  const btn = useRef<HTMLButtonElement>(null);
  const pop = useRef<HTMLDivElement>(null);
  const [open, setOpen] = useState(false);
  const [style, setStyle] = useState<CSSProperties>({ left: -9999, top: -9999 });

  const place = useCallback(() => {
    const b = btn.current?.getBoundingClientRect();
    const p = pop.current;
    if (!b || !p) return;
    const w = p.offsetWidth;
    const h = p.offsetHeight;
    const up = b.bottom + 6 + h > window.innerHeight - 10 && b.top - 6 - h > 10;
    const left = Math.min(Math.max(10, align === 'right' ? b.right - w : b.left), window.innerWidth - w - 10);
    setStyle({ left, top: up ? b.top - 6 - h : b.bottom + 6, ['--ox' as string]: align === 'right' ? '100%' : '0', ['--oy' as string]: up ? '100%' : '0' });
  }, [align]);

  useLayoutEffect(() => { if (open) place(); }, [open, place]);
  useEffect(() => {
    if (!open) return;
    const onDown = (e: Event) => {
      const t = e.target as Node;
      if (!pop.current?.contains(t) && !btn.current?.contains(t)) setOpen(false);
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); setOpen(false); btn.current?.focus(); return; }
      if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
      e.preventDefault();
      const list = Array.from(pop.current?.querySelectorAll<HTMLButtonElement>('button:not(:disabled)') || []);
      const i = list.indexOf(document.activeElement as HTMLButtonElement);
      list[(i + (e.key === 'ArrowDown' ? 1 : -1) + list.length) % list.length]?.focus();
    };
    const shut = () => setOpen(false);
    document.addEventListener('pointerdown', onDown, true);
    window.addEventListener('keydown', onKey, true);
    window.addEventListener('resize', shut);
    window.addEventListener('scroll', shut, true);
    return () => {
      document.removeEventListener('pointerdown', onDown, true);
      window.removeEventListener('keydown', onKey, true);
      window.removeEventListener('resize', shut);
      window.removeEventListener('scroll', shut, true);
    };
  }, [open]);

  return (
    <>
      <button ref={btn} type="button" className={className} aria-label={label} aria-haspopup="menu" aria-expanded={open} onClick={(e) => { e.stopPropagation(); setOpen((v) => !v); }}>
        {children}
      </button>
      {open && createPortal(
        <div ref={pop} className="ad3 ad3-pop" style={style} role="menu" aria-label={label} onClick={(e) => e.stopPropagation()}>
          {title && <p className="ad3-pop-t">{title}</p>}
          {items.filter((it): it is Exclude<PopItem, false | null | undefined> => !!it).map((it) => (
            <button key={it.key} type="button" role="menuitem" className={it.on ? 'on' : ''} disabled={it.disabled} onClick={() => { setOpen(false); it.onClick(); }}>
              <span>{it.label}</span>
              {it.hint && <small>{it.hint}</small>}
            </button>
          ))}
        </div>,
        document.body,
      )}
    </>
  );
}

/* ── 알림 ────────────────────────────────────────────────── */

/** '○○했어요 [되돌리기]' — 6초 안에 누르면 undo 를 부른다 */
export function toastUndo(message: string, undo: () => void | Promise<void>) {
  const id = toast((t) => (
    <span className="ad3-undo">
      {message}
      <button type="button" onClick={() => { toast.dismiss(t.id); void undo(); }}>되돌리기</button>
    </span>
  ), { duration: 6000 });
  return id;
}

/** 서버가 준 까닭이 있으면 그대로, 없으면 우리 말로 */
/** 받침에 맞는 '으로 · 로' — 고객으로 · 사회자로 */
export function ro(word: string) {
  const c = word.charCodeAt(word.length - 1) - 0xac00;
  const end = c >= 0 && c <= 11171 ? c % 28 : 0;
  return `${word}${end && end !== 8 ? '으로' : '로'}`;
}

export function failText(e: unknown, fallback: string) {
  const m = (e as { response?: { data?: { message?: unknown } } })?.response?.data?.message;
  const said = String((Array.isArray(m) ? m[0] : m) || '');
  return /[가-힣]/.test(said) ? said : fallback; // 'Internal server error' 같은 영어 까닭은 보여 주지 않는다
}

export async function copyText(text: string, done = '복사했어요') {
  try {
    await navigator.clipboard.writeText(text);
    toast.success(done);
  } catch {
    toast.error('복사하지 못했어요');
  }
}

export const won = (n?: number | null) => `${Math.round(Number(n) || 0).toLocaleString('ko-KR')}원`;
export const num = (n?: number | null) => (Number(n) || 0).toLocaleString('ko-KR');
