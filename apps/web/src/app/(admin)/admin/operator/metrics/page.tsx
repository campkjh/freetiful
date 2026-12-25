'use client';

import Link from 'next/link';
import { useEffect, useState } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from '../../_components/adminDialog';
import { formatKstDateTime, formatYmd, kstYmd } from '../../_components/adminEvent';
import { adminFetch } from '../../_components/adminFetch';
import { ENV_LABEL, opStatus, reactions, REACTION_LABEL, useOperatorEnv, type RealStats } from '../../_components/operatorAdmin';
import { Cell, ErrorNote, failText, Field, Foot, Hb, Info, Input, num, Sec, Stats, Tag } from '../../_components/ad3/bits';
import { Ctl, CtlSearch, CtlSeg, CtlWide } from '../../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Detail, Split } from '../../_components/ad3/split';
import { More, Table, useCols, type Col } from '../../_components/ad3/table';

/** 운영 콘텐츠 · 반응 수치 — 글마다 실제 반응 · 조회수 보정(줄이기만, 까닭 필수) · 테스트 수치(개발·스테이징 서버만) */
interface MetricRow {
  id: string; title: string; status: string; isActive: boolean; createdAt: string; groupName: string | null; isOperator: boolean; authorName: string | null;
  stats: RealStats; test: { likes: number; views: number } | null; lastCorrection: { at: string; reason: string | null } | null;
}
const DEFAULTS = { kind: 'operator', q: '', open: '' };
const getId = (r: MetricRow) => r.id;
const digits = (v: string) => v.replace(/\D/g, '').slice(0, 9);

function MetricDetail({ r, env, onClose, onPrev, onNext, onDone }: { r: MetricRow; env: { appEnv: string; testMetricsEnabled: boolean } | null; onClose: () => void; onPrev: (() => void) | null; onNext: (() => void) | null; onDone: () => void }) {
  const [views, setViews] = useState('');
  const [reason, setReason] = useState('');
  const [test, setTest] = useState({ likes: '', views: '' });
  const [busy, setBusy] = useState(false);
  useEffect(() => { setViews(''); setReason(''); setTest({ likes: r.test ? String(r.test.likes) : '', views: r.test ? String(r.test.views) : '' }); }, [r.id, r.test]);

  const next = views === '' ? null : Number(views);
  const cut = next == null ? 0 : r.stats.views - next;
  const ok = next != null && cut > 0 && reason.trim().length >= 5;
  const job = async (fn: () => Promise<unknown>, done: string, fail: string) => {
    if (busy) return;
    setBusy(true);
    try { await fn(); toast.success(done); onDone(); } catch (e) { toast.error((e as { response?: { status?: number } })?.response?.status === 404 ? '이 서버에서는 테스트 수치를 쓸 수 없어요' : failText(e, fail), { duration: 6000 }); } finally { setBusy(false); }
  };
  const fix = async () => {
    if (!ok) return;
    if (!(await adminConfirm({ title: `조회수를 ${num(next)}으로 바꿀까요?`, description: `지금 ${num(r.stats.views)}에서 ${num(cut)}만큼 줄어요. 되돌릴 수 없고 변경 이력에 까닭과 함께 남아요.`, confirmText: '바꾸기' }))) return;
    await job(() => adminFetch('PATCH', `/api/v1/admin/operator/metrics/${r.id}/views`, { value: next, reason: reason.trim() }), '조회수를 고쳤어요', '고치지 못했어요');
    setViews('');
    setReason('');
  };
  const by = reactions(r.stats.likesByType);
  return (
    <Detail
      id={r.id}
      title="반응 수치"
      onClose={onClose}
      onPrev={onPrev}
      onNext={onNext}
      foot={<Foot><Link href={r.isOperator ? `/admin/operator/posts/${r.id}` : `/admin/community?open=${r.id}`}>글 보기</Link><button type="button" className="main" disabled={!ok || busy} onClick={() => void fix()}>조회수 고치기</button></Foot>}
    >
      <div className="ad3-hero"><div><p className="ad3-hero-t">{r.title}</p><p className="ad3-hero-s">{[r.authorName, r.groupName, formatKstDateTime(r.createdAt)].filter(Boolean).join(' · ')}</p></div><Tag tone={opStatus(r)[1]}>{opStatus(r)[0]}</Tag></div>
      <Stats items={[
        { label: '좋아요', value: r.stats.likes, sub: r.test?.likes ? `테스트 +${num(r.test.likes)}` : undefined },
        { label: '댓글', value: r.stats.comments, sub: r.stats.replies ? `답글 ${num(r.stats.replies)}` : undefined },
        { label: '조회', value: next != null && cut > 0 ? next : r.stats.views, tone: next != null && cut > 0 ? 'blue' : undefined, sub: next != null && cut > 0 ? `${num(cut)} 줄어요` : r.test?.views ? `테스트 +${num(r.test.views)}` : undefined },
      ]}
      />
      {by.length > 0 && (
        <Sec title="좋아요 종류">
          <div className="ad3-poll">{by.map(([t, n]) => { const pct = Math.round((n / Math.max(1, r.stats.likes)) * 100); return <div key={t}><i style={{ width: `${pct}%` }} aria-hidden="true" /><span>{REACTION_LABEL[t] || t}</span><b>{pct}%</b><small>{num(n)}</small></div>; })}</div>
        </Sec>
      )}
      <Sec title="조회수 고치기" help="같은 사람이나 봇이 여러 번 센 조회를 빼는 용도예요. 늘리는 건 할 수 없어요.">
        {r.stats.views === 0 ? <p className="ad3-c2" style={{ margin: 0 }}>조회수가 0이라 줄일 게 없어요</p> : (
          <>
            <Field label="바꿀 조회수"><Input inputMode="numeric" value={views} placeholder={String(r.stats.views)} bad={next != null && cut <= 0} onChange={(e) => setViews(digits(e.target.value))} /></Field>
            {next != null && cut <= 0 && <p className="ad3-c2" style={{ margin: '6px 0 16px', color: 'var(--a-red)' }}>지금보다 작은 숫자만 쓸 수 있어요</p>}
            <Field label="까닭" count={`${reason.trim().length}/200`} required help="5자 이상 써 주세요. 변경 이력에 남아요."><Input value={reason} maxLength={200} placeholder="예: 새로고침으로 겹쳐 센 12건" onChange={(e) => setReason(e.target.value)} /></Field>
          </>
        )}
        {r.lastCorrection && <Info rows={[['지난번에 고친 때', formatKstDateTime(r.lastCorrection.at)], ['그때 까닭', r.lastCorrection.reason]]} />}
      </Sec>
      {env?.testMetricsEnabled && (
        <Sec title="테스트 수치" help={`${ENV_LABEL[env.appEnv] || env.appEnv} 서버에서만 쓸 수 있어요. 실제 수치는 그대로 두고 이 서버의 앱 화면 숫자에만 더해져요. 인기순과 통계에는 안 들어가요.`}>
          <div className="ad3-form two">
            <Field label="좋아요"><Input inputMode="numeric" value={test.likes} placeholder="0" onChange={(e) => setTest({ ...test, likes: digits(e.target.value) })} /></Field>
            <Field label="조회"><Input inputMode="numeric" value={test.views} placeholder="0" onChange={(e) => setTest({ ...test, views: digits(e.target.value) })} /></Field>
          </div>
          <div className="ad3-acts">
            <Hb tone="blue" disabled={busy} onClick={() => void job(() => adminFetch('PUT', `/api/v1/admin/test-metrics/${r.id}`, { likes: Number(test.likes || 0), views: Number(test.views || 0) }), '테스트 수치를 넣었어요', '넣지 못했어요')}>테스트 수치 넣기</Hb>
            {r.test && <Hb disabled={busy} onClick={() => void job(() => adminFetch('DELETE', `/api/v1/admin/test-metrics/${r.id}`), '테스트 수치를 지웠어요', '지우지 못했어요')}>지우기</Hb>}
          </div>
        </Sec>
      )}
    </Detail>
  );
}

export default function AdminOperatorMetricsPage() {
  const env = useOperatorEnv();
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { kind, q } = url;
  const list = useAdList<MetricRow>({
    key: `${kind}|${q}`,
    getId,
    limit: 20,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit), kind });
      if (q) sp.set('q', q);
      const d = await adminFetch('GET', `/api/v1/admin/operator/metrics?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link);
  const testOn = !!env?.testMetricsEnabled;

  const resetAll = async () => {
    if (!(await adminConfirm({ title: '테스트 수치를 모두 지울까요?', description: '이 서버에 넣은 테스트 좋아요와 조회수가 모두 사라져요. 실제 수치는 그대로예요.', confirmText: '모두 지우기' }))) return;
    try { const r = await adminFetch('POST', '/api/v1/admin/test-metrics/reset-all'); toast.success(`글 ${num(r.deleted)}개의 테스트 수치를 지웠어요`); void list.refresh(); } catch (e) { toast.error(failText(e, '지우지 못했어요')); }
  };

  const { cols, control: colControl } = useCols<MetricRow>('operator-metrics', [
    { key: 'post', head: '글', sk: 'two', cell: (r) => <Cell bold main={r.title} sub={[r.authorName, r.groupName, formatYmd(kstYmd(r.createdAt))].filter(Boolean).join(' · ')} sm={<span className="ad3-num">좋아요 {num(r.stats.likes)} · 댓글 {num(r.stats.comments)}</span>} /> },
    { key: 'status', head: '상태', w: 104, p: 3, sk: 'tag', cell: (r) => <Tag sm tone={opStatus(r)[1]}>{opStatus(r)[0]}</Tag> },
    { key: 'likes', head: '좋아요', w: 90, p: 2, align: 'r', cell: (r) => <Cell main={<span className="ad3-num">{num(r.stats.likes)}</span>} sub={r.test?.likes ? `+${num(r.test.likes)}` : undefined} /> },
    { key: 'comments', head: '댓글', w: 90, p: 2, align: 'r', cell: (r) => <Cell main={<span className="ad3-num">{num(r.stats.comments)}</span>} sub={r.stats.replies ? `답글 ${num(r.stats.replies)}` : undefined} /> },
    { key: 'views', head: '조회', w: 110, align: 'r', cell: (r) => <Cell main={<span className="ad3-num">{num(r.stats.views)}</span>} sub={r.test?.views ? `+${num(r.test.views)}` : r.lastCorrection ? '고친 적 있음' : undefined} /> },
  ] satisfies Col<MetricRow>[]);

  return (
    <Split
      viewKey={`${kind}|${q}`}
      count={list.total}
      unit="개"
      onReset={() => setUrl({ kind: 'operator', q: '' })}
      chips={[
        kind !== 'operator' && { key: 'k', label: '모든 글', onClear: () => setUrl({ kind: 'operator' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="볼 글"><CtlSeg label="볼 글" value={kind} options={[{ value: 'operator', label: '운영 글' }, { value: 'all', label: '모든 글' }]} onChange={(v) => setUrl({ kind: v })} /></Ctl>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="제목 · 본문" /></Ctl>
          {colControl}
          {testOn && <Ctl title="테스트 수치" help="이 서버의 앱 화면 숫자에만 더해지는 값이에요."><CtlWide onClick={() => void resetAll()}>모두 지우기</CtlWide></Ctl>}
        </>
      }
      detail={view.row && <MetricDetail r={view.row} env={env} onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} onDone={() => void list.refresh()} />}
    >
      <ErrorNote error={list.error} what="반응 수치를" onRetry={list.reload} />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>개</p>{testOn && <span className="r"><Tag tone="orange">{ENV_LABEL[env?.appEnv || ''] || env?.appEnv} 서버</Tag></span>}</div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        isOff={(r) => !(r.status === 'published' && r.isActive)}
        rowLabel={(r) => `${r.title} 조회 ${r.stats.views}`}
        empty={q ? { title: '찾는 글이 없어요', action: '모두 보기', onAction: () => setUrl({ q: '' }) } : { title: '아직 게시한 글이 없어요' }}
      />
      <More list={list} unit="개" />
    </Split>
  );
}
