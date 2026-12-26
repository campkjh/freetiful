'use client';

/**
 * 프로필 수정 머리 · 메뉴 스크롤 — 원라인 사규세팅(useRulesScroll)과 같은 규칙을 창 스크롤로(261226).
 *  · jump = 그 묶음으로. 서버 값 · 사진이 늦게 와 길이가 바뀌어도 1.5초 동안은 그 자리를 지킨다(손을 대면 그만).
 *  · active = 지금 머리 밑에 걸친 묶음 · menu = 위 메뉴 카드가 머리 뒤로 다 숨었나 · stuck = 조금이라도 내렸나 · away = [맨 위로]를 보일 때
 *  · 멈추면 한 묶음이 한 화면에 딱 맞춰 선다(html[data-pe-snap] · 261226 사장). 글칸을 쓰는 동안은 끄고, 다음에 손으로 넘길 때 다시 켠다.
 *    한 화면보다 긴 묶음(data-tall)은 끝에서도 한 번 선다 — 휙 넘겨도 아랫부분을 건너뛰지 않게.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { haptic } from '@/lib/haptics';

/** 이만큼은 넘쳐야 긴 묶음으로 본다 */
const TALL = 48;
const isField = (t: EventTarget | null) => t instanceof HTMLElement && (t.matches('input, textarea') || t.isContentEditable);

export function useEditScroll<K extends string>(keys: readonly K[]) {
  const bodyRef = useRef<HTMLDivElement>(null);
  const headRef = useRef<HTMLDivElement>(null);
  const stop = useRef<(() => void) | null>(null);
  const [at, setAt] = useState<{ away: boolean; stuck: boolean; menu: boolean; active: K }>({ away: false, stuck: false, menu: false, active: keys[0] });

  /** 머리 아래 끝(화면 위에서) */
  const line = () => headRef.current?.getBoundingClientRect().bottom ?? 0;
  const go = (top: number, smooth: boolean) =>
    window.scrollTo({ top, behavior: (smooth && !window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'smooth' : 'instant') as ScrollBehavior });

  useEffect(() => {
    const html = document.documentElement;
    let last = window.scrollY;
    let frame = 0;
    let rest = window.scrollY, calm = 0;   // 마지막으로 멈춰 있던 자리 — 휠을 알아챘을 때는 이미 조금 움직인 뒤다
    let cur = { away: false, stuck: false, menu: false, active: keys[0] };
    const read = () => {
      frame = 0;
      if (document.body.style.position === 'fixed') return;   // 시트가 떠 뒤 화면이 잠긴 동안(창 스크롤 0) 머리 모양을 그대로 둔다
      const y = window.scrollY;
      const top = line();
      const cards = bodyRef.current?.querySelector('[data-pe-menu]')?.getBoundingClientRect().bottom ?? Infinity;
      let active = keys[0];
      if (y > 0 && y + window.innerHeight >= html.scrollHeight - 2) active = keys[keys.length - 1];
      else for (const k of keys) { const s = document.getElementById(`pe-${k}`); if (s && s.getBoundingClientRect().top <= top + 72) active = k; }
      // [맨 위로]는 올릴 때만 — 내려가며 고치는 동안 줄 끝을 가리지 않게
      const still = Math.abs(y - last) < 6 && y > 480;
      const n = { away: still ? cur.away : y > 480 && y < last, stuck: y > 4, menu: y > 4 && cards <= top + 4, active };
      if (!still) last = y;
      if (n.away === cur.away && n.stuck === cur.stuck && n.menu === cur.menu && n.active === cur.active) return;
      const going = stop.current !== null;   // 메뉴를 눌러 가는 동안은 지나치는 묶음을 안 센다
      cur = n;
      setAt((p) => ({ ...n, active: going ? p.active : n.active }));
    };
    const on = () => {
      if (!frame) frame = requestAnimationFrame(read);
      window.clearTimeout(calm);
      calm = window.setTimeout(() => { rest = window.scrollY; }, 120);
    };
    const typing = (e: FocusEvent) => { if (isField(e.target)) html.setAttribute('data-pe-typing', ''); };
    const moved = () => { if (html.hasAttribute('data-pe-typing') && !isField(document.activeElement)) html.removeAttribute('data-pe-typing'); };
    // 마우스 휠 한 칸(100px 안팎)은 반 장이 안 돼 CSS 만으로는 제자리로 돌아온다 — 굴림이 멎으면 민 쪽 다음 장으로 넘긴다
    const pages = () => [...(bodyRef.current?.querySelectorAll<HTMLElement>('[data-pe-page]') ?? [])];
    let from = 0, sum = 0, idle = 0;
    const turn = () => {
      idle = 0;
      if (Math.abs(sum) < 24 || html.hasAttribute('data-pe-typing') || document.body.style.position === 'fixed') return;
      const tops = pages().map((p) => Math.round(window.scrollY + p.getBoundingClientRect().top - line()));
      const i = Math.max(0, tops.findLastIndex((t) => t <= from + 4));
      const page = tops[1] - tops[0];
      const end = (n: number) => Math.max(tops[n], (tops[n + 1] ?? html.scrollHeight - window.innerHeight + page) - page);   // 그 장의 끝(긴 묶음은 첫머리보다 아래)
      if (sum > 0 ? end(i) - from > TALL : from - tops[i] > TALL) return;   // 긴 묶음 안에서는 굴린 만큼만
      const to = sum > 0 ? tops[i + 1] : end(i - 1);
      if (to !== undefined && !Number.isNaN(to)) go(to, true);
    };
    const wheel = (e: WheelEvent) => {
      if (e.ctrlKey) return;
      if (!idle) { from = rest; sum = 0; }
      window.clearTimeout(idle);
      sum += e.deltaMode === 1 ? e.deltaY * 32 : e.deltaY;
      idle = window.setTimeout(turn, 90);
    };
    const sizes = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver((all) => {
      const page = window.innerHeight - (headRef.current?.offsetHeight ?? 0) - (bodyRef.current?.nextElementSibling?.clientHeight ?? 0);   // 다음 형제 = [저장하기] 칸
      all.forEach(({ target }) => target.toggleAttribute('data-tall', (target as HTMLElement).offsetHeight > page + TALL));
    });
    pages().forEach((p) => sizes?.observe(p));
    html.setAttribute('data-pe-snap', '');
    window.addEventListener('scroll', on, { passive: true });
    window.addEventListener('resize', on);
    window.addEventListener('focusin', typing);
    window.addEventListener('touchmove', moved, { passive: true });
    window.addEventListener('wheel', moved, { passive: true });
    window.addEventListener('wheel', wheel, { passive: true });
    read();
    return () => {
      window.removeEventListener('scroll', on);
      window.removeEventListener('resize', on);
      window.removeEventListener('focusin', typing);
      window.removeEventListener('touchmove', moved);
      window.removeEventListener('wheel', moved);
      window.removeEventListener('wheel', wheel);
      window.clearTimeout(idle);
      window.clearTimeout(calm);
      sizes?.disconnect();
      cancelAnimationFrame(frame);
      stop.current?.();
      html.removeAttribute('data-pe-snap');
      html.removeAttribute('data-pe-typing');
    };
  }, [keys]);

  const jump = useCallback((key: K, touch = true) => {
    stop.current?.();
    const to = document.getElementById(`pe-${key}`);
    if (!to) return false;
    if (touch) haptic('light');
    setAt((p) => ({ ...p, active: key }));
    const topOf = () => Math.max(0, window.scrollY + to.getBoundingClientRect().top - line());
    go(topOf(), true);
    let first = true;
    const ro = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(() => { if (first) { first = false; return; } go(topOf(), false); });
    if (bodyRef.current) ro?.observe(bodyRef.current);
    const end = () => {
      ro?.disconnect();
      window.clearTimeout(t);
      window.removeEventListener('touchstart', end);
      window.removeEventListener('wheel', end);
      stop.current = null;
    };
    // 끝난 뒤에도 누른 메뉴를 그대로 고른 채로 둔다 — 짧은 끝 묶음은 머리 밑까지 못 올라온다
    const t = window.setTimeout(end, 1500);
    window.addEventListener('touchstart', end, { passive: true });
    window.addEventListener('wheel', end, { passive: true });
    stop.current = end;
    return true;
  }, []);

  // 다른 화면에서 '#pe-press' 처럼 묶음을 짚어 들어오면 그 묶음으로(261218 기사 신청 화면 '프로필 수정 → 언론 기사 → 링크 추가')
  //   칸이 그려질 때까지 기다렸다가 내린다 — 뒤늦은 서버 값은 jump 가 자리를 지켜 준다
  useEffect(() => {
    const id = window.location.hash.replace(/^#pe-/, '') as K;
    if (!keys.includes(id)) return;
    let tries = 0;
    let again = 0;
    const t = window.setInterval(() => {
      if (!jump(id, false) && ++tries <= 40) return;
      window.clearInterval(t);
      again = window.setTimeout(() => jump(id, false), 900);   // 화면 전환 · 서버 값이 다 들어온 뒤 한 번 더
    }, 120);
    return () => { window.clearInterval(t); window.clearTimeout(again); };
  }, [keys, jump]);

  return { bodyRef, headRef, ...at, jump, toTop: () => { stop.current?.(); go(0, true); } };
}
