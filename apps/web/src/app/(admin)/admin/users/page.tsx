'use client';

import { useState, useEffect } from 'react';
import Link from 'next/link';
import { AdminProfilePhoto } from '../_components/AdminProfilePhoto';
import { Trash2 } from '@/app/(admin)/admin/_components/admin-icons';
import toast from 'react-hot-toast';
import { AdminErrorPanel, extractAdminError, type AdminErrorInfo } from '../_components/ErrorPanel';
import { AdminDateFilter, type AdminDateRange } from '../_components/AdminDateFilter';
import { AdminExportButton, exportRowsToXls, fetchAllAdminRows, formatExportDate } from '../_components/AdminExportButton';
import { AdminTerm } from '../_components/AdminHelpTooltip';
import { AdminInfiniteScroll, appendUniqueById } from '../_components/AdminInfiniteScroll';
import { adminFetch } from '../_components/adminFetch';
import { useAdminRefresh } from '../_components/adminRefresh';
import { adminConfirm } from '../_components/adminDialog';
import { PlannerAssignModal } from '../_components/plannerPartnersAdmin';
import { AdminListCard, AdminTableScroll } from '../_components/AdminListCard';
import { RollingNumber } from '../_components/AdminNumber';
import { AdminSearchField } from '../_components/AdminSearchField';
// 안드로이드 앱(2.0.6)에서 tel: 이 오류 화면이 되지 않게 시트로(261012)
import { handleAppLinkClick } from '@/components/AppLinkSheet';

interface UserItem {
  id: string;
  name: string;
  email: string;
  /** 서버 목록 API 가 이미 내려주고 있다 (admin.service listUsers select) */
  phone?: string | null;
  role: string;
  profileImageUrl: string | null;
  createdAt: string;
  paymentCount: number;
  signupDevice?: {
    platform: string;
    label: string;
    source: string;
  };
  proProfile: null | {
    id: string;
    status: 'draft' | 'pending' | 'approved' | 'rejected' | 'suspended';
    hasIntro: boolean;
    imageCount: number;
    serviceCount: number;
    isEmpty: boolean;
  };
  /** 플래너면 소속 업체(261215 회원관리에서 업체 골라 배정) */
  plannerPartner?: null | { plannerId: string; partnerId: string; partnerName: string; isActive: boolean };
}

function parseUsersPayload(data: any): { rows: UserItem[]; total: number } {
  const rows = Array.isArray(data?.data)
    ? data.data
    : Array.isArray(data?.items)
      ? data.items
      : Array.isArray(data)
        ? data
        : [];
  const total = Number(data?.total ?? data?.meta?.total ?? data?.pagination?.total ?? rows.length);
  return { rows, total: Number.isFinite(total) ? total : rows.length };
}

/** 권한 칩(회원 관리 · 유저 탭) */
const DEVICE_TONE: Record<string, string> = { ios: 'blue', android: 'green', web: '' };
/** 사회자 프로필 상태 → [이름, 뱃지 색] */
const PRO_STATUS: Record<string, [string, string]> = {
  approved: ['승인', 'green'],
  pending: ['승인 대기', 'orange'],
  rejected: ['반려', 'red'],
  suspended: ['정지', ''],
  draft: ['작성 중', ''],
};



const roleLabel: Record<string, string> = {
  general: '일반',
  user: '일반',
  pro: '사회자',
  business: '비즈',
  admin: '관리자',
  planner: '플래너',
};

/** 저장은 숫자만(01012345678) 또는 하이픈 포함 — 보기 좋게 통일해서 표시 */
function formatPhone(raw?: string | null): string {
  const d = String(raw ?? '').replace(/[^0-9]/g, '');
  if (!d) return '';
  if (d.length === 11) return `${d.slice(0, 3)}-${d.slice(3, 7)}-${d.slice(7)}`;
  if (d.length === 10) return `${d.slice(0, 3)}-${d.slice(3, 6)}-${d.slice(6)}`;
  return String(raw ?? '');
}

export default function AdminUsersPage() {
  const [users, setUsers] = useState<UserItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [exporting, setExporting] = useState(false);
  const [search, setSearch] = useState('');
  /* 권한 탭(전체·고객·사회자·비즈·관리자)은 뺐다(2026-10-05 사장) — 늘 전체. 서버 거르기 인자는 그대로 둔다 */
  const filterRole: string = '전체';
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [lastError, setLastError] = useState<AdminErrorInfo | null>(null);
  const [dateRange, setDateRange] = useState<AdminDateRange>({ startDate: '', endDate: '' });
  const LIMIT = 20;

  const fetchUsers = async (p = page, s = search, r = filterRole, range = dateRange, append = false) => {
    if (append) setLoadingMore(true);
    else setLoading(true);
    setLastError(null);
    try {
      const params: any = { page: p, limit: LIMIT };
      if (s) params.search = s;
      if (r !== '전체') params.role = r;
      if (range.startDate) params.startDate = range.startDate;
      if (range.endDate) params.endDate = range.endDate;
      const data = await adminFetch('GET', `/api/v1/admin/users?${new URLSearchParams(params).toString()}`, undefined, { cache: false });
      const { rows: nextUsers, total: nextTotal } = parseUsersPayload(data);
      setUsers((prev) => append ? appendUniqueById(prev, nextUsers) : nextUsers);
      setTotal(nextTotal);
      setPage(p);
    } catch (e: any) {
      const err = extractAdminError(e);
      setLastError(err);
      toast.error(`유저 목록 로드 실패${err.status ? ` (${err.status})` : ''}: ${err.message}`, { duration: 6000 });
    } finally {
      if (append) setLoadingMore(false);
      else setLoading(false);
    }
  };

  useEffect(() => { fetchUsers(); }, []);

  // 플래너로 고르면 업체를 골라야 배정된다(261215 사장 '회원관리에서 셀렉해서 배정')
  const [plannerPick, setPlannerPick] = useState<{ id: string; name: string } | null>(null);

  const handleRoleChange = async (id: string, role: string) => {
    const cur = users.find((u) => u.id === id);
    if (role === 'planner') {
      setPlannerPick({ id, name: cur?.name || '회원' });
      return;
    }
    if (cur?.plannerPartner) {
      // 플래너였던 계정 — 업체 배정도 같이 푼다(쓴 견적서·판매 기록은 그대로)
      if (!(await adminConfirm({ title: `${cur.name}님의 ${cur.plannerPartner.partnerName} 플래너 배정도 풀까요?`, description: `권한을 ${roleLabel[role] || role}(으)로 바꾸면 빌지 화면을 못 써요. 쓴 빌지·판매 기록은 그대로예요.`, confirmText: '바꾸기' }))) return;
      try {
        await adminFetch('POST', `/api/v1/admin/planner-sales/users/${id}/unassign`, {});
        await adminFetch('PATCH', `/api/v1/admin/users/${id}/role`, { role });
        toast.success('권한을 바꾸고 플래너 배정을 풀었어요');
        setUsers((prev) => prev.map((u) => (u.id === id ? { ...u, role, plannerPartner: null } : u)));
      } catch { toast.error('변경 실패'); }
      return;
    }
    const message = role === 'pro'
      ? '이 유저를 사회자(pro)로 전환할까요? 프로필이 없으면 승인된 사회자 프로필이 자동 생성됩니다.'
      : `권한을 ${role}로 변경하시겠습니까?`;
    if (!(await adminConfirm(message))) return;
    try {
      const result = await adminFetch('PATCH', `/api/v1/admin/users/${id}/role`, { role });
      toast.success(role === 'pro' ? '사회자 계정으로 전환되었습니다' : '권한이 변경되었습니다');
      setUsers((prev) => prev.map((u) => u.id === id ? {
        ...u,
        role: result?.role || role,
        ...(result?.proProfile !== undefined ? { proProfile: result.proProfile } : {}),
      } : u));
    } catch { toast.error('변경 실패'); }
  };

  const handleDelete = async (id: string, name: string) => {
    if (!(await adminConfirm(`${name}님을 삭제하시겠습니까? 이 작업은 되돌릴 수 없습니다.`))) return;
    try {
      await adminFetch('DELETE', `/api/v1/admin/users/${id}`);
      toast.success('삭제되었습니다');
      setUsers((prev) => prev.filter((u) => u.id !== id));
      setSelectedMap((prev) => { const n = new Map(prev); n.delete(id); return n; });
      setTotal((t) => t - 1);
    } catch (e: any) {
      const msg = e?.response?.data?.message || e?.message || '';
      toast.error(`삭제 실패: ${msg} — 연관 데이터(채팅/결제/메시지 등)가 있으면 "보관처리" 를 사용해주세요`, { duration: 8000 });
    }
  };

  // ─── 다중 선택 + 일괄 완전삭제 ───
  const [selectedMap, setSelectedMap] = useState<Map<string, UserItem>>(new Map());
  const [bulkDeleting, setBulkDeleting] = useState(false);
  const [bulkDone, setBulkDone] = useState(0);
  const [bulkTotal, setBulkTotal] = useState(0);

  const toggleSelect = (user: UserItem) => {
    if (bulkDeleting) return;
    setSelectedMap((prev) => {
      const next = new Map(prev);
      if (next.has(user.id)) next.delete(user.id); else next.set(user.id, user);
      return next;
    });
  };
  const allLoadedSelected = users.length > 0 && users.every((u) => selectedMap.has(u.id));
  const toggleSelectAllLoaded = () => {
    if (bulkDeleting) return;
    setSelectedMap((prev) => {
      const next = new Map(prev);
      if (users.length > 0 && users.every((u) => next.has(u.id))) {
        users.forEach((u) => next.delete(u.id));
      } else {
        users.forEach((u) => next.set(u.id, u));
      }
      return next;
    });
  };
  const clearSelection = () => { if (!bulkDeleting) setSelectedMap(new Map()); };

  const handleBulkDelete = async () => {
    const targets = Array.from(selectedMap.values());
    if (targets.length === 0) return;
    const preview = targets.slice(0, 15)
      .map((u) => `· ${u.name} (${u.email || '이메일 없음'})${u.role === 'admin' ? ' ⚠️관리자' : ''}`)
      .join('\n');
    const more = targets.length > 15 ? `\n…외 ${targets.length - 15}명` : '';
    const warn = `다음 ${targets.length}명을 완전삭제합니다.\n이 작업은 되돌릴 수 없으며, 각 계정의 채팅·견적·리뷰·매칭 등 연관 데이터도 함께 영구 삭제됩니다.\n\n${preview}${more}\n\n정말 진행하시겠습니까?`;
    if (!(await adminConfirm(warn))) return;
    const adminTargets = targets.filter((u) => u.role === 'admin');
    if (adminTargets.length > 0 && !(await adminConfirm(`선택에 관리자 계정 ${adminTargets.length}건이 포함되어 있습니다. 그래도 삭제할까요?`))) return;

    setBulkDeleting(true);
    setBulkTotal(targets.length);
    setBulkDone(0);
    const failed: { name: string; reason: string }[] = [];
    const failedMap = new Map<string, UserItem>();
    for (const u of targets) {
      try {
        await adminFetch('DELETE', `/api/v1/admin/users/${u.id}`);
        setUsers((prev) => prev.filter((x) => x.id !== u.id));
        setTotal((t) => Math.max(0, t - 1));
      } catch (e: any) {
        const reason = e?.response?.data?.message || e?.message || '오류';
        failed.push({ name: u.name, reason });
        failedMap.set(u.id, u);
      } finally {
        setBulkDone((d) => d + 1);
      }
    }
    setSelectedMap(failedMap); // 실패한 계정만 선택 유지 (재시도/보관처리용)
    setBulkDeleting(false);
    const okCount = targets.length - failed.length;
    if (failed.length === 0) {
      toast.success(`${okCount}명 완전삭제 완료`);
    } else {
      toast.error(
        `성공 ${okCount}명 / 실패 ${failed.length}명 — 실패: ${failed.map((f) => f.name).join(', ')}. 연관데이터로 막힌 계정은 "보관처리"를 사용하세요`,
        { duration: 10000 },
      );
    }
  };

  const handleExport = async () => {
    setExporting(true);
    try {
      const rows = await fetchAllAdminRows<UserItem>({
        fetchPage: async (p, limit) => {
          const params: any = { page: p, limit };
          if (search) params.search = search;
          if (filterRole !== '전체') params.role = filterRole;
          if (dateRange.startDate) params.startDate = dateRange.startDate;
          if (dateRange.endDate) params.endDate = dateRange.endDate;
          const data = await adminFetch('GET', `/api/v1/admin/users?${new URLSearchParams(params).toString()}`, undefined, { cache: false });
          const parsed = parseUsersPayload(data);
          return { rows: parsed.rows, total: parsed.total };
        },
      });

      exportRowsToXls('admin-users', '유저 관리', rows, [
        { header: '번호', value: (_, index) => index + 1 },
        { header: '유저ID', value: (row) => row.id },
        { header: '이름', value: (row) => row.name },
        { header: '이메일', value: (row) => row.email },
        { header: '연락처', value: (row) => formatPhone(row.phone) },
        { header: '가입기기', value: (row) => row.signupDevice?.label || 'Web' },
        { header: '권한', value: (row) => roleLabel[row.role] || row.role },
        { header: '프로필상태', value: (row) => row.proProfile?.status || '' },
        { header: '프로필사진수', value: (row) => row.proProfile?.imageCount ?? '' },
        { header: '서비스수', value: (row) => row.proProfile?.serviceCount ?? '' },
        { header: '결제수', value: (row) => row.paymentCount },
        { header: '가입일', value: (row) => formatExportDate(row.createdAt, true) },
      ]);
      toast.success(`${rows.length.toLocaleString()}명 엑셀 다운로드 완료`);
    } catch (e: any) {
      toast.error(`엑셀 다운로드 실패: ${e?.response?.data?.message || e?.message || ''}`);
    } finally {
      setExporting(false);
    }
  };

  const hasMore = users.length < total;

  // 머리 오른쪽 새로고침(종 옆) — 지금 검색·권한·기간 그대로
  useAdminRefresh(() => fetchUsers(1, search, filterRole, dateRange));

  return (
    <div className="space-y-5">
        <AdminErrorPanel error={lastError} label="유저 목록" />

        {selectedMap.size > 0 && (
          <div className="adm-selbar">
            <span className="text-sm font-bold text-red-700">{selectedMap.size}명 선택됨</span>
            {bulkDeleting && (
              <span className="text-xs font-semibold text-red-500">삭제 중… {bulkDone}/{bulkTotal}</span>
            )}
            <div className="ml-auto flex gap-2">
              <button
                onClick={clearSelection}
                disabled={bulkDeleting}
                className="rounded-lg bg-white px-3 py-2 text-xs font-bold text-gray-600 hover:bg-gray-100 disabled:opacity-50"
              >
                선택 해제
              </button>
              <button
                onClick={handleBulkDelete}
                disabled={bulkDeleting}
                className="flex items-center gap-1.5 rounded-lg bg-red-600 px-3.5 py-2 text-xs font-bold text-white hover:bg-red-700 disabled:opacity-50"
              >
                <Trash2 size={13} />
                {bulkDeleting ? '삭제 중…' : `선택 ${selectedMap.size}명 완전삭제`}
              </button>
            </div>
          </div>
        )}

        {/* 검색·조회기간 = 유저 표와 한 카드(2026-10-05 사장 '필터링 및 검색 섹션과 유저테이블 화면 합쳐줘') — AdminListCard.
            제목은 레이아웃 머리(회원 관리 · 유저 탭)가 그린다 */}
        <AdminListCard
          filter={<>
            <div className="adm-toolbar">
              <AdminSearchField className="grow" value={search} onChange={setSearch} onSubmit={(search) => { setPage(1); fetchUsers(1, search, filterRole, dateRange); }} placeholder="이름 또는 이메일 검색" />
              <span className="adm-count">총 <b><RollingNumber value={total} /></b>명</span>
              <AdminExportButton loading={exporting} onClick={handleExport} />
            </div>
            <AdminDateFilter
              value={dateRange}
              onApply={(range) => {
                setDateRange(range);
                setPage(1);
                fetchUsers(1, search, filterRole, range);
              }}
            />
          </>}
        >
          <AdminTableScroll>
            <table className="w-full">
              <thead>
                <tr className="border-b border-gray-200 bg-gray-50">
                  <th className="w-10 px-3 py-3 text-center">
                    <input
                      type="checkbox"
                      checked={allLoadedSelected}
                      onChange={toggleSelectAllLoaded}
                      disabled={bulkDeleting || users.length === 0}
                      className="h-4 w-4 cursor-pointer accent-red-600 align-middle"
                      title="현재 목록 전체 선택/해제"
                    />
                  </th>
                  <th className="text-left px-4 py-3">유저</th>
                  <th className="text-left px-4 py-3">연락처</th>
                  <th className="text-center px-4 py-3"><AdminTerm term="가입기기">가입기기</AdminTerm></th>
                  <th className="text-center px-4 py-3"><AdminTerm term="권한">권한</AdminTerm></th>
                  <th className="text-center px-4 py-3"><AdminTerm term="프로프로필">사회자 프로필</AdminTerm></th>
                  <th className="text-center px-4 py-3">결제</th>
                  <th className="text-center px-4 py-3">가입일</th>
                  <th className="text-center px-4 py-3" aria-label="관리" />
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-100">
                {loading ? (
                  Array.from({ length: 6 }).map((_, i) => (
                    <tr key={i}>
                      <td colSpan={9} className="px-4 py-3">
                        <div className="flex items-center gap-3">
                          <div className="skeleton h-9 w-9 rounded-full" />
                          <div className="flex-1 space-y-2">
                            <div className="skeleton h-3 w-44" />
                            <div className="skeleton h-3 w-72 max-w-full" />
                          </div>
                          <div className="skeleton h-8 w-20" />
                        </div>
                      </td>
                    </tr>
                  ))
                ) : users.length === 0 ? (
                  <tr><td colSpan={9} className="adm-empty">검색 결과가 없어요</td></tr>
                ) : users.map((user) => (
                  <tr key={user.id} className={`transition-colors ${selectedMap.has(user.id) ? 'bg-red-50/60' : 'hover:bg-gray-50'}`}>
                    <td className="w-10 px-3 py-3 text-center">
                      <input
                        type="checkbox"
                        checked={selectedMap.has(user.id)}
                        onChange={() => toggleSelect(user)}
                        disabled={bulkDeleting}
                        className="h-4 w-4 cursor-pointer accent-red-600 align-middle"
                      />
                    </td>
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-3">
                        <AdminProfilePhoto src={user.profileImageUrl} name={user.name} />
                        <span className="min-w-0">
                          <span className="adm-cell-main">{user.name}</span>
                          <span className="adm-cell-sub">{user.email}</span>
                        </span>
                      </div>
                    </td>
                    <td className="px-4 py-3 whitespace-nowrap">
                      {user.phone ? (
                        <a href={`tel:${user.phone}`} onClick={handleAppLinkClick} className="font-semibold text-[#3182F6] tabular-nums hover:underline">
                          {formatPhone(user.phone)}
                        </a>
                      ) : (
                        <span className="text-gray-300">—</span>
                      )}
                    </td>
                    <td className="px-4 py-3 text-center">
                      <span className={`adm-badge ${DEVICE_TONE[user.signupDevice?.platform || 'web'] || ''}`}>
                        {user.signupDevice?.label || '웹'}
                      </span>
                    </td>
                    <td className="px-4 py-3 text-center">
                      <select
                        value={user.role}
                        onChange={(e) => handleRoleChange(user.id, e.target.value)}
                        className={`adm-role ${user.role}`}
                        aria-label={`${user.name} 권한`}
                      >
                        <option value="general">고객</option>
                        <option value="pro">사회자</option>
                        <option value="business">비즈</option>
                        <option value="admin">관리자</option>
                        <option value="planner">플래너</option>
                      </select>
                      {user.plannerPartner && (
                        <div className="mt-1 text-[11px] font-semibold text-[#3182F6]" title="소속 플래너 업체">{user.plannerPartner.partnerName}</div>
                      )}
                    </td>
                    <td className="px-4 py-3 text-center">
                      {user.proProfile ? (
                        <div className="flex flex-col items-center gap-0.5">
                          <span className={`adm-badge ${PRO_STATUS[user.proProfile.status]?.[1] || ''}`}>{PRO_STATUS[user.proProfile.status]?.[0] || user.proProfile.status}</span>
                          <span className="text-[12px] text-[#B0B8C1]">
                            사진 {user.proProfile.imageCount} · 서비스 {user.proProfile.serviceCount}
                          </span>
                          {user.proProfile.isEmpty && (
                            <span className="text-[10px] text-red-500 font-bold">빈 프로필</span>
                          )}
                        </div>
                      ) : (
                        <span className="text-[11px] text-gray-300">—</span>
                      )}
                    </td>
                    <td className="px-4 py-3 text-center tabular-nums">{user.paymentCount}</td>
                    <td className="px-4 py-3 text-center whitespace-nowrap text-[13px] text-[#8B95A1]">
                      {new Date(user.createdAt).toLocaleDateString('ko-KR', { year: '2-digit', month: '2-digit', day: '2-digit' })}
                    </td>
                    <td className="px-4 py-3 text-center">
                      <div className="flex items-center justify-center gap-1">
                        <Link href={`/admin/users/${user.id}`} className="adm-btn weak sm">
                          상세
                        </Link>
                        <button
                          type="button"
                          onClick={() => handleDelete(user.id, user.name)}
                          className="adm-btn icon sm ghost text-[#F04452]"
                          aria-label={`${user.name} 삭제`}
                        >
                          <Trash2 size={14} />
                        </button>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </AdminTableScroll>

          <AdminInfiniteScroll
            hasMore={hasMore}
            loading={loadingMore}
            loaded={users.length}
            total={total}
            onLoadMore={() => {
              if (!hasMore || loading || loadingMore) return;
              fetchUsers(page + 1, search, filterRole, dateRange, true);
            }}
            itemLabel="명"
          />
        </AdminListCard>
      {plannerPick && (
        <PlannerAssignModal
          user={plannerPick}
          onClose={() => setPlannerPick(null)}
          onDone={(partnerName) => {
            const id = plannerPick.id;
            setPlannerPick(null);
            toast.success(`${partnerName} 플래너로 배정했어요`);
            setUsers((prev) => prev.map((u) => (u.id === id ? { ...u, role: 'planner', plannerPartner: { plannerId: '', partnerId: '', partnerName, isActive: true } } : u)));
          }}
        />
      )}
    </div>
  );
}
