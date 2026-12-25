'use client';

/* ─────────────────────────────────────────────────────────────
 * 고치는 화면 — 왼쪽 조절 칸(358)에서 바꾸면 오른쪽 휴대폰 미리보기가 바로 바뀐다(견본의 핵심).
 *  · EditSplit : 조절 칸 | 미리보기. 폰(699↓)에서는 위 두 칸 고르기(고치기 / 미리보기)로 오간다.
 *  · Phone     : '미리보기' 이름표가 달린 연회색 틀 안 흰 화면. 375 폭으로 그려 놓고 자리에 맞춰 통째로 줄인다.
 * ──────────────────────────────────────────────────────────── */
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { CtlSeg } from './controls';
import { useIsoLayoutEffect, useWidth } from './hooks';

export function EditSplit({ controls, stage, controlsLabel = '고치기', stageLabel = '미리보기', plain, bar }: {
  controls: ReactNode;
  stage: ReactNode;
  controlsLabel?: string;
  stageLabel?: string;
  /** 오른쪽이 휴대폰이 아니라 목록 — 위에서부터 스크롤 */
  plain?: boolean;
  bar?: ReactNode;
}) {
  const width = useWidth();
  const [side, setSide] = useState<'edit' | 'view'>('edit');
  const view = useRef<HTMLDivElement>(null);
  // 고치는 동안은 하루 요약 구슬을 치운다(미리보기와 겹치지 않게)
  useEffect(() => {
    document.body.toggleAttribute('data-ad3-edit', true);
    return () => document.body.removeAttribute('data-ad3-edit');
  }, []);
  return (
    <div className="ad3-body ad3-edit" data-side={width === 'slim' ? side : undefined}>
      {width === 'slim' && (
        <div className="ad3-editbar">
          <CtlSeg label="보기" value={side} options={[{ value: 'edit', label: controlsLabel }, { value: 'view', label: stageLabel }]} onChange={(v) => setSide(v as 'edit' | 'view')} />
        </div>
      )}
      <div className="ad3-split">
        <aside className="ad3-ctl wide" aria-label={controlsLabel}>{controls}</aside>
        {plain ? (
          <div className="ad3-right"><div ref={view} className="ad3-view"><div className="ad3-view-in">{stage}</div></div>{bar}</div>
        ) : (
          <div className="ad3-stage">{stage}{bar}</div>
        )}
      </div>
    </div>
  );
}

const W = 375;
/** 휴대폰 한 대 — 부모 칸의 남는 높이·폭에 맞춘다. tall = 정해진 높이(목록 옆에 둘 때) */
export function Phone({ label = '미리보기', right, children, bg = '#fff', tall, className = '', topKey }: {
  label?: ReactNode;
  right?: ReactNode;
  children: ReactNode;
  bg?: string;
  tall?: number;
  className?: string;
  /** 바뀌면 미리보기를 맨 위로 */
  topKey?: string;
}) {
  const box = useRef<HTMLDivElement>(null);
  const inner = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState<{ k: number; h: number } | null>(null);
  useIsoLayoutEffect(() => {
    const el = box.current?.parentElement;
    if (!el) return;
    const measure = () => {
      const cs = getComputedStyle(el);
      const w = el.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight) - 24;
      const free = tall ?? el.clientHeight - parseFloat(cs.paddingTop) - parseFloat(cs.paddingBottom);
      const h = Math.max(320, free - 55);
      if (w <= 0) return;
      // 글자가 너무 작아지지 않게 .62 아래로는 안 줄인다
      const k = Math.max(0.62, Math.min(1, w / W, h / 700));
      setSize({ k: Math.min(k, w / W), h: Math.min(h, 780 * k) });
    };
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, [tall]);
  useEffect(() => { inner.current?.scrollTo({ top: 0, behavior: 'smooth' }); }, [topKey]);
  return (
    <div ref={box} className={`ad3-frame ${className}`} style={{ visibility: size ? undefined : 'hidden' }}>
      <div className="ad3-frame-t"><span>{label}</span>{right}</div>
      <div className="ad3-screen" style={{ flex: 'none', width: W * (size?.k ?? 1), height: size?.h ?? 600, background: bg }}>
        {/* 미리보기 안은 눌러도 아무 일 없다(읽기만) */}
        <div ref={inner} className="ad3-screen-in" style={{ height: (size?.h ?? 600) / (size?.k ?? 1), transform: `scale(${size?.k ?? 1})`, background: bg }} onClickCapture={(e) => { if ((e.target as HTMLElement).closest('a, button')) { e.preventDefault(); e.stopPropagation(); } }}>
          {children}
        </div>
      </div>
    </div>
  );
}
