'use client';

/**
 * 프로필 수정 머리 — 원라인 사규세팅 머리(RulesHead)와 같은 모양 · 움직임(261226).
 *  · 맨 위 = 바탕색 + 제목 · 내리면 흐린 유리 · 메뉴 카드가 머리 뒤로 다 숨으면 제목이 위로 빠지고 밑줄 메뉴가 올라온다.
 *  · 지금 보고 있는 묶음이 고른 메뉴 — 밑줄 하나가 미끄러지고 그 메뉴가 가운데로 온다. 누르면 그 묶음으로.
 */
import { useLayoutEffect, useRef, useState, type RefObject } from 'react';
import { EditIcon } from './EditKit';

export function EditHead<K extends string>({ headRef, title, items = [], active = null, stuck = false, menu = false, onPick, onBack }: {
  headRef?: RefObject<HTMLDivElement>;
  title: string;
  items?: ReadonlyArray<{ id: K; label: string }>;
  active?: K | null;
  stuck?: boolean;
  menu?: boolean;
  onPick?: (id: K) => void;
  onBack: () => void;
}) {
  const bar = useRef<HTMLElement>(null);
  const [ink, setInk] = useState<{ x: number; w: number } | null>(null);
  useLayoutEffect(() => {
    const el = bar.current;
    if (!el) return;
    const measure = () => {
      const on = el.querySelector<HTMLElement>('[aria-current]');
      if (!on) return;
      setInk((p) => (p && p.x === on.offsetLeft && p.w === on.offsetWidth ? p : { x: on.offsetLeft, w: on.offsetWidth }));
      el.scrollTo({ left: on.offsetLeft + on.offsetWidth / 2 - el.clientWidth / 2, behavior: menu ? 'smooth' : 'auto' });
    };
    measure();
    // 글꼴이 늦게 붙거나 화면 너비가 바뀌면 다시 잰다
    if (typeof ResizeObserver === 'undefined') return;
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    if (el.firstElementChild) ro.observe(el.firstElementChild);
    return () => ro.disconnect();
  }, [active, menu]);
  return (
    <div ref={headRef} className="pe-hd" data-stuck={stuck || undefined} data-menu={menu || undefined} data-native-back-header data-native-glass-surface="">
      <div className="pe-hd-row">
        <button type="button" className="pe-hd-btn" aria-label="뒤로가기" onClick={onBack} data-native-glass="icon"><span><EditIcon name="back" size={24} /></span></button>
        <div className="pe-hd-mid">
          <h1 className="pe-hd-title" aria-hidden={menu || undefined}>{title}</h1>
          {items.length > 0 && (
            <nav ref={bar} className="pe-hd-tabs" aria-label={`${title} 메뉴`}>
              <div className="pe-hd-in">
                {items.map((m) => (
                  <button key={m.id} type="button" className="pe-hd-tab" data-pe-tab={m.id} aria-current={m.id === active ? 'true' : undefined} onClick={() => onPick?.(m.id)}>{m.label}</button>
                ))}
                {ink && <i aria-hidden="true" className="pe-hd-ink" style={{ width: ink.w, transform: `translateX(${ink.x}px)` }} />}
              </div>
            </nav>
          )}
        </div>
      </div>
    </div>
  );
}
