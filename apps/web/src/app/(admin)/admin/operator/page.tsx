'use client';

import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from '../_components/adminDialog';
import { formatKstDateTime } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { opStatus, reactions, REACTION_LABEL, type OperatorProfile, type PostStatus, type RealStats } from '../_components/operatorAdmin';
import { Cell, DetailSkeleton, ErrorNote, failText, Foot, Hb, Info, num, PopMenu, Sec, Select, Stats, Tag, toastUndo, Who } from '../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch } from '../_components/ad3/controls';
import { AdminHeadActions } from '../_components/ad3/head';
import { useAdList, useAdOne, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcMore } from '../_components/ad3/icons';
import { AppPost, PostThumb } from '../_components/ad3/post';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';

/** 운영 콘텐츠 · 운영 글 — 운영 프로필로 쓴 웨딩숲 글(임시저장 · 예약 · 비공개 포함) */
interface OpRow {
  id: string; title: string; excerpt: string; status: PostStatus; isActive: boolean; publishAt: string | null; createdAt: string; updatedAt: string;
  group: { id: string | null; name: string | null; parentName: string | null }; profile: { id: string; nickname: string; avatarUrl: string | null } | null;
  image: string | null; imageCount: number; stats: RealStats; test: { likes: number; views: number } | null;
}
type Full = { id: string; title: string; content: string; imageUrls: string[] };
type Extra = { counts: Record<string, number>; test: boolean };
type Action = 'publish' | 'private' | 'unschedule';

const STATUS: Array<[string, string]> = [['all', '전체'], ['published', '게시됨'], ['scheduled', '예약'], ['draft', '임시저장'], ['private', '비공개']];
const DEFAULTS = { status: 'all', profile: '', q: '', open: '' };
const getId = (r: OpRow) => r.id;
const live = (r: OpRow) => r.status === 'published' && r.isActive;
const shownOnce = (r: OpRow) => r.status === 'published' || r.status === 'private';
const whenOf = (r: OpRow) => (r.status === 'scheduled' ? `${formatKstDateTime(r.publishAt)}에 올라가요` : r.status === 'draft' ? `${formatKstDateTime(r.updatedAt)} 저장` : formatKstDateTime(r.createdAt));
const patchPost = (id: string, body: Record<string, unknown>) => adminFetch('PATCH', `/api/v1/admin/operator/posts/${id}`, body);

export default function AdminOperatorPostsPage() {
  const router = useRouter();
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, profile, q } = url;
  const key = [status, profile, q].join('|');
  const list = useAdList<OpRow, Extra>({
    key,
    getId,
    limit: 20,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
      if (status !== 'all') sp.set('status', status);
      if (profile) sp.set('profileId', profile);
      if (q) sp.set('q', q);
      const d = await adminFetch('GET', `/api/v1/admin/operator/posts?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0, extra: { counts: d.counts || {}, test: !!d.testMetricsEnabled } };
    },
  });
  const view = useOpenRow(list, getId, link);
  const r = view.row;
  const full = useAdOne<Full>(r?.id, (id) => adminFetch('GET', `/api/v1/admin/operator/posts/${id}`, undefined, { cache: false }));
  const [profiles, setProfiles] = useState<OperatorProfile[]>([]);
  useEffect(() => { adminFetch('GET', '/api/v1/admin/operator/profiles', undefined, { cache: false }).then((d) => setProfiles(d.data || [])).catch(() => setProfiles([])); }, []);
  const [busy, setBusy] = useState<string | null>(null);

  const run = async (x: OpRow, action: Action) => {
    if (busy) return;
    const first = action === 'publish' && (x.status === 'draft' || x.status === 'scheduled');
    if (first && !(await adminConfirm({ title: '지금 게시할까요?', description: '앱 웨딩숲 피드 맨 위에 바로 올라가고 ‘운영팀’ 표시가 붙어요.', confirmText: '게시하기' }))) return;
    setBusy(x.id);
    try {
      await patchPost(x.id, { action });
      const redo = async (body: Record<string, unknown>) => { try { await patchPost(x.id, body); toast.success('되돌렸어요'); void list.refresh(); } catch (e) { toast.error(failText(e, '되돌리지 못했어요')); } };
      if (action === 'private') toastUndo('비공개로 바꿨어요', () => redo({ action: 'publish' }));
      else if (action === 'unschedule') toastUndo('예약을 취소했어요', () => redo({ action: 'schedule', publishAt: x.publishAt }));
      else if (x.status === 'private') toastUndo('다시 공개했어요', () => redo({ action: 'private' }));
      else toast.success(first ? '게시했어요' : '다시 보이게 했어요');
      await list.refresh();
    } catch (e) {
      toast.error(failText(e, '바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요'));
    } finally {
      setBusy(null);
    }
  };
  const main = (x: OpRow): [string, Action] => (live(x) ? ['비공개로 바꾸기', 'private'] : x.status === 'private' ? ['다시 공개하기', 'publish'] : x.status === 'published' ? ['다시 보이게 하기', 'publish'] : ['지금 게시하기', 'publish']);

  const counts = list.extra?.counts || {};
  const all = STATUS.slice(1).reduce((a, [k]) => a + (counts[k] || 0), 0);
  const { cols, control: colControl } = useCols<OpRow>('operator-posts', [
    {
      key: 'post', head: '글', sk: 'who', cell: (x) => (
        <div className="ad3-postcell">
          <PostThumb src={x.image} n={x.imageCount} />
          <div><span className="ad3-c1 b">{x.title}</span><span className="ad3-c2">{[x.group.name, x.excerpt].filter(Boolean).join(' · ')}</span><span className="ad3-only"><span className="ad3-c2 ad3-num"><Tag sm tone={opStatus(x)[1]}>{opStatus(x)[0]}</Tag> {whenOf(x)}</span></span></div>
        </div>
      ),
    },
    { key: 'status', head: '상태', w: 190, p: 2, sk: 'two', cell: (x) => <><Tag sm tone={opStatus(x)[1]}>{opStatus(x)[0]}</Tag><span className="ad3-c2 ad3-num">{whenOf(x)}</span></> },
    { key: 'profile', head: '운영 프로필', w: 170, p: 4, sk: 'who', cell: (x) => (x.profile ? <Who src={x.profile.avatarUrl} name={x.profile.nickname} size="sm" /> : '—') },
    { key: 'react', head: '반응', w: 140, p: 3, align: 'r', sk: 'two', cell: (x) => (shownOnce(x) ? <Cell main={<span className="ad3-num">좋아요 {num(x.stats.likes)} · 댓글 {num(x.stats.comments)}</span>} sub={<span className="ad3-num">조회 {num(x.stats.views)}{x.test ? ` · 테스트 +${num(x.test.views)}` : ''}</span>} /> : '—') },
    { key: 'do', head: '', name: '빠른 단추', w: 96, p: 5, align: 'r', sk: 'tag', cell: (x) => <Hb size="sm" tone={live(x) ? 'line' : 'blue'} disabled={!!busy} onClick={() => void run(x, main(x)[1])}>{live(x) ? '비공개로' : x.status === 'private' ? '다시 공개' : x.status === 'published' ? '다시 보이게' : '지금 게시'}</Hb> },
  ] satisfies Col<OpRow>[]);

  const pName = profiles.find((p) => p.id === profile)?.nickname;
  const reset = () => setUrl({ status: 'all', profile: '', q: '' });
  return (
    <>
      <AdminHeadActions><Link className="ad3-hb dark" href={`/admin/operator/posts/new${profile ? `?profile=${profile}` : ''}`}>글 쓰기</Link></AdminHeadActions>
      <Split
        viewKey={key}
        count={list.total}
        unit="개"
        onReset={reset}
        chips={[
          status !== 'all' && { key: 's', label: STATUS.find((x) => x[0] === status)?.[1], onClear: () => setUrl({ status: 'all' }) },
          profile && { key: 'p', label: pName || '운영 프로필', onClear: () => setUrl({ profile: '' }) },
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        ]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="제목 · 본문" /></Ctl>
            <Ctl title="상태"><CtlRows label="글 상태" value={status} options={STATUS.map(([value, label]) => ({ value, label, n: list.extra ? num(value === 'all' ? all : counts[value] || 0) : undefined }))} onChange={(v) => setUrl({ status: v })} /></Ctl>
            <Ctl title="운영 프로필" more={{ label: '관리', onClick: () => router.push('/admin/operator/profiles') }}>
              <Select value={profile} ariaLabel="운영 프로필" options={[{ value: '', label: '모든 프로필' }, ...profiles.map((p) => ({ value: p.id, label: `${p.nickname}${p.isActive ? '' : ' (쉬는 중)'}` }))]} onChange={(v) => setUrl({ profile: v })} />
            </Ctl>
            {colControl}
          </>
        }
        detail={r && (
          <Detail
            id={r.id}
            title="운영 글"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            actions={(r.status === 'scheduled' || live(r)) && (
              <PopMenu label="더 보기" items={[
                r.status === 'scheduled' && { key: 'un', label: '예약 취소하기', onClick: () => void run(r, 'unschedule') },
                live(r) && { key: 'app', label: '앱 화면으로 보기', onClick: () => window.open(`/community/${r.id}`, '_blank', 'noreferrer') },
              ]}
              ><IcMore size={18} /></PopMenu>
            )}
            foot={<Foot><Link href={`/admin/operator/posts/${r.id}`}>고치기</Link><button type="button" className="main" disabled={!!busy} onClick={() => void run(r, main(r)[1])}>{busy === r.id ? '바꾸는 중' : main(r)[0]}</button></Foot>}
          >
            {!live(r) && <p className={`ad3-note ${r.status === 'scheduled' ? '' : 'warn'}`} style={{ marginBottom: 14 }}>{r.status === 'scheduled' ? `${formatKstDateTime(r.publishAt)}에 저절로 올라가요` : r.status === 'draft' ? '임시저장한 글이라 앱에는 안 보여요' : '앱에서 빠져 있어요. 좋아요와 댓글은 그대로 남아 있어요'}</p>}
            {full.error ? <ErrorNote error={full.error} what="글을" onRetry={full.reload} /> : !full.data ? <DetailSkeleton /> : (
              <div className="ad3-app-box">
                <AppPost linkImages p={{ name: r.profile?.nickname || '운영팀', avatar: r.profile?.avatarUrl, role: '운영팀', bio: profiles.find((p) => p.id === r.profile?.id)?.bio, when: whenOf(r), title: full.data.title, content: full.data.content, images: full.data.imageUrls, group: r.group.name, likes: r.stats.likes, comments: r.stats.comments, views: r.stats.views }} />
              </div>
            )}
            {shownOnce(r) && (
              <Sec title="반응">
                <Info rows={[
                  ['좋아요', <span key="l" className="ad3-num">{num(r.stats.likes)}{reactions(r.stats.likesByType).length > 1 ? ` (${reactions(r.stats.likesByType).map(([t, n]) => `${REACTION_LABEL[t] || t} ${n}`).join(' · ')})` : ''}</span>],
                  ['댓글', `${num(r.stats.comments)}${r.stats.replies ? ` (답글 ${num(r.stats.replies)})` : ''}`],
                  ['조회', num(r.stats.views)],
                  ['테스트 수치', r.test && `좋아요 +${num(r.test.likes)} · 조회 +${num(r.test.views)}`],
                ]}
                />
              </Sec>
            )}
          </Detail>
        )}
      >
        <ErrorNote error={list.error} what="운영 글을" onRetry={list.reload} />
        <Stats
          loading={!list.extra}
          items={[
            { label: '게시한 글', value: counts.published || 0, unit: '개', help: "앱에 보이는 글이에요. 늘 '운영팀' 표시가 붙어요." },
            { label: '예약', value: counts.scheduled || 0, unit: '개', tone: counts.scheduled ? 'blue' : undefined, help: '정한 시각에서 1분 안에 저절로 올라가요.' },
            { label: '임시저장', value: counts.draft || 0, unit: '개' },
            { label: '운영 프로필', value: profiles.filter((p) => p.isActive).length, unit: '개' },
          ]}
        />
        <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>개</p></div>
        <Table
          list={list}
          cols={cols}
          getId={getId}
          openId={view.id}
          onOpen={view.open}
          isOff={(x) => !live(x)}
          rowLabel={(x) => `${x.title} ${opStatus(x)[0]}`}
          empty={status !== 'all' || profile || q ? { title: '여기에 맞는 글이 없어요', action: '모두 보기', onAction: reset } : { title: '아직 운영 글이 없어요', desc: '오른쪽 위 글 쓰기로 첫 글을 올려 보세요' }}
        />
        <More list={list} unit="개" />
      </Split>
    </>
  );
}
