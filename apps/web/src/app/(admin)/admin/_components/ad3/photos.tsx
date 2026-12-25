'use client';

import { useRef, useState, type DragEvent } from 'react';
import { IcPlus, IcX } from './icons';

/* 사진 칸 — 눌러서 · 끌어다 놓아서 올리고, 끌어서 순서를 바꾼다. 사진을 누르면 대표(또는 맨 앞)가 된다. */
export function Photos({ items, max, busy, onFiles, onChange, main, onMain, label = '사진' }: {
  items: string[];
  max: number;
  /** 올리는 중 */
  busy?: boolean;
  onFiles: (files: File[]) => void;
  onChange: (next: string[]) => void;
  /** 대표 사진 번호 — 주면 '대표' 를 따로 고르고, 안 주면 맨 앞 사진이 대표다 */
  main?: number;
  onMain?: (i: number) => void;
  label?: string;
}) {
  const file = useRef<HTMLInputElement>(null);
  const [from, setFrom] = useState<number | null>(null);
  const [over, setOver] = useState<number | null>(null);
  const [drop, setDrop] = useState(false);
  const star = main ?? 0;
  const take = (list: FileList | null | undefined) => { const files = Array.from(list || []).filter((f) => f.type.startsWith('image/')); if (files.length) onFiles(files); };

  const move = (a: number, b: number) => {
    if (a === b) return;
    const next = [...items];
    const [x] = next.splice(a, 1);
    next.splice(b, 0, x);
    onChange(next);
    // 대표는 사진을 따라간다
    if (main != null && onMain) onMain(next.indexOf(items[main]));
  };
  const pick = (i: number) => { if (i === star) return; if (onMain) onMain(i); else move(i, 0); };
  const remove = (i: number) => {
    onChange(items.filter((_, k) => k !== i));
    if (main != null && onMain) onMain(i < main ? main - 1 : i === main ? 0 : main);
  };
  const isFiles = (e: DragEvent) => Array.from(e.dataTransfer.types).includes('Files');

  return (
    <div
      className={`ad3-photos ${drop ? 'drop' : ''}`}
      role="group"
      aria-label={label}
      onDragOver={(e) => { if (isFiles(e)) { e.preventDefault(); setDrop(true); } }}
      onDragLeave={(e) => { if (!e.currentTarget.contains(e.relatedTarget as Node | null)) setDrop(false); }}
      onDrop={(e) => { if (isFiles(e)) { e.preventDefault(); setDrop(false); take(e.dataTransfer.files); } }}
    >
      {items.map((src, i) => (
        <span
          key={src}
          className={`ph ${i === star ? 'on' : ''}`}
          draggable
          data-from={from === i ? '' : undefined}
          data-over={over === i && from !== i ? '' : undefined}
          onDragStart={(e) => { setFrom(i); e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(i)); }}
          onDragOver={(e) => { if (from != null) { e.preventDefault(); setOver(i); } }}
          onDrop={(e) => { if (from != null) { e.preventDefault(); move(from, i); setFrom(null); setOver(null); } }}
          onDragEnd={() => { setFrom(null); setOver(null); }}
        >
          <button type="button" className="pic" aria-pressed={i === star} title={i === star ? '대표 사진이에요' : '눌러서 대표 사진으로'} aria-label={`${i + 1}번째 사진${i === star ? ' (대표)' : ', 눌러서 대표로'}`} onClick={() => pick(i)}>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={src} alt="" draggable={false} />
          </button>
          {i === star && <em>대표</em>}
          <button type="button" className="x" aria-label={`${i + 1}번째 사진 빼기`} onClick={() => remove(i)}><IcX size={12} strokeWidth={2.6} /></button>
        </span>
      ))}
      {items.length < max && (
        <button type="button" className="add" disabled={busy} onClick={() => file.current?.click()}>
          {busy ? <span className="ad3-spin" aria-hidden="true" /> : <IcPlus size={20} />}
          <span>{busy ? '올리는 중' : `${items.length}/${max}`}</span>
        </button>
      )}
      <input ref={file} type="file" accept="image/*" multiple hidden onChange={(e) => { take(e.target.files); e.target.value = ''; }} />
    </div>
  );
}
