'use client';

import { useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { useParams, useRouter } from 'next/navigation';
import toast from 'react-hot-toast';
import { adminFetch, clearAdminFetchCache } from '../../_components/adminFetch';
import { adminConfirm } from '../../_components/adminDialog';
import { formatKstDateTime } from '../../_components/adminEvent';
import { PlannerAssignPanel } from '../../_components/plannerPartnersAdmin';
import { Area, copyText, DetailSkeleton, ErrorNote, failText, Field, Hb, Info, Input, PopMenu, Sec, Stats, Switch, Tag } from '../../_components/ad3/bits';
import { Ctl, CtlBox, CtlChecks, CtlRows, CtlSwitch } from '../../_components/ad3/controls';
import { AdminHeadActions, useAdminCrumb, useLeaveGuard, useSaveKey } from '../../_components/ad3/head';
import { useAdOne } from '../../_components/ad3/hooks';
import { IcMore } from '../../_components/ad3/icons';
import { phoneDigits, proStatus, providerName, roleName, ROLES, typePhone } from '../../_components/ad3/people';
import { EditSplit } from '../../_components/ad3/phone';
import { Relations, type RelData } from '../../_components/ad3/relations';
import { FaceZoom } from '../../_components/ad3/viewer';

/* 회원 상세 — 왼쪽에서 이름·권한·알림을 고치고, 오른쪽에서 이어진 기록을 본다.
 * 저장은 바뀐 값만 보낸다 — 서버는 권한 '사회자'가 오면 프로필을 승인 상태로 돌려놓기 때문에(ensureApprovedProProfile),
 * 전화번호만 고쳤는데 정지·반려한 프로필이 다시 승인되던 일이 있었다. */

type Payload = {
  user: {
    id: string;
    name: string | null;
    email: string | null;
    phone: string | null;
    role: string;
    profileImageUrl: string | null;
    isActive: boolean;
    isBanned: boolean;
    banReason: string | null;
    referralCode: string | null;
    createdAt: string;
    notificationSettings?: Record<string, boolean> | null;
    authProviders?: Array<{ id: string; provider: string; providerEmail?: string | null }>;
    proProfile?: { id: string; status: string; shortIntro?: string | null; images?: Array<{ imageUrl: string }>; _count?: { reviews?: number; quotations?: number; chatRooms?: number } } | null;
    _count?: { chatRooms?: number; matchRequests?: number; reviews?: number };
  };
  relations: RelData;
};

const NOTI = [
  ['chatPush', '채팅'], ['bookingPush', '예약'], ['paymentPush', '결제'], ['reviewPush', '리뷰'], ['systemPush', '공지'],
  ['marketingPush', '혜택 알림'], ['marketingSms', '혜택 문자'], ['marketingEmail', '혜택 이메일'],
] as const;

type Form = { name: string; email: string; phone: string; role: string; profileImageUrl: string; isActive: boolean; isBanned: boolean; banReason: string; referralCode: string; noti: string[] };
const formOf = (u: Payload['user']): Form => ({
  name: u.name || '', email: u.email || '', phone: typePhone(u.phone || ''), role: u.role === 'user' ? 'general' : u.role || 'general', profileImageUrl: u.profileImageUrl || '',
  isActive: !!u.isActive, isBanned: !!u.isBanned, banReason: u.banReason || '', referralCode: u.referralCode || '',
  noti: NOTI.map(([k]) => k).filter((k) => u.notificationSettings?.[k]),
});

export default function AdminUserDetailPage() {
  const params = useParams();
  const router = useRouter();
  const id = String(params?.id || '');
  const { data, error, reload, put } = useAdOne<Payload>(id || null, (k) => adminFetch('GET', `/api/v1/admin/users/${k}`, undefined, { cache: false }));
  const user = data?.user;
  const saved = useMemo(() => (user ? formOf(user) : null), [user]);
  const savedKey = saved ? `${id}|${JSON.stringify(saved)}` : '';
  const [form, setForm] = useState<Form | null>(null);
  // 기록을 고쳐 다시 받아도(값이 같으면) 고치던 글은 지킨다
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { if (saved) setForm(saved); }, [savedKey]);

  const dirty = !!form && !!saved && JSON.stringify(form) !== JSON.stringify(saved);
  const badEmail = !!form?.email && !/^\S+@\S+\.\S+$/.test(form.email);
  const [busy, setBusy] = useState(false);
  const letGo = useLeaveGuard(dirty);
  useAdminCrumb(user ? user.name || '이름 없음' : null);
  const edit = (p: Partial<Form>) => setForm((f) => (f ? { ...f, ...p } : f));

  const save = async () => {
    if (!form || !saved || !dirty || busy) return;
    if (badEmail) { toast.error('이메일을 다시 확인해 주세요'); return; }
    const body: Record<string, unknown> = {};
    for (const k of ['name', 'email', 'phone', 'role', 'profileImageUrl', 'isActive', 'isBanned', 'banReason', 'referralCode'] as const) if (form[k] !== saved[k]) body[k] = typeof form[k] === 'string' ? (form[k] as string).trim() : form[k];
    if ('phone' in body) body.phone = phoneDigits(form.phone);
    if (JSON.stringify(form.noti) !== JSON.stringify(saved.noti)) body.notificationSettings = Object.fromEntries(NOTI.map(([k]) => [k, form.noti.includes(k)]));
    if (body.role === 'pro' && !(await adminConfirm({ title: '사회자로 바꿀까요?', description: '사회자 프로필이 없으면 승인된 프로필이 저절로 만들어져요.', confirmText: '바꾸기' }))) return;
    if (body.role === 'admin' && !(await adminConfirm({ title: '관리자로 바꿀까요?', description: '모든 관리자 화면을 쓸 수 있게 돼요.', confirmText: '바꾸기' }))) return;
    setBusy(true);
    try {
      put(await adminFetch('PATCH', `/api/v1/admin/users/${id}`, body));
      clearAdminFetchCache();
      toast.success('저장했어요');
    } catch (e) {
      toast.error(failText(e, 'phone' in body || 'email' in body ? '저장하지 못했어요. 같은 번호나 이메일을 쓰는 회원이 있는지 봐 주세요' : '저장하지 못했어요'), { duration: 7000 });
    } finally {
      setBusy(false);
    }
  };
  useSaveKey(() => void save(), dirty);

  const name = form?.name || '이름 없음';
  /** 물음에는 저장된 이름 — 고치던 이름으로 묻지 않는다 */
  const realName = saved?.name || '이름 없음';
  const archive = async () => {
    if (!(await adminConfirm({ title: `${realName}님 계정을 보관할까요?`, description: '로그인할 수 없게 되고 이메일 앞에 표시가 붙어요. 채팅·결제 기록은 그대로 남아요.', confirmText: '보관하기' }))) return;
    try { await adminFetch('PATCH', `/api/v1/admin/users/${id}/archive`, {}); await reload(); toast.success('계정을 보관했어요'); } catch (e) { toast.error(failText(e, '보관하지 못했어요')); }
  };
  const drop = async () => {
    if (!(await adminConfirm({ title: `${realName}님을 완전히 지울까요?`, description: '채팅·견적·리뷰·매칭 기록까지 함께 지워지고 되돌릴 수 없어요.', confirmText: '완전히 지우기' }))) return;
    try {
      await adminFetch('DELETE', `/api/v1/admin/users/${id}`);
      await letGo();
      clearAdminFetchCache();
      toast.success('지웠어요');
      router.replace('/admin/users');
    } catch (e) { toast.error(`${failText(e, '지우지 못했어요')} — 이어진 기록 때문에 막히면 ‘보관하기’를 써 주세요`, { duration: 8000 }); }
  };

  const rel = data?.relations;
  const paid = (rel?.payments || []).filter((p) => ['completed', 'escrowed', 'settled'].includes(p.status || ''));

  return (
    <>
      <AdminHeadActions>
        {form && (
          <PopMenu label="더 보기" items={[
            { key: 'copy', label: '회원 번호 복사', onClick: () => void copyText(id, '회원 번호를 복사했어요') },
            { key: 'archive', label: '보관하기', onClick: () => void archive() },
            { key: 'drop', label: '완전히 지우기', onClick: () => void drop() },
          ]}
          ><IcMore size={18} /></PopMenu>
        )}
        <Link className="ad3-hb" href={`/admin/users?open=${id}`}>나가기</Link>
        <Hb tone="dark" disabled={!dirty} busy={busy} onClick={() => void save()} title="저장하기 ⌘S">저장하기</Hb>
      </AdminHeadActions>
      <EditSplit
        plain
        controlsLabel="고치기"
        stageLabel="기록"
        controls={!form ? <DetailSkeleton /> : (
          <>
            <Ctl title="기본 정보">
              <CtlBox>
                <Field label="이름"><Input value={form.name} maxLength={40} onChange={(e) => edit({ name: e.target.value })} /></Field>
                <Field label="이메일"><Input type="email" value={form.email} bad={badEmail} onChange={(e) => edit({ email: e.target.value })} /></Field>
                <Field label="연락처"><Input type="tel" inputMode="tel" value={form.phone} placeholder="010-0000-0000" onChange={(e) => edit({ phone: typePhone(e.target.value) })} /></Field>
                <Field label="프로필 사진 주소"><Input value={form.profileImageUrl} placeholder="https://" onChange={(e) => edit({ profileImageUrl: e.target.value })} /></Field>
                <Field label="추천 코드"><Input value={form.referralCode} onChange={(e) => edit({ referralCode: e.target.value })} /></Field>
              </CtlBox>
            </Ctl>
            <Ctl title="권한" help="플래너는 오른쪽 ‘플래너 업체’에서 배정하면 바뀌어요.">
              <CtlRows label="권한" value={form.role} options={ROLES.filter((r) => r.value !== 'planner' || form.role === 'planner' || saved?.role === 'planner')} onChange={(v) => edit({ role: v })} />
            </Ctl>
            <Ctl title="계정">
              <CtlSwitch label="로그인할 수 있어요"><Switch on={form.isActive} label="로그인할 수 있어요" onChange={(v) => edit({ isActive: v })} /></CtlSwitch>
              <CtlSwitch label="차단" help="차단하면 앱을 쓸 수 없어요."><Switch on={form.isBanned} label="차단" onChange={(v) => edit({ isBanned: v })} /></CtlSwitch>
              {(form.isBanned || form.banReason) && <div className="ad3-morph" style={{ marginTop: 8 }}><Field label="차단한 까닭"><Area minRows={2} value={form.banReason} onChange={(e) => edit({ banReason: e.target.value })} /></Field></div>}
            </Ctl>
            <Ctl title="알림 받기" more={{ label: form.noti.length === NOTI.length ? '모두 끄기' : '모두 켜기', onClick: () => edit({ noti: form.noti.length === NOTI.length ? [] : NOTI.map(([k]) => k) }) }}>
              <CtlChecks label="알림 받기" values={form.noti} options={NOTI.map(([value, label]) => ({ value: value as string, label }))} onChange={(v) => edit({ noti: NOTI.map(([k]) => k as string).filter((k) => v.includes(k)) })} />
            </Ctl>
          </>
        )}
        stage={
          <>
            <ErrorNote error={error} what="회원을" onRetry={reload} />
            {!user || !form ? (error ? null : <DetailSkeleton />) : (
              <>
                <div className="ad3-hero">
                  <FaceZoom src={form.profileImageUrl} name={form.name} />
                  <div>
                    <p className="ad3-hero-t">{name}</p>
                    <p className="ad3-hero-s">{form.email || '이메일 없음'}</p>
                  </div>
                  <span className="ad3-tags">
                    <Tag tone="blue">{roleName(form.role)}</Tag>
                    {form.isBanned ? <Tag tone="red">차단</Tag> : !form.isActive ? <Tag>보관됨</Tag> : null}
                  </span>
                </div>
                <Stats items={[
                  { label: '채팅', value: user._count?.chatRooms ?? rel?.chatRooms?.length ?? 0, unit: '개' },
                  { label: '매칭 요청', value: user._count?.matchRequests ?? rel?.matchRequests?.length ?? 0, unit: '번' },
                  { label: '결제', value: paid.reduce((a, p) => a + (p.amount || 0), 0), unit: '원', sub: paid.length ? `${paid.length}건` : undefined },
                  { label: '쓴 리뷰', value: user._count?.reviews ?? rel?.reviews?.length ?? 0, unit: '개' },
                ]}
                />
                <Sec title="가입">
                  <Info rows={[
                    ['가입한 날', formatKstDateTime(user.createdAt)],
                    ['로그인', user.authProviders?.map((a) => providerName(a.provider)).join(' · ')],
                  ]}
                  />
                </Sec>
                {user.proProfile && (
                  <Sec title="사회자 프로필" right={<span className="ad3-acts"><Link className="ad3-hb blue sm" href={`/admin/pros/${user.proProfile.id}/edit`}>사회자 고치기</Link><a className="ad3-hb sm" href={`/pros/${user.proProfile.id}`} target="_blank" rel="noreferrer">공개 페이지</a></span>}>
                    <div className="ad3-line">
                      <FaceZoom src={user.proProfile.images?.[0]?.imageUrl || user.profileImageUrl} name={user.name} />
                      <div>
                        <span className="ad3-c1"><Tag sm tone={proStatus(user.proProfile.status)[1]}>{proStatus(user.proProfile.status)[0]}</Tag> 리뷰 {user.proProfile._count?.reviews || 0} · 견적 {user.proProfile._count?.quotations || 0} · 채팅 {user.proProfile._count?.chatRooms || 0}</span>
                        <span className="ad3-c2 wrap2">{user.proProfile.shortIntro || '한 줄 소개가 없어요'}</span>
                      </div>
                    </div>
                  </Sec>
                )}
                <Sec title="플래너 업체"><div style={{ maxWidth: 420 }}><PlannerAssignPanel userId={id} userName={realName} onChanged={() => void reload()} /></div></Sec>
                <Sec title="이어진 기록"><Relations relations={rel} side="user" onChanged={reload} /></Sec>
              </>
            )}
          </>
        }
      />
    </>
  );
}
