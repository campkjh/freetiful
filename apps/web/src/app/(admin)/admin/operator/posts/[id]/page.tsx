'use client';

import Link from 'next/link';
import { useRouter, useSearchParams } from 'next/navigation';
import { useEffect, useMemo, useState } from 'react';
import toast from 'react-hot-toast';
import type { CGroup } from '../../../_components/communityAdmin';
import { AdminDatePop } from '../../../_components/AdminDatePop';
import { adminConfirm } from '../../../_components/adminDialog';
import { formatKstDateTime } from '../../../_components/adminEvent';
import { adminFetch } from '../../../_components/adminFetch';
import { isoToKstLocal, kstLocalToIso, nextSlot, opStatus, reactions, REACTION_LABEL, uploadAdminImage, useOperatorEnv, type OperatorProfile, type PostStatus, type RealStats } from '../../../_components/operatorAdmin';
import { Area, DetailSkeleton, ErrorNote, failText, Field, Hb, Info, Input, num, PopMenu, Select, Tag, toastUndo } from '../../../_components/ad3/bits';
import { Ctl, CtlBox, CtlRows, CtlSeg, CtlWide } from '../../../_components/ad3/controls';
import { AdminHeadActions, useAdminCrumb, useLeaveGuard, useSaveKey } from '../../../_components/ad3/head';
import { useAdOne } from '../../../_components/ad3/hooks';
import { IcBack, IcMore } from '../../../_components/ad3/icons';
import { Photos } from '../../../_components/ad3/photos';
import { EditSplit, Phone } from '../../../_components/ad3/phone';
import { AppPost } from '../../../_components/ad3/post';

/* 운영 글 쓰기 · 고치기 — /admin/operator/posts/new · /admin/operator/posts/:id
 * 왼쪽에서 쓰는 대로 오른쪽 휴대폰(피드 · 글 상세)이 바로 바뀐다. */

interface LoadedPost {
  id: string; profileId: string; groupId: string; title: string; content: string; imageUrls: string[]; status: PostStatus; isActive: boolean;
  publishAt: string | null; createdAt: string; updatedAt: string; stats: RealStats; test: { likes: number; views: number } | null;
}
type Form = { profileId: string; groupId: string; title: string; content: string; imageUrls: string[] };
type Mode = 'publish' | 'schedule' | 'draft';
type Action = 'save' | 'publish' | 'schedule' | 'unschedule' | 'private';
const EMPTY: Form = { profileId: '', groupId: '', title: '', content: '', imageUrls: [] };
const MAX = 5;
const formOf = (p: LoadedPost): Form => ({ profileId: p.profileId, groupId: p.groupId, title: p.title, content: p.content, imageUrls: p.imageUrls || [] });
const DONE: Record<Action, string> = { save: '저장했어요', publish: '게시했어요', schedule: '예약했어요', unschedule: '예약을 취소했어요', private: '비공개로 바꿨어요' };
const base = '/api/v1/admin/operator/posts';

/** 예약 날짜 + 시각(한국 시간) */
function When({ value, onChange }: { value: string; onChange: (v: string) => void }) {
  const [date, time] = value.split('T');
  return (
    <div className="ad3-when">
      <span className="ad3-date"><AdminDatePop value={date} onChange={(v) => { if (v) onChange(`${v}T${time}`); }} placeholder="날짜" ariaLabel="예약 날짜" /></span>
      <Input type="time" value={time} aria-label="예약 시각" onChange={(e) => { if (e.target.value) onChange(`${date}T${e.target.value}`); }} />
    </div>
  );
}

export default function AdminOperatorPostEditPage({ params }: { params: { id: string } }) {
  const isNew = params.id === 'new';
  const router = useRouter();
  const from = useSearchParams()?.get('profile') || '';
  const env = useOperatorEnv();
  const post = useAdOne<LoadedPost>(isNew ? null : params.id, (id) => adminFetch('GET', `${base}/${id}`, undefined, { cache: false }));
  const profiles = useAdOne<OperatorProfile[]>('profiles', async () => (await adminFetch('GET', '/api/v1/admin/operator/profiles', undefined, { cache: false })).data || []);
  const groups = useAdOne<CGroup[]>('groups', async () => (await adminFetch('GET', '/api/v1/admin/community/groups')).data || []);
  const loaded = post.data;
  const saved = useMemo(() => (loaded ? formOf(loaded) : null), [loaded]);
  const [form, setForm] = useState<Form | null>(isNew ? EMPTY : null);
  const [mode, setMode] = useState<Mode>('publish');
  const [when, setWhen] = useState(nextSlot);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [up, setUp] = useState(false);
  const [look, setLook] = useState<'feed' | 'post'>('feed');

  useEffect(() => { if (saved) setForm(saved); if (loaded?.publishAt) setWhen(isoToKstLocal(loaded.publishAt)); }, [saved, loaded]);
  // 새 글은 첫 프로필(또는 넘어온 프로필)을 골라 둔다
  const people = profiles.data;
  useEffect(() => {
    if (!isNew || !people) return;
    setForm((f) => (f && !f.profileId ? { ...f, profileId: people.find((p) => p.isActive && p.id === from)?.id || people.find((p) => p.isActive)?.id || '' } : f));
  }, [isNew, people, from]);

  const status = loaded?.status;
  const waiting = status === 'draft' || status === 'scheduled';
  const dirty = !!form && (isNew ? !!(form.title || form.content || form.imageUrls.length) : !!saved && JSON.stringify(form) !== JSON.stringify(saved));
  const letGo = useLeaveGuard(dirty);
  useAdminCrumb(isNew ? '새 글' : loaded?.title || null);
  const edit = (p: Partial<Form>) => setForm((f) => (f ? { ...f, ...p } : f));
  const profile = people?.find((p) => p.id === form?.profileId) || null;
  const group = groups.data?.flatMap((g) => g.children).find((c) => c.id === form?.groupId)?.name;

  const addPhotos = async (files: File[]) => {
    if (!form) return;
    const room = MAX - form.imageUrls.length;
    if (files.length > room) toast(`사진은 ${MAX}장까지라 앞의 ${room}장만 올려요`);
    setUp(true);
    try {
      for (const f of files.slice(0, room)) { const src = await uploadAdminImage(f); setForm((x) => (x ? { ...x, imageUrls: [...x.imageUrls, src].slice(0, MAX) } : x)); }
    } catch (e) { toast.error(failText(e, (e as Error)?.message || '사진을 올리지 못했어요')); } finally { setUp(false); }
  };

  const problem = !form ? '' : !form.profileId ? '운영 프로필을 골라 주세요' : !form.groupId ? '카테고리를 골라 주세요' : !form.title.trim() ? '제목을 써 주세요' : !form.content.trim() && !form.imageUrls.length ? '본문이나 사진을 넣어 주세요' : '';
  const past = new Date(kstLocalToIso(when)).getTime() <= Date.now();

  const create = async () => {
    if (!form || busy || up) return;
    if (problem) { toast.error(problem); return; }
    if (mode === 'schedule' && past) { toast.error('지금보다 뒤 시각을 골라 주세요'); return; }
    if (mode === 'publish' && !(await adminConfirm({ title: '지금 게시할까요?', description: `‘${profile?.nickname}’ 이름으로 앱 웨딩숲 피드 맨 위에 바로 올라가요.`, confirmText: '게시하기' }))) return;
    setBusy(true);
    try {
      const res = await adminFetch('POST', base, { ...form, mode, publishAt: mode === 'schedule' ? kstLocalToIso(when) : undefined, reason: reason.trim() || undefined });
      toast.success(DONE[mode === 'draft' ? 'save' : mode]);
      await letGo();
      router.replace(`/admin/operator/posts/${res.id}`);
    } catch (e) { toast.error(failText(e, '저장하지 못했어요'), { duration: 6000 }); } finally { setBusy(false); }
  };

  /** 상태를 바꿀 때 고치던 내용도 함께 저장된다 */
  const update = async (action: Action, back = false) => {
    if (!loaded || !form || !saved || busy || up) return;
    if (problem) { toast.error(problem); return; }
    if (action === 'schedule' && past) { toast.error('지금보다 뒤 시각을 골라 주세요'); return; }
    if (action === 'publish' && waiting && !(await adminConfirm({ title: '지금 게시할까요?', description: '앱 웨딩숲 피드 맨 위에 바로 올라가요.', confirmText: '게시하기' }))) return;
    setBusy(true);
    try {
      const body: Record<string, unknown> = { action, reason: reason.trim() || undefined };
      for (const k of ['title', 'content', 'groupId', 'profileId', 'imageUrls'] as const) if (JSON.stringify(form[k]) !== JSON.stringify(saved[k])) body[k] = form[k];
      if (action === 'schedule') body.publishAt = kstLocalToIso(when);
      await adminFetch('PATCH', `${base}/${loaded.id}`, body);
      const shownAgain = action === 'publish' && !waiting;
      if (back) toast.success('되돌렸어요');
      else if (action === 'private') toastUndo(DONE.private, () => flip('publish'));
      else if (shownAgain && status === 'private') toastUndo('다시 공개했어요', () => flip('private'));
      else toast.success(shownAgain ? '다시 보이게 했어요' : DONE[action]);
      post.put(await adminFetch('GET', `${base}/${loaded.id}`, undefined, { cache: false }));
      setReason('');
    } catch (e) { toast.error(failText(e, '저장하지 못했어요'), { duration: 6000 }); } finally { setBusy(false); }
  };
  /** 되돌리기 — 고치던 글은 건드리지 않고 상태만 */
  const flip = async (action: Action) => {
    try { await adminFetch('PATCH', `${base}/${params.id}`, { action }); await post.reload(); toast.success('되돌렸어요'); } catch (e) { toast.error(failText(e, '되돌리지 못했어요')); }
  };
  const remove = async () => {
    if (!loaded || !(await adminConfirm({ title: '이 글을 완전히 지울까요?', description: '댓글과 좋아요까지 사라지고 되돌릴 수 없어요. 잠깐 내리려면 비공개로 바꾸세요.', confirmText: '완전히 지우기' }))) return;
    setBusy(true);
    try {
      await adminFetch('DELETE', `${base}/${loaded.id}${reason.trim() ? `?reason=${encodeURIComponent(reason.trim())}` : ''}`);
      await letGo();
      toast.success('지웠어요');
      router.replace('/admin/operator');
    } catch (e) { toast.error(failText(e, '지우지 못했어요')); setBusy(false); }
  };
  useSaveKey(() => void (isNew ? create() : update('save')), dirty);

  const st = loaded && opStatus(loaded);
  const live = status === 'published' && !!loaded?.isActive;
  const post4 = { name: profile?.nickname || '운영 프로필', avatar: profile?.avatarUrl, role: '운영팀', bio: profile?.bio, when: loaded && !waiting ? formatKstDateTime(loaded.createdAt) : '방금', group: group || null, title: form?.title.trim(), content: form?.content, images: form?.imageUrls, likes: loaded?.stats.likes || 0, comments: loaded?.stats.comments || 0, views: loaded?.stats.views || 0 };
  const mainText = busy ? '저장하는 중' : isNew ? { publish: '게시하기', schedule: '예약하기', draft: '임시저장' }[mode] : '저장하기';

  return (
    <>
      <AdminHeadActions>
        {loaded && (
          <PopMenu label="더 보기" items={[
            live && { key: 'app', label: '앱 화면으로 보기', onClick: () => window.open(`/community/${loaded.id}`, '_blank', 'noreferrer') },
            status === 'scheduled' && { key: 'un', label: '예약 취소하기', onClick: () => void update('unschedule') },
            { key: 'del', label: '완전히 지우기', onClick: () => void remove() },
          ]}
          ><IcMore size={18} /></PopMenu>
        )}
        <Link className="ad3-hb" href="/admin/operator">나가기</Link>
        <Hb tone="dark" disabled={!dirty || up} busy={busy} title={`${isNew ? '올리기' : '저장하기'} ⌘S`} onClick={() => void (isNew ? create() : update('save'))}>{mainText}</Hb>
      </AdminHeadActions>
      <EditSplit
        controls={!form ? (post.error ? <ErrorNote error={post.error} what="글을" onRetry={post.reload} /> : <DetailSkeleton />) : (
          <>
            {loaded && st && (
              <Ctl title="지금 상태">
                <p className="ad3-state"><Tag tone={st[1]}>{st[0]}</Tag><span className="ad3-num">{status === 'scheduled' ? `${formatKstDateTime(loaded.publishAt)}에 올라가요` : status === 'draft' ? '앱에는 안 보여요' : `${formatKstDateTime(loaded.createdAt)} 게시`}</span></p>
                {waiting && <When value={when} onChange={setWhen} />}
                <div className="ad3-acts" style={{ marginTop: 10 }}>
                  {waiting && <Hb tone="blue" disabled={busy || up} onClick={() => void update('publish')}>지금 게시하기</Hb>}
                  {waiting && <Hb disabled={busy || up || past || (status === 'scheduled' && when === isoToKstLocal(loaded.publishAt))} onClick={() => void update('schedule')}>{status === 'scheduled' ? '예약 시각 바꾸기' : '이 시각에 예약하기'}</Hb>}
                  {live && <Hb disabled={busy} onClick={() => void update('private')}>비공개로 바꾸기</Hb>}
                  {!waiting && !live && <Hb tone="blue" disabled={busy} onClick={() => void update('publish')}>{status === 'private' ? '다시 공개하기' : '다시 보이게 하기'}</Hb>}
                </div>
              </Ctl>
            )}
            <Ctl title="누가 · 어디에" help={loaded && !waiting ? '이미 게시한 글은 쓴 프로필을 바꿀 수 없어요.' : undefined}>
              <CtlBox>
                <Field label="운영 프로필"><Select value={form.profileId} disabled={!!loaded && !waiting} ariaLabel="운영 프로필" options={[{ value: '', label: people && !people.length ? '먼저 프로필을 만들어 주세요' : '프로필 고르기' }, ...(people || []).filter((p) => p.isActive || p.id === form.profileId).map((p) => ({ value: p.id, label: `${p.nickname}${p.isActive ? '' : ' (쉬는 중)'}` }))]} onChange={(v) => edit({ profileId: v })} /></Field>
                <Field label="카테고리"><Select value={form.groupId} ariaLabel="카테고리" options={[{ value: '', label: '카테고리 고르기' }, ...(groups.data || []).flatMap((g) => g.children.map((c) => ({ value: c.id, label: `${g.name} · ${c.name}` })))]} onChange={(v) => edit({ groupId: v })} /></Field>
              </CtlBox>
              {people && !people.length && <Link className="ad3-wide" style={{ marginTop: 8 }} href="/admin/operator/profiles?open=new">운영 프로필 만들기</Link>}
            </Ctl>
            <Ctl title="글">
              <Field label="제목" count={`${form.title.length}/120`}><Input value={form.title} maxLength={120} placeholder="제목" onChange={(e) => edit({ title: e.target.value })} /></Field>
              <Field label="본문" count={`${num(form.content.length)}/10,000`}><Area minRows={9} value={form.content} maxLength={10000} placeholder="웨딩숲 회원에게 보일 글" onChange={(e) => edit({ content: e.target.value })} /></Field>
            </Ctl>
            <Ctl title="사진" help="끌어서 순서를 바꾸고, 누르면 맨 앞으로 와요. 파일을 여기에 끌어다 놓아도 올라가요."><Photos items={form.imageUrls} max={MAX} busy={up} onFiles={(f) => void addPhotos(f)} onChange={(imageUrls) => edit({ imageUrls })} /></Ctl>
            {isNew && (
              <Ctl title="언제 올릴까요">
                <CtlRows label="언제 올릴까요" value={mode} options={[{ value: 'publish', label: '지금 바로' }, { value: 'schedule', label: '시각을 정해서' }, { value: 'draft', label: '임시저장만' }]} onChange={(v) => setMode(v as Mode)} />
                {mode === 'schedule' && <div className="ad3-morph" style={{ marginTop: 8 }}><When value={when} onChange={setWhen} /></div>}
              </Ctl>
            )}
            <Ctl title="메모" help="변경 이력에만 남아요. 회원에게는 보이지 않아요."><Input value={reason} maxLength={200} placeholder="예: 웨딩홀 투어 안내" onChange={(e) => setReason(e.target.value)} /></Ctl>
            {loaded && !waiting && (
              <Ctl title="실제 반응">
                <Info rows={[
                  ['좋아요', `${num(loaded.stats.likes)}${reactions(loaded.stats.likesByType).length > 1 ? ` (${reactions(loaded.stats.likesByType).map(([t, n]) => `${REACTION_LABEL[t] || t} ${n}`).join(' · ')})` : ''}`],
                  ['댓글', `${num(loaded.stats.comments)}${loaded.stats.replies ? ` (답글 ${num(loaded.stats.replies)})` : ''}`],
                  ['조회', num(loaded.stats.views)],
                  ['테스트 수치', env?.testMetricsEnabled && loaded.test && `좋아요 +${num(loaded.test.likes)} · 조회 +${num(loaded.test.views)}`],
                ]}
                />
                <CtlWide onClick={() => router.push(`/admin/operator/metrics?open=${loaded.id}`)}>반응 수치에서 보기</CtlWide>
              </Ctl>
            )}
          </>
        )}
        stage={
          <Phone topKey={look} right={<span className="ad3-framepick"><CtlSeg label="미리볼 화면" value={look} options={[{ value: 'feed', label: '피드' }, { value: 'post', label: '글 상세' }]} onChange={(v) => setLook(v as 'feed' | 'post')} /></span>}>
            <div className="ad3-appbar">{look === 'post' ? <><IcBack size={24} /><b>{group || '카테고리'}</b></> : <b className="big">웨딩숲</b>}</div>
            <div key={look} className="ad3-apppad ad3-morph">
              <AppPost hint feed={look === 'feed'} p={post4} />
              {look === 'feed' && [0, 1].map((i) => <div key={i} className="ad3-ghostpost" aria-hidden="true"><i className="c" /><span><i style={{ width: '38%' }} /><i style={{ width: '22%' }} /><i style={{ width: '90%', marginTop: 14 }} /><i style={{ width: '64%' }} /></span></div>)}
            </div>
          </Phone>
        }
      />
    </>
  );
}
