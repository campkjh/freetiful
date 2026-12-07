'use client';

import { Fragment, useEffect, useRef, useState } from 'react';
import toast from 'react-hot-toast';
import { AdminErrorPanel, extractAdminError, type AdminErrorInfo } from '../_components/ErrorPanel';
import { AdminDateFilter, type AdminDateRange } from '../_components/AdminDateFilter';
import { AdminInfiniteScroll } from '../_components/AdminInfiniteScroll';
import { AdminListCard, AdminTableScroll } from '../_components/AdminListCard';
import { RollingNumber } from '../_components/AdminNumber';
import { AdminRadioGroup } from '../_components/AdminRadioGroup';
import { AdminSearchField } from '../_components/AdminSearchField';
import { adminFetch } from '../_components/adminFetch';
import { useAdminRefresh } from '../_components/adminRefresh';
import { formatKstDateTime, formatPhone, formatYmd, kstToday } from '../_components/adminEvent';

/* ─────────────────────────────────────────────────────────────
 * 알림톡 발송(261207 사장 "알림톡이 제대로 발송이 되었는지 어드민에서 확인할 수 있게끔").
 * 대행사(NCP · Solapi) 발송 기록을 그대로 읽어 — 누구에게 · 어떤 알림톡이 · 실제로 카카오톡에 도착했는지 · 못 받았으면 왜인지.
 * API GET /admin/alimtalk (admin-alimtalk.service) — 하루씩 대행사 조회 + 캐시, 최대 31일.
 * ──────────────────────────────────────────────────────────── */

type Result = 'success' | 'fail' | 'pending';
type Audience = 'customer' | 'pro' | 'admin' | 'unknown';
type Provider = 'ncp' | 'solapi' | 'none';

interface AlimRow {
  id: string;
  provider: Provider;
  templateCode: string;
  label: string;
  audience: Audience;
  title: string | null;
  to: string;
  requestedAt: string;
  completedAt: string | null;
  result: Result;
  code: string | null;
  reason: string | null;
  content: string;
  user: { id: string; name: string; role: string } | null;
  accounts: number;
  adminPhone: boolean;
}

interface Kind { code: string; label: string; audience: Audience; provider: Provider; total: number; success: number; fail: number; pending: number }

interface AlimResp {
  range: { startDate: string; endDate: string; clamped: boolean; maxDays: number };
  providers: { ncp: boolean; solapi: boolean; matchProvider: string };
  warnings: string[];
  summary: { total: number; success: number; fail: number; pending: number };
  kinds: Kind[];
  reasons: { reason: string; count: number }[];
  counts: { all: number; success: number; fail: number; pending: number };
  total: number;
  page: number;
  limit: number;
  data: AlimRow[];
}

const LIMIT = 50;
const PROVIDER_LABEL: Record<Provider, string> = { ncp: 'NCP', solapi: 'Solapi', none: '보내기 전' };
const AUDIENCE_LABEL: Record<Audience, string> = { customer: '고객', pro: '사회자', admin: '운영자', unknown: '' };
const ROLE_LABEL: Record<string, string> = { general: '고객', pro: '사회자', business: '비즈', admin: '관리자' };
const RESULT_BADGE: Record<Result, [string, string]> = {
  success: ['green', '도착'],
  fail: ['red', '못 받음'],
  pending: ['orange', '확인 중'],
};

/** 못 받은 이유 → 운영자가 할 일 */
function reasonHint(reason: string) {
  if (/72시간|미사용/.test(reason)) return '최근 3일 카카오톡을 안 썼거나 알림톡을 막았어요 — 앱 푸시로만 받아요';
  if (/수신 차단/.test(reason)) return '카카오톡에서 알림톡 받기를 막아 두었어요 — 앱 푸시로만 받아요';
  if (/차단/.test(reason)) return '프리티풀 카카오 채널을 차단했어요 — 앱 푸시로만 받아요';
  if (/전화번호 형식/.test(reason)) return '회원 전화번호가 휴대폰 번호 형식이 아니에요 — 번호를 고쳐야 받아요';
  if (/전송경로 없음/.test(reason)) return '카카오톡을 쓰지 않는 번호예요';
  if (/템플릿|설정|대행사|오류/.test(reason)) return '우리 쪽 설정·템플릿 문제예요 — 개발 확인이 필요해요';
  return '';
}

const pct = (a: number, b: number) => (b > 0 ? Math.round((a / b) * 1000) / 10 : 0);

function rangeText(r?: { startDate: string; endDate: string }) {
  if (!r) return '';
  return r.startDate === r.endDate ? `${formatYmd(r.startDate)} 하루` : `${formatYmd(r.startDate)} ~ ${formatYmd(r.endDate)}`;
}

function hhmm(iso: string | null) {
  if (!iso) return '';
  return formatKstDateTime(iso).split(' ').pop() || '';
}

export default function AdminAlimtalkPage() {
  const today = kstToday();
  const [range, setRange] = useState<AdminDateRange>({ startDate: today, endDate: today });
  const [result, setResult] = useState<'all' | Result>('all');
  const [template, setTemplate] = useState('');
  const [reason, setReason] = useState('');
  const [q, setQ] = useState('');
  const [meta, setMeta] = useState<AlimResp | null>(null);
  const [rows, setRows] = useState<AlimRow[]>([]);
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [openId, setOpenId] = useState<string | null>(null);
  const [lastError, setLastError] = useState<AdminErrorInfo | null>(null);
  const seq = useRef(0);

  type Opts = { range: AdminDateRange; result: 'all' | Result; template: string; reason: string; q: string };
  const cur = (): Opts => ({ range, result, template, reason, q });

  const load = async (p = 1, o: Opts = cur(), append = false) => {
    const my = ++seq.current;
    if (append) setLoadingMore(true);
    else setLoading(true);
    setLastError(null);
    try {
      const params = new URLSearchParams({ page: String(p), limit: String(LIMIT) });
      if (o.range.startDate) params.set('startDate', o.range.startDate);
      if (o.range.endDate) params.set('endDate', o.range.endDate);
      if (o.result !== 'all') params.set('result', o.result);
      if (o.template) params.set('template', o.template);
      if (o.reason) params.set('reason', o.reason);
      if (o.q.trim()) params.set('q', o.q.trim());
      const data: AlimResp = await adminFetch('GET', `/api/v1/admin/alimtalk?${params.toString()}`, undefined, { cache: false });
      if (my !== seq.current) return;
      setMeta(data);
      setRows((prev) => (append ? [...prev, ...data.data.filter((r) => !prev.some((x) => x.id === r.id))] : data.data));
      setPage(p);
      if (!append) setOpenId(null);
    } catch (e) {
      if (my !== seq.current) return;
      const err = extractAdminError(e);
      setLastError(err);
      toast.error(`알림톡 기록을 불러오지 못했어요${err.status ? ` (${err.status})` : ''}: ${err.message}`, { duration: 6000 });
    } finally {
      if (my === seq.current) {
        if (append) setLoadingMore(false);
        else setLoading(false);
      }
    }
  };

  useEffect(() => {
    load(1);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  useAdminRefresh(() => load(1));

  const apply = (patch: Partial<Opts>) => {
    const next = { ...cur(), ...patch };
    if (patch.range !== undefined) setRange(next.range);
    if (patch.result !== undefined) setResult(next.result);
    if (patch.template !== undefined) setTemplate(next.template);
    if (patch.reason !== undefined) setReason(next.reason);
    if (patch.q !== undefined) setQ(next.q);
    load(1, next);
  };

  const s = meta?.summary;
  const big = (v?: number) => (meta ? <RollingNumber value={v || 0} /> : '—');
  const hasMore = !!meta && rows.length < meta.total;
  const failTop = meta?.reasons[0];

  return (
    <div className="space-y-5">
      <div className="adm-grid grid-cols-2 lg:grid-cols-4">
        <div className="adm-stat">
          <p className="adm-stat-label">보낸 알림톡</p>
          <p className="adm-stat-value">{big(s?.total)}<small>건</small></p>
          <p className="adm-stat-sub">{meta ? rangeText(meta.range) : '불러오는 중'}</p>
        </div>
        <div className="adm-stat">
          <p className="adm-stat-label">카카오톡 도착</p>
          <p className="adm-stat-value" style={s && s.total > 0 ? { color: 'var(--admin-green)' } : undefined}>{big(s?.success)}<small>건</small></p>
          <p className="adm-stat-sub">{s ? `도착률 ${pct(s.success, s.total)}%` : '—'}</p>
        </div>
        <div className="adm-stat">
          <p className="adm-stat-label">못 받음</p>
          <p className="adm-stat-value" style={s?.fail ? { color: 'var(--admin-red)' } : undefined}>{big(s?.fail)}<small>건</small></p>
          <p className="adm-stat-sub">{failTop ? `가장 많은 이유 · ${failTop.reason}` : s ? '모두 도착했어요' : '—'}</p>
        </div>
        <div className="adm-stat">
          <p className="adm-stat-label">확인 중</p>
          <p className="adm-stat-value" style={s?.pending ? { color: 'var(--admin-orange)' } : undefined}>{big(s?.pending)}<small>건</small></p>
          <p className="adm-stat-sub">카카오 결과를 기다리는 중</p>
        </div>
      </div>

      {meta && (meta.warnings.length > 0 || meta.range.clamped || (!meta.providers.ncp && !meta.providers.solapi)) && (
        <div className="adm-stack" style={{ gap: 8 }}>
          {!meta.providers.ncp && !meta.providers.solapi && <p className="adm-note">알림톡 대행사(NCP·Solapi) 키가 서버에 없어 기록을 볼 수 없어요</p>}
          {meta.warnings.map((w) => <p key={w} className="adm-note">{w}</p>)}
          {meta.range.clamped && <p className="adm-note adm-op-rule">한 번에 최대 {meta.range.maxDays}일까지 봐요 — {rangeText(meta.range)}만 보여요</p>}
        </div>
      )}

      <div className="adm-grid lg:grid-cols-2">
        <section className="adm-card">
          <div className="adm-card-head">
            <div>
              <h2 className="adm-card-title">종류별</h2>
              <p className="adm-card-sub">누르면 아래 목록을 그 종류만 봐요</p>
            </div>
          </div>
          {!meta ? (
            <div className="adm-skel h-[160px]" />
          ) : meta.kinds.length === 0 ? (
            <p className="adm-alim-empty">이 기간에 보낸 알림톡이 없어요</p>
          ) : (
            <div className="adm-alim-list">
              {meta.kinds.map((k) => {
                const on = template === k.code;
                const rate = pct(k.success, k.total);
                return (
                  <button key={k.code} type="button" className={`adm-alim-item ${on ? 'on' : ''}`} aria-pressed={on}
                    onClick={() => apply({ template: on ? '' : k.code })}>
                    <span className="adm-alim-item-main">
                      <span className="adm-alim-item-title">
                        <span className="adm-alim-ellipsis">{k.label}</span>
                        {AUDIENCE_LABEL[k.audience] && <span className="adm-badge">{AUDIENCE_LABEL[k.audience]}</span>}
                        <span className="adm-alim-prov">{PROVIDER_LABEL[k.provider]}</span>
                      </span>
                      <span className="adm-alim-meter" aria-hidden><i style={{ width: `${rate}%` }} /></span>
                    </span>
                    <span className="adm-alim-num">
                      {k.total.toLocaleString()}건
                      <small className={k.fail ? 'bad' : ''}>{k.fail ? `못 받음 ${k.fail.toLocaleString()}` : '모두 도착'}{k.pending ? ` · 확인 중 ${k.pending}` : ''}</small>
                    </span>
                  </button>
                );
              })}
            </div>
          )}
        </section>

        <section className="adm-card">
          <div className="adm-card-head">
            <div>
              <h2 className="adm-card-title">못 받은 이유</h2>
              <p className="adm-card-sub">대행사·카카오가 알려 준 실패 사유예요</p>
            </div>
          </div>
          {!meta ? (
            <div className="adm-skel h-[160px]" />
          ) : meta.reasons.length === 0 ? (
            <p className="adm-alim-empty">{meta.summary.total ? '이 기간 알림톡은 모두 도착했어요' : '이 기간에 보낸 알림톡이 없어요'}</p>
          ) : (
            <div className="adm-alim-list">
              {meta.reasons.map((r) => {
                const on = reason === r.reason;
                const hint = reasonHint(r.reason);
                return (
                  <button key={r.reason} type="button" className={`adm-alim-item ${on ? 'on' : ''}`} aria-pressed={on}
                    onClick={() => apply(on ? { reason: '' } : { reason: r.reason, result: 'fail' })}>
                    <span className="adm-alim-item-main">
                      <span className="adm-alim-item-title"><span className="adm-alim-ellipsis">{r.reason}</span></span>
                      {hint && <span className="adm-alim-item-sub">{hint}</span>}
                    </span>
                    <span className="adm-alim-num bad">{r.count.toLocaleString()}건<small>{pct(r.count, meta.summary.total)}%</small></span>
                  </button>
                );
              })}
            </div>
          )}
        </section>
      </div>

      <AdminErrorPanel error={lastError} label="알림톡 발송" />

      <AdminListCard
        filter={<>
          <div className="adm-toolbar">
            <AdminSearchField className="grow" value={q} onChange={setQ} onSubmit={(v) => apply({ q: v })} placeholder="이름 · 번호 뒷자리 · 내용" />
            <AdminRadioGroup
              value={result}
              ariaLabel="결과"
              options={[
                { value: 'all', label: '전체', count: meta?.counts.all.toLocaleString() },
                { value: 'success', label: '도착', count: meta?.counts.success.toLocaleString() },
                { value: 'fail', label: '못 받음', count: meta?.counts.fail.toLocaleString() },
                { value: 'pending', label: '확인 중', count: meta?.counts.pending.toLocaleString() },
              ]}
              onChange={(v) => apply({ result: v, ...(v !== 'fail' ? { reason: '' } : {}) })}
            />
            <select value={template} onChange={(e) => apply({ template: e.target.value })} className="adm-input sm adm-select-sm" aria-label="알림톡 종류">
              <option value="">모든 종류</option>
              {(meta?.kinds || []).map((k) => (
                <option key={k.code} value={k.code}>{k.label}{AUDIENCE_LABEL[k.audience] ? ` · ${AUDIENCE_LABEL[k.audience]}` : ''} ({PROVIDER_LABEL[k.provider]})</option>
              ))}
            </select>
            {reason && (
              <button type="button" className="adm-chip on adm-alim-reason-chip" onClick={() => apply({ reason: '' })} aria-label={`'${reason}' 거르기 풀기`}>
                {reason} <span aria-hidden>✕</span>
              </button>
            )}
            <span className="adm-count">총 <b><RollingNumber value={meta?.total || 0} /></b>건</span>
          </div>
          <AdminDateFilter value={range} onApply={(r) => apply({ range: r })} />
        </>}
      >
        <AdminTableScroll>
          <table className="adm-table">
            <thead>
              <tr>
                <th>보낸 시각</th>
                <th>받는 사람</th>
                <th>결과</th>
                <th>알림톡</th>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                Array.from({ length: 6 }).map((_, i) => <tr key={i}><td colSpan={4}><div className="adm-skel h-[44px]" /></td></tr>)
              ) : rows.length === 0 ? (
                <tr><td colSpan={4} className="adm-empty">조건에 맞는 알림톡이 없어요</td></tr>
              ) : rows.map((r) => {
                const open = openId === r.id;
                const [tone, text] = RESULT_BADGE[r.result];
                const who = r.user?.name || (r.adminPhone ? '운영자 번호' : '회원 아님');
                const role = r.user ? ROLE_LABEL[r.user.role] || r.user.role : '';
                return (
                  <Fragment key={r.id}>
                    <tr className={`adm-alim-tr ${open ? 'open' : ''}`} onClick={() => setOpenId(open ? null : r.id)} aria-expanded={open}>
                      <td className="whitespace-nowrap">
                        <span className="adm-cell-main adm-num">{formatKstDateTime(r.requestedAt)}</span>
                        <span className="adm-cell-sub">{PROVIDER_LABEL[r.provider]}</span>
                      </td>
                      <td>
                        <span className="adm-cell-main">{who}{role && <span className="adm-alim-role">{role}</span>}</span>
                        <span className="adm-cell-sub adm-num">{formatPhone(r.to) || '번호 없음'}{r.accounts > 1 ? ` · 같은 번호 계정 ${r.accounts}개` : ''}</span>
                      </td>
                      <td className="adm-reason">
                        <span className={`adm-badge ${tone}`}>{text}</span>
                        <span className="adm-cell-sub adm-wrap">
                          {r.result === 'success' ? `${hhmm(r.completedAt)} 도착` : r.result === 'fail' ? r.reason : '카카오 결과 기다리는 중'}
                        </span>
                      </td>
                      <td>
                        <span className="adm-cell-main">{r.label}</span>
                        <span className="adm-cell-sub">{r.title && r.title !== r.label ? r.title : AUDIENCE_LABEL[r.audience] ? `${AUDIENCE_LABEL[r.audience]}에게` : r.templateCode}</span>
                      </td>
                    </tr>
                    {open && (
                      <tr className="adm-alim-detail">
                        <td colSpan={4}>
                          {r.content ? <p className="adm-alim-content">{r.content}</p> : <p className="adm-alim-content muted">대행사까지 가지 않아 보낸 글이 없어요</p>}
                          <p className="adm-alim-meta">
                            {[
                              PROVIDER_LABEL[r.provider],
                              r.templateCode && `템플릿 ${r.templateCode}`,
                              r.code && `결과 코드 ${r.code}`,
                              r.completedAt && `처리 ${formatKstDateTime(r.completedAt)}`,
                              r.result === 'fail' && r.reason && reasonHint(r.reason),
                            ].filter(Boolean).join(' · ')}
                          </p>
                        </td>
                      </tr>
                    )}
                  </Fragment>
                );
              })}
            </tbody>
          </table>
        </AdminTableScroll>

        <AdminInfiniteScroll
          hasMore={hasMore}
          loading={loadingMore}
          loaded={rows.length}
          total={meta?.total || 0}
          onLoadMore={() => {
            if (!hasMore || loading || loadingMore) return;
            load(page + 1, cur(), true);
          }}
        />
      </AdminListCard>
    </div>
  );
}
