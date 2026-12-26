'use client';

/**
 * 플래너 업체 관리(261215 사장 '플래너 업체 관리 같은거 어드민에 하나 · 회원관리에서 셀렉해서 배정').
 *  · PlannerPartnersAdmin = /admin/planner-partners 본문 — 왼쪽에서 업체를 고르고 이름·수수료·가격을 바꾸면
 *    오른쪽 플래너 화면 미리보기가 바로 바뀐다. 가운데 = 소속 플래너(줄을 누르면 상세).
 *  · PlannerAssignModal = 회원관리 목록에서 권한을 '플래너'로 고를 때 업체를 고르는 창.
 *  · PlannerAssignPanel = 회원 상세의 '플래너 업체' 칸(배정·옮기기·풀기).
 * 배정 = POST /admin/planner-sales/users/:id/assign · 풀기 = .../unassign(플래너 권한이었으면 일반 회원으로). 쓴 견적서·판매 기록은 그대로.
 * 고객에게 보내는 링크는 플래너가 플래너 탭(/planner)에서 견적서를 쓰고 [공유하기]로 보내는 결제 링크(토스)다 — 어드민은 링크를 안 보낸다.
 */
import { useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import toast from 'react-hot-toast';
import { SalesStyles, won as salesWon } from '@/components/sales/salesUi';
import { tierOf } from '@/lib/api/sales.api';
import { adminFetch } from './adminFetch';
import { adminConfirm } from './adminDialog';
import { formatPhone, formatYmd, kstYmd } from './adminEvent';
import { copyText, Empty, ErrorNote, failText, Field, Foot, Hb, Info, Input, Modal, num, ro, Sec, Select, Sk, Stats, Switch, Tag, Tel, won } from './ad3/bits';
import { Ctl, CtlBox, CtlRows, CtlSearch, CtlSwitch, CtlWide } from './ad3/controls';
import { AdminHeadActions, useLeaveGuard, useSaveKey } from './ad3/head';
import { useAdOne, useUrlState } from './ad3/hooks';
import { IcCheck, IcPlus } from './ad3/icons';
import { roleName } from './ad3/people';
import { Phone } from './ad3/phone';
import { Detail, Split } from './ad3/split';
import { Table, type Col } from './ad3/table';

type Tally = { sent: number; paidCount: number; sales: number; refunds: number; net: number; commission: number; freetiful: number };
type Product = { key: string; name: string; price: number };
type PlannerUser = { id: string; name: string; email: string | null; phone: string | null; role: string };
type Planner = { id: string; name: string; phone: string | null; isActive: boolean; createdAt: string; tally: Tally; user: PlannerUser | null };
type Partner = { id: string; name: string; commissionRate: number; products: Product[]; accessToken: string; isActive: boolean; memo: string | null; tally: Tally; planners: Planner[] };
export type PartnerLite = { id: string; name: string; isActive: boolean; commissionRate: number; plannerCount: number };
type FoundUser = { id: string; name: string; email: string | null; phone: string | null; role: string; salesPlanner: { id: string; name: string } | null };

const API = '/api/v1/admin/planner-sales';
const origin = () => (typeof window === 'undefined' ? 'https://freetiful.com' : window.location.origin);
const digits = (s: string) => s.replace(/[^0-9]/g, '');
const comma = (s: string) => (s ? Number(s).toLocaleString('ko-KR') : '');
const UNLINK = { title: '플래너 배정을 풀까요?', description: '플래너 권한이면 일반 회원으로 돌아가고 견적서 화면을 못 써요. 쓴 견적서와 판매 기록은 그대로예요.', confirmText: '배정 풀기' };

const assignUser = (userId: string, partnerId: string, setRole: boolean): Promise<{ partnerName: string }> =>
  adminFetch('POST', `${API}/users/${userId}/assign`, { partnerId, setRole });

/** 업체 짧은 목록 */
function usePartnerList(enabled = true) {
  const { data, error } = useAdOne<PartnerLite[]>(enabled ? 'partners' : null, async () => (await adminFetch('GET', `${API}/partners`, undefined, { cache: false })).partners);
  return error ? [] : data;
}

// ── /admin/planner-partners 본문 ─────────────────────────────────────────────

type Draft = { name: string; rate: string; products: Array<{ key: string; name: string; price: string }> };
const NEW = 'new';
/** 새 업체의 상품은 서버가 만든다(스탠다드 35만 · 프리미엄 45만) — 미리보기에만 쓴다 */
const BASE_PRODUCTS: Draft['products'] = [{ key: 'standard', name: '스탠다드 사회자', price: '350000' }, { key: 'premium', name: '프리미엄 사회자', price: '450000' }];
const draftOf = (p: Partner | null): Draft => (p
  ? { name: p.name, rate: String(p.commissionRate), products: p.products.map((x) => ({ key: x.key, name: x.name, price: String(x.price) })) }
  : { name: '', rate: '30', products: BASE_PRODUCTS });

export function PlannerPartnersAdmin() {
  const [url, setUrl, shut] = useUrlState({ p: '', open: '' });
  const { data: ov, error, reload } = useAdOne<{ month: string; partners: Partner[] }>('overview', () => adminFetch('GET', `${API}/overview`, undefined, { cache: false }));
  const partners = ov?.partners || [];
  const making = url.p === NEW;
  const p = making ? null : partners.find((x) => x.id === url.p) || partners[0] || null;

  const saved = useMemo(() => draftOf(p), [p]);
  const [draft, setDraft] = useState<Draft>(saved);
  // 값이 같으면(스위치를 눌러 다시 받은 때) 고치던 글을 지킨다
  const savedKey = `${p?.id || NEW}|${JSON.stringify(saved)}`;
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { setDraft(saved); }, [savedKey]);
  const dirty = JSON.stringify(draft) !== JSON.stringify(saved);
  const ready = !!draft.name.trim() && draft.products.every((x) => x.price) && draft.rate !== '';
  const [busy, setBusy] = useState(false);
  const [adding, setAdding] = useState(false);
  useLeaveGuard(dirty);

  const go = async (id: string) => {
    if (dirty && !(await adminConfirm({ title: '저장하지 않고 옮길까요?', description: '바꾼 내용이 사라져요.', confirmText: '옮기기', cancelText: '계속 고치기' }))) return;
    setUrl({ p: id, open: '' });
  };

  const act = async (fn: () => Promise<unknown>, done: string, fail: string) => {
    setBusy(true);
    try {
      const r = await fn();
      await reload();
      toast.success(done);
      return r;
    } catch (e) {
      toast.error(failText(e, fail));
      return null;
    } finally {
      setBusy(false);
    }
  };
  const save = async () => {
    if (!dirty || !ready || busy) return;
    if (making) {
      const made = (await act(() => adminFetch('POST', `${API}/partners`, { name: draft.name.trim(), commissionRate: Number(draft.rate) }), `${draft.name.trim()} 업체를 만들었어요`, '업체를 만들지 못했어요')) as { id?: string } | null;
      if (made) setUrl({ p: made.id || '' });
      return;
    }
    if (!p) return;
    await act(
      () => adminFetch('PATCH', `${API}/partners/${p.id}`, { name: draft.name.trim(), commissionRate: Number(draft.rate), products: draft.products.map((x) => ({ key: x.key, name: x.name, price: Number(x.price) })) }),
      '저장했어요. 이미 쓴 견적서는 쓴 때 금액 그대로예요', '저장하지 못했어요',
    );
  };
  useSaveKey(() => void save(), dirty);

  const patchPlanner = (pl: Planner, isActive: boolean) => act(() => adminFetch('PATCH', `${API}/planners/${pl.id}`, { isActive }), isActive ? `${pl.name} 플래너를 다시 켰어요` : `${pl.name} 플래너를 껐어요`, '바꾸지 못했어요');

  const linked = p?.planners.filter((x) => x.user) || [];
  // 배정은 풀렸지만 판매 기록이 있는 플래너도 옅게 보인다
  const loose = p?.planners.filter((x) => !x.user && (x.tally.sent > 0 || x.tally.paidCount > 0)) || [];
  const rows = [...linked, ...loose];
  const at = rows.findIndex((x) => x.id === url.open);
  const pl = at >= 0 ? rows[at] : null;
  const openAt = (i: number) => setUrl({ open: rows[i].id }, url.open ? 'replace' : 'push');

  const cols: Col<Planner>[] = [
    { key: 'name', head: '플래너', sk: 'two', cell: (x) => <><span className="ad3-c1 b">{x.name}</span><span className="ad3-c2">{x.user ? x.user.email || '이메일 없음' : '배정이 풀려 기록만 남았어요'}</span></> },
    { key: 'phone', head: '연락처', w: 128, p: 3, cell: (x) => { const t = x.user?.phone ?? x.phone; return t ? <Tel phone={t} /> : '—'; } },
    { key: 'role', head: '권한', w: 84, p: 4, sk: 'tag', cell: (x) => (x.user ? <Tag tone={x.user.role === 'planner' ? 'green' : 'gray'}>{roleName(x.user.role)}</Tag> : '—') },
    { key: 'tally', head: '이 달 결제', w: 118, p: 2, align: 'r', sk: 'two', cell: (x) => <><span className="ad3-c1 b ad3-num">{won(x.tally.net)}</span><span className="ad3-c2">{num(x.tally.paidCount)}건</span></> },
    { key: 'on', head: '사용', w: 66, align: 'r', sk: 'tag', cell: (x) => (x.user ? <Switch on={x.isActive} label={`${x.name} 사용`} busy={busy} onChange={(v) => void patchPlanner(x, v)} /> : null) },
  ];

  const rate = Number(draft.rate) || 0;

  return (
    <>
      {dirty && (
        <AdminHeadActions>
          <Hb onClick={() => setDraft(saved)} disabled={busy}>되돌리기</Hb>
          <Hb tone="dark" onClick={() => void save()} busy={busy} disabled={!ready}>{making ? '만들기' : '저장하기'}</Hb>
        </AdminHeadActions>
      )}
      <Split
        viewKey={p?.id || NEW}
        controlsTitle="업체 · 가격"
        chips={[{ key: 'p', label: making ? '새 업체' : p?.name || '업체' }]}
        controls={
          <>
            <Ctl title="업체">
              {!ov && !error ? <Sk h={36} style={{ borderRadius: 10 }} /> : (
                <>
                  <CtlRows
                    label="플래너 업체"
                    value={making ? NEW : p?.id || ''}
                    options={[
                      ...partners.map((x) => ({ value: x.id, label: x.isActive ? x.name : `${x.name} (쉬는 중)`, n: `${x.planners.filter((k) => k.user).length}명` })),
                      ...(making ? [{ value: NEW, label: draft.name.trim() || '새 업체' }] : []),
                    ]}
                    onChange={(v) => void go(v)}
                  />
                  {!making && <div style={{ marginTop: 6 }}><CtlWide onClick={() => void go(NEW)}><IcPlus size={15} />업체 추가하기</CtlWide></div>}
                </>
              )}
            </Ctl>
            {(p || making) && (
              <>
                <Ctl title="이름과 수수료" help="수수료는 결제 금액에서 업체가 가져가는 몫이에요.">
                  <CtlBox>
                    <Field label="업체 이름" required><Input value={draft.name} maxLength={40} placeholder="예) 예시플랜 웨딩" onChange={(e) => setDraft({ ...draft, name: e.target.value })} /></Field>
                    <Field label="업체 수수료" required><Input unit="%" inputMode="numeric" value={draft.rate} onChange={(e) => setDraft({ ...draft, rate: String(Math.min(90, Number(digits(e.target.value)) || 0)) })} /></Field>
                  </CtlBox>
                </Ctl>
                <Ctl title="사회자 가격" help={making ? '새 업체는 이 가격으로 만들어져요. 만든 뒤에 고칠 수 있어요.' : 'VAT 포함이에요. 플래너는 둘 중 하나를 고르고 금액은 못 바꿔요. 이미 쓴 견적서는 쓴 때 금액 그대로예요.'}>
                  <CtlBox>
                    {draft.products.map((x, i) => (
                      <Field key={x.key} label={x.name}>
                        <Input unit="원" inputMode="numeric" disabled={making} value={comma(x.price)} bad={!x.price} onChange={(e) => setDraft({ ...draft, products: draft.products.map((y, j) => (j === i ? { ...y, price: digits(e.target.value) } : y)) })} />
                      </Field>
                    ))}
                  </CtlBox>
                </Ctl>
              </>
            )}
            {p && (
              <>
                <Ctl title="쓰기">
                  <CtlSwitch label="이 업체 쓰기" help="끄면 소속 플래너가 견적서를 새로 못 써요. 쓴 견적서는 그대로예요."><Switch on={p.isActive} label={`${p.name} 쓰기`} busy={busy} onChange={(v) => void act(() => adminFetch('PATCH', `${API}/partners/${p.id}`, { isActive: v }), v ? '다시 켰어요' : '껐어요', '바꾸지 못했어요')} /></CtlSwitch>
                </Ctl>
                <Ctl title="업체 관리자 링크" help="플래너별 판매와 수수료를 읽기만 하는 링크예요. 업체 담당자에게 직접 보내 주세요.">
                  <CtlWide onClick={() => void copyText(`${origin()}/partner/${p.accessToken}`, '업체 관리자 링크를 복사했어요')}>링크 복사하기</CtlWide>
                  <CtlWide
                    disabled={busy}
                    onClick={async () => {
                      if (await adminConfirm({ title: '링크를 새로 만들까요?', description: '지금 링크는 바로 못 쓰게 돼요.', confirmText: '새로 만들기' })) void act(() => adminFetch('PATCH', `${API}/partners/${p.id}`, { rotateToken: true }), '새 링크를 만들었어요. 복사해서 다시 보내 주세요', '새로 만들지 못했어요');
                    }}
                  >새 링크 만들기</CtlWide>
                </Ctl>
              </>
            )}
          </>
        }
        detail={pl && p && (
          <Detail
            id={pl.id}
            title="플래너"
            onClose={() => shut({ open: '' })}
            onPrev={at > 0 ? () => openAt(at - 1) : null}
            onNext={at < rows.length - 1 ? () => openAt(at + 1) : null}
            foot={<Foot>{pl.user && <Link href={`/admin/users/${pl.user.id}`}>회원 보기</Link>}<Link className="main" href={`/admin/planner-sales?tab=orders&partner=${p.id}&planner=${pl.id}`}>판매 보기</Link></Foot>}
          >
            <div className="ad3-hero"><div><p className="ad3-hero-t">{pl.name}</p><p className="ad3-hero-s">{p.name} 플래너</p></div>{pl.user ? <Tag tone={pl.isActive ? 'green' : 'gray'}>{pl.isActive ? '쓰는 중' : '꺼 둠'}</Tag> : <Tag>배정 풀림</Tag>}</div>
            <Sec title="계정">
              <Info rows={[
                ['회원 이름', pl.user?.name || '이어진 계정이 없어요'],
                ['권한', pl.user && roleName(pl.user.role)],
                ['이메일', pl.user?.email],
                ['연락처', (pl.user?.phone ?? pl.phone) && <Tel phone={pl.user?.phone ?? pl.phone} />],
                ['배정한 날', formatYmd(kstYmd(pl.createdAt))],
              ]}
              />
            </Sec>
            <Sec title="이 달 판매">
              <Info rows={[
                ['보낸 견적서', `${num(pl.tally.sent)}건`],
                ['결제', `${num(pl.tally.paidCount)}건 · ${won(pl.tally.sales)}`],
                ['환불', pl.tally.refunds > 0 && won(pl.tally.refunds)],
                ['업체 수수료', won(pl.tally.commission)],
              ]}
              />
            </Sec>
            {pl.user && (
              <Sec title="관리">
                <CtlSwitch label="견적서 쓰기" help="끄면 이 플래너만 견적서를 새로 못 써요."><Switch on={pl.isActive} label={`${pl.name} 사용`} busy={busy} onChange={(v) => void patchPlanner(pl, v)} /></CtlSwitch>
                <div style={{ marginTop: 8 }}>
                  <CtlWide disabled={busy} onClick={async () => { if (await adminConfirm({ ...UNLINK, title: `${pl.name}님 플래너 배정을 풀까요?` })) { shut({ open: '' }); void act(() => adminFetch('POST', `${API}/planners/${pl.id}/unlink`, {}), '배정을 풀었어요', '배정을 풀지 못했어요'); } }}>배정 풀기</CtlWide>
                </div>
              </Sec>
            )}
          </Detail>
        )}
      >
        <ErrorNote error={error} what="플래너 업체를" onRetry={reload} />
        <div className="ad3-withphone">
          <div>
            {making ? (
              <Empty title="업체를 만들면 플래너를 배정할 수 있어요" desc={'왼쪽에 이름과 수수료를 적고 [만들기]를 눌러 주세요.\n플래너는 앱 하단 플래너 탭에서 견적서를 써요.'} />
            ) : (
              <>
                {p && (
                  <Stats items={[
                    { label: '플래너', value: linked.length, unit: '명' },
                    { label: '이 달 결제', value: p.tally.paidCount, unit: '건' },
                    { label: '이 달 판매', value: p.tally.net, unit: '원' },
                    { label: '업체 수수료', value: p.tally.commission, unit: '원', tone: 'blue' },
                  ]}
                  />
                )}
                <div className="ad3-listtop">
                  <h2 className="ad3-block-t" style={{ margin: 0 }}>소속 플래너</h2>
                  {p && <div className="r"><Hb tone="blue" onClick={() => setAdding(true)}><IcPlus size={15} />플래너 추가</Hb></div>}
                </div>
                <Table
                  list={{ rows, loading: !ov && !error, stale: false, round: partners.indexOf(p as Partner) }}
                  cols={cols}
                  getId={(x) => x.id}
                  openId={pl?.id}
                  onOpen={(_, i) => openAt(i)}
                  isOff={(x) => !x.user || !x.isActive}
                  skeleton={5}
                  empty={p ? { title: '아직 배정된 플래너가 없어요', desc: '회원 관리에서 권한을 플래너로 바꿔도 배정돼요', action: '플래너 추가', onAction: () => setAdding(true) } : { title: '플래너 업체가 없어요', desc: '제휴 업체를 먼저 만들어 주세요', action: '업체 추가하기', onAction: () => void go(NEW) }}
                />
              </>
            )}
          </div>
          {(p || making) && (
            <div className="side">
              <Phone label="플래너 화면 미리보기" tall={560} bg="#F4F6FA">
                <PlannerPreview draft={draft} planner={linked[0]?.name} />
              </Phone>
              <dl className="ad3-info" style={{ margin: '16px 6px 0' }}>
                {draft.products.map((x) => {
                  const price = Number(x.price) || 0;
                  const cut = Math.round((price * rate) / 100);
                  return <div key={x.key} style={{ gridTemplateColumns: '1fr auto' }}><dt>{x.name.replace(' 사회자', '')} 1건</dt><dd className="ad3-num">업체 {won(cut)}</dd></div>;
                })}
              </dl>
            </div>
          )}
        </div>
      </Split>
      {p && (
        <PlannerAddModal
          open={adding}
          partner={p}
          onClose={() => setAdding(false)}
          onAssign={async (u) => { setAdding(false); await act(() => assignUser(u.id, p.id, false), `${u.name}님을 ${p.name} 플래너로 배정했어요`, '배정하지 못했어요'); }}
        />
      )}
    </>
  );
}

/** 플래너 앱(/planner) '견적서 작성' 화면 모양 — 가격·이름이 바로 비친다 */
function PlannerPreview({ draft, planner }: { draft: Draft; planner?: string }) {
  return (
    <div className="sl-root" style={{ minHeight: '100%' }}>
      <SalesStyles />
      <style>{PREVIEW_CSS}</style>
      <div className="sl-page" style={{ paddingTop: 22 }}>
        <p className="sl-eyebrow">{draft.name.trim() || '새 업체'} · {planner || '예시'} 플래너</p>
        <div className="plx-seg"><span className="on">견적서 작성</span><span>고객 관리</span><span>보낸 견적서</span></div>
        <p className="sl-h1" style={{ marginTop: 18 }}>견적서 작성하기</p>
        <p className="sl-sub">사회자를 고르고 예식 정보를 적으면 고객에게 보낼 견적서(결제 링크)가 만들어져요.</p>
        <div className="sl-field">
          <span className="sl-label">사회자</span>
          <div className="plx-tiers">
            {draft.products.map((x, i) => {
              const tier = tierOf(x.name);
              return (
                <div key={x.key} className={`plx-tier ${tier} ${i === 0 ? 'on' : ''}`}>
                  <span className="plx-check">{i === 0 && <IcCheck size={12} color="#fff" />}</span>
                  <b>{x.name}</b>
                  <span key={x.price} className="plx-price ad3-morph">{salesWon(Number(x.price) || 0)}</span>
                </div>
              );
            })}
          </div>
          <p className="plx-hint">VAT 포함 · 고객 결제 금액이에요</p>
        </div>
        <div className="sl-field"><span className="sl-label">고객</span><div className="sl-input plx-ph">예) 김신랑 · 이신부</div></div>
        <div className="sl-field"><span className="sl-label">고객 휴대폰<i>선택</i></span><div className="sl-input plx-ph">010-0000-0000</div></div>
      </div>
    </div>
  );
}
const PREVIEW_CSS = `
.plx-seg { margin-top: 12px; display: grid; grid-template-columns: repeat(3, 1fr); gap: 2px; padding: 4px; border-radius: 14px; background: #E9ECF1; }
.plx-seg span { display: flex; align-items: center; justify-content: center; height: 38px; border-radius: 11px; color: #6B7684; font-size: 14.5px; font-weight: 600; }
.plx-seg span.on { background: #fff; color: #191F28; box-shadow: 0 1px 3px rgba(0,0,0,.06); }
.plx-tiers { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
.plx-tier { position: relative; display: flex; flex-direction: column; gap: 3px; padding: 16px 14px 14px; border: 1.5px solid #E5E8EB; border-radius: 18px; background: #fff; }
.plx-tier.on { border-color: #3182F6; background: #F4F9FF; }
.plx-tier b { padding-right: 22px; color: #191F28; font-size: 16px; word-break: keep-all; }
.plx-tier.premium b { color: #7A1F2B; }
.plx-check { position: absolute; top: 12px; right: 12px; display: grid; place-items: center; width: 20px; height: 20px; box-sizing: border-box; border: 1.5px solid #D1D6DB; border-radius: 10px; }
.plx-tier.on .plx-check { border-color: #3182F6; background: #3182F6; }
.plx-price { margin-top: 8px; color: #191F28; font-size: 18px; font-weight: 700; font-variant-numeric: tabular-nums; }
.plx-hint { margin: 8px 4px 0; color: #8B95A1; font-size: 12.5px; }
.plx-ph { display: flex; align-items: center; color: #B0B8C1; }
`;

/** 회원을 찾아 이 업체 플래너로 */
function PlannerAddModal({ open, partner, onClose, onAssign }: { open: boolean; partner: Partner; onClose: () => void; onAssign: (u: FoundUser) => Promise<void> }) {
  const [q, setQ] = useState('');
  useEffect(() => { if (open) setQ(''); }, [open]);
  const { data, loading } = useAdOne<FoundUser[]>(open && q.length >= 2 ? q : null, async (term) => (await adminFetch('GET', `${API}/users?q=${encodeURIComponent(term)}`, undefined, { cache: false })).users);
  const pick = async (u: FoundUser) => {
    if (u.salesPlanner && !(await adminConfirm({ title: `${u.name}님은 이미 플래너예요`, description: `${ro(partner.name)} 옮길까요? 그동안 쓴 견적서와 판매 기록은 원래 업체에 그대로 남아요.`, confirmText: '옮기기' }))) return;
    await onAssign(u);
  };
  return (
    <Modal open={open} onClose={onClose} title="어떤 회원을 플래너로 둘까요?" sub={`${partner.name} 소속이 돼요`} foot={<Foot><button type="button" onClick={onClose}>닫기</button></Foot>}>
      <CtlSearch value={q} onSearch={setQ} placeholder="이름 · 이메일 · 휴대폰 4자리 이상" />
      <div style={{ minHeight: 236 }}>
        {q.length < 2 ? <Empty mini plain title="두 글자 이상 적어 주세요" desc="플래너가 먼저 프리티풀에 가입해 있어야 해요" />
          : loading ? <div className="ad3-lines">{[0, 1, 2].map((i) => <div key={i} className="ad3-line"><Sk w={`${70 - i * 12}%`} /></div>)}</div>
            : !data?.length ? <Empty mini title="찾는 회원이 없어요" desc="플래너가 먼저 프리티풀에 가입해야 해요" />
              : (
                <div className="ad3-lines ad3-rise">
                  {data.map((u) => (
                    <button key={u.id} type="button" className="ad3-line" onClick={() => void pick(u)}>
                      <div><span className="ad3-c1 b">{u.name}</span><span className="ad3-c2">{[u.email, formatPhone(u.phone)].filter(Boolean).join(' · ') || '연락처 없음'}</span></div>
                      <Tag tone={u.salesPlanner ? 'blue' : 'gray'}>{u.salesPlanner ? '이미 플래너' : roleName(u.role)}</Tag>
                    </button>
                  ))}
                </div>
              )}
      </div>
    </Modal>
  );
}

// ── 회원관리: 업체 고르는 창 ───────────────────────────────────────────────────

/** 회원관리 목록에서 권한을 '플래너'로 고를 때 — 업체를 골라야 배정된다(권한도 플래너로) */
export function PlannerAssignModal({ user, onClose, onDone }: { user: { id: string; name: string } | null; onClose: () => void; onDone: (partnerName: string) => void }) {
  const partners = usePartnerList(!!user);
  const [pick, setPick] = useState('');
  const [busy, setBusy] = useState(false);
  const [name, setName] = useState('');
  useEffect(() => { if (user) { setName(user.name); setPick(''); } }, [user]);
  const live = (partners ?? []).filter((p) => p.isActive);
  const chosen = pick || (live.length === 1 ? live[0].id : '');

  const submit = async () => {
    if (!user || !chosen || busy) return;
    setBusy(true);
    try {
      onDone((await assignUser(user.id, chosen, true)).partnerName);
    } catch (e) {
      toast.error(failText(e, '배정하지 못했어요'));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Modal
      open={!!user}
      onClose={onClose}
      busy={busy}
      title={`${name}님을 어느 업체 플래너로 둘까요?`}
      sub="앱 하단 플래너 탭에서 견적서를 쓰고 고객을 관리해요"
      foot={<Foot><button type="button" onClick={onClose} disabled={busy}>닫기</button><button type="button" className="main" disabled={!chosen || busy} onClick={() => void submit()}>{busy ? '배정하는 중' : '플래너로 배정'}</button></Foot>}
    >
      {!partners ? <Sk h={36} style={{ borderRadius: 10 }} />
        : !live.length ? <Empty mini title="쓰고 있는 플래너 업체가 없어요" desc="플래너 업체 화면에서 먼저 만들어 주세요" />
          : <CtlRows label="플래너 업체" value={chosen} options={live.map((p) => ({ value: p.id, label: p.name, n: `수수료 ${p.commissionRate}% · ${p.plannerCount}명` }))} onChange={setPick} />}
    </Modal>
  );
}

// ── 회원 상세: 플래너 업체 칸 ─────────────────────────────────────────────────

type UserPlanner = { id: string; name: string; isActive: boolean; partnerId: string; partnerName: string } | null;

export function PlannerAssignPanel({ userId, userName, onChanged }: { userId: string; userName: string; onChanged: () => void }) {
  const partners = usePartnerList();
  const { data, error, reload } = useAdOne<{ planner: UserPlanner }>(userId, () => adminFetch('GET', `${API}/users/${userId}/planner`, undefined, { cache: false }));
  const cur = data?.planner ?? null;
  const [pick, setPick] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => { setPick(cur?.partnerId || ''); }, [cur?.partnerId, userId]);

  const run = useCallback(async (fn: () => Promise<unknown>, done: string, fail: string) => {
    setBusy(true);
    try {
      await fn();
      await reload();
      onChanged();
      toast.success(done);
    } catch (e) {
      toast.error(failText(e, fail));
    } finally {
      setBusy(false);
    }
  }, [reload, onChanged]);

  if (!data && !error) return <Sk h={36} style={{ borderRadius: 10 }} />;
  const picked = partners?.find((p) => p.id === pick);
  return (
    <div style={{ display: 'grid', gap: 8 }}>
      <Select
        value={pick}
        ariaLabel="플래너 업체"
        disabled={busy}
        options={[{ value: '', label: '업체를 골라 주세요' }, ...(partners ?? []).filter((p) => p.isActive || p.id === cur?.partnerId).map((p) => ({ value: p.id, label: p.isActive ? p.name : `${p.name} (쉬는 중)` }))]}
        onChange={setPick}
      />
      <div className="ad3-acts">
        {pick && pick !== cur?.partnerId && (
          <Hb tone="blue" busy={busy} onClick={() => void run(() => assignUser(userId, pick, true), `${userName}님을 ${picked?.name ?? ''} 플래너로 배정했어요`, '배정하지 못했어요')}>{cur ? '이 업체로 옮기기' : '플래너로 배정'}</Hb>
        )}
        {cur && (
          <Hb disabled={busy} onClick={async () => { if (await adminConfirm(UNLINK)) void run(() => adminFetch('POST', `${API}/users/${userId}/unassign`, {}), '배정을 풀었어요', '배정을 풀지 못했어요'); }}>배정 풀기</Hb>
        )}
        {cur && !cur.isActive && <Tag>견적서 쓰기 꺼 둠</Tag>}
        <Link className="ad3-hb" href={cur ? `/admin/planner-partners?p=${cur.partnerId}` : '/admin/planner-partners'}>업체 보기</Link>
      </div>
    </div>
  );
}
