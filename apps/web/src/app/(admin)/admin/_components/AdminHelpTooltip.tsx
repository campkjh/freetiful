'use client';

import { useCallback, useEffect, useId, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';

const TIP_W = 248;

/** 제목 옆 ⓘ — 말풍선은 body 포털에 fixed 로 띄운다(261005 사장 '횡스크롤하면 표가 짤리는 느낌' — 스크롤 칸에 안 걸리게).
 *  숨을 땐 DOM 에 없고, 보일 땐 화면 기준으로 떠서 어떤 칸에도 안 잘린다. 누르면(손가락) 그 자리에 머문다. */
export function AdminHelpTooltip({ label, description, className = '' }: { label: string; description: string; className?: string }) {
  const tipId = useId();
  const anchorRef = useRef<HTMLSpanElement>(null);
  const [pos, setPos] = useState<{ left: number; top?: number; bottom?: number } | null>(null);
  const [shown, setShown] = useState(false);

  const open = useCallback(() => {
    const el = anchorRef.current;
    if (!el) return;
    const r = el.getBoundingClientRect();
    const vw = window.innerWidth;
    const left = Math.min(Math.max(8, r.left + r.width / 2 - TIP_W / 2), Math.max(8, vw - TIP_W - 8));
    // 아래 자리가 모자라면(화면 아래 120px 안) 위로 띄운다
    if (window.innerHeight - r.bottom < 120 && r.top > 120) setPos({ left, bottom: window.innerHeight - r.top + 8 });
    else setPos({ left, top: r.bottom + 8 });
  }, []);
  const close = useCallback(() => { setShown(false); setPos(null); }, []);

  // 뜬 다음 프레임에 투명도 전환(스르르) · 스크롤·크기 바뀌면 닫는다(fixed 라 따라가지 않으니)
  useEffect(() => {
    if (!pos) return;
    const raf = requestAnimationFrame(() => setShown(true));
    window.addEventListener('scroll', close, true);
    window.addEventListener('resize', close);
    return () => {
      cancelAnimationFrame(raf);
      window.removeEventListener('scroll', close, true);
      window.removeEventListener('resize', close);
    };
  }, [pos, close]);

  return (
    <span
      ref={anchorRef}
      tabIndex={0}
      aria-label={`${label} 도움말`}
      aria-describedby={pos ? tipId : undefined}
      onMouseEnter={open}
      onMouseLeave={close}
      onFocus={open}
      onBlur={close}
      onClick={(e) => { e.preventDefault(); e.stopPropagation(); }}
      onKeyDown={(e) => { if (e.key === 'Escape' && pos) { e.preventDefault(); close(); } }}
      className={`ad3-help ${className}`}
    >
      <svg width="15" height="15" viewBox="0 0 16 16" fill="none" aria-hidden="true">
        <circle cx="8" cy="8" r="6.4" stroke="currentColor" strokeWidth="1.3" />
        <path d="M8 7.3v3.6" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" />
        <circle cx="8" cy="5.05" r=".95" fill="currentColor" />
      </svg>
      {pos && typeof document !== 'undefined' && createPortal(
        <span id={tipId} role="tooltip" className={`ad3 ad3-tip ${shown ? 'on' : ''}`} style={{ left: pos.left, top: pos.top, bottom: pos.bottom, width: TIP_W }}>
          {description}
        </span>,
        document.body,
      )}
    </span>
  );
}

/** 옛 화면의 용어 + ⓘ (옮기는 동안만) */
export function AdminTerm({ term, children, description, className = '' }: { term: string; children?: ReactNode; description?: string; className?: string }) {
  return (
    <span className={`inline-flex items-center gap-1 align-middle ${className}`}>
      <span>{children ?? term}</span>
      {description && <AdminHelpTooltip label={term} description={description} />}
    </span>
  );
}
