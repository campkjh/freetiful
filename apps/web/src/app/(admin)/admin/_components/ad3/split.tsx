'use client';

import { useCallback, useEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { Foot } from './bits';
import { useAdKeys, useWidth } from './hooks';
import { IcBack, IcDown, IcFilter, IcUp, IcX } from './icons';

/* ─────────────────────────────────────────────────────────────
 * 조절 칸 | 오른쪽(표·미리보기) | 밀려 나오는 상세 판
 *  · 넓음(1256↑): 조절 칸이 늘 펴져 있다.
 *  · 중간(700~1255 · 듀오 펼침 · 아이패드): 위 한 줄 [거르기] — 누르면 조절 칸이 옆에 펼쳐져 표가 바로 반응한다.
 *  · 좁음(699↓): [거르기] 가 아래 시트. 상세 판은 온 화면(뒤로 ←).
 * ──────────────────────────────────────────────────────────── */

export type Chip = { key: string; label: ReactNode; /** 있으면 ✕ 로 풀 수 있다 */ onClear?: () => void } | false | null | undefined | '';

/** 폰 거르기 시트 */
function Sheet({ open, onClose, onReset, count, unit, children }: { open: boolean; onClose: () => void; onReset?: () => void; count?: number; unit: string; children: ReactNode }) {
  const [alive, setAlive] = useState(open);
  const [on, setOn] = useState(false);
  const drag = useRef<{ y: number; el: HTMLDivElement } | null>(null);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (open) {
      setAlive(true);
      const raf = requestAnimationFrame(() => requestAnimationFrame(() => setOn(true)));
      return () => cancelAnimationFrame(raf);
    }
    setOn(false);
    const t = window.setTimeout(() => setAlive(false), 420);
    return () => window.clearTimeout(t);
  }, [open]);
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape' && !e.defaultPrevented && !document.querySelector('.adm-datepop')) { e.preventDefault(); onClose(); } };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, onClose]);
  if (!alive || typeof document === 'undefined') return null;
  return createPortal(
    <div className={`ad3 ad3-sheet-root ${on ? 'on' : ''}`}>
      <button type="button" className="ad3-dim" aria-label="닫기" tabIndex={-1} onClick={onClose} />
      <div ref={box} className="ad3-sheet" role="dialog" aria-modal="true" aria-label="거르기">
        <div
          style={{ touchAction: 'none', paddingBottom: 8 }}
          onPointerDown={(e) => { if (box.current) { drag.current = { y: e.clientY, el: box.current }; box.current.style.transition = 'none'; (e.target as HTMLElement).setPointerCapture?.(e.pointerId); } }}
          onPointerMove={(e) => { if (drag.current) drag.current.el.style.transform = `translate3d(0, ${Math.max(0, e.clientY - drag.current.y)}px, 0)`; }}
          onPointerUp={(e) => { const d = drag.current; drag.current = null; if (!d) return; d.el.style.transition = ''; d.el.style.transform = ''; if (e.clientY - d.y > 90) onClose(); }}
          onPointerCancel={() => { const d = drag.current; drag.current = null; if (d) { d.el.style.transition = ''; d.el.style.transform = ''; } }}
        >
          <div className="ad3-sheet-bar" />
        </div>
        <div className="ad3-sheet-body">{children}</div>
        <div className="ad3-sheet-foot">
          <Foot>
            {onReset && <button type="button" onClick={onReset}>처음으로</button>}
            <button type="button" className="main" onClick={onClose}>{typeof count === 'number' ? `${count.toLocaleString('ko-KR')}${unit} 보기` : '닫기'}</button>
          </Foot>
        </div>
      </div>
    </div>,
    document.body,
  );
}

export function Split({ controls, controlsTitle = '거르기', chips, onReset, count, unit = '건', detail, detailWidth = 440, bar, flush, children, viewKey }: {
  /** 왼쪽 조절 칸 — <Ctl> 묶음들 */
  controls?: ReactNode;
  controlsTitle?: string;
  /** 좁을 때 위 한 줄에 보여 줄 '지금 걸린 것' */
  chips?: Chip[];
  /** 거르기를 모두 처음 값으로 */
  onReset?: () => void;
  count?: number;
  unit?: string;
  /** 상세 판(<Detail>) — null 이면 닫힘 */
  detail?: ReactNode;
  detailWidth?: number;
  /** 고른 줄 처리 막대 등 — 오른쪽 아래에 떠 있다 */
  bar?: ReactNode;
  /** 안쪽 위 여백 없이(표 머리가 맨 위에 붙게) */
  flush?: boolean;
  children: ReactNode;
  /** 바뀌면 오른쪽을 맨 위로 올린다(거르기 묶음) */
  viewKey?: string;
}) {
  const width = useWidth();
  const [ctlOpen, setCtlOpen] = useState(false);
  const view = useRef<HTMLDivElement>(null);
  const open = !!detail;
  // 닫힐 때 스르르 밀려 나가는 동안 앞 내용을 붙들어 둔다
  const last = useRef<ReactNode>(null);
  if (detail) last.current = detail;
  const [, bump] = useState(0);
  useEffect(() => {
    if (open) return;
    const t = window.setTimeout(() => { last.current = null; bump((n) => n + 1); }, 440);
    return () => window.clearTimeout(t);
  }, [open]);

  // 상세 판이 떠 있으면 떠다니는 브리핑 구슬을 비켜 준다
  useEffect(() => {
    document.body.toggleAttribute('data-ad3-detail', open);
    return () => document.body.removeAttribute('data-ad3-detail');
  }, [open]);

  const firstKey = useRef(viewKey);
  useEffect(() => {
    if (firstKey.current === viewKey) return;
    firstKey.current = viewKey;
    view.current?.scrollTo({ top: 0, behavior: 'smooth' });
  }, [viewKey]);

  const live = (chips || []).filter((c): c is Exclude<Chip, false | null | undefined | ''> => !!c);
  const closeSheet = useCallback(() => setCtlOpen(false), []);
  const showCtl = !!controls && (width === 'wide' || (width === 'mid' && ctlOpen));

  return (
    <div className="ad3-body" data-detail={open ? '' : undefined} style={{ ['--dw' as string]: `${detailWidth}px` } as CSSProperties}>
      {controls && width !== 'wide' && (
        <div className="ad3-chips">
          <button type="button" className={`ad3-chip ${ctlOpen ? 'open' : ''}`} aria-expanded={ctlOpen} onClick={() => setCtlOpen((v) => !v)}>
            <IcFilter size={16} />{controlsTitle}{live.length > 0 && <b>{live.length}</b>}
          </button>
          {live.map((c) => (
            <button key={c.key} type="button" className="ad3-chip" title={c.onClear ? '누르면 풀려요' : undefined} onClick={() => (c.onClear ? c.onClear() : setCtlOpen(true))}>
              {c.label}{c.onClear && <span className="x"><IcX size={12} strokeWidth={2.4} /></span>}
            </button>
          ))}
          {typeof count === 'number' && <span className="ad3-chips-n"><b>{count.toLocaleString('ko-KR')}</b>{unit}</span>}
        </div>
      )}
      <div className="ad3-split">
        {showCtl && <aside className="ad3-ctl" aria-label={controlsTitle}>{controls}</aside>}
        <div className="ad3-right">
          <div ref={view} className="ad3-view" tabIndex={-1} style={{ outline: 'none' }}>
            <div className={`ad3-view-in ${flush ? 'flush' : ''}`}>{children}</div>
          </div>
          {bar}
        </div>
      </div>
      <aside className={`ad3-detail ${open ? 'on' : ''}`} aria-label="상세" aria-hidden={!open}>
        {detail || last.current}
      </aside>
      {controls && width === 'slim' && (
        <Sheet open={ctlOpen} onClose={closeSheet} onReset={onReset} count={count} unit={unit}>{controls}</Sheet>
      )}
    </div>
  );
}

/**
 * 상세 판 안 — 머리(이름 · ↑↓ · ✕) · 몸 · 아래 단추.
 * id 가 바뀌면(다음 줄) 내용이 스르르 갈아 끼워진다. Esc 로 닫고, ↑↓ 는 표가 맡는다.
 */
export function Detail({ id, title, onClose, onPrev, onNext, actions, foot, children }: {
  id: string;
  title: ReactNode;
  onClose: () => void;
  onPrev?: (() => void) | null;
  onNext?: (() => void) | null;
  /** 머리 오른쪽(⋯ 메뉴 등) */
  actions?: ReactNode;
  foot?: ReactNode;
  children: ReactNode;
}) {
  const body = useRef<HTMLDivElement>(null);
  useEffect(() => { body.current?.scrollTo({ top: 0 }); }, [id]);
  useAdKeys((e) => { if (e.key === 'Escape') { e.preventDefault(); onClose(); } });
  return (
    <>
      <div className="ad3-detail-head">
        <button type="button" className="ad3-ib ad3-detail-back" aria-label="뒤로가기" onClick={onClose}><IcBack size={22} /></button>
        <h2>{title}</h2>
        {actions}
        {onPrev !== undefined && <button type="button" className="ad3-ib" aria-label="앞 줄" title="앞 줄 ↑" disabled={!onPrev} style={onPrev ? undefined : { opacity: .3 }} onClick={() => onPrev?.()}><IcUp size={17} /></button>}
        {onNext !== undefined && <button type="button" className="ad3-ib" aria-label="다음 줄" title="다음 줄 ↓" disabled={!onNext} style={onNext ? undefined : { opacity: .3 }} onClick={() => onNext?.()}><IcDown size={17} /></button>}
        <button type="button" className="ad3-ib ad3-detail-x" aria-label="닫기" title="닫기 Esc" onClick={onClose}><IcX size={18} /></button>
      </div>
      <div ref={body} className="ad3-detail-body">
        <div key={id} className="ad3-detail-in">{children}</div>
      </div>
      {foot && <div className="ad3-detail-foot">{foot}</div>}
    </>
  );
}
