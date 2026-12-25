'use client';

import { useCallback, useState } from 'react';
import Link from 'next/link';
import toast from 'react-hot-toast';
import { adminFetch, clearAdminFetchCache } from '../_components/adminFetch';
import { adminConfirm } from '../_components/adminDialog';
import { formatKstDateTime, formatPhone, formatYmd, kstYmd } from '../_components/adminEvent';
import { PlannerAssignModal, PlannerAssignPanel } from '../_components/plannerPartnersAdmin';
import { copyText, DetailSkeleton, ErrorNote, failText, Foot, Hb, Info, num, PopMenu, ro, Sec, Select, Tag, Tel, toastUndo, Who, won } from '../_components/ad3/bits';
import { Ctl, CtlExcel, CtlRange, CtlSearch, rangeText } from '../_components/ad3/controls';
import { exportRowsToXls, fetchAllAdminRows, formatExportDate } from '../_components/ad3/excel';
import { useAdList, useAdOne, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcMore } from '../_components/ad3/icons';
import { deviceOf, proStatus, providerName, roleName, ROLES } from '../_components/ad3/people';
import type { RelData } from '../_components/ad3/relations';
import { Detail, Split } from '../_components/ad3/split';
import { openPalette } from '../_components/ad3/palette';
import { More, PickBar, Table, useCols, type Col } from '../_components/ad3/table';
import { FaceZoom } from '../_components/ad3/viewer';

/* 회원 관리 · 유저 — 왼쪽에서 찾기·가입한 날을 바꾸면 표가 바로 따라온다. 줄을 누르면 오른쪽에서 회원 요약이 밀려 나온다.
 * 권한은 줄에서 바로 고른다(261215 사장 '회원관리에서 셀렉해서 배정') — 플래너를 고르면 업체를 묻는다.
 * 권한 탭·중복 계정 진단은 뺀 것(2026-10-05 사장) — 되살리지 말 것. */

type ProSummary = { id: string; status: string; hasIntro: boolean; imageCount: number; serviceCount: number; isEmpty: boolean };
type UserItem = {
  id: string;
  name: string | null;
  email: string | null;
  phone?: string | null;
  role: string;
  profileImageUrl: string | null;
  createdAt: string;
  signupDevice?: { platform: string; label: string; source: string };
  proProfile: ProSummary | null;
  /** 플래너면 소속 업체 */
  plannerPartner?: { plannerId: string; partnerId: string; partnerName: string; isActive: boolean } | null;
};
type UserDetail = {
  user: UserItem & {
    isActive?: boolean;
    isBanned?: boolean;
    banReason?: string | null;
    authProviders?: Array<{ id: string; provider: string }>;
    _count?: { chatRooms?: number; matchRequests?: number; reviews?: number };
  };
  relations: RelData;
};

const getId = (u: UserItem) => u.id;
const nameOf = (u?: { name?: string | null } | null) => u?.name || '이름 없음';
const DEFAULTS = { q: '', from: '', to: '', open: '' };

function parseUsers(d: any): { rows: UserItem[]; total: number } {
  const rows = Array.isArray(d?.data) ? d.data : Array.isArray(d?.items) ? d.items : Array.isArray(d) ? d : [];
  const total = Number(d?.total ?? d?.meta?.total ?? d?.pagination?.total ?? rows.length);
  return { rows, total: Number.isFinite(total) ? total : rows.length };
}

export default function AdminUsersPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { q, from, to } = url;
  const range = { from, to };

  const params = (page: number, limit: number) => {
    const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
    if (q) sp.set('search', q);
    if (from) sp.set('startDate', from);
    if (to) sp.set('endDate', to);
    return sp.toString();
  };
  const key = [q, from, to].join('|');
  const list = useAdList<UserItem>({
    key,
    getId,
    load: async (page, limit) => parseUsers(await adminFetch('GET', `/api/v1/admin/users?${params(page, limit)}`, undefined, { cache: false })),
  });
  const view = useOpenRow(list, getId, link, true);
  const one = useAdOne<UserDetail>(view.id || null, (id) => adminFetch('GET', `/api/v1/admin/users/${id}`, undefined, { cache: false }));

  const [picks, setPicks] = useState<Set<string>>(new Set());
  const [plannerPick, setPlannerPick] = useState<{ id: string; name: string } | null>(null);
  const [wipe, setWipe] = useState<{ done: number; total: number } | null>(null);

  const { patch, remove } = list;
  const reloadOne = one.reload;
  const setRow = useCallback((id: string, p: Partial<UserItem>) => { patch(id, p); void reloadOne(); }, [patch, reloadOne]);

  /* ── 권한 ── */
  const putRole = async (id: string, role: string) => {
    const r = await adminFetch('PATCH', `/api/v1/admin/users/${id}/role`, { role });
    setRow(id, { role: r?.role || role, ...(r?.proProfile !== undefined ? { proProfile: r.proProfile } : {}) });
  };
  const changeRole = async (u: UserItem, role: string) => {
    const name = nameOf(u);
    if (role === u.role) return;
    if (role === 'planner') { setPlannerPick({ id: u.id, name }); return; }
    if (u.plannerPartner) {
      // 플래너였던 계정 — 업체 배정도 같이 푼다(쓴 견적서·판매 기록은 그대로)
      if (!(await adminConfirm({ title: `${name}님의 ${u.plannerPartner.partnerName} 플래너 배정도 풀까요?`, description: `권한을 ${ro(roleName(role))} 바꾸면 견적서 화면을 못 써요. 쓴 견적서와 판매 기록은 그대로예요.`, confirmText: '바꾸기' }))) return;
      try {
        await adminFetch('POST', `/api/v1/admin/planner-sales/users/${u.id}/unassign`, {});
        await putRole(u.id, role);
        setRow(u.id, { plannerPartner: null });
        toast.success('권한을 바꾸고 플래너 배정을 풀었어요');
      } catch (e) { toast.error(failText(e, '권한을 바꾸지 못했어요')); }
      return;
    }
    const heavy = role === 'pro' || role === 'admin' || u.role === 'admin' || u.role === 'pro';
    if (heavy) {
      const ok = await adminConfirm({
        title: `${name}님을 ${ro(roleName(role))} 바꿀까요?`,
        description: role === 'pro'
          ? '사회자 프로필이 없으면 승인된 프로필이 저절로 만들어져요.'
          : role === 'admin' ? '모든 관리자 화면을 쓸 수 있게 돼요.' : `지금은 ${roleName(u.role)}예요.`,
        confirmText: '바꾸기',
      });
      if (!ok) return;
    }
    const was = u.role;
    try {
      await putRole(u.id, role);
      if (heavy) toast.success(`${name}님을 ${ro(roleName(role))} 바꿨어요`);
      else toastUndo(`${name}님을 ${ro(roleName(role))} 바꿨어요`, async () => { try { await putRole(u.id, was); } catch (e) { toast.error(failText(e, '되돌리지 못했어요')); } });
    } catch (e) { toast.error(failText(e, '권한을 바꾸지 못했어요')); }
  };
  const roleSelect = (u: UserItem) => (
    <span className="ad3-mini" data-stop="">
      <Select value={u.role === 'user' ? 'general' : u.role} options={ROLES} ariaLabel={`${nameOf(u)} 권한`} onChange={(v) => void changeRole(u, v)} />
    </span>
  );

  /* ── 보관 · 삭제 ── */
  const archive = async (u: UserItem) => {
    if (!(await adminConfirm({ title: `${nameOf(u)}님 계정을 보관할까요?`, description: '로그인할 수 없게 되고 이메일 앞에 표시가 붙어요. 채팅·결제 기록은 그대로 남아요.', confirmText: '보관하기' }))) return;
    try {
      await adminFetch('PATCH', `/api/v1/admin/users/${u.id}/archive`, {});
      toast.success('계정을 보관했어요');
      void list.refresh();
      void one.reload();
    } catch (e) { toast.error(failText(e, '보관하지 못했어요')); }
  };
  const drop = async (u: UserItem) => {
    if (!(await adminConfirm({ title: `${nameOf(u)}님을 완전히 지울까요?`, description: '채팅·견적·리뷰·매칭 기록까지 함께 지워지고 되돌릴 수 없어요.', confirmText: '완전히 지우기' }))) return;
    try {
      await adminFetch('DELETE', `/api/v1/admin/users/${u.id}`);
      view.close();
      remove(u.id);
      setPicks((s) => { const n = new Set(s); n.delete(u.id); return n; });
      toast.success('지웠어요');
    } catch (e) {
      toast.error(`${failText(e, '지우지 못했어요')} — 이어진 기록 때문에 막히면 ‘보관하기’를 써 주세요`, { duration: 8000 });
    }
  };
  /** 고른 회원 한꺼번에 지우기 — 하나씩 지우고, 못 지운 회원만 고른 채로 남긴다 */
  const dropPicked = async () => {
    const targets = list.rows.filter((u) => picks.has(u.id));
    if (!targets.length) return;
    const names = targets.slice(0, 15).map((u) => `${nameOf(u)} · ${u.email || '이메일 없음'}${u.role === 'admin' ? ' (관리자)' : ''}`).join('\n');
    if (!(await adminConfirm({
      title: `${num(targets.length)}명을 완전히 지울까요?`,
      description: `채팅·견적·리뷰·매칭 기록까지 함께 지워지고 되돌릴 수 없어요.\n\n${names}${targets.length > 15 ? `\n외 ${targets.length - 15}명` : ''}`,
      confirmText: '완전히 지우기',
    }))) return;
    const admins = targets.filter((u) => u.role === 'admin').length;
    if (admins && !(await adminConfirm({ title: `관리자 계정 ${admins}개가 들어 있어요`, description: '그래도 함께 지울까요?', confirmText: '함께 지우기' }))) return;
    setWipe({ done: 0, total: targets.length });
    const failed: UserItem[] = [];
    for (const u of targets) {
      try {
        await adminFetch('DELETE', `/api/v1/admin/users/${u.id}`);
        remove(u.id);
        if (u.id === url.open) view.close();
      } catch { failed.push(u); }
      setWipe((w) => (w ? { ...w, done: w.done + 1 } : w));
    }
    setWipe(null);
    setPicks(new Set(failed.map(getId)));
    const ok = targets.length - failed.length;
    if (!failed.length) toast.success(`${num(ok)}명을 지웠어요`);
    else toast.error(`${num(ok)}명을 지웠고 ${failed.map(nameOf).join(', ')}님은 지우지 못했어요. 이어진 기록이 있으면 ‘보관하기’를 써 주세요`, { duration: 10000 });
  };

  const { cols, control: colControl } = useCols<UserItem>('users', [
    { key: 'who', head: '유저', sk: 'who', cell: (u) => <Who src={u.profileImageUrl} name={nameOf(u)} sub={u.email || '이메일 없음'} /> },
    { key: 'phone', head: '연락처', w: 134, p: 2, cell: (u) => (u.phone ? <Tel phone={u.phone} /> : <span className="ad3-c2" style={{ margin: 0 }}>—</span>) },
    { key: 'device', head: '가입한 곳', w: 92, p: 4, sk: 'tag', help: '처음 가입한 곳이에요. 앱 알림을 켰거나 앱으로 로그인한 기록이 있으면 앱으로 봐요.', cell: (u) => { const [label, tone] = deviceOf(u.signupDevice?.platform); return <Tag tone={tone}>{label}</Tag>; } },
    {
      key: 'pro', head: '사회자 프로필', w: 146, p: 3, sk: 'two', help: '사회자로 등록한 회원만 보여요. 승인된 프로필만 고객에게 보여요.',
      cell: (u) => { const p = u.proProfile; if (!p) return <span className="ad3-c2" style={{ margin: 0 }}>—</span>; const [label, tone] = proStatus(p.status); return <><Tag sm tone={tone}>{label}</Tag>{p.isEmpty && <Tag sm tone="red">빈 프로필</Tag>}<span className="ad3-c2">사진 {p.imageCount} · 서비스 {p.serviceCount}</span></>; },
    },
    { key: 'joined', head: '가입한 날', w: 96, p: 3, cell: (u) => <span className="ad3-num">{formatYmd(kstYmd(u.createdAt))}</span> },
    { key: 'role', head: '권한', w: 124, align: 'r', sk: 'tag', help: '플래너로 고르면 어느 업체 소속인지 물어봐요.', cell: (u) => <>{roleSelect(u)}{u.plannerPartner && <span className="ad3-c2">{u.plannerPartner.partnerName}</span>}</> },
  ] satisfies Col<UserItem>[]);

  const excel = async () => {
    const rows = await fetchAllAdminRows<UserItem & { paymentCount?: number }>({ fetchPage: async (page, limit) => parseUsers(await adminFetch('GET', `/api/v1/admin/users?${params(page, limit)}`, undefined, { cache: false })) });
    if (!rows.length) return 0;
    exportRowsToXls('admin-users', '유저 관리', rows, [
      { header: '번호', value: (_, i) => i + 1 },
      { header: '유저ID', value: (r) => r.id },
      { header: '이름', value: (r) => r.name },
      { header: '이메일', value: (r) => r.email },
      { header: '연락처', value: (r) => formatPhone(r.phone) },
      { header: '가입기기', value: (r) => deviceOf(r.signupDevice?.platform)[0] },
      { header: '권한', value: (r) => roleName(r.role) },
      { header: '프로필상태', value: (r) => (r.proProfile ? proStatus(r.proProfile.status)[0] : '') },
      { header: '프로필사진수', value: (r) => r.proProfile?.imageCount ?? '' },
      { header: '서비스수', value: (r) => r.proProfile?.serviceCount ?? '' },
      { header: '결제수', value: (r) => r.paymentCount ?? '' },
      { header: '가입일', value: (r) => formatExportDate(r.createdAt, true) },
    ]);
    return rows.length;
  };

  const d = one.data;
  /** 목록 줄이 있으면 그 값부터 보이고, 상세가 오면 채운다 */
  const u: UserItem | null = view.row || d?.user || null;
  const digits = /^[\d-]{4,}$/.test(q);

  return (
    <>
      <Split
        viewKey={key}
        count={list.total}
        unit="명"
        onReset={() => setUrl({ q: '', from: '', to: '' })}
        chips={[
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
          rangeText(range) && { key: 'range', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
        ]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 또는 이메일" /></Ctl>
            <Ctl title="가입한 날"><CtlRange value={range} onChange={(r) => setUrl(r)} /></Ctl>
            {colControl}
            <Ctl title="내려받기" help="지금 거르기 그대로 모두 받아요."><CtlExcel run={excel} /></Ctl>
          </>
        }
        bar={
          <PickBar n={picks.size} unit="명" onClear={() => { if (!wipe) setPicks(new Set()); }}>
            <Hb className="solid" busy={!!wipe} onClick={() => void dropPicked()}>{wipe ? `지우는 중 ${wipe.done}/${wipe.total}` : '완전히 지우기'}</Hb>
          </PickBar>
        }
        detail={view.id && (
          <Detail
            id={view.id}
            title="회원"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            actions={u && (
              <PopMenu label="더 보기" items={[
                { key: 'copy', label: '회원 번호 복사', onClick: () => void copyText(u.id, '회원 번호를 복사했어요') },
                { key: 'archive', label: '보관하기', onClick: () => void archive(u) },
                { key: 'drop', label: '완전히 지우기', onClick: () => void drop(u) },
              ]}
              ><IcMore size={18} /></PopMenu>
            )}
            foot={<Foot><Link href={`/admin/chat-connections?q=${encodeURIComponent(u?.name || '')}`}>대화 보기</Link><Link className="main" href={`/admin/users/${view.id}`}>자세히 고치기</Link></Foot>}
          >
            <ErrorNote error={one.error} what="회원을" onRetry={one.reload} />
            {!u ? (one.error ? null : <DetailSkeleton />) : (
              <>
                <div className="ad3-hero">
                  <FaceZoom src={u.profileImageUrl} name={u.name} />
                  <div>
                    <p className="ad3-hero-t">{nameOf(u)}</p>
                    <p className="ad3-hero-s">{u.email || '이메일 없음'}</p>
                  </div>
                  {roleSelect(u)}
                </div>
                <Sec title="기본 정보">
                  <Info rows={[
                    ['연락처', u.phone ? <Tel phone={u.phone} /> : '아직 없어요'],
                    ['가입한 날', formatKstDateTime(u.createdAt)],
                    ['가입한 곳', [deviceOf(u.signupDevice?.platform)[0], d?.user.authProviders?.map((a) => providerName(a.provider)).join(' · ')].filter(Boolean).join(' · ')],
                    ['계정', d && (d.user.isBanned ? <><Tag tone="red">차단</Tag> {d.user.banReason}</> : d.user.isActive === false ? <Tag>보관됨</Tag> : <Tag tone="green">쓰는 중</Tag>)],
                  ]}
                  />
                </Sec>
                {u.proProfile && (
                  <Sec title="사회자 프로필">
                    <Info rows={[
                      ['상태', <><Tag key="s" tone={proStatus(u.proProfile.status)[1]}>{proStatus(u.proProfile.status)[0]}</Tag>{u.proProfile.isEmpty && <> <Tag tone="red">빈 프로필</Tag></>}</>],
                      ['채운 것', `사진 ${u.proProfile.imageCount ?? '—'} · 서비스 ${u.proProfile.serviceCount ?? '—'}`],
                    ]}
                    />
                    <div className="ad3-acts" style={{ marginTop: 12 }}>
                      <Link className="ad3-hb blue" href={`/admin/pros/${u.proProfile.id}/edit`}>사회자 고치기</Link>
                      <a className="ad3-hb" href={`/pros/${u.proProfile.id}`} target="_blank" rel="noreferrer">공개 페이지</a>
                    </div>
                  </Sec>
                )}
                {(u.role === 'planner' || u.plannerPartner) && (
                  <Sec title="플래너 업체"><PlannerAssignPanel userId={u.id} userName={nameOf(u)} onChanged={() => { clearAdminFetchCache('/admin/users'); void list.refresh(); void one.reload(); }} /></Sec>
                )}
                <Sec title="기록">
                  {!d ? <p className="ad3-c2" style={{ margin: 0 }}>불러오는 중</p> : (
                    <Info rows={[
                      ['채팅', `${num(d.user._count?.chatRooms ?? d.relations.chatRooms?.length)}개`],
                      ['매칭 요청', `${num(d.user._count?.matchRequests ?? d.relations.matchRequests?.length)}번`],
                      ['견적', `${num(d.relations.quotations?.length)}건`],
                      ['결제', d.relations.payments?.length ? `${num(d.relations.payments.length)}건 · ${won(d.relations.payments.filter((p) => ['completed', 'escrowed', 'settled'].includes(p.status || '')).reduce((a, p) => a + (p.amount || 0), 0))}` : '아직 없어요'],
                      ['쓴 리뷰', `${num(d.user._count?.reviews ?? d.relations.reviews?.length)}개`],
                    ]}
                    />
                  )}
                </Sec>
              </>
            )}
          </Detail>
        )}
      >
        <ErrorNote error={list.error} what="회원을" onRetry={list.reload} />
        <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>명</p></div>
        <Table
          list={list}
          cols={cols}
          getId={getId}
          openId={view.id}
          onOpen={view.open}
          picks={{ ids: picks, onChange: (n) => { if (!wipe) setPicks(n); }, label: (id) => `${nameOf(list.rows.find((r) => r.id === id))} 고르기` }}
          rowLabel={(r) => `${nameOf(r)} ${roleName(r.role)}`}
          empty={q
            ? { title: `‘${q}’에 맞는 회원이 없어요`, desc: digits ? '이 목록은 이름과 이메일만 찾아요' : from || to ? '가입한 날을 풀고 다시 찾아볼까요?' : '이름이나 이메일을 다시 확인해 주세요', ...(digits ? { action: '번호로 찾기', onAction: () => openPalette(q) } : from || to ? { action: '전체에서 다시 찾기', onAction: () => setUrl({ from: '', to: '' }) } : {}) }
            : { title: '이 기간에 가입한 회원이 없어요', ...(from || to ? { action: '모두 보기', onAction: () => setUrl({ from: '', to: '' }) } : {}) }}
        />
        <More list={list} unit="명" />
      </Split>
      <PlannerAssignModal
        user={plannerPick}
        onClose={() => setPlannerPick(null)}
        onDone={(partnerName) => {
          const id = plannerPick?.id;
          setPlannerPick(null);
          toast.success(`${partnerName} 플래너로 배정했어요`);
          if (id) setRow(id, { role: 'planner', plannerPartner: { plannerId: '', partnerId: '', partnerName, isActive: true } });
        }}
      />
    </>
  );
}
