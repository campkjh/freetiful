'use client';

import Link from 'next/link';
import { adminFetch } from '../../_components/adminFetch';
import { formatKstDateTime } from '../../_components/adminEvent';
import { ago, CommunityStats, NICK_SOURCE, roleText, useCommunityNews, useNickForm, type NickSource } from '../../_components/communityAdmin';
import { Cell, ErrorNote, Info, num, Sec, Tag, Who } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch } from '../../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Detail, Split } from '../../_components/ad3/split';
import { More, Table, useCols, type Col } from '../../_components/ad3/table';

/** 커뮤니티 · 닉네임 — 웨딩숲에 보이는 이름을 훑어보고, 줄을 누르면 오른쪽에서 바로 바꾼다(261004) */
interface MemberRow {
  userId: string; nickname: string; autoNickname: string; source: NickSource; realName: string | null; role: string; avatar: string | null;
  posts: number; comments: number; lastActiveAt: string | null; changedAt: string | null;
}
const SOURCES: NickSource[] = ['custom', 'admin', 'auto', 'name'];
const DEFAULTS = { source: '', q: '', open: '' };
const getId = (r: MemberRow) => r.userId;

function MemberDetail({ r, onClose, onPrev, onNext }: { r: MemberRow; onClose: () => void; onPrev: (() => void) | null; onNext: (() => void) | null }) {
  const f = useNickForm(r.userId);
  return (
    <Detail id={r.userId} title="닉네임 바꾸기" onClose={onClose} onPrev={onPrev} onNext={onNext} foot={f.foot}>
      {f.body}
      <Sec title="이 회원">
        <Info rows={[
          ['실제 이름', r.realName], ['구분', roleText(r.role)], ['쓴 글', `${num(r.posts)}개`], ['쓴 댓글', `${num(r.comments)}개`],
          ['최근 활동', r.lastActiveAt && ago(r.lastActiveAt)], ['자동 닉네임', r.autoNickname], ['관리자가 바꾼 때', r.source === 'admin' && r.changedAt && formatKstDateTime(r.changedAt)],
        ]}
        />
        <Link className="ad3-hb" style={{ marginTop: 10 }} href={`/admin/users?open=${r.userId}`}>회원 정보 보기</Link>
      </Sec>
    </Detail>
  );
}

export default function AdminCommunityMembersPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { source, q } = url;
  const key = [source, q].join('|');
  const list = useAdList<MemberRow, Record<string, number>>({
    key,
    getId,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
      if (q) sp.set('q', q);
      if (source) sp.set('source', source);
      const d = await adminFetch('GET', `/api/v1/admin/community/members?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0, extra: d.counts || {} };
    },
  });
  const view = useOpenRow(list, getId, link);
  // 이름을 바꾸면 종류(직접 · 관리자)도 함께 달라진다 — 줄은 바로, 나머지는 조용히 다시
  useCommunityNews((n) => { if (n.kind === 'nick') { list.patch(n.id, { nickname: n.nickname }); void list.refresh(); } });

  const counts = list.extra || {};
  const all = Object.values(counts).reduce((a, b) => a + b, 0);
  const { cols, control: colControl } = useCols<MemberRow>('community-members', [
    { key: 'nick', head: '웨딩숲 닉네임', sk: 'who', cell: (r) => <Who src={r.avatar} name={r.nickname} sub={r.source === 'custom' || r.source === 'admin' ? `원래 ${r.autoNickname}` : r.realName || ''} /> },
    { key: 'source', head: '종류', w: 130, sk: 'tag', cell: (r) => <Tag sm tone={NICK_SOURCE[r.source]?.[1]}>{NICK_SOURCE[r.source]?.[0]}</Tag> },
    { key: 'real', head: '실제 계정', w: 150, p: 3, sk: 'two', cell: (r) => <Cell main={r.realName || '—'} sub={roleText(r.role)} /> },
    { key: 'act', head: '활동', w: 150, p: 2, align: 'r', sk: 'two', cell: (r) => <Cell main={<span className="ad3-num">글 {num(r.posts)} · 댓글 {num(r.comments)}</span>} sub={r.lastActiveAt ? ago(r.lastActiveAt) : '활동 없음'} /> },
  ] satisfies Col<MemberRow>[]);

  return (
    <Split
      viewKey={key}
      count={list.total}
      unit="명"
      onReset={() => setUrl({ source: '', q: '' })}
      chips={[
        source && { key: 's', label: NICK_SOURCE[source as NickSource]?.[0], onClear: () => setUrl({ source: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="닉네임 · 실제 이름" /></Ctl>
          <Ctl title="닉네임 종류" help="회원은 꾸밈말과 동물로 된 닉네임이 자동으로 붙고, 허용된 계정만 직접 정할 수 있어요. 바꾼 기록은 변경 이력에 남아요.">
            <CtlRows label="닉네임 종류" value={source} options={[{ value: '', label: '전체', n: all ? num(all) : undefined }, ...SOURCES.map((s) => ({ value: s as string, label: NICK_SOURCE[s][0], n: counts[s] != null ? num(counts[s]) : undefined }))]} onChange={(v) => setUrl({ source: v })} />
          </Ctl>
          {colControl}
        </>
      }
      detail={view.row && <MemberDetail r={view.row} onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} />}
    >
      <ErrorNote error={list.error} what="닉네임을" onRetry={list.reload} />
      <CommunityStats />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>명</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(r) => `${r.nickname} ${NICK_SOURCE[r.source]?.[0]}`}
        empty={source || q ? { title: '여기에 맞는 회원이 없어요', action: '모두 보기', onAction: () => setUrl({ source: '', q: '' }) } : { title: '아직 글이나 댓글을 쓴 회원이 없어요' }}
      />
      <More list={list} unit="명" />
    </Split>
  );
}
