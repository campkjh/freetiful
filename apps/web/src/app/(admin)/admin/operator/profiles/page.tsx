'use client';

import Link from 'next/link';
import { useEffect, useMemo, useRef, useState } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from '../../_components/adminDialog';
import { formatKstDateTime } from '../../_components/adminEvent';
import { adminFetch } from '../../_components/adminFetch';
import { uploadAdminImage, type OperatorProfile } from '../../_components/operatorAdmin';
import { Area, Cell, ErrorNote, failText, Field, Foot, Hb, Info, Input, num, Sec, Switch, Tag, toastUndo, Who } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch } from '../../_components/ad3/controls';
import { AdminHeadActions, useLeaveGuard, useSaveKey } from '../../_components/ad3/head';
import { useAdList, useAdView, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { AppPost } from '../../_components/ad3/post';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, useCols, type Col } from '../../_components/ad3/table';
import { FaceZoom } from '../../_components/ad3/viewer';

/** 운영 콘텐츠 · 운영 프로필 — 회원 계정을 빌리지 않는 운영팀 전용 이름. 줄을 누르면 오른쪽에서 고치고 앱 모양이 바로 바뀐다 */
type Draft = { nickname: string; avatarUrl: string | null; bio: string };
const NEW = 'new';
const DEFAULTS = { use: 'all', q: '', open: '' };
const getId = (r: OperatorProfile) => r.id;
const draftOf = (r?: OperatorProfile | null): Draft => ({ nickname: r?.nickname || '', avatarUrl: r?.avatarUrl || null, bio: r?.bio || '' });

function ProfileDetail({ row, onClose, onPrev, onNext, onSaved, onToggle }: { row: OperatorProfile | null; onClose: () => void; onPrev?: (() => void) | null; onNext?: (() => void) | null; onSaved: (id: string) => void; onToggle: (r: OperatorProfile, on: boolean) => void }) {
  const id = row?.id || NEW;
  const saved = useMemo(() => draftOf(row), [row]);
  const savedKey = JSON.stringify(saved);
  const [d, setD] = useState<Draft>(saved);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { setD(saved); }, [id, savedKey]);
  const [busy, setBusy] = useState(false);
  const [up, setUp] = useState(false);
  const file = useRef<HTMLInputElement>(null);
  const dirty = JSON.stringify(d) !== savedKey;
  useLeaveGuard(dirty);

  const pick = async (f?: File) => {
    if (!f) return;
    setUp(true);
    try { const url = await uploadAdminImage(f); setD((x) => ({ ...x, avatarUrl: url })); } catch (e) { toast.error(failText(e, (e as Error)?.message || '사진을 올리지 못했어요')); } finally { setUp(false); }
  };
  const save = async () => {
    if (busy || up || !dirty) return;
    if (d.nickname.trim().length < 2) { toast.error('이름을 2자 이상 써 주세요'); return; }
    setBusy(true);
    try {
      const body = { nickname: d.nickname.trim(), avatarUrl: d.avatarUrl, bio: d.bio.trim() };
      const res = row ? await adminFetch('PATCH', `/api/v1/admin/operator/profiles/${row.id}`, body) : await adminFetch('POST', '/api/v1/admin/operator/profiles', body);
      toast.success(row ? '저장했어요' : '운영 프로필을 만들었어요');
      onSaved(row?.id || res?.id || '');
    } catch (e) {
      toast.error(failText(e, row ? '저장하지 못했어요' : '만들지 못했어요'), { duration: 6000 });
    } finally {
      setBusy(false);
    }
  };
  useSaveKey(() => void save(), dirty);

  return (
    <Detail
      id={id}
      title={row ? '운영 프로필' : '새 운영 프로필'}
      onClose={onClose}
      onPrev={onPrev}
      onNext={onNext}
      foot={
        <Foot>
          {row && (row.isActive ? <Link href={`/admin/operator/posts/new?profile=${row.id}`}>이 이름으로 글 쓰기</Link> : null)}
          <button type="button" className="main" disabled={!dirty || busy || up} title="저장 ⌘S" onClick={() => void save()}>{busy ? '저장하는 중' : row ? '저장하기' : '만들기'}</button>
        </Foot>
      }
    >
      <div className="ad3-app-box"><AppPost blank p={{ name: d.nickname || '운영 프로필 이름', avatar: d.avatarUrl, role: '운영팀', bio: d.bio || null }} /></div>
      <Field as="div" label="사진">
        <span className="ad3-acts" style={{ alignItems: 'center' }}>
          <FaceZoom src={d.avatarUrl} name={d.nickname || '운'} />
          <Hb busy={up} onClick={() => file.current?.click()}>{d.avatarUrl ? '사진 바꾸기' : '사진 올리기'}</Hb>
          {d.avatarUrl && <Hb tone="line" onClick={() => setD({ ...d, avatarUrl: null })}>빼기</Hb>}
          <input ref={file} type="file" accept="image/*" hidden onChange={(e) => { void pick(e.target.files?.[0]); e.target.value = ''; }} />
        </span>
      </Field>
      <Field label="이름" count={`${d.nickname.length}/16`} help="2~16자예요. 회원이나 사회자처럼 보이는 말, ‘꾸밈말 동물’ 모양은 쓸 수 없어요.">
        <Input value={d.nickname} maxLength={16} placeholder="예: 웨딩숲 운영팀" onChange={(e) => setD({ ...d, nickname: e.target.value })} />
      </Field>
      <Field label="소개" count={`${d.bio.length}/120`} help="운영 글을 눌러 들어가면 이름 아래에 보여요.">
        <Area minRows={2} value={d.bio} maxLength={120} placeholder="예: 결혼 준비에 필요한 정보를 모아 드려요" onChange={(e) => setD({ ...d, bio: e.target.value })} />
      </Field>
      {row && (
        <Sec title="기록" help="이름과 사진을 바꿔도 이미 올라간 글 · 댓글은 그때 이름으로 남아요. 임시저장 · 예약 글은 새 이름으로 올라가요.">
          <div className="ad3-sw" style={{ marginBottom: 6 }}><span>새 글을 쓸 수 있어요</span><Switch on={row.isActive} label={`${row.nickname} 쓰기`} onChange={(v) => onToggle(row, v)} /></div>
          <Info rows={[
            ['게시한 글', `${num(row.posts.published)}개`], ['예약 · 임시', `${num(row.posts.scheduled)} · ${num(row.posts.draft)}`], ['비공개', row.posts.private ? `${num(row.posts.private)}개` : ''],
            ['마지막 글', row.lastPostAt && formatKstDateTime(row.lastPostAt)], ['만든 날', formatKstDateTime(row.createdAt)],
          ]}
          />
          <Link className="ad3-hb" style={{ marginTop: 10 }} href={`/admin/operator?profile=${row.id}`}>쓴 글 보기</Link>
        </Sec>
      )}
    </Detail>
  );
}

export default function AdminOperatorProfilesPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { use, q } = url;
  const list = useAdList<OperatorProfile>({
    key: 'all',
    getId,
    limit: 500,
    load: async () => { const rows: OperatorProfile[] = (await adminFetch('GET', '/api/v1/admin/operator/profiles', undefined, { cache: false })).data || []; return { rows, total: rows.length }; },
  });
  // 몇 개 안 되는 목록이라 거르기는 화면에서 바로
  const shown = useAdView(list, `${use}|${q}`, (r) => (use === 'all' || (use === 'on') === r.isActive) && (!q || `${r.nickname} ${r.bio || ''}`.includes(q)));
  const { rows } = shown;
  const view = useOpenRow(shown, getId, link, true);

  const toggle = async (r: OperatorProfile, on: boolean, back = false) => {
    if (!on && !back && r.posts.scheduled > 0 && !(await adminConfirm({ title: `‘${r.nickname}’ 프로필을 쉬게 할까요?`, description: `새 글을 쓸 수 없게 돼요. 이미 올린 글과 예약한 글 ${r.posts.scheduled}개는 그대로예요.`, confirmText: '쉬게 하기' }))) return;
    list.patch(r.id, { isActive: on });
    try {
      await adminFetch('PATCH', `/api/v1/admin/operator/profiles/${r.id}`, { isActive: on });
      if (back) toast.success('되돌렸어요'); else toastUndo(on ? '다시 쓸 수 있게 했어요' : '새 글을 못 쓰게 했어요. 올린 글은 그대로예요', () => toggle(r, !on, true));
    } catch (e) {
      list.patch(r.id, { isActive: !on });
      toast.error(failText(e, '바꾸지 못했어요'));
    }
  };

  const { cols, control: colControl } = useCols<OperatorProfile>('operator-profiles', [
    { key: 'who', head: '운영 프로필', sk: 'who', cell: (r) => <Who src={r.avatarUrl} name={r.nickname} sub={r.bio || '소개가 없어요'} right={!r.isActive && <Tag sm>쉬는 중</Tag>} /> },
    { key: 'posts', head: '글', w: 170, p: 2, align: 'r', sk: 'two', cell: (r) => <Cell main={<span className="ad3-num">게시 {num(r.posts.published)}</span>} sub={<span className="ad3-num">예약 {r.posts.scheduled} · 임시 {r.posts.draft} · 비공개 {r.posts.private}</span>} /> },
    { key: 'last', head: '마지막 글', w: 134, p: 3, align: 'r', cell: (r) => <span className="ad3-num">{r.lastPostAt ? formatKstDateTime(r.lastPostAt) : '—'}</span> },
    { key: 'on', head: '쓰기', w: 72, align: 'r', help: '끄면 이 이름으로 새 글을 쓸 수 없어요. 이미 올린 글은 그대로 보여요.', sk: 'tag', cell: (r) => <Switch on={r.isActive} label={`${r.nickname} 쓰기`} onChange={(v) => void toggle(r, v)} /> },
  ] satisfies Col<OperatorProfile>[]);

  const isNew = view.id === NEW;
  return (
    <>
      <AdminHeadActions><Hb tone="dark" onClick={() => setUrl({ open: NEW }, 'push')}>프로필 만들기</Hb></AdminHeadActions>
      <Split
        viewKey={`${use}|${q}`}
        count={rows.length}
        unit="개"
        onReset={() => setUrl({ use: 'all', q: '' })}
        chips={[
          use !== 'all' && { key: 'u', label: use === 'on' ? '쓰는 중' : '쉬는 중', onClear: () => setUrl({ use: 'all' }) },
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        ]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 소개" /></Ctl>
            <Ctl title="상태" help="운영 프로필은 운영팀만 쓰는 이름이에요. 이 이름으로 쓴 글과 댓글에는 늘 ‘운영팀’ 표시가 붙어요.">
              <CtlRows label="프로필 상태" value={use} options={[{ value: 'all', label: '전체', n: num(list.rows.length) }, { value: 'on', label: '쓰는 중', n: num(list.rows.filter((r) => r.isActive).length) }, { value: 'off', label: '쉬는 중', n: num(list.rows.filter((r) => !r.isActive).length) }]} onChange={(v) => setUrl({ use: v })} />
            </Ctl>
            {colControl}
          </>
        }
        detail={(isNew || view.row) && (
          <ProfileDetail row={isNew ? null : view.row} onClose={view.close} onPrev={isNew ? undefined : view.onPrev} onNext={isNew ? undefined : view.onNext} onSaved={(id) => { void list.refresh(); if (isNew) setUrl({ open: id }); }} onToggle={(r, on) => void toggle(r, on)} />
        )}
      >
        <ErrorNote error={list.error} what="운영 프로필을" onRetry={list.reload} />
        <div className="ad3-listtop"><p className="n"><b>{num(rows.length)}</b>개</p></div>
        <Table
          list={shown}
          cols={cols}
          getId={getId}
          openId={isNew ? null : view.id}
          onOpen={view.open}
          isOff={(r) => !r.isActive}
          rowLabel={(r) => r.nickname}
          empty={use !== 'all' || q ? { title: '여기에 맞는 프로필이 없어요', action: '모두 보기', onAction: () => setUrl({ use: 'all', q: '' }) } : { title: '아직 운영 프로필이 없어요', desc: '이름을 하나 만들면 운영 글을 쓸 수 있어요', action: '프로필 만들기', onAction: () => setUrl({ open: NEW }, 'push') }}
        />
      </Split>
    </>
  );
}
