'use client';

/* ─────────────────────────────────────────────────────────────
 * 사진 크게 보기 — 상세 · 대화 · 신청 사진을 누르면 온 화면으로 뜬다.
 *  · 여러 장이면 ← → 로 넘기고, Esc 나 바깥을 누르면 스르르 닫힌다. 원본은 새 창으로도 열 수 있다.
 * ──────────────────────────────────────────────────────────── */
import { useCallback, useEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { Avatar } from './bits';
import { IcChev, IcX } from './icons';

export function PhotoZoom({ photos, at = 0, name, className = '', style, children }: {
  photos: string[];
  at?: number;
  name: string;
  className?: string;
  style?: CSSProperties;
  children: ReactNode;
}) {
  const [open, setOpen] = useState(false);
  const trigger = useRef<HTMLButtonElement>(null);
  const close = useCallback(() => { setOpen(false); trigger.current?.focus({ preventScroll: true }); }, []);
  return (
    <>
      <button ref={trigger} type="button" className={`ad3-zoom ${className}`} style={style} aria-label={`${name} 사진 크게 보기`} title="크게 보기" onClick={(e) => { e.stopPropagation(); setOpen(true); }}>{children}</button>
      {open && <Viewer photos={photos} at={at} name={name} onClose={close} />}
    </>
  );
}

/** 상세 판의 큰 얼굴 사진 — 사진이 있으면 눌러서 크게 */
export function FaceZoom({ src, name }: { src?: string | null; name?: string | null }) {
  const face = <Avatar src={src} name={name} size="lg" />;
  return src ? <PhotoZoom photos={[src]} name={name || '프로필'} className="round">{face}</PhotoZoom> : face;
}

function Viewer({ photos, at, name, onClose }: { photos: string[]; at: number; name: string; onClose: () => void }) {
  const box = useRef<HTMLDialogElement>(null);
  const [i, setI] = useState(at);
  const [out, setOut] = useState(false);
  const n = photos.length;
  useEffect(() => {
    const el = box.current;
    el?.showModal();
    el?.focus(); // 첫 단추에 초점 테두리가 뜨지 않게 판이 받는다(Tab 으로 단추로 간다)
    return () => el?.close();
  }, []);
  const leave = useCallback(() => {
    setOut(true);
    window.setTimeout(onClose, 180);
  }, [onClose]);
  const go = (d: number) => setI((v) => (v + d + n) % n);
  return createPortal(
    <dialog
      ref={box}
      tabIndex={-1}
      className={`ad3 ad3-viewer ${out ? 'out' : ''}`}
      aria-label={`${name} 사진`}
      onCancel={(e) => { e.preventDefault(); leave(); }}
      onClick={(e) => { e.stopPropagation(); if (e.target === e.currentTarget) leave(); }}
      onKeyDown={(e) => {
        e.stopPropagation();
        if (n < 2 || (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight')) return;
        e.preventDefault();
        go(e.key === 'ArrowRight' ? 1 : -1);
      }}
    >
      <header>
        <b>{name}</b>
        {n > 1 && <span>{i + 1} / {n}</span>}
        <a href={photos[i]} target="_blank" rel="noreferrer">원본 열기</a>
        <button type="button" aria-label="사진 닫기" onClick={leave}><IcX size={18} /></button>
      </header>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img key={photos[i]} src={photos[i]} alt={`${name} 사진${n > 1 ? ` ${i + 1}` : ''}`} />
      {n > 1 && <button type="button" className="go prev" aria-label="앞 사진" onClick={() => go(-1)}><IcChev size={22} /></button>}
      {n > 1 && <button type="button" className="go next" aria-label="다음 사진" onClick={() => go(1)}><IcChev size={22} /></button>}
    </dialog>,
    document.body,
  );
}
