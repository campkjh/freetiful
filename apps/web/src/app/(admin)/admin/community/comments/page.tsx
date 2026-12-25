'use client';

import { adminFetch } from '../../_components/adminFetch';
import { formatKstDateTime } from '../../_components/adminEvent';
import { ago, Author, CommunityStats, PostDetail, renameIn, showIt, useCommunityNews, useNickModal, type CAuthor } from '../../_components/communityAdmin';
import { Cell, ErrorNote, num, Switch, Tag } from '../../_components/ad3/bits';
import { Ctl, CtlRange, CtlRows, CtlSearch, rangeText } from '../../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Split } from '../../_components/ad3/split';
import { More, Table, useCols, type Col } from '../../_components/ad3/table';

/** 커뮤니티 · 댓글 — 최근 댓글부터. 줄을 누르면 원글이 열리고 그 댓글을 짚어 준다 */
interface CommentRow {
  id: string; content: string; isReply: boolean; isActive: boolean; createdAt: string;
  post: { id: string; title: string; isActive: boolean }; author: CAuthor; likeCount: number; reportCount: number;
}
const STATUS: Array<[string, string]> = [['all', '전체'], ['visible', '보이는 댓글'], ['hidden', '숨긴 댓글'], ['reported', '신고된 댓글']];
const DEFAULTS = { status: 'all', q: '', from: '', to: '', open: '' };
const getId = (r: CommentRow) => r.id;

export default function AdminCommunityCommentsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q, from, to } = url;
  const key = [status, q, from, to].join('|');
  const list = useAdList<CommentRow>({
    key,
    getId,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
      if (q) sp.set('q', q);
      if (status !== 'all') sp.set('status', status);
      if (from) sp.set('startDate', from);
      if (to) sp.set('endDate', to);
      const d = await adminFetch('GET', `/api/v1/admin/community/comments?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link);
  const nick = useNickModal();
  useCommunityNews((n) => {
    if (n.kind === 'comment') list.patch(n.id, (r) => ({ ...r, isActive: n.on, reportCount: n.on ? r.reportCount : 0 }));
    if (n.kind === 'nick') list.setRows((rows) => renameIn(rows, n.id, n.nickname));
    if (n.kind === 'post') { if (n.on === null) void list.refresh(); else { const on = n.on; list.setRows((rows) => rows.map((r) => (r.post.id === n.id ? { ...r, post: { ...r.post, isActive: on } } : r))); } }
  });

  const { cols, control: colControl } = useCols<CommentRow>('community-comments', [
    {
      key: 'text', head: '댓글', sk: 'two', cell: (r) => (
        <>
          <span className="ad3-c1 wrap2">{r.isReply && <Tag sm>답글</Tag>} {r.content}{r.reportCount > 0 && <> <Tag sm tone="red">신고 {r.reportCount}</Tag></>}</span>
          <span className="ad3-c2">{r.post.title}{!r.post.isActive && ' · 숨긴 글'}{r.likeCount > 0 && ` · 좋아요 ${num(r.likeCount)}`}</span>
          <span className="ad3-only"><span className="ad3-c2">{r.author.nickname} · {ago(r.createdAt)}</span></span>
        </>
      ),
    },
    { key: 'author', head: '쓴 사람', w: 210, p: 3, sk: 'who', cell: (r) => <Author a={r.author} onRename={nick.open} /> },
    { key: 'at', head: '쓴 때', w: 134, p: 2, align: 'r', sk: 'two', cell: (r) => <Cell main={<span className="ad3-num">{formatKstDateTime(r.createdAt)}</span>} sub={ago(r.createdAt)} /> },
    { key: 'on', head: '보이기', w: 78, align: 'r', help: '끄면 앱에서 이 댓글만 사라져요. 걸려 있던 신고도 함께 처리돼요.', sk: 'tag', cell: (r) => <Switch on={r.isActive} label="댓글 보이기" onChange={(v) => void showIt('comment', r.id, v, { reports: r.reportCount })} /> },
  ] satisfies Col<CommentRow>[]);

  const filtered = status !== 'all' || !!q || !!from || !!to;
  const reset = () => setUrl({ ...DEFAULTS, open: url.open });
  return (
    <Split
      viewKey={key}
      count={list.total}
      unit="개"
      onReset={reset}
      chips={[
        status !== 'all' && { key: 's', label: STATUS.find((x) => x[0] === status)?.[1], onClear: () => setUrl({ status: 'all' }) },
        (from || to) && { key: 'd', label: rangeText({ from, to }), onClear: () => setUrl({ from: '', to: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="댓글 내용" /></Ctl>
          <Ctl title="상태"><CtlRows label="댓글 상태" value={status} options={STATUS.map(([value, label]) => ({ value, label }))} onChange={(v) => setUrl({ status: v })} /></Ctl>
          <Ctl title="쓴 날"><CtlRange value={{ from, to }} onChange={(v) => setUrl(v)} /></Ctl>
          {colControl}
        </>
      }
      detailWidth={460}
      detail={view.row && <PostDetail rowId={view.row.id} postId={view.row.post.id} focus={view.row.id} title="댓글이 달린 글" onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} onRename={nick.open} />}
    >
      <ErrorNote error={list.error} what="댓글을" onRetry={list.reload} />
      <CommunityStats />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>개</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        isOff={(r) => !r.isActive}
        rowLabel={(r) => `${r.author.nickname} ${r.content}`}
        empty={filtered ? { title: '여기에 맞는 댓글이 없어요', desc: '거르기를 풀면 모두 볼 수 있어요', action: '모두 보기', onAction: reset } : { title: '아직 댓글이 없어요' }}
      />
      <More list={list} unit="개" />
      {nick.modal}
    </Split>
  );
}
