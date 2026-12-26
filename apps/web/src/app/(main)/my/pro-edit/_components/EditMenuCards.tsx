'use client';

/**
 * 프로필 수정 맨 위 메뉴 — 흰 카드(이름 · 한 줄 설명 · 오른쪽 아래 회색 아이콘) + [N개 설정 더보기].
 * 원라인 사규세팅(RulesMenuCards)과 같다: 처음엔 여섯 칸, 더보기를 누르면 전부 펴진다(접는 단추 없음).
 * 아이콘 = ~/Documents/흑백아이콘 → public/icons/mono (마스크로 칠한다).
 */
import { useState, type CSSProperties } from 'react';

export type EditMenuItem<K extends string = string> = { id: K; label: string; desc: string; icon: string };

const FIRST = 6;
const src = (icon: string) => ({ '--pe-src': `url(/icons/mono/${icon}.svg)` }) as CSSProperties;

export function EditMenuCards<K extends string>({ items, onPick }: { items: ReadonlyArray<EditMenuItem<K>>; onPick: (id: K) => void }) {
  const [open, setOpen] = useState(false);
  const hidden = items.length - FIRST;
  // 하나만 남으면 더보기 대신 그냥 보여 준다
  const all = open || hidden < 2;
  return (
    <div className="pe-menu" data-pe-menu="">
      <div className="pe-menu-grid">
        {(all ? items : items.slice(0, FIRST)).map((m, i) => (
          <button key={m.id} type="button" className={`pe-mc${open && i >= FIRST ? ' pe-late' : ''}`} onClick={() => onPick(m.id)}>
            <span className="pe-mc-lb">{m.label}</span>
            <span className="pe-mc-ds">{m.desc}</span>
            <i className="pe-mc-ic" aria-hidden="true" style={src(m.icon)} />
          </button>
        ))}
      </div>
      {!all && (
        <button type="button" className="pe-menu-more" onClick={() => setOpen(true)}>
          <span aria-hidden="true">{items.slice(FIRST, FIRST + 2).map((m) => <i key={m.id} style={src(m.icon)} />)}</span>
          {hidden}개 설정 더보기
        </button>
      )}
    </div>
  );
}
