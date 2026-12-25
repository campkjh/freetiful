'use client';

import { useEffect, useState } from 'react';
import { adminFetch } from '../_components/adminFetch';
import { formatKstDateTime } from '../_components/adminEvent';
import { ago, Author, CommunityStats, POST_KIND, PostDetail, renameIn, showIt, useCommunityNews, useNickModal, type CAuthor, type CGroup } from '../_components/communityAdmin';
import { Cell, ErrorNote, num, Select, Switch, Tag } from '../_components/ad3/bits';
import { Ctl, CtlRange, CtlRows, CtlSearch, CtlSeg, rangeText } from '../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { PostThumb } from '../_components/ad3/post';
import { Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';

/** 커뮤니티 · 글 — 웨딩숲 글을 찾아 보고 숨기거나 지운다(261004). 줄을 누르면 앱에 보이는 모양 그대로 */
interface PostRow {
  id: string; title: string; excerpt: string; type: string; isActive: boolean; createdAt: string;
  group: { id: string | null; name: string | null; parentName: string | null }; author: CAuthor;
  images: string[]; imageCount: number; likeCount: number; commentCount: number; viewCount: number; reportCount: number;
}
const STATUS: Array<[string, string]> = [['all', '전체'], ['visible', '보이는 글'], ['hidden', '숨긴 글'], ['reported', '신고된 글']];
const KIND: Array<[string, string]> = [['', '모두'], ['member', '회원'], ['operator', '운영팀']];
const DEFAULTS = { status: 'all', kind: '', group: '', q: '', from: '', to: '', open: '' };
const getId = (r: PostRow) => r.id;

export default function AdminCommunityPostsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, kind, group, q, from, to } = url;
  const key = [status, kind, group, q, from, to].join('|');
  const list = useAdList<PostRow>({
    key,
    getId,
    limit: 20,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
      if (q) sp.set('q', q);
      if (status !== 'all') sp.set('status', status);
      if (group) sp.set('groupId', group);
      if (kind) sp.set('kind', kind);
      if (from) sp.set('startDate', from);
      if (to) sp.set('endDate', to);
      const d = await adminFetch('GET', `/api/v1/admin/community/posts?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link, true);
  const nick = useNickModal();
  const [groups, setGroups] = useState<CGroup[]>([]);
  useEffect(() => { adminFetch('GET', '/api/v1/admin/community/groups').then((d: { data: CGroup[] }) => setGroups(d.data || [])).catch(() => setGroups([])); }, []);

  useCommunityNews((n) => {
    if (n.kind === 'post') { if (n.on === null) list.remove(n.id); else { const on = n.on; list.patch(n.id, (r) => ({ ...r, isActive: on, reportCount: on ? r.reportCount : 0 })); } }
    if (n.kind === 'nick') list.setRows((rows) => renameIn(rows, n.id, n.nickname));
  });

  const { cols, control: colControl } = useCols<PostRow>('community-posts', [
    {
      key: 'post', head: '글', sk: 'who', cell: (r) => (
        <div className="ad3-postcell">
          <PostThumb src={r.images[0]} n={r.imageCount} />
          <div>
            <span className="ad3-c1 b">{r.title}</span>
            <span className="ad3-c2">{[r.group.name, POST_KIND[r.type], r.excerpt].filter(Boolean).join(' · ')}</span>
            <span className="ad3-only"><span className="ad3-c2">{r.author.nickname} · {ago(r.createdAt)}</span></span>
          </div>
          {r.reportCount > 0 && <Tag sm tone="red">신고 {r.reportCount}</Tag>}
        </div>
      ),
    },
    { key: 'author', head: '쓴 사람', w: 200, p: 3, sk: 'who', cell: (r) => <Author a={r.author} onRename={nick.open} /> },
    { key: 'react', head: '반응', w: 132, p: 4, align: 'r', sk: 'two', cell: (r) => <Cell main={<span className="ad3-num">좋아요 {num(r.likeCount)} · 댓글 {num(r.commentCount)}</span>} sub={<span className="ad3-num">조회 {num(r.viewCount)}</span>} /> },
    { key: 'at', head: '쓴 때', w: 116, p: 2, align: 'r', sk: 'two', cell: (r) => <Cell main={<span className="ad3-num">{formatKstDateTime(r.createdAt)}</span>} sub={ago(r.createdAt)} /> },
    { key: 'on', head: '보이기', w: 78, align: 'r', help: '끄면 앱에서 바로 사라져요. 걸려 있던 신고도 함께 처리돼요.', sk: 'tag', cell: (r) => <Switch on={r.isActive} label={`${r.title} 보이기`} onChange={(v) => void showIt('post', r.id, v, { reports: r.reportCount })} /> },
  ] satisfies Col<PostRow>[]);

  const groupName = groups.flatMap((g) => [{ id: g.id, name: g.name }, ...g.children]).find((g) => g.id === group)?.name;
  const filtered = status !== 'all' || !!kind || !!group || !!q || !!from || !!to;
  const reset = () => setUrl({ ...DEFAULTS, open: url.open });
  return (
    <Split
      viewKey={key}
      count={list.total}
      unit="개"
      onReset={reset}
      chips={[
        status !== 'all' && { key: 's', label: STATUS.find((x) => x[0] === status)?.[1], onClear: () => setUrl({ status: 'all' }) },
        kind && { key: 'k', label: `${KIND.find((x) => x[0] === kind)?.[1]} 글`, onClear: () => setUrl({ kind: '' }) },
        group && { key: 'g', label: groupName || '카테고리', onClear: () => setUrl({ group: '' }) },
        (from || to) && { key: 'd', label: rangeText({ from, to }), onClear: () => setUrl({ from: '', to: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="제목 · 내용" /></Ctl>
          <Ctl title="상태"><CtlRows label="글 상태" value={status} options={STATUS.map(([value, label]) => ({ value, label }))} onChange={(v) => setUrl({ status: v })} /></Ctl>
          <Ctl title="쓴 사람"><CtlSeg label="쓴 사람" value={kind} options={KIND.map(([value, label]) => ({ value, label }))} onChange={(v) => setUrl({ kind: v })} /></Ctl>
          <Ctl title="카테고리">
            <Select value={group} ariaLabel="카테고리" options={[{ value: '', label: '모든 카테고리' }, ...groups.flatMap((g) => [{ value: g.id, label: `${g.name} 전체` }, ...g.children.map((c) => ({ value: c.id, label: `　${c.name}` }))])]} onChange={(v) => setUrl({ group: v })} />
          </Ctl>
          <Ctl title="쓴 날"><CtlRange value={{ from, to }} onChange={(v) => setUrl(v)} /></Ctl>
          {colControl}
        </>
      }
      detailWidth={460}
      detail={view.id && <PostDetail rowId={view.id} postId={view.id} onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} onRename={nick.open} />}
    >
      <ErrorNote error={list.error} what="글을" onRetry={list.reload} />
      <CommunityStats />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>개</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        isOff={(r) => !r.isActive}
        rowLabel={(r) => `${r.title} ${r.author.nickname}`}
        empty={filtered ? { title: '여기에 맞는 글이 없어요', desc: '거르기를 풀면 모두 볼 수 있어요', action: '모두 보기', onAction: reset } : { title: '아직 글이 없어요' }}
      />
      <More list={list} unit="개" />
      {nick.modal}
    </Split>
  );
}
