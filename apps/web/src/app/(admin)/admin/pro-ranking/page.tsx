'use client';

import { useLayoutEffect, useMemo, useRef, useState } from 'react';
import toast from 'react-hot-toast';
import { adminFetch } from '../_components/adminFetch';
import { Empty, ErrorNote, failText, Hb, Sk, Tag, Who } from '../_components/ad3/bits';
import { Ctl, CtlChecks, CtlSearch, CtlWide } from '../_components/ad3/controls';
import { AdminHeadActions, useLeaveGuard, useSaveKey } from '../_components/ad3/head';
import { useAdOne, useDebounced } from '../_components/ad3/hooks';
import { IcDown, IcGrip, IcStar, IcUp } from '../_components/ad3/icons';
import { Phone } from '../_components/ad3/phone';
import { Split } from '../_components/ad3/split';

/* 사회자 랭킹 — 줄을 끌거나 ↑↓ 단추로 순서를 바꾸면 오른쪽 손님 화면(사회자 목록) 미리보기가 바로 따라온다.
 * 저장하면 사회자 목록(추천·평점 정렬)에 이 순서가 반영된다. */

type Pro = { proProfileId: string; name: string; rating: number; reviewCount: number; rankOrder: number | null; isFeatured: boolean; image: string | null };
const ids = (l: Pro[]) => l.map((p) => p.proProfileId).join(',');

export default function ProRankingPage() {
  const { data, error, reload, put } = useAdOne<Pro[]>('rank', async () => { const d = await adminFetch('GET', '/api/v1/admin/pro-ranking', undefined, { cache: false }); return Array.isArray(d?.data) ? d.data : []; });
  const [draft, setDraft] = useState<Pro[] | null>(null);
  const list = draft || data || [];
  const dirty = !!draft && !!data && ids(draft) !== ids(data);
  const [busy, setBusy] = useState(false);
  const [q, setQ] = useState('');
  const [mark, setMark] = useState<string>('');
  const [show, setShow] = useState<string[]>(['featured', 'rating']);
  const drag = useRef<number | null>(null);
  const [over, setOver] = useState<number | null>(null);
  useLeaveGuard(dirty);

  /* 순서가 바뀔 때 줄이 새 자리로 스르르(FLIP) — 바꾸기 전 위치를 재 두고, 그린 뒤 차이만큼 되돌렸다가 0 으로 */
  const rows = useRef(new Map<string, HTMLLIElement>());
  const before = useRef<Map<string, number> | null>(null);
  useLayoutEffect(() => {
    const prev = before.current;
    if (!prev) return;
    before.current = null;
    rows.current.forEach((el, id) => {
      const top = prev.get(id);
      const dy = top == null ? 0 : top - el.getBoundingClientRect().top;
      if (!dy) return;
      el.style.transition = 'none';
      el.style.transform = `translateY(${dy}px)`;
      requestAnimationFrame(() => { el.style.transition = 'transform .38s cubic-bezier(.22,1,.36,1)'; el.style.transform = ''; });
    });
  }, [draft]);

  const move = (from: number, to: number) => {
    if (to < 0 || to >= list.length || from === to) return;
    before.current = new Map(Array.from(rows.current, ([id, el]) => [id, el.getBoundingClientRect().top]));
    const next = [...list];
    const [item] = next.splice(from, 1);
    next.splice(to, 0, item);
    setMark(item.proProfileId);
    setDraft(next);
  };
  const save = async () => {
    if (!dirty || busy) return;
    setBusy(true);
    try {
      await adminFetch('PATCH', '/api/v1/admin/pro-ranking', { orderedIds: list.map((p) => p.proProfileId) });
      put(list);
      setDraft(null);
      toast.success('순서를 저장했어요');
    } catch (e) { toast.error(failText(e, '저장하지 못했어요')); } finally { setBusy(false); }
  };
  useSaveKey(() => void save(), dirty);
  const reset = () => {
    before.current = new Map(Array.from(rows.current, ([id, el]) => [id, el.getBoundingClientRect().top]));
    setDraft(data ? [...data] : null);
  };

  const find = (v: string) => {
    setQ(v);
    if (!v) { setMark(''); return; }
    const hit = list.find((p) => p.name.includes(v));
    setMark(hit?.proProfileId || '');
    if (hit) rows.current.get(hit.proProfileId)?.scrollIntoView({ block: 'center', behavior: 'smooth' });
  };
  const hitAt = mark ? list.findIndex((p) => p.proProfileId === mark) : -1;
  const top = useDebounced(list, 120);
  const preview = useMemo(() => top.slice(0, 8), [top]);

  return (
    <>
      <AdminHeadActions>
        {dirty && <Hb onClick={reset} disabled={busy}>되돌리기</Hb>}
        <Hb tone="dark" disabled={!dirty} busy={busy} onClick={() => void save()} title="저장하기 ⌘S">순서 저장</Hb>
      </AdminHeadActions>
      <Split
        controlsTitle="찾기"
        count={list.length}
        unit="명"
        chips={[q && { key: 'q', label: `‘${q}’`, onClear: () => find('') }]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={find} placeholder="사회자 이름" /></Ctl>
            {hitAt >= 0 && (
              <Ctl title={list[hitAt].name} help="고른 사회자를 한 번에 옮겨요.">
                <CtlWide disabled={hitAt === 0} onClick={() => move(hitAt, 0)}>맨 위로 올리기</CtlWide>
                <CtlWide disabled={hitAt < 10} onClick={() => move(hitAt, 9)}>10위로 올리기</CtlWide>
                <CtlWide disabled={hitAt === list.length - 1} onClick={() => move(hitAt, list.length - 1)}>맨 아래로 내리기</CtlWide>
              </Ctl>
            )}
            <Ctl title="줄에 보일 것"><CtlChecks label="줄에 보일 것" values={show} options={[{ value: 'featured', label: '추천 표시' }, { value: 'rating', label: '평점과 리뷰' }]} onChange={setShow} /></Ctl>
          </>
        }
      >
        <ErrorNote error={error} what="순서를" onRetry={reload} />
        <div className="ad3-withphone">
          <div>
            <div className="ad3-listtop">
              <p className="n"><b>{list.length}</b>명</p>
              {dirty && <Tag tone="orange">아직 저장하지 않았어요</Tag>}
            </div>
            {!data && !error ? (
              <div style={{ display: 'grid', gap: 8 }}>{[0, 1, 2, 3, 4, 5, 6].map((i) => <Sk key={i} h={60} style={{ borderRadius: 14, animationDelay: `${i * 60}ms` }} />)}</div>
            ) : !list.length ? <Empty title="순서를 정할 사회자가 없어요" desc="승인된 사회자가 생기면 여기에 나와요" /> : (
              <ul className="ad3-rank">
                {list.map((p, i) => (
                  <li
                    key={p.proProfileId}
                    ref={(el) => { if (el) rows.current.set(p.proProfileId, el); else rows.current.delete(p.proProfileId); }}
                    draggable
                    style={{ ['--r' as string]: Math.min(i, 14) }}
                    data-mark={p.proProfileId === mark ? '' : undefined}
                    data-over={over === i && drag.current !== i ? '' : undefined}
                    onDragStart={(e) => { drag.current = i; e.dataTransfer.effectAllowed = 'move'; }}
                    onDragOver={(e) => { e.preventDefault(); setOver(i); }}
                    onDragEnd={() => { drag.current = null; setOver(null); }}
                    onDrop={(e) => { e.preventDefault(); if (drag.current != null) move(drag.current, i); drag.current = null; setOver(null); }}
                    onClick={(e) => { if (!(e.target as HTMLElement).closest('button')) setMark(p.proProfileId === mark ? '' : p.proProfileId); }}
                  >
                    <span className="grip" aria-hidden="true"><IcGrip size={18} /></span>
                    <span className={`no ${i < 3 ? 'top' : ''}`}>{i + 1}</span>
                    <Who src={p.image} name={p.name} sub={show.includes('rating') ? `평점 ${p.rating.toFixed(1)} · 리뷰 ${p.reviewCount}` : undefined} right={show.includes('featured') && p.isFeatured ? <Tag sm tone="blue">추천</Tag> : undefined} />
                    <span className="mv">
                      <button type="button" className="ad3-ib" disabled={i === 0} aria-label={`${p.name} 한 칸 위로`} onClick={() => move(i, i - 1)}><IcUp size={16} /></button>
                      <button type="button" className="ad3-ib" disabled={i === list.length - 1} aria-label={`${p.name} 한 칸 아래로`} onClick={() => move(i, i + 1)}><IcDown size={16} /></button>
                    </span>
                  </li>
                ))}
              </ul>
            )}
          </div>
          {!!preview.length && (
            <div className="side">
              <Phone label="손님 화면 미리보기" tall={600}>
                <div style={{ padding: '26px 20px' }}>
                  <p style={{ fontSize: 22, fontWeight: 700, letterSpacing: '-0.03em' }}>사회자</p>
                  <p style={{ margin: '4px 0 16px', color: '#8B95A1', fontSize: 14 }}>추천순</p>
                  {preview.map((p) => (
                    <div key={p.proProfileId} className="ad3-morph" style={{ display: 'flex', gap: 14, padding: '12px 0' }}>
                      {p.image
                        // eslint-disable-next-line @next/next/no-img-element
                        ? <img src={p.image} alt="" style={{ width: 84, height: 104, borderRadius: 14, objectFit: 'cover', background: '#F2F4F6' }} />
                        : <span style={{ width: 84, height: 104, borderRadius: 14, background: '#F2F4F6' }} />}
                      <div style={{ paddingTop: 6 }}>
                        <p style={{ fontSize: 17, fontWeight: 700 }}>{p.name}</p>
                        <p style={{ display: 'flex', alignItems: 'center', gap: 3, marginTop: 6, color: '#4E5968', fontSize: 14 }}><IcStar size={14} />{p.rating.toFixed(1)} <span style={{ color: '#8B95A1' }}>({p.reviewCount})</span></p>
                      </div>
                    </div>
                  ))}
                </div>
              </Phone>
            </div>
          )}
        </div>
      </Split>
    </>
  );
}
