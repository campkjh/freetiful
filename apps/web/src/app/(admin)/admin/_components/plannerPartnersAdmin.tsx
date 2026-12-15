'use client';

/**
 * 플래너 업체 관리(261215 사장 '플래너 업체 관리 같은거 어드민에 하나 · 회원관리에서 셀렉해서 배정').
 *  · PlannerPartnersAdmin = /admin/planner-partners 본문 — 제휴 업체(수수료율·상품·업체 관리자 링크·사용)와 소속 플래너(배정된 계정·이 달 결제),
 *    [＋ 플래너 추가] = 회원을 찾아 이 업체로 배정.
 *  · PlannerAssignModal = 회원관리 목록에서 권한을 '플래너'로 고를 때 업체를 고르는 창.
 *  · PlannerAssignPanel = 회원 상세의 '플래너 업체' 칸(배정·옮기기·풀기).
 * 배정 = POST /admin/planner-sales/users/:id/assign · 풀기 = .../unassign(플래너 권한이었으면 일반 회원으로). 쓴 빌지·판매 기록은 그대로.
 * 고객에게 보내는 링크는 플래너가 플래너 화면(/planner)에서 빌지를 쓰고 [공유하기]로 보내는 결제 링크(토스)다 — 어드민은 링크를 안 보낸다.
 */
import { useCallback, useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import { AdminListCard, AdminTableScroll } from './AdminListCard';
import { AdminSwitch } from './AdminSwitch';
import { adminFetch } from './adminFetch';
import { useAdminRefresh } from './adminRefresh';
import { adminAlert, adminConfirm } from './adminDialog';

type Tally = { sent: number; paidCount: number; sales: number; refunds: number; net: number; commission: number; freetiful: number };
type Product = { key: string; name: string; price: number };
type PlannerUser = { id: string; name: string; email: string | null; phone: string | null; role: string };
type Planner = { id: string; name: string; phone: string | null; isActive: boolean; createdAt: string; tally: Tally; user: PlannerUser | null };
type Partner = { id: string; name: string; commissionRate: number; products: Product[]; accessToken: string; isActive: boolean; memo: string | null; tally: Tally; planners: Planner[] };
export type PartnerLite = { id: string; name: string; isActive: boolean; commissionRate: number; plannerCount: number };
type FoundUser = { id: string; name: string; email: string | null; phone: string | null; role: string; salesPlanner: { id: string; name: string } | null };

const API = '/api/v1/admin/planner-sales';
const won = (n: number) => `${Math.round(n || 0).toLocaleString('ko-KR')}원`;
const phoneView = (d: string | null) => (!d ? '' : d.length === 11 ? `${d.slice(0, 3)}-${d.slice(3, 7)}-${d.slice(7)}` : d);
const origin = () => (typeof window === 'undefined' ? 'https://freetiful.com' : window.location.origin);
const msg = (e: any, f: string) => { const m = e?.response?.data?.message || e?.message; return (Array.isArray(m) ? m[0] : m) || f; };
const ROLE_LABEL: Record<string, string> = { general: '고객', pro: '사회자', business: '비즈', admin: '관리자', planner: '플래너' };

async function copy(text: string, label = '링크') {
  try {
    await navigator.clipboard.writeText(text);
    await adminAlert(`${label}를 복사했어요\n${text}`);
  } catch {
    await adminAlert(`복사하지 못했어요. 직접 골라 복사해 주세요.\n${text}`);
  }
}

function FormRow({ children }: { children: React.ReactNode }) {
  return <div className="flex flex-wrap items-center gap-2 py-1">{children}</div>;
}

/** 업체 짧은 목록 */
function usePartnerList() {
  const [partners, setPartners] = useState<PartnerLite[] | null>(null);
  const load = useCallback(async () => {
    try {
      const r = await adminFetch('GET', `${API}/partners`, undefined, { cache: false });
      setPartners(r.partners);
    } catch {
      setPartners([]);
    }
  }, []);
  useEffect(() => { load(); }, [load]);
  return partners;
}

async function assignUser(userId: string, partnerId: string, setRole: boolean): Promise<{ partnerName: string }> {
  return adminFetch('POST', `${API}/users/${userId}/assign`, { partnerId, setRole });
}

// ── /admin/planner-partners 본문 ─────────────────────────────────────────────

export function PlannerPartnersAdmin() {
  const [ov, setOv] = useState<{ month: string; partners: Partner[] } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [adding, setAdding] = useState(false);
  const [np, setNp] = useState({ name: '', rate: '30', product: '결혼식 1부 전문사회자', price: '350000' });
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      setOv(await adminFetch('GET', `${API}/overview`, undefined, { cache: false }));
      setError(null);
    } catch (e) {
      setError(msg(e, '불러오지 못했어요'));
    }
  }, []);
  useEffect(() => { load(); }, [load]);
  useAdminRefresh(load);

  const create = async () => {
    setBusy(true);
    try {
      await adminFetch('POST', `${API}/partners`, {
        name: np.name,
        commissionRate: Number(np.rate),
        products: [{ key: 'p1', name: np.product, price: Number(np.price.replace(/[^0-9]/g, '')) }],
      });
      setAdding(false);
      setNp({ name: '', rate: '30', product: '결혼식 1부 전문사회자', price: '350000' });
      await load();
    } catch (e) {
      await adminAlert(`업체를 만들지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-5">
      <p className="text-[13px] leading-relaxed text-[var(--admin-muted)]">
        플래너 배정 = 회원관리에서 권한을 <b>플래너</b>로 고르고 업체를 고르면 돼요(여기 [＋ 플래너 추가]로도 돼요). 배정된 플래너는 앱 마이 › 플래너에서 빌지를 쓰고 결제 링크를 고객에게 보내요.
      </p>
      {error && <p className="adm-empty">{error}</p>}
      {!ov ? (
        <p className="adm-empty">불러오는 중…</p>
      ) : (
        ov.partners.map((p) => <PartnerCard key={p.id} p={p} reload={load} />)
      )}
      <div className="adm-card">
        {adding ? (
          <div className="space-y-2 p-1">
            <b className="text-[16px]">새 플래너 업체</b>
            <FormRow>
              <input className="adm-input sm" style={{ width: 200, height: 40 }} placeholder="업체 이름" value={np.name} onChange={(e) => setNp({ ...np, name: e.target.value })} />
              <span className="text-[13px]">수수료</span>
              <input className="adm-input sm" style={{ width: 70, height: 40 }} inputMode="numeric" value={np.rate} onChange={(e) => setNp({ ...np, rate: e.target.value.replace(/[^0-9]/g, '') })} />
              <span className="text-[13px]">%</span>
            </FormRow>
            <FormRow>
              <input className="adm-input sm" style={{ width: 240, height: 40 }} placeholder="기본 상품 이름" value={np.product} onChange={(e) => setNp({ ...np, product: e.target.value })} />
              <input className="adm-input sm" style={{ width: 130, height: 40 }} inputMode="numeric" placeholder="가격(VAT 포함)" value={np.price} onChange={(e) => setNp({ ...np, price: e.target.value.replace(/[^0-9]/g, '') })} />
              <span className="text-[13px]">원</span>
              <button type="button" className="adm-btn primary sm" disabled={busy || !np.name.trim() || !np.price} onClick={create}>만들기</button>
              <button type="button" className="adm-btn ghost sm" onClick={() => setAdding(false)}>닫기</button>
            </FormRow>
            <p className="text-[12px] text-[var(--admin-muted)]">기본 상품은 플래너가 빌지를 쓸 때 누르면 채워지는 버튼이에요. 총액은 플래너가 바꿀 수 있어요.</p>
          </div>
        ) : (
          <button type="button" className="adm-btn weak" onClick={() => setAdding(true)}>＋ 플래너 업체 추가</button>
        )}
      </div>
    </div>
  );
}

function PartnerCard({ p, reload }: { p: Partner; reload: () => Promise<void> }) {
  const [busy, setBusy] = useState(false);
  const [edit, setEdit] = useState<{ name: string; rate: string; product: string; price: string } | null>(null);
  const [adding, setAdding] = useState(false);
  const prod = p.products[0];
  const linked = p.planners.filter((pl) => pl.user);
  const loose = p.planners.filter((pl) => !pl.user && (pl.tally.sent > 0 || pl.tally.paidCount > 0));

  const act = async (fn: () => Promise<any>, done?: string) => {
    setBusy(true);
    try {
      await fn();
      setEdit(null);
      setAdding(false);
      await reload();
      if (done) await adminAlert(done);
    } catch (e) {
      await adminAlert(`처리하지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };
  const patchPartner = (body: any, done?: string) => act(() => adminFetch('PATCH', `${API}/partners/${p.id}`, body), done);

  return (
    <AdminListCard
      filter={
        <>
          <div className="adm-toolbar">
            {edit ? (
              <>
                <input className="adm-input sm" style={{ width: 170 }} value={edit.name} onChange={(e) => setEdit({ ...edit, name: e.target.value })} aria-label="업체 이름" />
                <span className="text-[13px]">수수료</span>
                <input className="adm-input sm" style={{ width: 64 }} inputMode="numeric" value={edit.rate} onChange={(e) => setEdit({ ...edit, rate: e.target.value.replace(/[^0-9]/g, '') })} aria-label="수수료율" />
                <span className="text-[13px]">%</span>
                <input className="adm-input sm" style={{ width: 200 }} value={edit.product} onChange={(e) => setEdit({ ...edit, product: e.target.value })} aria-label="기본 상품" />
                <input className="adm-input sm" style={{ width: 110 }} inputMode="numeric" value={edit.price} onChange={(e) => setEdit({ ...edit, price: e.target.value.replace(/[^0-9]/g, '') })} aria-label="기본 상품 가격" />
                <span className="text-[13px]">원</span>
                <button type="button" className="adm-btn primary sm" disabled={busy || !edit.name.trim()} onClick={() => patchPartner({ name: edit.name, commissionRate: Number(edit.rate), products: [{ key: prod?.key || 'p1', name: edit.product, price: Number(edit.price) }] }, '바꿨어요 — 이미 쓴 빌지는 쓴 때 금액·수수료율 그대로예요')}>저장</button>
                <button type="button" className="adm-btn ghost sm" onClick={() => setEdit(null)}>닫기</button>
              </>
            ) : (
              <>
                <b className="text-[16px]">{p.name}</b>
                <span className="adm-badge blue">수수료 {p.commissionRate}%</span>
                {p.products.map((x) => <span key={x.key} className="adm-badge">{x.name} {won(x.price)}</span>)}
                <button type="button" className="adm-btn ghost sm" onClick={() => setEdit({ name: p.name, rate: String(p.commissionRate), product: prod?.name || '', price: String(prod?.price || '') })}>수정</button>
              </>
            )}
            <span className="grow" />
            <span className="text-[13px]">사용</span>
            <AdminSwitch checked={p.isActive} disabled={busy} onChange={(v) => patchPartner({ isActive: v })} />
          </div>
          <div className="adm-toolbar">
            <span className="text-[13px] text-[var(--admin-muted)]">업체 관리자 링크(플래너별 판매·수수료 읽기만)</span>
            <button type="button" className="adm-btn ghost sm" onClick={() => copy(`${origin()}/partner/${p.accessToken}`, '업체 관리자 링크')}>링크 복사</button>
            <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={async () => {
              if (await adminConfirm({ title: '업체 관리자 링크를 새로 만들까요?', description: '지금 링크는 바로 못 쓰게 돼요.', confirmText: '새로 만들기' })) patchPartner({ rotateToken: true }, '새 링크를 만들었어요 — 복사해서 다시 보내 주세요');
            }}>링크 새로 만들기</button>
            <span className="grow" />
            <span className="adm-count">플래너 <b>{linked.length}</b>명 · 이 달 결제 <b>{p.tally.paidCount}</b>건 · {won(p.tally.net)}</span>
            <button type="button" className="adm-btn primary sm" disabled={busy} onClick={() => setAdding((v) => !v)}>＋ 플래너 추가</button>
          </div>
        </>
      }
    >
      {adding && (
        <div className="px-5 pt-2">
          <UserFindForm
            busy={busy}
            onCancel={() => setAdding(false)}
            onPick={async (u) => {
              if (u.salesPlanner && !(await adminConfirm({ title: `${u.name}님은 이미 플래너예요`, description: `${p.name}(으)로 옮길까요? 그동안 쓴 빌지·판매 기록은 원래 업체에 그대로 남아요.`, confirmText: '옮기기' }))) return;
              act(() => assignUser(u.id, p.id, false), `${u.name}님을 ${p.name} 플래너로 배정했어요`);
            }}
          />
        </div>
      )}
      {linked.length === 0 && loose.length === 0 ? (
        <p className="adm-empty">아직 배정된 플래너가 없어요 — 회원관리에서 권한을 플래너로 고르거나 [＋ 플래너 추가]를 눌러 주세요</p>
      ) : (
        <AdminTableScroll>
          <table className="adm-table">
            <thead>
              <tr><th>플래너</th><th>프리티풀 계정</th><th>연락처</th><th className="r">이 달 결제</th><th>사용</th><th /></tr>
            </thead>
            <tbody>
              {[...linked, ...loose].map((pl) => (
                <tr key={pl.id} style={pl.isActive && pl.user ? undefined : { opacity: 0.5 }}>
                  <td><b>{pl.name}</b></td>
                  <td className="whitespace-nowrap">
                    {pl.user ? (
                      <>
                        <a href={`/admin/users/${pl.user.id}`} className="font-semibold hover:underline">{pl.user.name}</a>{' '}
                        <span className={`adm-badge ${pl.user.role === 'planner' ? 'green' : ''}`}>{ROLE_LABEL[pl.user.role] || pl.user.role}</span>
                        <div className="text-[12px] text-[var(--admin-muted)]">{pl.user.email || '이메일 없음'}</div>
                      </>
                    ) : (
                      <span className="adm-badge">배정 풀림(기록만)</span>
                    )}
                  </td>
                  <td className="whitespace-nowrap">{phoneView(pl.user?.phone ?? pl.phone) || '-'}</td>
                  <td className="r">{pl.tally.paidCount}건 · {won(pl.tally.net)}</td>
                  <td>{pl.user && <AdminSwitch checked={pl.isActive} disabled={busy} onChange={(v) => act(() => adminFetch('PATCH', `${API}/planners/${pl.id}`, { isActive: v }))} />}</td>
                  <td className="r whitespace-nowrap">
                    {pl.user && (
                      <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={async () => {
                        if (await adminConfirm({ title: `${pl.name} 플래너 배정을 풀까요?`, description: '플래너 권한이면 일반 회원으로 돌아가고 빌지 화면을 못 써요. 쓴 빌지·판매 기록은 그대로예요.', confirmText: '배정 풀기' })) {
                          act(() => adminFetch('POST', `${API}/planners/${pl.id}/unlink`, {}), '배정을 풀었어요');
                        }
                      }}>배정 풀기</button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </AdminTableScroll>
      )}
    </AdminListCard>
  );
}

/** 회원 찾기(이름 · 이메일 · 휴대폰 4자리 이상) */
function UserFindForm({ busy, onCancel, onPick }: { busy: boolean; onCancel: () => void; onPick: (u: FoundUser) => void }) {
  const [q, setQ] = useState('');
  const [users, setUsers] = useState<FoundUser[] | null>(null);
  useEffect(() => {
    if (q.trim().length < 2) { setUsers(null); return; }
    const t = window.setTimeout(async () => {
      try {
        const r = await adminFetch('GET', `${API}/users?q=${encodeURIComponent(q.trim())}`, undefined, { cache: false });
        setUsers(r.users);
      } catch { setUsers([]); }
    }, 250);
    return () => window.clearTimeout(t);
  }, [q]);
  return (
    <div className="space-y-1 pb-2">
      <FormRow>
        <b className="text-[14px]">플래너로 배정할 회원</b>
        <input className="adm-input sm" style={{ width: 260 }} placeholder="이름 · 이메일 · 휴대폰 4자리 이상" value={q} onChange={(e) => setQ(e.target.value)} aria-label="회원 찾기" autoFocus />
        <button type="button" className="adm-btn ghost sm" onClick={onCancel}>닫기</button>
      </FormRow>
      {users && (
        <FormRow>
          {users.length === 0 && <span className="text-[12px] text-[var(--admin-muted)]">찾는 회원이 없어요 — 플래너가 먼저 프리티풀에 가입해야 해요</span>}
          {users.map((u) => (
            <button key={u.id} type="button" className="adm-chip" disabled={busy} onClick={() => onPick(u)}>
              {u.name} · {u.email || phoneView(u.phone) || '연락처 없음'} · {ROLE_LABEL[u.role] || u.role}{u.salesPlanner ? ' (이미 플래너)' : ''}
            </button>
          ))}
        </FormRow>
      )}
    </div>
  );
}

// ── 회원관리: 업체 고르는 창 ───────────────────────────────────────────────────

/** 회원관리 목록에서 권한을 '플래너'로 고를 때 — 업체를 골라야 배정된다(권한도 플래너로) */
export function PlannerAssignModal({ user, onClose, onDone }: { user: { id: string; name: string }; onClose: () => void; onDone: (partnerName: string) => void }) {
  const partners = usePartnerList();
  const [pick, setPick] = useState('');
  const [busy, setBusy] = useState(false);
  const [shown, setShown] = useState(false);
  useEffect(() => {
    const r = requestAnimationFrame(() => setShown(true));
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    window.addEventListener('keydown', onKey);
    return () => { cancelAnimationFrame(r); window.removeEventListener('keydown', onKey); };
  }, [onClose]);
  useEffect(() => {
    const live = (partners ?? []).filter((p) => p.isActive);
    if (!pick && live.length === 1) setPick(live[0].id);
  }, [partners, pick]);

  const submit = async () => {
    if (!pick || busy) return;
    setBusy(true);
    try {
      const r = await assignUser(user.id, pick, true);
      onDone(r.partnerName);
    } catch (e) {
      await adminAlert(`배정하지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };

  if (typeof document === 'undefined') return null;
  return createPortal(
    <div className={`admin-shell adm-modal-root${shown ? ' on' : ''}`} role="dialog" aria-modal="true" aria-label="플래너 업체 고르기">
      <button type="button" className="adm-modal-dim" aria-label="닫기" onClick={onClose} />
      <div className="adm-modal">
        <p className="adm-modal-title">{user.name}님을 어느 업체 플래너로 둘까요?</p>
        <div className="mt-4 space-y-2">
          {partners === null && <p className="text-[13px] text-[var(--admin-muted)]">불러오는 중…</p>}
          {partners?.length === 0 && (
            <p className="text-[13px] text-[var(--admin-muted)]">플래너 업체가 없어요. <a href="/admin/planner-partners" className="underline">플래너 업체</a>에서 먼저 만들어 주세요.</p>
          )}
          {partners?.map((p) => (
            <label key={p.id} className={`flex cursor-pointer items-center gap-3 rounded-2xl border px-4 py-3 ${pick === p.id ? 'border-[#3182F6] bg-[#F2F8FF]' : 'border-[#E5E8EB]'}`} style={p.isActive ? undefined : { opacity: 0.5 }}>
              <input type="radio" name="planner-partner" checked={pick === p.id} disabled={!p.isActive} onChange={() => setPick(p.id)} />
              <span className="grow">
                <b className="text-[15px]">{p.name}</b>
                <span className="ml-2 text-[13px] text-[var(--admin-muted)]">수수료 {p.commissionRate}% · 플래너 {p.plannerCount}명{p.isActive ? '' : ' · 중지'}</span>
              </span>
            </label>
          ))}
        </div>
        <p className="adm-modal-note">권한이 플래너로 바뀌고, 앱 마이 › 플래너에서 빌지를 쓰고 결제 링크를 보낼 수 있어요.</p>
        <div className="adm-modal-actions">
          <span className="grow" />
          <button type="button" className="adm-btn ghost" onClick={onClose}>취소</button>
          <button type="button" className="adm-btn primary" disabled={!pick || busy} onClick={submit}>{busy ? '배정 중…' : '플래너로 배정'}</button>
        </div>
      </div>
    </div>,
    document.body,
  );
}

// ── 회원 상세: 플래너 업체 칸 ─────────────────────────────────────────────────

type UserPlanner = { id: string; name: string; isActive: boolean; partnerId: string; partnerName: string } | null;

export function PlannerAssignPanel({ userId, userName, onChanged }: { userId: string; userName: string; onChanged: () => void }) {
  const partners = usePartnerList();
  const [cur, setCur] = useState<UserPlanner | undefined>(undefined);
  const [pick, setPick] = useState('');
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      const r = await adminFetch('GET', `${API}/users/${userId}/planner`, undefined, { cache: false });
      setCur(r.planner);
      setPick(r.planner?.partnerId || '');
    } catch {
      setCur(null);
    }
  }, [userId]);
  useEffect(() => { load(); }, [load]);

  const run = async (fn: () => Promise<any>, done: string) => {
    setBusy(true);
    try {
      await fn();
      await load();
      onChanged();
      await adminAlert(done);
    } catch (e) {
      await adminAlert(`처리하지 못했어요\n${msg(e, '')}`);
    } finally {
      setBusy(false);
    }
  };

  if (cur === undefined) return <p className="text-[13px] text-[var(--admin-muted)]">불러오는 중…</p>;
  const picked = partners?.find((p) => p.id === pick);
  return (
    <div className="space-y-3">
      <p className="text-[14px]">
        {cur ? <><b>{cur.partnerName}</b> 플래너{cur.isActive ? '' : ' (꺼 둠)'}</> : <span className="text-[var(--admin-muted)]">플래너 업체에 배정되지 않았어요</span>}
      </p>
      <div className="flex flex-wrap items-center gap-2">
        <select className="adm-input sm adm-select-sm" style={{ width: 220 }} value={pick} onChange={(e) => setPick(e.target.value)} aria-label="플래너 업체">
          <option value="">업체 고르기</option>
          {(partners ?? []).map((p) => <option key={p.id} value={p.id} disabled={!p.isActive}>{p.name}{p.isActive ? '' : ' (중지)'}</option>)}
        </select>
        <button type="button" className="adm-btn primary sm" disabled={busy || !pick || pick === cur?.partnerId} onClick={() => run(() => assignUser(userId, pick, true), `${userName}님을 ${picked?.name ?? ''} 플래너로 배정했어요`)}>
          {cur ? '이 업체로 옮기기' : '플래너로 배정'}
        </button>
        {cur && (
          <button type="button" className="adm-btn ghost sm" disabled={busy} onClick={async () => {
            if (await adminConfirm({ title: '플래너 배정을 풀까요?', description: '플래너 권한이면 일반 회원으로 돌아가고 빌지 화면을 못 써요. 쓴 빌지·판매 기록은 그대로예요.', confirmText: '배정 풀기' })) {
              run(() => adminFetch('POST', `${API}/users/${userId}/unassign`, {}), '배정을 풀었어요');
            }
          }}>배정 풀기</button>
        )}
        <a href="/admin/planner-partners" className="text-[13px] text-[var(--admin-muted)] underline">플래너 업체 관리</a>
      </div>
    </div>
  );
}
