'use client';

import { useState } from 'react';
import toast from 'react-hot-toast';
import { adminFetch } from '../../_components/adminFetch';
import { ago, Author, CommunityStats, PostDetail, renameIn, REPORT_STATUS, ReportLine, tellSaved, useCommunityNews, useNickModal, type CAuthor } from '../../_components/communityAdmin';
import { Cell, ErrorNote, failText, Foot, Hb, num, Tag } from '../../_components/ad3/bits';
import { Ctl, CtlRows } from '../../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Split } from '../../_components/ad3/split';
import { More, Table, useCols, type Col } from '../../_components/ad3/table';

/** 커뮤니티 · 신고 — 숨기기(대상 숨김 + 같은 대상 신고 함께 처리) / 그대로 두기. 처리하면 다음 신고로 넘어간다 */
interface ReportRow {
  id: string; targetType: 'post' | 'comment'; reason: string; detail: string | null; status: string; createdAt: string; reporter: string; postId: string | null;
  post: { id: string; title: string; isActive: boolean } | null; comment: { id: string; content: string; isActive: boolean } | null;
  targetAuthor: CAuthor | null; targetActive: boolean | null; sameTargetPending: number;
}
/** 주소에 남기는 값 → 서버 값 · 이름 */
const STATUS: Array<{ value: string; server: string; label: string }> = [
  { value: 'wait', server: '접수', label: '처리 대기' }, { value: 'hidden', server: '처리', label: '숨긴 것' }, { value: 'kept', server: '기각', label: '그대로 둔 것' }, { value: 'all', server: 'all', label: '전체' },
];
const DEFAULTS = { status: 'wait', open: '' };
const getId = (r: ReportRow) => r.id;
const what = (r: ReportRow) => (r.targetType === 'comment' ? '댓글' : '글');
const targetOf = (r: ReportRow) => (r.targetType === 'comment' ? r.comment?.id : r.post?.id) || r.id;
const textOf = (r: ReportRow) => (r.targetType === 'comment' ? r.comment?.content || '지워진 댓글' : r.post?.title || '지워진 글');

export default function AdminCommunityReportsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status } = url;
  const list = useAdList<ReportRow>({
    key: status,
    getId,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit), status: STATUS.find((s) => s.value === status)?.server || '접수' });
      const d = await adminFetch('GET', `/api/v1/admin/community/reports?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link);
  const nick = useNickModal();
  const [busy, setBusy] = useState<string | null>(null);
  useCommunityNews((n) => {
    if (n.kind === 'nick') list.setRows((rows) => renameIn(rows, n.id, n.nickname));
    if ((n.kind === 'post' && n.on !== null) || n.kind === 'comment') list.setRows((rows) => rows.map((r) => (r.targetType === n.kind && targetOf(r) === n.id ? { ...r, targetActive: n.on } : r)));
    if (n.kind === 'post' && n.on === null) void list.refresh();
  });

  const resolve = async (r: ReportRow, action: 'hide' | 'dismiss') => {
    if (busy) return;
    setBusy(r.id);
    const same = (x: ReportRow) => x.targetType === r.targetType && targetOf(x) === targetOf(r);
    try {
      await adminFetch('PATCH', `/api/v1/admin/community/reports/${r.id}`, { action });
      const n = list.rows.filter((x) => same(x) && x.status === '접수').length;
      toast.success(`${action === 'hide' ? `${what(r)}을 숨겼어요` : '그대로 뒀어요'}${n > 1 ? `. 같은 신고 ${n}건도 함께 처리했어요` : ''}`);
      if (status === 'wait') {
        // 이어서 다음 신고 — 처리한 줄은 목록에서 빠진다
        const at = list.rows.findIndex((x) => x.id === r.id);
        const next = [...list.rows.slice(at + 1), ...list.rows.slice(0, at)].find((x) => !same(x));
        if (view.id) { if (next) view.open(next); else view.close(); }
        list.remove(list.rows.filter(same).map(getId));
      } else {
        list.setRows((rows) => rows.map((x) => (same(x) ? { ...x, status: action === 'hide' ? '처리' : '기각', targetActive: action === 'hide' ? false : x.targetActive } : x)));
      }
      tellSaved();
      void list.refresh();
    } catch (e) {
      toast.error(failText(e, '처리하지 못했어요. 잠시 뒤 다시 눌러 주세요'));
    } finally {
      setBusy(null);
    }
  };

  const { cols, control: colControl } = useCols<ReportRow>('community-reports', [
    {
      key: 'target', head: '신고된 것', sk: 'two', cell: (r) => (
        <>
          <span className="ad3-c1 wrap2">{textOf(r)}</span>
          <span className="ad3-c2">{[what(r), r.targetType === 'comment' && r.post?.title, r.targetAuthor == null ? '지워짐' : r.targetActive === false && '숨김'].filter(Boolean).join(' · ')}</span>
          <span className="ad3-only"><span className="ad3-c2">{r.reason} · {ago(r.createdAt)}</span></span>
        </>
      ),
    },
    { key: 'why', head: '까닭', w: 190, p: 2, sk: 'two', cell: (r) => <><Tag sm tone={r.status === '접수' ? 'red' : 'gray'}>{r.reason}</Tag>{r.sameTargetPending > 1 && <Tag sm tone="orange">{r.sameTargetPending}건</Tag>}<span className="ad3-c2" title={r.detail || undefined}>{r.detail || '자세한 말은 없어요'}</span></> },
    { key: 'author', head: '쓴 사람', w: 190, p: 4, sk: 'who', cell: (r) => (r.targetAuthor ? <Author a={r.targetAuthor} onRename={nick.open} /> : '—') },
    { key: 'by', head: '신고한 사람', w: 110, p: 5, align: 'r', sk: 'two', cell: (r) => <Cell main={r.reporter} sub={ago(r.createdAt)} /> },
    {
      key: 'do', head: '처리', name: '처리 단추', w: 156, p: 3, align: 'r', sk: 'one', cell: (r) => (r.status !== '접수' ? <Tag sm>{REPORT_STATUS[r.status]?.[0] || r.status}</Tag> : (
        <span className="ad3-acts r">
          <Hb size="sm" tone="blue" disabled={!!busy || r.targetAuthor == null || r.targetActive === false} onClick={() => void resolve(r, 'hide')}>숨기기</Hb>
          <Hb size="sm" tone="line" disabled={!!busy} onClick={() => void resolve(r, 'dismiss')}>그대로 두기</Hb>
        </span>
      )),
    },
  ] satisfies Col<ReportRow>[]);

  const r = view.row;
  return (
    <Split
      viewKey={status}
      count={list.total}
      onReset={() => setUrl({ status: 'wait' })}
      chips={[{ key: 's', label: STATUS.find((s) => s.value === status)?.label, onClear: status === 'wait' ? undefined : () => setUrl({ status: 'wait' }) }]}
      controls={
        <>
          <Ctl title="상태" help="글이나 댓글을 숨기면 거기에 걸린 신고가 모두 함께 처리돼요."><CtlRows label="신고 상태" value={status} options={STATUS.map(({ value, label }) => ({ value, label, n: value === status && !list.loading ? num(list.total) : undefined }))} onChange={(v) => setUrl({ status: v })} /></Ctl>
          {colControl}
        </>
      }
      detailWidth={460}
      detail={r && (
        <PostDetail
          rowId={r.id}
          postId={r.post?.id}
          focus={r.targetType === 'comment' ? r.comment?.id : null}
          title={`신고된 ${what(r)}`}
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          onRename={nick.open}
          top={
            <div style={{ marginBottom: 20 }}>
              <ReportLine r={r} />
              {r.sameTargetPending > 1 && <p className="ad3-note warn" style={{ marginTop: 10 }}>같은 {what(r)}에 신고가 {r.sameTargetPending}건 쌓였어요</p>}
            </div>
          }
          foot={r.status === '접수' ? (
            <Foot>
              <button type="button" disabled={!!busy} onClick={() => void resolve(r, 'dismiss')}>그대로 두기</button>
              <button type="button" className="main" disabled={!!busy || r.targetAuthor == null || r.targetActive === false} onClick={() => void resolve(r, 'hide')}>{busy === r.id ? '처리하는 중' : `${what(r)} 숨기기`}</button>
            </Foot>
          ) : undefined}
        />
      )}
    >
      <ErrorNote error={list.error} what="신고를" onRetry={list.reload} />
      <CommunityStats />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>건</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${what(x)} 신고 ${x.reason} ${textOf(x)}`}
        empty={status === 'wait' ? { title: '처리할 신고가 없어요', desc: '새 신고가 오면 여기에 쌓여요', action: '지난 신고 보기', onAction: () => setUrl({ status: 'all' }) } : { title: '신고가 없어요' }}
      />
      <More list={list} />
      {nick.modal}
    </Split>
  );
}
