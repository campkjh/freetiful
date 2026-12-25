'use client';

import { useCallback, useEffect, useMemo, useRef, useState, type CSSProperties, type MouseEvent, type ReactNode } from 'react';
import { Empty, Help, Sk } from './bits';
import { CheckBox } from './controls';
import { useAdKeys, type AdList } from './hooks';
import { IcSort, IcSortNone } from './icons';

/* ─────────────────────────────────────────────────────────────
 * 표 — 조절 칸에 바로 반응하는 오른쪽 목록
 *  · 처음 = 뼈대가 위에서부터 떠오르고 내용으로 바뀜 · 거르기를 바꾸면 줄이 다시 한 줄씩 흐릿 → 선명
 *  · 줄 누르기 / Enter = 상세 판 열기 · ↑↓ = 다음 줄(판이 열려 있으면 내용도 따라 바뀜) · Esc = 닫기(판이 맡는다)
 *  · 폭이 줄면 덜 중요한 칸(p 가 큰 것)부터 접힌다 — 가로 스크롤 없음
 * ──────────────────────────────────────────────────────────── */

export type Col<T> = {
  key: string;
  head?: ReactNode;
  help?: string;
  /** 칸 폭(px). 비우면 남는 폭을 나눠 갖는다 */
  w?: number | string;
  /** 1 = 늘 보임 … 5 = 아주 넓을 때만 */
  p?: 1 | 2 | 3 | 4 | 5;
  align?: 'r' | 'c';
  sort?: { on: boolean; asc?: boolean; onClick: () => void; title?: string };
  cell: (row: T, i: number) => ReactNode;
  /** 뼈대 모양 */
  sk?: 'who' | 'two' | 'one' | 'tag';
};

export type Picks = { ids: Set<string>; onChange: (next: Set<string>) => void; label?: (id: string) => string };

const SK_W = [68, 52, 76, 60, 44, 72, 56, 64];

function SkCell({ kind, i, k }: { kind: Col<unknown>['sk']; i: number; k: number }) {
  const w = `${SK_W[(i * 3 + k) % SK_W.length]}%`;
  if (kind === 'who') return <span className="ad3-who"><Sk w={36} h={36} round /><span style={{ flex: 1, display: 'grid', gap: 7 }}><Sk w={w} h={13} /><Sk w={`${SK_W[(i + k + 3) % 8] - 12}%`} h={11} /></span></span>;
  if (kind === 'tag') return <Sk w={54} h={22} style={{ borderRadius: 7 }} />;
  if (kind === 'two') return <span style={{ display: 'grid', gap: 7 }}><Sk w={w} h={13} /><Sk w={`${SK_W[(i + k + 5) % 8] - 14}%`} h={11} /></span>;
  return <Sk w={w} h={13} />;
}

export function Table<T>({ list, cols, getId, onOpen, openId, picks, isOff, empty, skeleton = 9, rowLabel }: {
  list: Pick<AdList<T, unknown>, 'rows' | 'loading' | 'stale' | 'round'>;
  cols: Col<T>[];
  getId: (row: T) => string;
  onOpen?: (row: T, i: number) => void;
  openId?: string | null;
  picks?: Picks;
  /** 옅게 보일 줄(숨긴 글 등) */
  isOff?: (row: T) => boolean;
  empty: { title: string; desc?: string; action?: string; onAction?: () => void };
  skeleton?: number;
  rowLabel?: (row: T) => string;
}) {
  const { rows, loading, stale, round } = list;
  const [cur, setCur] = useState(-1);
  const body = useRef<HTMLTableSectionElement>(null);
  const lastPick = useRef(-1);

  useEffect(() => { setCur(-1); lastPick.current = -1; }, [round]);

  const openAt = openId ? rows.findIndex((r) => getId(r) === openId) : -1;
  const at = openAt >= 0 ? openAt : cur;

  const reveal = useCallback((i: number) => {
    const tr = body.current?.children[i] as HTMLElement | undefined;
    tr?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  }, []);

  useAdKeys((e) => {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    if ((e.key === 'ArrowDown' || e.key === 'ArrowUp') && rows.length) {
      const next = Math.min(rows.length - 1, Math.max(0, at + (e.key === 'ArrowDown' ? 1 : -1)));
      e.preventDefault();
      if (next === at) return;
      setCur(next);
      reveal(next);
      if (openAt >= 0 && onOpen) onOpen(rows[next], next);
    } else if (e.key === 'Enter' && at >= 0 && openAt < 0 && onOpen && !(document.activeElement instanceof HTMLButtonElement || document.activeElement instanceof HTMLAnchorElement)) {
      e.preventDefault();
      onOpen(rows[at], at);
    }
  });

  const pickOne = (i: number, shift: boolean) => {
    if (!picks) return;
    const next = new Set(picks.ids);
    const id = getId(rows[i]);
    const on = !next.has(id);
    // Shift 로 누르면 앞에 고른 줄부터 여기까지 한꺼번에
    const from = shift && lastPick.current >= 0 ? Math.min(lastPick.current, i) : i;
    const to = shift && lastPick.current >= 0 ? Math.max(lastPick.current, i) : i;
    for (let k = from; k <= to; k += 1) { if (on) next.add(getId(rows[k])); else next.delete(getId(rows[k])); }
    lastPick.current = i;
    picks.onChange(next);
  };
  const allOn = !!picks && rows.length > 0 && rows.every((r) => picks.ids.has(getId(r)));
  const someOn = !!picks && picks.ids.size > 0;

  const rowClick = (e: MouseEvent<HTMLTableRowElement>, row: T, i: number) => {
    if (!onOpen) return;
    if ((e.target as HTMLElement).closest('a, button, input, select, textarea, label, [data-stop]')) return;
    // 글자를 끌어 고르는 중이면 열지 않는다
    if (String(window.getSelection() || '').length > 0) return;
    setCur(i);
    onOpen(row, i);
  };

  const head = (
    <thead>
      <tr>
        {picks && <th style={{ width: 38, paddingRight: 0 }}><CheckBox on={allOn} some={someOn} label="모두 고르기" onChange={() => picks.onChange(allOn ? new Set() : new Set(rows.map(getId)))} /></th>}
        {cols.map((c) => (
          <th key={c.key} data-p={c.p && c.p > 1 ? c.p : undefined} className={c.align || ''} style={c.w != null ? { width: c.w } : undefined} aria-sort={c.sort?.on ? (c.sort.asc ? 'ascending' : 'descending') : undefined}>
            {c.sort ? (
              <button type="button" className={`ad3-thsort ${c.sort.on ? 'on' : ''} ${c.sort.on && c.sort.asc ? 'asc' : ''}`} onClick={c.sort.onClick} title={c.sort.title}>
                {c.head}{c.sort.on ? <IcSort size={13} /> : <IcSortNone size={13} />}
              </button>
            ) : (
              <span className="ad3-th">{c.head}{c.help && <Help label={typeof c.head === 'string' ? c.head : c.key}>{c.help}</Help>}</span>
            )}
          </th>
        ))}
      </tr>
    </thead>
  );

  const skRows = useMemo(() => Array.from({ length: skeleton }, (_, i) => i), [skeleton]);

  if (loading) {
    return (
      <table className="ad3-table" aria-busy="true" aria-label="불러오는 중">
        {head}
        <tbody>
          {skRows.map((i) => (
            <tr key={i} className="sk" style={{ ['--r' as string]: i * 1.6 } as CSSProperties}>
              {picks && <td style={{ paddingRight: 0 }}><Sk w={18} h={18} style={{ borderRadius: 5 }} /></td>}
              {cols.map((c, k) => <td key={c.key} data-p={c.p && c.p > 1 ? c.p : undefined} className={c.align || ''}><SkCell kind={c.sk || 'one'} i={i} k={k} /></td>)}
            </tr>
          ))}
        </tbody>
      </table>
    );
  }

  if (!rows.length) return <Empty key={round} {...empty} />;

  return (
    <table className={`ad3-table ${stale ? 'ad3-stale' : ''}`} aria-busy={stale || undefined}>
      {head}
      <tbody ref={body} key={round}>
        {rows.map((row, i) => {
          const id = getId(row);
          return (
            <tr
              key={id}
              className={onOpen ? 'click' : ''}
              style={{ ['--r' as string]: Math.min(i, 14) } as CSSProperties}
              data-on={i === openAt ? '' : undefined}
              data-cur={i === cur && i !== openAt ? '' : undefined}
              data-off={isOff?.(row) ? '' : undefined}
              aria-label={rowLabel?.(row)}
              onClick={(e) => rowClick(e, row, i)}
            >
              {picks && <td style={{ paddingRight: 0 }}><CheckBox on={picks.ids.has(id)} label={picks.label?.(id) || '고르기'} onChange={({ shift }) => pickOne(i, shift)} /></td>}
              {cols.map((c) => <td key={c.key} data-p={c.p && c.p > 1 ? c.p : undefined} className={c.align || ''}>{c.cell(row, i)}</td>)}
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}

/** 표 아래 — 화면에 가까워지면 이어서 불러온다 */
export function More({ list, unit = '건' }: { list: Pick<AdList<unknown, unknown>, 'hasMore' | 'moreLoading' | 'more' | 'rows' | 'total' | 'loading' | 'stale'>; unit?: string }) {
  const ref = useRef<HTMLDivElement>(null);
  const live = useRef(list);
  live.current = list;
  const { hasMore, moreLoading, rows, total, loading } = list;

  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return;
    const io = new IntersectionObserver(([en]) => {
      const l = live.current;
      if (en?.isIntersecting && l.hasMore && !l.moreLoading && !l.loading && !l.stale) void l.more();
    }, { rootMargin: '0px 0px 600px 0px' });
    io.observe(el);
    return () => io.disconnect();
    // 줄이 늘어도 아직 화면 안이면 다시 본다
  }, [rows.length, hasMore]);

  if (loading || !rows.length) return null;
  return (
    <div ref={ref} className="ad3-more">
      {moreLoading ? <><span className="ad3-spin sm" aria-hidden="true" />이어서 불러오는 중</> : hasMore ? `${rows.length.toLocaleString('ko-KR')} / ${total.toLocaleString('ko-KR')}${unit}` : rows.length > 12 ? '모두 봤어요' : null}
    </div>
  );
}

/** 앞·뒤 줄로 옮기기 — 상세 판 머리의 ↑↓ */
export function neighbors<T>(rows: T[], getId: (r: T) => string, openId: string | null | undefined, open: (r: T) => void) {
  const i = openId ? rows.findIndex((r) => getId(r) === openId) : -1;
  return {
    row: i >= 0 ? rows[i] : null,
    onPrev: i > 0 ? () => open(rows[i - 1]) : null,
    onNext: i >= 0 && i < rows.length - 1 ? () => open(rows[i + 1]) : null,
  };
}

/** 고른 줄 처리 막대 */
export function PickBar({ n, unit = '건', onClear, children }: { n: number; unit?: string; onClear: () => void; children: ReactNode }) {
  useAdKeys((e) => { if (e.key === 'Escape' && !document.body.hasAttribute('data-ad3-detail')) { e.preventDefault(); onClear(); } }, n > 0);
  if (!n) return null;
  return (
    <div className="ad3-pickbar" role="region" aria-label="고른 줄">
      <span><b>{n.toLocaleString('ko-KR')}</b>{unit} 골랐어요</span>
      <button type="button" className="ad3-hb" onClick={onClear}>풀기</button>
      {children}
    </div>
  );
}
