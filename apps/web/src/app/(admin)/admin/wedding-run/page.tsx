'use client';

import { useState } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from '../_components/adminDialog';
import { formatKstDateTime } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { Cell, ErrorNote, failText, Foot, Hb, Info, num, PopMenu, Sec, Sk, Stats, Tag, toastUndo, type Tone } from '../_components/ad3/bits';
import { Ctl, CtlRows } from '../_components/ad3/controls';
import { recountBadges, useAdList, useAdOne, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcMore } from '../_components/ad3/icons';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';

/* 웨딩런 기록 확인(261011 검증 E5) — 대조는 통과했지만 사람이 내기 어려운 판은 저절로 보류된다.
 *  · 순위에 반영 = 숨김을 풀고 순위 요약을 다시 셈 / 보류 유지 = 계속 숨기고 '운영 확인'을 남김 / 플레이어 숨기기 = 그 사람 기록 전부.
 *  · API: GET /game/wedding-run/admin/scores?hidden=auto|1|0&sort=recent|top|long&playerOf= · POST …/:id/hide · POST …/:id/player (바꾼 것은 변경 이력에 남는다) */
type Row = {
  id: string; nickname: string; playerNickname: string | null; score: number; stage: number; segment: number; arrived: boolean; laps: number; durationMs: number;
  hearts: number; envelopes: number; scorePerSec: number; createdAt: string; hiddenAt: string | null; hiddenReason: string | null; playerHiddenAt: string | null;
};
const TABS: Array<{ value: string; label: string; q: string }> = [
  { value: 'auto', label: '확인할 판', q: 'hidden=auto&sort=recent' }, { value: 'hidden', label: '숨긴 판', q: 'hidden=1&sort=recent' }, { value: 'top', label: '점수 높은 판', q: 'hidden=0&sort=top' },
  { value: 'long', label: '오래 달린 판', q: 'hidden=0&sort=long' }, { value: 'recent', label: '최근 판', q: 'sort=recent' },
];
const SEG = ['서울', '종로', '경복궁', '상견례', '드레스 매장', '가전 매장', '웨딩플래너 상담', '빈 웨딩홀', '하객 웨딩홀', '비행기', '발리', '신혼집'];
const WHY: Record<string, [string, string]> = {
  'auto:many-laps': ['완주 3번 이상', '한 판에 세 번 넘게 완주했어요'],
  'auto:long-run': ['12분 넘게 무사고', '12분이 넘도록 한 번도 부딪히지 않았어요'],
  'auto:high-collect': ['너무 많이 모음', '달린 거리에 비해 하트와 봉투를 너무 많이 모았어요'],
  'auto:high-rate': ['초당 점수가 너무 높음', '1초에 얻을 수 있는 점수보다 높아요'],
};
const BASE = '/api/v1/game/wedding-run/admin/scores';
const DEFAULTS = { tab: 'auto', open: '' };
const getId = (r: Row) => r.id;
const who = (r: Row) => r.playerNickname || r.nickname;
const dur = (ms: number) => { const s = Math.round(ms / 1000); return `${Math.floor(s / 60)}분 ${String(s % 60).padStart(2, '0')}초`; };
const held = (r: Row) => !!r.hiddenAt && (r.hiddenReason || '').startsWith('auto:');
const state = (r: Row): [string, Tone] => (r.playerHiddenAt ? ['플레이어 숨김', 'red'] : held(r) ? ['보류', 'orange'] : r.hiddenAt ? ['숨김', 'gray'] : ['순위에 있음', 'green']);
const whyOf = (r: Row) => WHY[r.hiddenReason || '']?.[0] || (r.hiddenReason || '').replace(/^(admin|auto):?/, '');
const road = (r: Row) => `${r.laps > 0 ? `완주 ${r.laps}번 · ` : ''}${SEG[r.segment] ?? `${r.segment + 1}번째 구간`}`;

export default function WeddingRunAdminPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const tab = TABS.find((t) => t.value === url.tab) || TABS[0];
  const list = useAdList<Row>({
    key: tab.value,
    getId,
    limit: 50,
    load: async (page, limit) => { const d = await adminFetch('GET', `${BASE}?${tab.q}&limit=${limit}&page=${page}`, undefined, { cache: false }); return { rows: Array.isArray(d?.data) ? d.data : [], total: Number(d?.total) || 0 }; },
  });
  const view = useOpenRow(list, getId, link);
  const r = view.row;
  const others = useAdOne<Row[]>(r?.id, async (id) => (await adminFetch('GET', `${BASE}?playerOf=${id}&sort=top&limit=6`, undefined, { cache: false }))?.data || []);
  const [busy, setBusy] = useState(false);

  const hide = (id: string, hidden: boolean, reason: string) => adminFetch('POST', `${BASE}/${id}/hide`, { hidden, reason });
  const player = (id: string, hidden: boolean, reason: string) => adminFetch('POST', `${BASE}/${id}/player`, { hidden, reason });
  const done = () => { recountBadges(); void list.refresh(); };
  /** 확인할 판에서는 처리한 줄이 빠지고 다음 판으로 넘어간다 */
  const leave = (x: Row) => {
    if (tab.value !== 'auto') return;
    const at = list.rows.findIndex((y) => y.id === x.id);
    const next = list.rows[at + 1] || list.rows[at - 1];
    if (view.id) { if (next) view.open(next); else view.close(); }
    list.remove(x.id);
  };
  const job = async (fn: () => Promise<void>) => { if (busy) return; setBusy(true); try { await fn(); } catch (e) { toast.error(failText(e, '처리하지 못했어요. 잠시 뒤 다시 눌러 주세요')); } finally { setBusy(false); } };
  const back = (fn: () => Promise<unknown>) => async () => { try { await fn(); toast.success('되돌렸어요'); done(); } catch (e) { toast.error(failText(e, '되돌리지 못했어요')); } };

  const publish = (x: Row) => job(async () => {
    await hide(x.id, false, '운영 확인: 반영');
    toastUndo(`${who(x)}님 ${num(x.score)}점을 순위에 반영했어요`, back(() => hide(x.id, true, '운영 확인: 반영 되돌림')));
    leave(x);
    done();
  });
  const keep = (x: Row) => job(async () => {
    await hide(x.id, true, '운영 확인: 보류 유지');
    toast.success('계속 숨겨 둘게요. 숨긴 판에서 다시 볼 수 있어요');
    leave(x);
    done();
  });
  const drop = (x: Row) => job(async () => {
    const on = !x.playerHiddenAt;
    if (on && !(await adminConfirm({ title: `${who(x)}님을 숨길까요?`, description: '이 사람의 모든 기록이 순위에서 빠져요.', confirmText: '플레이어 숨기기' }))) return;
    await player(x.id, on, on ? '운영 확인: 웨딩런 기록 이상' : '운영 확인: 숨김 풀기');
    toastUndo(on ? '플레이어를 숨겼어요' : '플레이어를 다시 보이게 했어요', back(() => player(x.id, !on, '운영 확인: 되돌림')));
    done();
  });

  const { cols, control: colControl } = useCols<Row>('wedding-run', [
    { key: 'who', head: '플레이어', sk: 'two', cell: (x) => <Cell bold main={who(x)} sub={formatKstDateTime(x.createdAt)} /> },
    { key: 'score', head: '점수', w: 116, align: 'r', sk: 'two', cell: (x) => <Cell bold main={<span className="ad3-num">{num(x.score)}</span>} sub={<span className="ad3-num">초당 {x.scorePerSec}</span>} /> },
    { key: 'road', head: '간 곳', w: 170, p: 3, sk: 'two', cell: (x) => <Cell main={road(x)} sub={dur(x.durationMs)} /> },
    { key: 'got', head: '모은 것', w: 130, p: 5, align: 'r', cell: (x) => <Cell main={<span className="ad3-num">하트 {num(x.hearts)}</span>} sub={<span className="ad3-num">봉투 {num(x.envelopes)}</span>} /> },
    { key: 'state', head: '상태', w: 176, p: 2, sk: 'two', cell: (x) => <><Tag sm tone={state(x)[1]}>{state(x)[0]}</Tag>{x.hiddenAt && <span className="ad3-c2" title={whyOf(x)}>{whyOf(x)}</span>}</> },
    {
      key: 'do', head: '', name: '처리 단추', w: 150, p: 4, align: 'r', sk: 'one', cell: (x) => (x.hiddenAt ? (
        <span className="ad3-acts r"><Hb size="sm" tone="blue" disabled={busy} onClick={() => void publish(x)}>반영</Hb>{held(x) && <Hb size="sm" tone="line" disabled={busy} onClick={() => void keep(x)}>보류 유지</Hb>}</span>
      ) : null),
    },
  ] satisfies Col<Row>[]);

  const rest = (others.data || []).filter((x) => x.id !== r?.id).slice(0, 5);
  return (
    <Split
      viewKey={tab.value}
      count={list.total}
      unit="판"
      onReset={() => setUrl({ tab: 'auto' })}
      chips={[{ key: 't', label: tab.label, onClear: tab.value === 'auto' ? undefined : () => setUrl({ tab: 'auto' }) }]}
      controls={
        <>
          <Ctl title="볼 기록" help="사람이 내기 어려운 기록은 저절로 보류돼요. 확인해서 순위에 반영하거나 계속 숨겨 두면 돼요.">
            <CtlRows label="볼 기록" value={tab.value} options={TABS.map((t) => ({ value: t.value, label: t.label, n: t.value === tab.value && !list.loading && !list.stale ? num(list.total) : undefined }))} onChange={(v) => setUrl({ tab: v })} />
          </Ctl>
          {colControl}
        </>
      }
      detail={r && (
        <Detail
          id={r.id}
          title="웨딩런 판"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          actions={<PopMenu label="더 보기" items={[{ key: 'p', label: r.playerHiddenAt ? '플레이어 다시 보이기' : '플레이어 숨기기', hint: r.playerHiddenAt ? undefined : '모든 기록', disabled: busy, onClick: () => void drop(r) }]}><IcMore size={18} /></PopMenu>}
          foot={
            <Foot>
              {held(r) && <button type="button" disabled={busy} onClick={() => void keep(r)}>보류 유지</button>}
              {r.hiddenAt ? <button type="button" className="main" disabled={busy} onClick={() => void publish(r)}>순위에 반영하기</button> : <button type="button" disabled={busy} onClick={() => void job(async () => { await hide(r.id, true, '운영 확인: 숨김'); toastUndo('이 판을 순위에서 뺐어요', back(() => hide(r.id, false, '운영 확인: 되돌림'))); done(); })}>순위에서 빼기</button>}
            </Foot>
          }
        >
          <div className="ad3-hero"><div><p className="ad3-hero-t">{who(r)}</p><p className="ad3-hero-s">{formatKstDateTime(r.createdAt)}</p></div><Tag tone={state(r)[1]}>{state(r)[0]}</Tag></div>
          {r.hiddenAt && whyOf(r) && <p className="ad3-note warn" style={{ marginBottom: 18 }}><b>{whyOf(r)}</b>{WHY[r.hiddenReason || ''] && <><br />{WHY[r.hiddenReason || ''][1]}</>}</p>}
          <Stats items={[{ label: '점수', value: r.score, unit: '점' }, { label: '달린 시간', value: Math.round(r.durationMs / 1000), unit: '초', sub: dur(r.durationMs) }, { label: '초당 점수', value: r.scorePerSec, decimals: 1 }]} />
          <Sec title="달린 기록">
            <Info rows={[['간 곳', road(r)], ['도착', r.arrived ? '신혼집까지 갔어요' : '중간에 멈췄어요'], ['하트', `${num(r.hearts)}개`], ['봉투', `${num(r.envelopes)}개`], ['그때 닉네임', r.nickname !== who(r) && r.nickname]]} />
          </Sec>
          <Sec title="이 플레이어의 다른 판" n={others.data ? rest.length : undefined}>
            {!others.data ? <Sk h={64} style={{ borderRadius: 14 }} /> : !rest.length ? <p className="ad3-c2" style={{ margin: 0 }}>이 판뿐이에요</p> : rest.map((x) => (
              <div key={x.id} className="ad3-line"><div><span className="ad3-c1 ad3-num">{num(x.score)}점 <Tag sm tone={state(x)[1]}>{state(x)[0]}</Tag></span><span className="ad3-c2">{road(x)} · {dur(x.durationMs)}</span></div><span className="ad3-c2 ad3-num">{formatKstDateTime(x.createdAt)}</span></div>
            ))}
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="기록을" onRetry={list.reload} />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>판</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${who(x)} ${num(x.score)}점 ${state(x)[0]}`}
        empty={tab.value === 'auto' ? { title: '확인할 판이 없어요', desc: '이상한 기록이 오면 여기에 모여요', action: '점수 높은 판 보기', onAction: () => setUrl({ tab: 'top' }) } : { title: '기록이 없어요' }}
      />
      <More list={list} unit="판" />
    </Split>
  );
}
