'use client';

/**
 * 플래너 화면(261214 조앤힐컨설팅부터) — /planner, 하단 탭 '플래너'(플래너 계정은 매칭 자리, 261215). 어드민 회원관리에서 업체 배정한 계정만.
 * 위 칸 3개:
 *  · 견적서 작성 — 사회자 등급(스탠다드 35만 · 프리미엄 45만, 업체 상품 · 금액 고정)을 고르고 고객·예식을 적으면 결제 링크(/pay/<code>)가 생긴다
 *    → [고객에게 견적서 보내기](공유 시트, 카톡 등) → 고객이 토스로 결제 → 판매·업체 수수료로 잡힌다(어드민 /admin/planner-sales · 업체 /partner)
 *  · 고객 관리(CRM) — 상담 중 · 결제 전 · 결제 완료 · 예식 끝 · 보류. 견적서를 쓰면 같은 휴대폰(없으면 이름+예식일) 고객에 붙는다
 *  · 보낸 견적서 — 이번 달 숫자 · 링크 다시 보내기 · 결제 전 취소
 * 고객 화면 미리보기는 같은 창(/pay/<code>?preview=1, 뒤로가기 단추) — 돌아오면 ?done=<code> · ?tab= 로 보던 자리를 되살린다.
 * 로그인 안 했으면 (main) 레이아웃이 로그인 창을 띄우고 이 주소로 돌아온다(AUTH_REQUIRED).
 */
import { useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useAuthStore } from '@/lib/store/auth.store';
import {
  errMsg,
  payUrl,
  previewUrl,
  salesApi,
  tierOf,
  type CustomerInput,
  type CustomerStage,
  type PlannerHome,
  type SalesCustomer,
  type SalesOrderView,
} from '@/lib/api/sales.api';
import { ASSIGN_LABEL, Badge, CheckIcon, SalesStyles, copyText, dateLabel, shareLink, statusView, timeLabel, won } from '@/components/sales/salesUi';

type Tab = 'quote' | 'customers' | 'quotes';
const TABS: Array<{ key: Tab; label: string }> = [
  { key: 'quote', label: '견적서 작성' },
  { key: 'customers', label: '고객 관리' },
  { key: 'quotes', label: '보낸 견적서' },
];
type Form = { productKey: string; customerId: string; customerName: string; customerPhone: string; weddingDate: string; weddingTime: string; venue: string; detail: string };
const EMPTY: Form = { productKey: '', customerId: '', customerName: '', customerPhone: '', weddingDate: '', weddingTime: '', venue: '', detail: '' };
const QUOTE_FILTERS = [
  { key: 'all', label: '전체' },
  { key: 'sent', label: '결제 전' },
  { key: 'paid', label: '결제 완료' },
] as const;
const STAGES: Array<{ key: CustomerStage; label: string; tone: 'gray' | 'orange' | 'blue' | 'green' | 'red' }> = [
  { key: 'lead', label: '상담 중', tone: 'blue' },
  { key: 'quoted', label: '결제 전', tone: 'orange' },
  { key: 'paid', label: '결제 완료', tone: 'green' },
  { key: 'done', label: '예식 끝', tone: 'gray' },
  { key: 'lost', label: '보류', tone: 'gray' },
];
const stageOf = (k: CustomerStage) => STAGES.find((s) => s.key === k) ?? STAGES[0];

const phoneMask = (v: string) => {
  const d = v.replace(/[^0-9]/g, '').slice(0, 11);
  if (d.length < 4) return d;
  if (d.length < 8) return `${d.slice(0, 3)}-${d.slice(3)}`;
  return `${d.slice(0, 3)}-${d.slice(3, d.length === 10 ? 6 : 7)}-${d.slice(d.length === 10 ? 6 : 7)}`;
};
const kstToday = () => new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 10);
/** 예식까지 D-day — 지났으면 '예식 끝' */
function dday(d: string | null): string | null {
  if (!d) return null;
  const diff = Math.round((Date.parse(`${d}T00:00:00Z`) - Date.parse(`${kstToday()}T00:00:00Z`)) / 86400000);
  if (diff === 0) return 'D-DAY';
  return diff > 0 ? `D-${diff}` : '예식 끝';
}
const TIER_NOTE: Record<string, string> = { standard: '검증된 전문사회자', premium: '상위 등급 전문사회자' };

export default function PlannerPage() {
  const router = useRouter();
  const hydrated = useAuthStore((s) => s.hasHydrated);
  const authUser = useAuthStore((s) => s.user);
  const [data, setData] = useState<PlannerHome | null>(null);
  const [error, setError] = useState<{ msg: string; notPlanner: boolean } | null>(null);
  const [tab, setTab] = useState<Tab>('quote');
  const [form, setForm] = useState<Form>(EMPTY);
  const [busy, setBusy] = useState(false);
  const [made, setMade] = useState<SalesOrderView | null>(null);
  const [pendingDone, setPendingDone] = useState<string | null>(null);
  const [qFilter, setQFilter] = useState<(typeof QUOTE_FILTERS)[number]['key']>('all');
  const [openQuote, setOpenQuote] = useState<string | null>(null);
  const [cFilter, setCFilter] = useState<CustomerStage | 'all'>('all');
  const [cSearch, setCSearch] = useState('');
  const [detailId, setDetailId] = useState<string | null>(null);
  const [editing, setEditing] = useState<SalesCustomer | 'new' | null>(null);
  const [picking, setPicking] = useState(false);
  const [toast, setToast] = useState<string | null>(null);

  const say = (t: string) => {
    setToast(t);
    window.setTimeout(() => setToast((x) => (x === t ? null : x)), 2200);
  };

  // 미리보기에서 돌아오면 보던 칸으로(?tab=·?done=)
  useEffect(() => {
    const sp = new URLSearchParams(window.location.search);
    const t = sp.get('tab') as Tab | null;
    if (t && TABS.some((x) => x.key === t)) setTab(t);
    const d = sp.get('done');
    if (d) setPendingDone(d);
  }, []);
  const remember = (q: string) => window.history.replaceState(window.history.state, '', `/planner${q}`);
  const switchTab = (t: Tab) => {
    setTab(t);
    setMade(null);
    remember(t === 'quote' ? '' : `?tab=${t}`);
    window.scrollTo({ top: 0 });
  };

  const load = useCallback(async () => {
    try {
      setData(await salesApi.me());
      setError(null);
    } catch (e: any) {
      setError({ msg: errMsg(e, '불러오지 못했어요'), notPlanner: e?.response?.status === 403 });
    }
  }, []);
  useEffect(() => {
    if (hydrated && authUser) load();
  }, [hydrated, authUser?.id, load]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!pendingDone || !data) return;
    const o = data.orders.find((x) => x.code === pendingDone);
    if (o) { setMade(o); setTab('quote'); }
    setPendingDone(null);
  }, [pendingDone, data]);

  // 등급 하나만 있으면 미리 골라 둔다
  useEffect(() => {
    if (data && !form.productKey && data.products.length === 1) setForm((f) => ({ ...f, productKey: data.products[0].key }));
  }, [data, form.productKey]);

  const quotes = useMemo(() => {
    const list = data?.orders ?? [];
    if (qFilter === 'sent') return list.filter((o) => o.status === 'sent' || o.status === 'waiting_for_deposit');
    if (qFilter === 'paid') return list.filter((o) => o.status === 'paid' || o.status === 'refunded');
    return list;
  }, [data, qFilter]);

  const customers = useMemo(() => {
    const q = cSearch.trim().replace(/-/g, '');
    return (data?.customers ?? []).filter((c) => {
      if (cFilter !== 'all' && c.stage !== cFilter) return false;
      if (!q) return true;
      return c.name.includes(q) || (c.phone ?? '').includes(q) || (c.venue ?? '').includes(q);
    });
  }, [data, cFilter, cSearch]);
  const stageCount = useMemo(() => {
    const m = new Map<string, number>();
    for (const c of data?.customers ?? []) m.set(c.stage, (m.get(c.stage) ?? 0) + 1);
    return m;
  }, [data]);

  const set = (k: keyof Form) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
    const v = e.target.value;
    setForm((f) => ({ ...f, [k]: k === 'customerPhone' ? phoneMask(v) : v }));
  };
  const product = data?.products.find((p) => p.key === form.productKey) ?? null;

  /** 고객으로 견적서 쓰기 — 고객 칸을 채워 견적서 작성으로 */
  const quoteFor = (c: SalesCustomer) => {
    setForm((f) => ({
      ...f,
      customerId: c.id,
      customerName: c.name,
      customerPhone: c.phone ? phoneMask(c.phone) : '',
      weddingDate: c.weddingDate ?? '',
      weddingTime: c.weddingTime ?? '',
      venue: c.venue ?? '',
    }));
    setDetailId(null);
    setPicking(false);
    setTab('quote');
    setMade(null);
    remember('');
    window.scrollTo({ top: 0 });
  };
  const clearCustomer = () => setForm((f) => ({ ...f, customerId: '', customerName: '', customerPhone: '', weddingDate: '', weddingTime: '', venue: '' }));

  const submit = async () => {
    if (busy) return;
    if (!product) return say('스탠다드 · 프리미엄 중에 골라 주세요');
    if (form.customerName.trim().length < 2) return say('고객 이름을 적어 주세요');
    if (!form.weddingDate) return say('예식 날짜를 골라 주세요');
    if (!form.venue.trim()) return say('예식장을 적어 주세요');
    setBusy(true);
    try {
      const o = await salesApi.createBill({
        productKey: product.key,
        customerId: form.customerId || undefined,
        customerName: form.customerName.trim(),
        customerPhone: form.customerPhone || undefined,
        weddingDate: form.weddingDate,
        weddingTime: form.weddingTime || undefined,
        venue: form.venue.trim(),
        detail: form.detail.trim() || undefined,
      });
      setMade(o);
      setForm({ ...EMPTY, productKey: data && data.products.length === 1 ? data.products[0].key : '' });
      window.scrollTo({ top: 0 });
      load();
    } catch (e) {
      say(errMsg(e, '견적서를 만들지 못했어요'));
    } finally {
      setBusy(false);
    }
  };

  const cancel = async (o: SalesOrderView) => {
    if (!window.confirm(`${o.customerName}님 견적서를 취소할까요?\n고객이 링크를 열면 '취소된 견적'으로 보여요.`)) return;
    try {
      await salesApi.cancelBill(o.code);
      say('견적서를 취소했어요');
      load();
    } catch (e) {
      say(errMsg(e, '취소하지 못했어요'));
    }
  };
  /** 견적서 보내기 — 폰은 공유 시트(카톡 등), 안 되면 복사 */
  const share = async (o: SalesOrderView | { code: string; customerName: string; productName: string; amount: number }) => {
    const r = await shareLink(payUrl(o.code), '프리티풀 전문사회자 견적서', `${o.customerName}님, 프리티풀 ${o.productName} 견적서예요(${won(o.amount)}). 링크에서 확인하고 결제할 수 있어요.`);
    if (r === 'copied') say('견적서 링크를 복사했어요');
    else if (r === 'failed') say('공유하지 못했어요 — 링크 복사를 눌러 주세요');
  };
  const copyLink = async (code: string) => {
    say((await copyText(payUrl(code))) ? '견적서 링크를 복사했어요' : '복사하지 못했어요');
  };
  /** 고객 화면 미리보기 — 같은 창, 돌아오면 지금 자리로 */
  const preview = (code: string, back: string) => {
    remember(back);
    router.push(previewUrl(code));
  };

  const saveCustomer = async (body: CustomerInput, id?: string) => {
    try {
      if (id) await salesApi.updateCustomer(id, body);
      else {
        const c = await salesApi.createCustomer(body);
        setDetailId(c.id);
      }
      setEditing(null);
      say(id ? '고객 정보를 고쳤어요' : '고객을 추가했어요');
      await load();
      return true;
    } catch (e) {
      say(errMsg(e, '저장하지 못했어요'));
      return false;
    }
  };
  const removeCustomer = async (c: SalesCustomer) => {
    if (!window.confirm(`${c.name} 고객을 지울까요?\n메모도 함께 지워지고 되돌릴 수 없어요.`)) return;
    try {
      await salesApi.deleteCustomer(c.id);
      setDetailId(null);
      say('고객을 지웠어요');
      load();
    } catch (e) {
      say(errMsg(e, '지우지 못했어요'));
    }
  };

  if (!hydrated || !authUser) {
    return <div className="sl-root"><SalesStyles /><div className="sl-page"><p className="sl-sub" style={{ paddingTop: 80, textAlign: 'center' }}>로그인이 필요해요</p></div></div>;
  }
  if (error && !data) {
    return (
      <div className="sl-root white">
        <SalesStyles />
        <div className="sl-page sl-center" style={{ paddingTop: 110 }}>
          <p className="sl-h1">{error.notPlanner ? '플래너 계정이 아니에요' : '불러오지 못했어요'}</p>
          <p className="sl-sub" style={{ whiteSpace: 'pre-line' }}>{error.notPlanner ? '프리티풀에서 이 계정을 업체 플래너로 배정하면\n견적서를 쓰고 고객에게 보낼 수 있어요.' : error.msg}</p>
          <div style={{ height: 24 }} />
          <Link href="/main" className="sl-btn gray" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', textDecoration: 'none' }}>홈으로</Link>
        </div>
      </div>
    );
  }
  if (!data) {
    return <div className="sl-root"><SalesStyles /><div className="sl-page"><p className="sl-sub" style={{ paddingTop: 80, textAlign: 'center' }}>불러오는 중…</p></div></div>;
  }

  const s = data.summary;
  const detail = detailId ? data.customers.find((c) => c.id === detailId) ?? null : null;
  const picked = form.customerId ? data.customers.find((c) => c.id === form.customerId) ?? null : null;

  return (
    <div className="sl-root">
      <SalesStyles />
      <style dangerouslySetInnerHTML={{ __html: PLANNER_CSS }} />
      <div className="sl-page pl-page">
        <div className="sl-rise">
          <p className="sl-eyebrow">{data.partner.name} · {data.planner.name} 플래너</p>
          <div className="pl-seg" role="tablist" aria-label="플래너 메뉴">
            {TABS.map((t) => (
              <button key={t.key} type="button" role="tab" aria-selected={tab === t.key} className={tab === t.key ? 'on' : ''} onClick={() => switchTab(t.key)}>
                {t.label}
              </button>
            ))}
          </div>
        </div>

        {tab === 'quote' && made ? (
          <div className="sl-rise" key={`done-${made.code}`}>
            <div className="sl-card sl-center" style={{ paddingTop: 28, paddingBottom: 24 }}>
              <div className="sl-done-ic"><CheckIcon /></div>
              <p className="sl-h1" style={{ marginTop: 16, fontSize: 22 }}>견적서를 만들었어요</p>
              <p className="sl-sub">
                {made.customerName}님에게 견적서를 보내 주세요.<br />고객이 링크에서 <b style={{ color: '#191F28' }}>{won(made.amount)}</b>을 결제하면<br />보낸 견적서에 결제 완료로 표시돼요.
              </p>
            </div>
            <div className="sl-card">
              <div className="sl-row"><span>사회자</span><span>{made.productName}</span></div>
              <div className="sl-row"><span>고객</span><span>{made.customerName}</span></div>
              <div className="sl-row"><span>예식</span><span>{dateLabel(made.weddingDate)}{made.weddingTime ? ` ${timeLabel(made.weddingTime)}` : ''}</span></div>
              <div className="sl-row"><span>예식장</span><span>{made.venue}</span></div>
              <div className="sl-line" />
              <div className="sl-total"><span>결제할 금액</span><span>{won(made.amount)}</span></div>
            </div>
            <div style={{ height: 16 }} />
            <button type="button" className="sl-btn" onClick={() => share(made)}>고객에게 견적서 보내기</button>
            <div className="sl-btns" style={{ marginTop: 8 }}>
              <button type="button" className="sl-btn gray" onClick={() => copyLink(made.code)}>링크 복사</button>
              <button type="button" className="sl-btn gray" onClick={() => preview(made.code, `?done=${made.code}`)}>고객 화면 보기</button>
            </div>
            <button type="button" className="sl-btn gray" style={{ background: 'transparent', marginTop: 4 }} onClick={() => { setMade(null); remember(''); window.scrollTo({ top: 0 }); }}>새 견적서 작성하기</button>
          </div>
        ) : tab === 'quote' ? (
          <div className="sl-rise" style={{ animationDelay: '40ms' }}>
            <p className="sl-h1" style={{ marginTop: 18 }}>견적서 작성하기</p>
            <p className="sl-sub">사회자를 고르고 예식 정보를 적으면 고객에게 보낼 견적서(결제 링크)가 만들어져요.</p>

            <div className="sl-field">
              <span className="sl-label">사회자</span>
              <div className="pl-tiers">
                {data.products.map((p) => {
                  const tier = tierOf(p.name);
                  const on = form.productKey === p.key;
                  return (
                    <button key={p.key} type="button" className={`pl-tier ${tier}${on ? ' on' : ''}`} aria-pressed={on} onClick={() => setForm((f) => ({ ...f, productKey: p.key }))}>
                      <span className="pl-tier-check" aria-hidden>{on && <CheckIcon size={14} color="#FFFFFF" />}</span>
                      <span className="pl-tier-name">{p.name}</span>
                      <span className="pl-tier-note">{TIER_NOTE[tier]}</span>
                      <span className="pl-tier-price">{won(p.price)}</span>
                    </button>
                  );
                })}
              </div>
              {data.products.length === 0 && <p className="sl-note">사회자 상품이 아직 없어요. 프리티풀에 문의해 주세요.</p>}
              <p className="pl-hint">VAT 포함 · 고객 결제 금액이에요</p>
            </div>

            <div className="sl-field">
              <div className="pl-label-row">
                <label className="sl-label" htmlFor="pl-name" style={{ marginBottom: 0 }}>고객</label>
                {data.customers.length > 0 && (
                  <button type="button" className="pl-link" onClick={() => setPicking(true)}>{picked ? '다른 고객 고르기' : '내 고객에서 고르기'}</button>
                )}
              </div>
              {picked && (
                <div className="pl-picked">
                  <span>{picked.name} 고객 정보로 채웠어요</span>
                  <button type="button" onClick={clearCustomer} aria-label="고른 고객 지우기">✕</button>
                </div>
              )}
              <input id="pl-name" className="sl-input" style={{ marginTop: 8 }} value={form.customerName} onChange={set('customerName')} placeholder="예) 김신랑 · 이신부" maxLength={40} autoComplete="off" />
            </div>
            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-phone">고객 휴대폰<i>선택</i></label>
              <input id="pl-phone" className="sl-input" value={form.customerPhone} onChange={set('customerPhone')} placeholder="010-0000-0000" inputMode="numeric" autoComplete="off" />
            </div>
            <div className="sl-field sl-2col">
              <div>
                <label className="sl-label" htmlFor="pl-date">예식 날짜</label>
                <input id="pl-date" className="sl-input" type="date" value={form.weddingDate} onChange={set('weddingDate')} />
              </div>
              <div>
                <label className="sl-label" htmlFor="pl-time">예식 시간<i>선택</i></label>
                <input id="pl-time" className="sl-input" type="time" step={600} value={form.weddingTime} onChange={set('weddingTime')} />
              </div>
            </div>
            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-venue">예식장</label>
              <input id="pl-venue" className="sl-input" value={form.venue} onChange={set('venue')} placeholder="예) 빌라드지디 강남 3층 그랜드홀" maxLength={80} autoComplete="off" />
            </div>
            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-detail">상세 내용<i>선택 · 고객 견적서에 보여요</i></label>
              <textarea id="pl-detail" className="sl-input" value={form.detail} onChange={set('detail')} placeholder="원하는 사회자 스타일 · 2부 진행 여부 · 식순 · 특이사항" maxLength={2000} />
            </div>
            <div style={{ height: 24 }} />
            <button type="button" className="sl-btn" disabled={busy} onClick={submit}>
              {busy ? '만드는 중…' : `견적서 만들기${product ? ` · ${won(product.price)}` : ''}`}
            </button>
            <p className="sl-note">
              고객이 결제하면 프리티풀이 <b>7일 안에 전문사회자를 배정</b>하고 프로필·진행 영상을 고객에게 보내 드려요(불만족 시 1회 교체).
            </p>
          </div>
        ) : tab === 'customers' ? (
          <div className="sl-rise" style={{ animationDelay: '40ms' }}>
            <div className="pl-search" data-native-search-shell>
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden><circle cx="11" cy="11" r="6.5" stroke="#8B95A1" strokeWidth="2" /><path d="M16 16l4 4" stroke="#8B95A1" strokeWidth="2" strokeLinecap="round" /></svg>
              <input data-native-glass="search" value={cSearch} onChange={(e) => setCSearch(e.target.value)} placeholder="이름 · 번호 · 예식장 검색" aria-label="고객 검색" />
            </div>
            <div className="pl-chips">
              <button type="button" className={cFilter === 'all' ? 'on' : ''} onClick={() => setCFilter('all')}>전체 {data.customers.length}</button>
              {STAGES.map((st) => (
                <button key={st.key} type="button" className={cFilter === st.key ? 'on' : ''} onClick={() => setCFilter(st.key)}>
                  {st.label} {stageCount.get(st.key) ?? 0}
                </button>
              ))}
            </div>
            <button type="button" className="sl-btn weak" style={{ marginTop: 12 }} onClick={() => setEditing('new')}>＋ 고객 추가</button>
            <div style={{ marginTop: 12 }}>
              {customers.length === 0 ? (
                <div className="sl-card sl-empty">{data.customers.length ? '이 조건의 고객이 없어요' : '아직 고객이 없어요\n상담한 고객을 추가하거나 견적서를 쓰면 여기 모여요'}</div>
              ) : customers.map((c) => {
                const st = stageOf(c.stage);
                const dd = c.stage === 'done' ? null : dday(c.weddingDate);
                return (
                  <button key={c.id} type="button" className="sl-item pl-cust" onClick={() => setDetailId(c.id)}>
                    <div className="sl-item-top">
                      <span className="sl-item-name">{c.name}</span>
                      <span style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
                        {dd && <span className="pl-dday">{dd}</span>}
                        <Badge tone={st.tone}>{st.label}</Badge>
                      </span>
                    </div>
                    <p className="sl-item-meta">
                      {c.weddingDate ? `${dateLabel(c.weddingDate)}${c.weddingTime ? ` ${timeLabel(c.weddingTime)}` : ''}` : '예식일 미정'}
                      {c.venue ? ` · ${c.venue}` : ''}
                    </p>
                    {c.lastQuote ? (
                      <p className="pl-cust-quote">
                        {c.lastQuote.productName} · {won(c.lastQuote.amount)} · {statusView(c.lastQuote.status).label}
                        {c.lastQuote.assignedProName ? ` · ${c.lastQuote.assignedProName} 사회자` : ''}
                      </p>
                    ) : c.memo ? (
                      <p className="pl-cust-quote memo">{c.memo.split('\n')[0]}</p>
                    ) : null}
                  </button>
                );
              })}
            </div>
          </div>
        ) : (
          <div className="sl-rise" style={{ animationDelay: '40ms' }}>
            <div className="sl-sec" style={{ marginTop: 18 }}>
              <div className="sl-sec-title"><span>이번 달</span></div>
              <div className="sl-stats">
                <div className="sl-stat"><p>보낸 견적서</p><p>{s.sent}<small>건</small></p></div>
                <div className="sl-stat"><p>결제 완료</p><p>{s.paidCount}<small>건</small></p></div>
                <div className="sl-stat"><p>판매 금액</p><p>{Math.round(s.net / 10000).toLocaleString('ko-KR')}<small>만원</small></p></div>
              </div>
            </div>
            <div className="sl-sec">
              <div className="sl-sec-title">
                <span>견적서</span>
                <span style={{ display: 'flex', gap: 4 }}>
                  {QUOTE_FILTERS.map((f) => (
                    <button key={f.key} type="button" className={`sl-chip${qFilter === f.key ? ' blue' : ''}`} style={{ height: 30, fontSize: 13 }} onClick={() => setQFilter(f.key)}>{f.label}</button>
                  ))}
                </span>
              </div>
              {quotes.length === 0 ? (
                <div className="sl-card sl-empty">{data.orders.length ? '이 조건의 견적서가 없어요' : '아직 보낸 견적서가 없어요\n견적서 작성에서 첫 견적서를 만들어 보세요'}</div>
              ) : quotes.map((o) => {
                const st = statusView(o.status, o.refundAmount);
                const isOpen = openQuote === o.code;
                return (
                  <div key={o.code} className="sl-item" role="button" tabIndex={0} onClick={() => setOpenQuote(isOpen ? null : o.code)} style={{ cursor: 'pointer' }}>
                    <div className="sl-item-top">
                      <span className="sl-item-name">{o.customerName}</span>
                      <Badge tone={st.tone}>{st.label}</Badge>
                    </div>
                    <p className="sl-item-meta">
                      {dateLabel(o.weddingDate)}{o.weddingTime ? ` ${timeLabel(o.weddingTime)}` : ''}<br />
                      {o.venue}
                    </p>
                    <p className="sl-item-amount">{o.productName} · {won(o.amount)}</p>
                    {(o.status === 'paid' || o.status === 'refunded') && (
                      <p className="sl-item-meta" style={{ marginTop: 4 }}>{ASSIGN_LABEL[o.assignStatus] ?? o.assignStatus}{o.assignedProName ? ` ${o.assignedProName}` : ''}</p>
                    )}
                    <div className="sl-item-actions" onClick={(e) => e.stopPropagation()}>
                      {o.status === 'sent' && <button type="button" className="sl-chip blue" onClick={() => share(o)}>견적서 보내기</button>}
                      {o.status === 'sent' && <button type="button" className="sl-chip" onClick={() => copyLink(o.code)}>링크 복사</button>}
                      <button type="button" className="sl-chip" onClick={() => preview(o.code, '?tab=quotes')}>고객 화면</button>
                      {isOpen && o.status === 'sent' && <button type="button" className="sl-chip red" onClick={() => cancel(o)}>견적서 취소</button>}
                    </div>
                    {isOpen && o.detail && <p className="sl-note" style={{ marginTop: 10, whiteSpace: 'pre-line' }}>{o.detail}</p>}
                  </div>
                );
              })}
            </div>
            <p className="sl-note">판매 집계·수수료는 업체로 매월 정산돼요.</p>
          </div>
        )}
      </div>

      {detail && (
        <CustomerSheet
          c={detail}
          orders={data.orders.filter((o) => o.customerId === detail.id)}
          onClose={() => setDetailId(null)}
          onQuote={() => quoteFor(detail)}
          onEdit={() => setEditing(detail)}
          onSave={(body) => saveCustomer(body, detail.id)}
          onRemove={() => removeCustomer(detail)}
          onShare={share}
          onPreview={(code) => { setDetailId(null); preview(code, '?tab=customers'); }}
        />
      )}
      {editing && <CustomerForm c={editing === 'new' ? null : editing} onClose={() => setEditing(null)} onSave={(body) => saveCustomer(body, editing === 'new' ? undefined : editing.id)} />}
      {picking && (
        <Sheet title="내 고객에서 고르기" onClose={() => setPicking(false)}>
          <div className="pl-pick-list">
            {data.customers.filter((c) => c.stage !== 'done').map((c) => (
              <button key={c.id} type="button" className="pl-pick" onClick={() => quoteFor(c)}>
                <span>
                  <b>{c.name}</b>
                  <small>{c.weddingDate ? dateLabel(c.weddingDate, false) : '예식일 미정'}{c.venue ? ` · ${c.venue}` : ''}</small>
                </span>
                <Badge tone={stageOf(c.stage).tone}>{stageOf(c.stage).label}</Badge>
              </button>
            ))}
          </div>
        </Sheet>
      )}
      {toast && <div className="sl-toast" role="status" style={{ bottom: 'calc(env(safe-area-inset-bottom, 0px) + 92px)' }}>{toast}</div>}
    </div>
  );
}

/** 아래에서 올라오는 시트 — 열려 있을 때만 그린다(iOS 네이티브 탭바가 role=dialog 를 보고 숨는다) */
function Sheet({ title, onClose, children }: { title: string; onClose: () => void; children: React.ReactNode }) {
  useEffect(() => {
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    window.addEventListener('keydown', onKey);
    return () => { document.body.style.overflow = prev; window.removeEventListener('keydown', onKey); };
  }, [onClose]);
  return (
    <div className="pl-sheet-root" role="dialog" aria-modal="true" aria-label={title}>
      <div className="pl-sheet-dim" onClick={onClose} />
      <div className="pl-sheet">
        <div className="pl-sheet-head">
          <p>{title}</p>
          <button type="button" onClick={onClose} aria-label="닫기">
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" aria-hidden><path d="M6 6l12 12M18 6L6 18" stroke="#4E5968" strokeWidth="2" strokeLinecap="round" /></svg>
          </button>
        </div>
        <div className="pl-sheet-body">{children}</div>
      </div>
    </div>
  );
}

function CustomerSheet({
  c, orders, onClose, onQuote, onEdit, onSave, onRemove, onShare, onPreview,
}: {
  c: SalesCustomer;
  orders: SalesOrderView[];
  onClose: () => void;
  onQuote: () => void;
  onEdit: () => void;
  onSave: (body: CustomerInput) => Promise<boolean>;
  onRemove: () => void;
  onShare: (o: SalesOrderView) => void;
  onPreview: (code: string) => void;
}) {
  const [memo, setMemo] = useState(c.memo ?? '');
  const [saving, setSaving] = useState(false);
  useEffect(() => setMemo(c.memo ?? ''), [c.id, c.memo]);
  const st = stageOf(c.stage);
  const dd = c.stage === 'done' ? null : dday(c.weddingDate);
  const memoDirty = memo.trim() !== (c.memo ?? '').trim();
  const saveMemo = async () => {
    setSaving(true);
    await onSave({ memo });
    setSaving(false);
  };
  return (
    <Sheet title="고객" onClose={onClose}>
      <div className="pl-cs-top">
        <div>
          <p className="pl-cs-name">{c.name}</p>
          <p className="pl-cs-sub">{c.phone ? phoneMask(c.phone) : '번호 없음'}</p>
        </div>
        <span style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
          {dd && <span className="pl-dday">{dd}</span>}
          <Badge tone={st.tone}>{st.label}</Badge>
        </span>
      </div>
      {c.phone && (
        <div className="sl-btns" style={{ marginTop: 14 }}>
          <a className="sl-btn gray sm pl-a" href={`tel:${c.phone}`}>전화</a>
          <a className="sl-btn gray sm pl-a" href={`sms:${c.phone}`}>문자</a>
        </div>
      )}
      <div className="sl-card pl-cs-card">
        <div className="sl-row"><span>예식</span><span>{c.weddingDate ? `${dateLabel(c.weddingDate)}${c.weddingTime ? ` ${timeLabel(c.weddingTime)}` : ''}` : '미정'}</span></div>
        <div className="sl-row"><span>예식장</span><span>{c.venue || '미정'}</span></div>
        <button type="button" className="pl-link" style={{ marginTop: 4 }} onClick={onEdit}>정보 고치기</button>
      </div>

      <p className="pl-cs-h">상담 메모</p>
      <textarea className="sl-input" style={{ height: 110 }} value={memo} onChange={(e) => setMemo(e.target.value)} placeholder="상담 내용 · 원하는 분위기 · 다음 연락 날짜" maxLength={3000} />
      {memoDirty && (
        <button type="button" className="sl-btn sm" style={{ marginTop: 8, width: '100%' }} disabled={saving} onClick={saveMemo}>{saving ? '저장 중…' : '메모 저장'}</button>
      )}

      <p className="pl-cs-h">견적서 {orders.length ? orders.length : ''}</p>
      {orders.length === 0 ? (
        <p className="pl-cs-empty">아직 보낸 견적서가 없어요</p>
      ) : orders.map((o) => {
        const s = statusView(o.status, o.refundAmount);
        return (
          <div key={o.code} className="pl-cs-quote">
            <div className="sl-item-top">
              <span style={{ fontSize: 15, fontWeight: 600 }}>{o.productName} · {won(o.amount)}</span>
              <Badge tone={s.tone}>{s.label}</Badge>
            </div>
            <p className="sl-item-meta" style={{ marginTop: 4 }}>
              {dateLabel(o.weddingDate)}{o.status === 'paid' ? ` · ${ASSIGN_LABEL[o.assignStatus] ?? ''}${o.assignedProName ? ` ${o.assignedProName}` : ''}` : ''}
            </p>
            <div className="sl-item-actions">
              {o.status === 'sent' && <button type="button" className="sl-chip blue" onClick={() => onShare(o)}>견적서 보내기</button>}
              <button type="button" className="sl-chip" onClick={() => onPreview(o.code)}>고객 화면</button>
            </div>
          </div>
        );
      })}

      <div style={{ height: 18 }} />
      <button type="button" className="sl-btn" onClick={onQuote}>이 고객 견적서 작성하기</button>
      <div className="sl-btns" style={{ marginTop: 8 }}>
        {c.stage === 'lost' ? (
          <button type="button" className="sl-btn gray" onClick={() => onSave({ stage: 'lead' })}>상담 중으로 되돌리기</button>
        ) : c.stage === 'lead' || c.stage === 'quoted' ? (
          <button type="button" className="sl-btn gray" onClick={() => onSave({ stage: 'lost' })}>보류로 옮기기</button>
        ) : null}
        {c.quoteCount === 0 && <button type="button" className="sl-btn gray" style={{ color: '#E42939' }} onClick={onRemove}>고객 지우기</button>}
      </div>
    </Sheet>
  );
}

function CustomerForm({ c, onClose, onSave }: { c: SalesCustomer | null; onClose: () => void; onSave: (body: CustomerInput) => Promise<boolean> }) {
  const [f, setF] = useState({
    name: c?.name ?? '',
    phone: c?.phone ? phoneMask(c.phone) : '',
    weddingDate: c?.weddingDate ?? '',
    weddingTime: c?.weddingTime ?? '',
    venue: c?.venue ?? '',
    memo: c?.memo ?? '',
  });
  const [busy, setBusy] = useState(false);
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
    setF((x) => ({ ...x, [k]: k === 'phone' ? phoneMask(e.target.value) : e.target.value }));
  const save = async () => {
    if (!f.name.trim()) return;
    setBusy(true);
    await onSave({
      name: f.name.trim(),
      phone: f.phone || null,
      weddingDate: f.weddingDate || null,
      weddingTime: f.weddingTime || null,
      venue: f.venue.trim() || null,
      ...(c ? {} : { memo: f.memo.trim() || null }),
    });
    setBusy(false);
  };
  return (
    <Sheet title={c ? '고객 정보 고치기' : '고객 추가'} onClose={onClose}>
      <div className="sl-field" style={{ marginTop: 0 }}>
        <label className="sl-label" htmlFor="cf-name">이름</label>
        <input id="cf-name" className="sl-input" value={f.name} onChange={set('name')} placeholder="예) 김신랑 · 이신부" maxLength={40} autoComplete="off" />
      </div>
      <div className="sl-field">
        <label className="sl-label" htmlFor="cf-phone">휴대폰<i>선택</i></label>
        <input id="cf-phone" className="sl-input" value={f.phone} onChange={set('phone')} placeholder="010-0000-0000" inputMode="numeric" autoComplete="off" />
      </div>
      <div className="sl-field sl-2col">
        <div>
          <label className="sl-label" htmlFor="cf-date">예식 날짜<i>선택</i></label>
          <input id="cf-date" className="sl-input" type="date" value={f.weddingDate} onChange={set('weddingDate')} />
        </div>
        <div>
          <label className="sl-label" htmlFor="cf-time">시간<i>선택</i></label>
          <input id="cf-time" className="sl-input" type="time" step={600} value={f.weddingTime} onChange={set('weddingTime')} />
        </div>
      </div>
      <div className="sl-field">
        <label className="sl-label" htmlFor="cf-venue">예식장<i>선택</i></label>
        <input id="cf-venue" className="sl-input" value={f.venue} onChange={set('venue')} placeholder="예) 빌라드지디 강남" maxLength={80} autoComplete="off" />
      </div>
      {!c && (
        <div className="sl-field">
          <label className="sl-label" htmlFor="cf-memo">상담 메모<i>선택</i></label>
          <textarea id="cf-memo" className="sl-input" value={f.memo} onChange={set('memo')} placeholder="상담 내용 · 원하는 분위기 · 다음 연락 날짜" maxLength={3000} />
        </div>
      )}
      <div style={{ height: 20 }} />
      <button type="button" className="sl-btn" disabled={busy || !f.name.trim()} onClick={save}>{busy ? '저장 중…' : c ? '저장' : '고객 추가'}</button>
    </Sheet>
  );
}

const PLANNER_CSS = `
.pl-page { padding-bottom: calc(env(safe-area-inset-bottom, 0px) + 112px); }
.pl-seg { margin-top: 12px; display: grid; grid-template-columns: repeat(3, 1fr); gap: 2px; padding: 4px; border-radius: 14px; background: #E9ECF1; }
.pl-seg button { height: 38px; border: 0; border-radius: 11px; background: transparent; color: #6B7684; font-size: 14.5px; font-weight: 600; cursor: pointer; transition: background .18s, color .18s; -webkit-tap-highlight-color: transparent; }
.pl-seg button.on { background: #FFFFFF; color: #191F28; box-shadow: 0 1px 3px rgba(0,0,0,.06); }
.pl-tiers { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
.pl-tier { position: relative; text-align: left; border: 1.5px solid #E5E8EB; background: #FFFFFF; border-radius: 18px; padding: 16px 14px 14px; cursor: pointer; display: flex; flex-direction: column; gap: 3px; transition: border-color .15s, background .15s, transform .12s; -webkit-tap-highlight-color: transparent; }
.pl-tier:active { transform: scale(.98); }
.pl-tier.on { border-color: #3182F6; background: #F4F9FF; }
.pl-tier.premium.on { border-color: #7A1F2B; background: #FBF5F4; }
.pl-tier-check { position: absolute; top: 12px; right: 12px; width: 20px; height: 20px; border-radius: 10px; border: 1.5px solid #D1D6DB; display: flex; align-items: center; justify-content: center; }
.pl-tier.on .pl-tier-check { border-color: #3182F6; background: #3182F6; }
.pl-tier.premium.on .pl-tier-check { border-color: #7A1F2B; background: #7A1F2B; }
.pl-tier-name { font-size: 16px; font-weight: 700; color: #191F28; padding-right: 22px; }
.pl-tier-note { font-size: 12.5px; color: #8B95A1; }
.pl-tier-price { margin-top: 8px; font-size: 18px; font-weight: 700; color: #191F28; font-variant-numeric: tabular-nums; }
.pl-tier.premium .pl-tier-name { color: #7A1F2B; }
.pl-hint { margin: 8px 4px 0; font-size: 12.5px; color: #8B95A1; }
.pl-label-row { display: flex; align-items: center; justify-content: space-between; margin-bottom: 0; }
.pl-link { border: 0; background: transparent; padding: 4px 0; color: #3182F6; font-size: 14px; font-weight: 600; cursor: pointer; }
.pl-picked { margin-top: 8px; display: flex; align-items: center; justify-content: space-between; gap: 8px; padding: 10px 12px; border-radius: 12px; background: #E8F3FF; color: #1B64DA; font-size: 13.5px; font-weight: 600; }
.pl-picked button { border: 0; background: transparent; color: #1B64DA; font-size: 14px; cursor: pointer; padding: 0 2px; }
.pl-search { margin-top: 18px; display: flex; align-items: center; gap: 8px; height: 46px; padding: 0 14px; border-radius: 14px; background: #FFFFFF; }
.pl-search input { flex: 1; min-width: 0; border: 0; outline: none; background: transparent; font-size: 16px; color: #191F28; }
.pl-chips { margin: 10px -20px 0; padding: 0 20px; display: flex; gap: 6px; overflow-x: auto; scrollbar-width: none; }
.pl-chips::-webkit-scrollbar { display: none; }
.pl-chips button { flex-shrink: 0; height: 34px; padding: 0 12px; border-radius: 17px; border: 0; background: #FFFFFF; color: #4E5968; font-size: 13.5px; font-weight: 600; cursor: pointer; white-space: nowrap; }
.pl-chips button.on { background: #191F28; color: #FFFFFF; }
.pl-cust { display: block; width: 100%; text-align: left; border: 0; cursor: pointer; font: inherit; }
.pl-cust-quote { margin-top: 8px; font-size: 13.5px; font-weight: 600; color: #4E5968; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pl-cust-quote.memo { font-weight: 500; color: #8B95A1; }
.pl-dday { font-size: 12.5px; font-weight: 700; color: #3182F6; font-variant-numeric: tabular-nums; }
.pl-sheet-root { position: fixed; inset: 0; z-index: 60; }
.pl-sheet-dim { position: absolute; inset: 0; background: rgba(0,0,0,.42); animation: plDim .2s ease both; }
.pl-sheet { position: absolute; left: 0; right: 0; bottom: 0; max-width: 560px; margin: 0 auto; max-height: 92dvh; display: flex; flex-direction: column; background: #FFFFFF; border-radius: 24px 24px 0 0; animation: plUp .32s cubic-bezier(.22,1,.36,1) both; }
.pl-sheet-head { display: flex; align-items: center; justify-content: space-between; padding: 18px 16px 6px 22px; }
.pl-sheet-head p { font-size: 18px; font-weight: 700; color: #191F28; }
.pl-sheet-head button { width: 36px; height: 36px; border: 0; background: transparent; border-radius: 18px; display: flex; align-items: center; justify-content: center; cursor: pointer; }
.pl-sheet-body { overflow-y: auto; padding: 8px 22px calc(env(safe-area-inset-bottom, 0px) + 22px); -webkit-overflow-scrolling: touch; overscroll-behavior: contain; }
@keyframes plDim { from { opacity: 0; } to { opacity: 1; } }
@keyframes plUp { from { transform: translateY(100%); } to { transform: translateY(0); } }
.pl-cs-top { display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; }
.pl-cs-name { font-size: 22px; font-weight: 700; color: #191F28; }
.pl-cs-sub { margin-top: 4px; font-size: 15px; color: #6B7684; font-variant-numeric: tabular-nums; }
.pl-a { text-decoration: none; flex: 1; width: auto; }
.pl-cs-card { margin-top: 14px; background: #F9FAFB; padding: 12px 16px; }
.pl-cs-h { margin: 22px 2px 8px; font-size: 15px; font-weight: 700; color: #191F28; }
.pl-cs-empty { font-size: 14px; color: #8B95A1; padding: 4px 2px; }
.pl-cs-quote { padding: 14px 0; border-top: 1px solid #F2F4F6; }
.pl-cs-quote:first-of-type { border-top: 0; }
.pl-pick-list { display: flex; flex-direction: column; }
.pl-pick { display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 14px 2px; border: 0; border-bottom: 1px solid #F2F4F6; background: transparent; text-align: left; cursor: pointer; font: inherit; }
.pl-pick b { display: block; font-size: 16px; font-weight: 600; color: #191F28; }
.pl-pick small { display: block; margin-top: 2px; font-size: 13px; color: #8B95A1; }
@media (prefers-reduced-motion: reduce) { .pl-sheet, .pl-sheet-dim { animation: none; } }
`;
