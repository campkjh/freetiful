'use client';

/* TM 사회자 — 응대 관리(지원 → 배정) | 현황(지원 · 선정 · 정산 · 프로필 카드) */
import Link from 'next/link';
import { useMemo, useState } from 'react';
import { adminConfirm } from '../../_components/adminDialog';
import { Avatar, Cell, DetailSkeleton, Empty, ErrorNote, Field, Hb, num, Sec, Sk, Stats, Tag, toastUndo, Who, won } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch, CtlSeg } from '../../_components/ad3/controls';
import { useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { IcStar } from '../../_components/ad3/icons';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, type Col } from '../../_components/ad3/table';
import { PhotoZoom } from '../../_components/ad3/viewer';
import { useTm, type Act, type TmMcDetail, type TmMcs, type TmMcStat } from '../../_components/tm/store';
import { ago, flat, SaveInput, TTag, useTmRows } from '../../_components/tm/ui';

type Before = TmMcs['desk']['before'][number];
type Paid = TmMcs['desk']['paid'][number];
const SORTS = [['won', '선정 많은순'], ['applied', '지원 많은순'], ['pend', '정산 대기 금액순'], ['rate', '평점순']] as const;
const NONE = { rows: [], loading: true, stale: false };

function Desk({ d, act, busy }: { d: TmMcs['desk'] | null; act: Act; busy: boolean }) {
  const list = useTmRows(d?.before, '');
  const cap = d?.cap || 3;
  const nameOf = (mc: string) => d?.names.find((x) => x.mc === mc)?.name || '';
  const assign = async (p: Paid, mc: string) => {
    const real = nameOf(mc);
    const others = p.apps.length - 1;
    if (!(await adminConfirm({ title: `${p.name}님 예식을 ${real || mc}에게 배정할까요?`, description: `${mc}에게 선정 알림${others ? `, 다른 지원자 ${others}명에게 미선정 알림` : ''}이 바로 가요.${real ? `\n고객에게는 ‘${real}’ 이름으로 배정 알림톡이 가요.` : '\n사회자 실명이 비어 있어서 고객에게는 배정 알림톡이 가지 않아요.'}\n배정한 뒤에는 되돌릴 수 없어요.`, confirmText: '배정하기' }))) return;
    void act({ action: 'assign', room: p.room, mc }, { ok: `${p.name}님 예식을 ${real || mc}에게 배정했어요` });
  };
  const cols: Col<Before>[] = [
    { key: 'who', head: '신청자', w: 'min(130px, 27vw)', sk: 'two', cell: (r) => <Cell bold main={<Link href={`/admin/tm/chat?room=${r.room}`}>{r.name}</Link>} sm={`${r.region} · ${r.ev}`} /> },
    { key: 'plan', head: '상품', w: 120, p: 4, cell: (r) => <span className="ad3-c1">{r.product}</span> },
    { key: 'ev', head: '지역 · 행사일', p: 2, sk: 'two', cell: (r) => <Cell main={r.ev || '—'} sub={r.region} /> },
    { key: 'at', head: '등록', w: 90, p: 4, align: 'r', cell: (r) => <span className="ad3-num">{ago(r.at)}</span> },
    { key: 'apps', head: '응대 사회자', w: 'min(190px, 35vw)', sk: 'tag', cell: (r) => <span className="ad3-tm-tags"><Tag sm tone={r.apps.length >= cap ? 'red' : 'orange'}>{r.apps.length}/{cap}</Tag><span className="ad3-c2" style={{ margin: 0 }}>{r.apps.map((mc) => nameOf(mc) || mc).join(', ') || '—'}</span></span> },
  ];
  return (
    <>
      <Stats
        loading={!d}
        items={[
          { label: '결제 완료 · 배정 대기', value: d ? d.toAssign : null, unit: '건', tone: d?.toAssign ? 'orange' : undefined },
          { label: '응대 모집 중', value: d ? d.open : null, unit: '건', sub: '정원 미달' },
          { label: '응대 마감', value: d ? d.full : null, unit: '건', sub: d && `정원 ${d.cap}명` },
          { label: '배정 완료', value: d ? d.assigned : null, unit: '건' },
        ]}
      />
      <section className="ad3-block">
        <h2 className="ad3-block-t">결제 완료 고객 <span className="n">{d?.paid.length || ''}</span></h2>
        {!d ? <Sk h={150} style={{ borderRadius: 16 }} /> : !d.paid.length ? <Empty mini title="결제를 마친 고객이 없어요" /> : (
          <div className="ad3-tm-lines">
            {d.paid.map((p) => (
              <div key={p.room} className="tall">
                <span><b><Link href={`/admin/tm/chat?room=${p.room}`}>{p.name}</Link></b><small>{[p.region, p.ev].filter(Boolean).join(' · ')}</small><small>{p.place}</small></span>
                <span className="ad3-tm-tags r">{p.claimedBy ? <Tag tone="green">{nameOf(p.claimedBy) || p.claimedBy} 배정</Tag> : p.apps.length ? p.apps.map((mc) => <Hb key={mc} size="sm" tone="blue" disabled={busy} onClick={() => void assign(p, mc)}>{nameOf(mc) || mc} 배정</Hb>) : <small>지원한 사회자가 아직 없어요</small>}</span>
              </div>
            ))}
          </div>
        )}
      </section>
      <section className="ad3-block">
        <h2 className="ad3-block-t">결제 전 신청 <span className="n">{d?.before.length || ''}</span></h2>
        <Table list={list} cols={cols} getId={(r) => String(r.room)} rowLabel={(r) => r.name} skeleton={6} empty={{ title: '결제 전 신청이 없어요' }} />
      </section>
    </>
  );
}

function McBody({ m, tab, setTab }: { m: TmMcDetail; tab: string; setTab: (t: string) => void }) {
  return (
    <>
      <CtlSeg label="사회자 상세" value={tab} options={[{ value: 'work', label: '활동 · 정산' }, { value: 'card', label: '프로필 카드' }]} onChange={setTab} />
      {tab === 'card' ? (
        <>
          <div className="ad3-hero" style={{ paddingTop: 18 }}><Avatar src={m.photo} name={m.name} size="lg" /><div><p className="ad3-hero-t">{m.name}</p><p className="ad3-hero-s"><span className="ad3-star"><IcStar size={13} />{m.rate}</span>후기 {num(m.reviews)}건</p></div></div>
          {m.line && <p className="ad3-tm-say">{m.line}</p>}
          <div className="ad3-tm-row" style={{ margin: '10px 0 16px' }}>{m.tags.map((t) => <Tag key={t} tone="blue">{t}</Tag>)}</div>
          <div className="ad3-tm-kv"><div><small>경력</small><b>{m.years}년</b></div><div><small>활동 지역</small><b>{m.area}</b></div><div><small>사진</small><b>{m.photos.length}장</b></div><div><small>영상</small><b>{m.videos.length}개</b></div></div>
          <Sec title="주요 경력">{m.career.length ? <ul className="ad3-tm-ul">{m.career.map((c) => <li key={c}>{c}</li>)}</ul> : <Empty mini title="등록된 경력이 없어요" />}</Sec>
          {m.intro && <Sec title="소개"><p className="ad3-tm-say">{m.intro}</p></Sec>}
          <Sec title="사진 · 영상">
            {m.photos.length > 0 && <div className="ad3-tm-photos">{m.photos.map((u, i) => (
              <PhotoZoom key={u} photos={m.photos} at={i} name={`${m.name} 사진`}>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={u} alt="" loading="lazy" />
              </PhotoZoom>
            ))}</div>}
            {m.videos.length ? <div className="ad3-tm-lines">{m.videos.map((v) => <a key={v.url} href={v.url} target="_blank" rel="noreferrer"><span><b>{v.title}</b></span><small>영상 보기</small></a>)}</div> : <p className="ad3-tm-hint">등록된 영상이 없어요</p>}
          </Sec>
        </>
      ) : (
        <>
          <div className="ad3-tm-kv" style={{ marginTop: 18 }}><div><small>지원 횟수</small><b>{num(m.applied)}회</b></div><div><small>선정 횟수</small><b>{num(m.won)}회</b></div><div><small>선정률</small><b>{m.winRate}%</b></div><div><small>지금 진행</small><b>{num(m.running)}건</b></div></div>
          <Sec title="정산">
            <div className="ad3-tm-kv"><div><small>정산 대기</small><b>{num(m.pending.count)}건</b></div><div><small>보낼 금액</small><b>{won(m.pending.amount)}</b></div><div><small>정산 완료</small><b>{num(m.done.count)}건</b></div><div><small>보낸 금액</small><b>{won(m.done.amount)}</b></div></div>
          </Sec>
          <Sec title="지원 현황" n={m.live.length || undefined} help="지금 실제로 쌓인 지원만 보여 줘요.">
            {m.live.length ? <div className="ad3-tm-lines">{m.live.map((l, i) => <div key={i}><span><b>{l.name}</b><small>{[l.ev, l.region].filter(Boolean).join(' · ')}</small></span><TTag t={l.result} /></div>)}</div> : <Empty mini title="지금 쌓인 지원 내역이 없어요" />}
          </Sec>
          <Sec title={`정산 내역 (수수료 ${m.feePercent}% 제외)`} n={m.settlements.length || undefined}>
            {m.settlements.length ? <div className="ad3-tm-lines">{m.settlements.map((x) => <div key={x.id}><span><b>{x.customer}님 · {won(x.net)}</b><small>{x.event || '—'}</small><small>결제 {x.when || '—'} · {won(x.gross)}</small></span><Tag sm tone={x.done ? 'green' : 'orange'}>{x.done ? '완료' : '대기'}</Tag></div>)}</div> : <Empty mini title="정산 내역이 없어요" />}
          </Sec>
          <Sec title="진행(선정) 이력" n={m.history.length || undefined} help="지원 · 선정 횟수와 지난 이력에는 시연용 기준값이 포함돼 있어요. ‘지원 현황’은 실제로 쌓인 것만 보여 줘요.">
            <div className="ad3-tm-lines">{m.history.map((h, i) => <div key={i}><span><b>{h.customer}님 · {won(h.amount)}</b><small>{h.event}</small></span><span className="ad3-tm-tags r"><TTag t={h.run} /><TTag t={h.state} /></span></div>)}</div>
          </Sec>
        </>
      )}
    </>
  );
}

export default function TmMcsPage() {
  const link = useUrlState({ t: '', q: '', sort: 'won', open: '' });
  const [url, setUrl] = link;
  const { q, sort } = url;
  const people = url.t === 'people';
  const { data, error, act, busy, reload } = useTm({ view: 'mcs', ...(url.open && people ? { open: url.open } : {}) });
  const [tab, setTab] = useState('work');
  const k = flat(q);
  const rows = useMemo(() => {
    const by = (x: TmMcStat) => (sort === 'applied' ? x.applied : sort === 'pend' ? x.pending.amount : sort === 'rate' ? x.rate : x.won);
    return data && data.people.filter((x) => !k || flat(x.name + x.area + x.tags.join('')).includes(k)).sort((a, b) => by(b) - by(a));
  }, [data, k, sort]);
  const list = useTmRows(rows, `${q}|${sort}`);
  const view = useOpenRow(people ? list : NONE, (x: TmMcStat) => x.id, link);
  const m = data?.detail && data.detail.id === view.id ? data.detail : null;
  const d = data?.desk || null;
  const total = (f: (x: TmMcStat) => number) => (data ? data.people.reduce((a, x) => a + f(x), 0) : null);

  const setCap = async (value: number) => {
    if (!d || busy) return;
    const was = d.cap;
    if (await act({ action: 'config', key: 'mcCap', value })) toastUndo(`응대 정원을 ${value}명으로 바꿨어요`, async () => { await act({ action: 'config', key: 'mcCap', value: was }); });
  };
  const cols: Col<TmMcStat>[] = [
    { key: 'who', head: '사회자', sk: 'who', cell: (x) => <Who src={x.photo} name={x.name} sub={[x.area, x.tags.join(' · ')].filter(Boolean).join(' · ')} /> },
    { key: 'rate', head: '평점 · 후기', w: 100, p: 3, sk: 'two', cell: (x) => <Cell main={<span className="ad3-star"><IcStar size={13} />{x.rate}</span>} sub={`${num(x.reviews)}건`} /> },
    { key: 'app', head: '지원', w: 66, p: 3, align: 'r', cell: (x) => <span className="ad3-num">{num(x.applied)}회</span> },
    { key: 'won', head: '선정', w: 92, p: 2, align: 'r', sk: 'two', cell: (x) => <Cell main={<span className="ad3-num">{num(x.won)}회</span>} sub={`선정률 ${x.winRate}%`} /> },
    { key: 'pend', head: '정산 대기', w: 116, align: 'r', sk: 'two', cell: (x) => (x.pending.count ? <Cell bold main={<span className="ad3-num">{won(x.pending.amount)}</span>} sub={`${num(x.pending.count)}건`} /> : <span className="ad3-c2">—</span>) },
    { key: 'done', head: '정산 완료', w: 116, p: 4, align: 'r', sk: 'two', cell: (x) => (x.done.count ? <Cell main={<span className="ad3-num">{won(x.done.amount)}</span>} sub={`${num(x.done.count)}건`} /> : <span className="ad3-c2">—</span>) },
  ];
  return (
    <Split
      viewKey={people ? `${q}|${sort}` : 'desk'}
      count={people ? list.rows.length : undefined}
      unit="명"
      controlsTitle={people ? '거르기' : '설정'}
      onReset={people ? () => setUrl({ q: '', sort: 'won' }) : undefined}
      detailWidth={500}
      chips={people ? [q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) }, { key: 's', label: SORTS.find((s) => s[0] === sort)?.[1] }] : [d && { key: 'c', label: `정원 ${d.cap}명` }]}
      controls={people ? (
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 지역 · 분야" /></Ctl>
          <Ctl title="순서"><CtlRows label="순서" value={sort} options={SORTS.map(([value, label]) => ({ value: value as string, label }))} onChange={(v) => setUrl({ sort: v })} /></Ctl>
        </>
      ) : d ? (
        <>
          <Ctl title="응대 정원" help="결제 전 신청 한 건에 응대할 수 있는 사회자 수예요. 차면 닫혀요."><CtlSeg label="응대 정원" value={String(d.cap)} options={d.caps.map((c) => ({ value: String(c), label: `${c}명` }))} onChange={(v) => void setCap(Number(v))} /></Ctl>
          <Ctl title="사회자 이름" help="배정 완료 알림톡에 이 이름이 나가요. 비워 두면 고객에게 배정 알림톡을 보내지 않아요.">
            {d.names.map((x) => <Field key={x.mc} label={x.mc}><SaveInput value={x.name} maxLength={20} placeholder="실명" onSave={(name) => act({ action: 'mcName', mc: x.mc, name }, { ok: `${x.mc} 이름을 저장했어요` })} /></Field>)}
          </Ctl>
          <Ctl title="사회자 선점 화면" help="사회자가 지원할 때 보는 화면이에요."><a className="ad3-wide" href={d.pageUrl} target="_blank" rel="noreferrer">새 창으로 열기</a></Ctl>
        </>
      ) : <Sk h={200} style={{ borderRadius: 16 }} />}
      detail={view.row && (
        <Detail id={view.id} title={`${view.row.name} 사회자`} onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} foot={m && tab === 'card' ? <div className="ad3-foot"><a className="main" href={m.cardUrl} target="_blank" rel="noreferrer">고객에게 보이는 카드 열기</a></div> : undefined}>
          {m ? <McBody m={m} tab={tab} setTab={setTab} /> : <DetailSkeleton />}
        </Detail>
      )}
    >
      <ErrorNote error={error} what="사회자를" onRetry={() => void reload()} />
      {people ? (
        <>
          <Stats
            loading={!data}
            items={[
              { label: '등록 사회자', value: data ? data.people.length : null, unit: '명' },
              { label: '누적 지원', value: total((x) => x.applied), unit: '회', help: '시연용 기준값에 실제 지원을 더한 숫자예요.' },
              { label: '누적 선정', value: total((x) => x.won), unit: '회', help: '시연용 기준값에 실제 배정을 더한 숫자예요.' },
              { label: '정산 대기', value: total((x) => x.pending.count), unit: '건', sub: data && `보낼 금액 ${won(total((x) => x.pending.amount))}` },
            ]}
          />
          <div className="ad3-listtop"><p className="n"><b>{num(list.rows.length)}</b>명</p></div>
          <Table list={list} cols={cols} getId={(x) => x.id} openId={view.id} onOpen={view.open} rowLabel={(x) => x.name} empty={{ title: '찾는 사회자가 없어요', action: '찾는 말 지우기', onAction: () => setUrl({ q: '' }) }} />
        </>
      ) : <Desk d={d} act={act} busy={busy} />}
    </Split>
  );
}
