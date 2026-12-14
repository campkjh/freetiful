'use client';

/**
 * 플래너 화면(261214 조앤힐컨설팅부터) — /planner, 로그인한 플래너 계정(role planner)만.
 * 흐름(사장 261214): 플래너가 고객에게 총액을 말한다 → 고객이 프리티풀 계좌로 입금 → 플래너가 빌지를 써서 프리티풀에 넘긴다
 *   → 어드민이 입금을 이 빌지에 맞춰 [입금 확인] → 플래너 판매·업체 수수료로 잡힌다(어드민 /admin/planner-sales · 업체 /partner).
 * 총액·내용은 플래너가 적는다(업체 상품 버튼은 채워 넣기용). 입금 전 빌지만 거둘 수 있다.
 * 로그인 안 했으면 (main) 레이아웃이 로그인 창을 띄우고 이 주소로 돌아온다(AUTH_REQUIRED).
 */
import { useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { useAuthStore } from '@/lib/store/auth.store';
import { errMsg, salesApi, type PlannerHome, type SalesOrderView } from '@/lib/api/sales.api';
import { ASSIGN_LABEL, Badge, CheckIcon, SalesStyles, copyText, dateLabel, statusView, timeLabel, won } from '@/components/sales/salesUi';

type Form = { productName: string; amount: string; customerName: string; customerPhone: string; weddingDate: string; weddingTime: string; venue: string; depositorName: string; detail: string };
const EMPTY: Form = { productName: '', amount: '', customerName: '', customerPhone: '', weddingDate: '', weddingTime: '', venue: '', depositorName: '', detail: '' };
const FILTERS = [
  { key: 'all', label: '전체' },
  { key: 'sent', label: '입금 전' },
  { key: 'paid', label: '입금 확인' },
] as const;

const phoneMask = (v: string) => {
  const d = v.replace(/[^0-9]/g, '').slice(0, 11);
  if (d.length < 4) return d;
  if (d.length < 8) return `${d.slice(0, 3)}-${d.slice(3)}`;
  return `${d.slice(0, 3)}-${d.slice(3, d.length === 10 ? 6 : 7)}-${d.slice(d.length === 10 ? 6 : 7)}`;
};
const digits = (v: string) => v.replace(/[^0-9]/g, '').replace(/^0+(?=\d)/, '').slice(0, 8); // 서버 상한 5천만원
const commaNum = (v: string) => (v ? Number(v).toLocaleString('ko-KR') : '');

export default function PlannerPage() {
  const hydrated = useAuthStore((s) => s.hasHydrated);
  const authUser = useAuthStore((s) => s.user);
  const [data, setData] = useState<PlannerHome | null>(null);
  const [error, setError] = useState<{ msg: string; notPlanner: boolean } | null>(null);
  const [mode, setMode] = useState<'list' | 'form' | 'done'>('list');
  const [form, setForm] = useState<Form>(EMPTY);
  const [busy, setBusy] = useState(false);
  const [made, setMade] = useState<SalesOrderView | null>(null);
  const [filter, setFilter] = useState<(typeof FILTERS)[number]['key']>('all');
  const [open, setOpen] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);

  const say = (t: string) => {
    setToast(t);
    window.setTimeout(() => setToast((x) => (x === t ? null : x)), 2200);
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

  const rows = useMemo(() => {
    const list = data?.orders ?? [];
    if (filter === 'sent') return list.filter((o) => o.status === 'sent' || o.status === 'waiting_for_deposit');
    if (filter === 'paid') return list.filter((o) => o.status === 'paid' || o.status === 'refunded');
    return list;
  }, [data, filter]);

  const set = (k: keyof Form) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
    const v = e.target.value;
    setForm((f) => ({ ...f, [k]: k === 'customerPhone' ? phoneMask(v) : k === 'amount' ? digits(v) : v }));
  };

  const openForm = () => {
    const only = data?.products.length === 1 ? data.products[0] : null;
    setForm({ ...EMPTY, productName: only?.name ?? '', amount: only ? String(only.price) : '' });
    setMode('form');
    window.scrollTo({ top: 0 });
  };

  const amountNum = Number(form.amount || 0);
  const submit = async () => {
    if (busy) return;
    if (!form.productName.trim()) return say('진행 내용을 적어 주세요');
    if (!amountNum || amountNum < 10000) return say('총액을 적어 주세요');
    if (amountNum > 50000000) return say('총액을 다시 확인해 주세요(5천만원까지)');
    if (form.customerName.trim().length < 2) return say('고객 이름을 적어 주세요');
    if (!form.weddingDate) return say('예식 날짜를 골라 주세요');
    if (!form.venue.trim()) return say('예식장을 적어 주세요');
    setBusy(true);
    try {
      const o = await salesApi.createBill({
        productName: form.productName.trim(),
        amount: amountNum,
        customerName: form.customerName.trim(),
        customerPhone: form.customerPhone || undefined,
        weddingDate: form.weddingDate,
        weddingTime: form.weddingTime || undefined,
        venue: form.venue.trim(),
        depositorName: form.depositorName.trim() || undefined,
        detail: form.detail.trim() || undefined,
      });
      setMade(o);
      setMode('done');
      setForm(EMPTY);
      window.scrollTo({ top: 0 });
      load();
    } catch (e) {
      say(errMsg(e, '빌지를 넘기지 못했어요'));
    } finally {
      setBusy(false);
    }
  };

  const cancel = async (o: SalesOrderView) => {
    if (!window.confirm(`${o.customerName}님 빌지를 취소할까요?`)) return;
    try {
      await salesApi.cancelBill(o.code);
      say('빌지를 취소했어요');
      load();
    } catch (e) {
      say(errMsg(e, '취소하지 못했어요'));
    }
  };
  const copyGuide = async () => {
    if (!data?.partner.depositGuide) return;
    say((await copyText(data.partner.depositGuide)) ? '입금 계좌를 복사했어요' : '복사하지 못했어요');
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
          <p className="sl-sub" style={{ whiteSpace: 'pre-line' }}>{error.notPlanner ? '소속 업체에서 받은 플래너 초대 링크를 열고\n이 계정으로 연결해 주세요.' : error.msg}</p>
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
  const guide = data.partner.depositGuide;
  const guideCard = guide ? (
    <div className="sl-card" style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
      <div style={{ flex: 1, minWidth: 0 }}>
        <p style={{ fontSize: 13, color: '#8B95A1', fontWeight: 500 }}>고객 입금 계좌</p>
        <p style={{ fontSize: 16, fontWeight: 600, marginTop: 4, whiteSpace: 'pre-line', wordBreak: 'keep-all' }}>{guide}</p>
      </div>
      <button type="button" className="sl-chip blue" onClick={copyGuide}>복사</button>
    </div>
  ) : null;

  return (
    <div className={`sl-root${mode === 'form' ? ' white' : ''}`}>
      <SalesStyles />
      <div className="sl-page">
        {mode === 'form' ? (
          <div className="sl-rise">
            <button type="button" className="sl-chip" onClick={() => setMode('list')} style={{ background: 'transparent', padding: 0, height: 32, fontSize: 15 }}>‹ 돌아가기</button>
            <p className="sl-h1" style={{ marginTop: 14 }}>빌지 쓰기</p>
            <p className="sl-sub">고객에게 말한 총액 그대로 적어 프리티풀에 넘겨 주세요.</p>

            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-product">진행 내용</label>
              {data.products.length > 0 && (
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginBottom: 8 }}>
                  {data.products.map((p) => (
                    <button key={p.key} type="button" className={`sl-chip${form.productName === p.name && amountNum === p.price ? ' blue' : ''}`}
                      onClick={() => setForm((f) => ({ ...f, productName: p.name, amount: String(p.price) }))}>
                      {p.name} · {won(p.price)}
                    </button>
                  ))}
                </div>
              )}
              <input id="pl-product" className="sl-input" value={form.productName} onChange={set('productName')} placeholder="예) 결혼식 1부 전문사회자" maxLength={60} autoComplete="off" />
            </div>
            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-amount">총액<i>VAT 포함</i></label>
              <div style={{ position: 'relative' }}>
                <input id="pl-amount" className="sl-input" value={commaNum(form.amount)} onChange={set('amount')} placeholder="350,000" inputMode="numeric" autoComplete="off" style={{ paddingRight: 44, fontWeight: 600 }} />
                <span style={{ position: 'absolute', right: 16, top: '50%', transform: 'translateY(-50%)', fontSize: 16, color: '#4E5968' }}>원</span>
              </div>
            </div>
            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-name">고객 이름</label>
              <input id="pl-name" className="sl-input" value={form.customerName} onChange={set('customerName')} placeholder="예) 김신랑 · 이신부" maxLength={40} autoComplete="off" />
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
              <label className="sl-label" htmlFor="pl-depositor">입금자명<i>비우면 고객 이름</i></label>
              <input id="pl-depositor" className="sl-input" value={form.depositorName} onChange={set('depositorName')} placeholder={form.customerName.trim() || '통장에 찍힐 이름'} maxLength={30} autoComplete="off" />
            </div>
            <div className="sl-field">
              <label className="sl-label" htmlFor="pl-detail">상세 내용<i>선택</i></label>
              <textarea id="pl-detail" className="sl-input" value={form.detail} onChange={set('detail')} placeholder="원하는 사회자 스타일 · 2부 진행 여부 · 식순 · 특이사항" maxLength={2000} />
            </div>
            <div style={{ height: 24 }} />
            <button type="button" className="sl-btn" disabled={busy} onClick={submit}>
              {busy ? '넘기는 중…' : `프리티풀에 빌지 넘기기${amountNum ? ` · ${won(amountNum)}` : ''}`}
            </button>
          </div>
        ) : mode === 'done' && made ? (
          <div className="sl-rise">
            <div className="sl-card sl-center" style={{ paddingTop: 28, paddingBottom: 24 }}>
              <div className="sl-done-ic"><CheckIcon /></div>
              <p className="sl-h1" style={{ marginTop: 16, fontSize: 22 }}>빌지를 넘겼어요</p>
              <p className="sl-sub">
                {made.customerName}님에게 <b style={{ color: '#191F28' }}>{won(made.amount)}</b>을<br />
                프리티풀 계좌로 입금해 달라고 안내해 주세요.<br />입금이 확인되면 목록에 표시돼요.
              </p>
            </div>
            {guideCard}
            <div className="sl-card">
              <div className="sl-row"><span>진행 내용</span><span>{made.productName}</span></div>
              <div className="sl-row"><span>예식</span><span>{dateLabel(made.weddingDate)}{made.weddingTime ? ` ${timeLabel(made.weddingTime)}` : ''}</span></div>
              <div className="sl-row"><span>예식장</span><span>{made.venue}</span></div>
              <div className="sl-row"><span>입금자명</span><span>{made.depositorName}</span></div>
              <div className="sl-line" />
              <div className="sl-total"><span>총액</span><span>{won(made.amount)}</span></div>
            </div>
            <div style={{ height: 16 }} />
            <button type="button" className="sl-btn gray" onClick={() => { setMode('list'); setMade(null); }}>빌지 목록으로</button>
          </div>
        ) : (
          <>
            <div className="sl-rise">
              <p className="sl-eyebrow">{data.partner.name} · 플래너</p>
              <p className="sl-h1">{data.planner.name} 플래너님,<br />고객이 입금할 총액으로 빌지를 넘겨 주세요</p>
            </div>

            <div className="sl-sec sl-rise" style={{ animationDelay: '60ms' }}>
              <div className="sl-sec-title"><span>이번 달</span></div>
              <div className="sl-stats">
                <div className="sl-stat"><p>넘긴 빌지</p><p>{s.sent}<small>건</small></p></div>
                <div className="sl-stat"><p>입금 확인</p><p>{s.paidCount}<small>건</small></p></div>
                <div className="sl-stat"><p>판매 금액</p><p>{Math.round(s.net / 10000).toLocaleString('ko-KR')}<small>만원</small></p></div>
              </div>
            </div>

            <div className="sl-sec sl-rise" style={{ animationDelay: '120ms' }}>
              <button type="button" className="sl-btn" onClick={openForm}>＋ 빌지 쓰기</button>
              {guideCard && <div style={{ marginTop: 12 }}>{guideCard}</div>}
            </div>

            <div className="sl-sec sl-rise" style={{ animationDelay: '180ms' }}>
              <div className="sl-sec-title">
                <span>넘긴 빌지</span>
                <span style={{ display: 'flex', gap: 4 }}>
                  {FILTERS.map((f) => (
                    <button key={f.key} type="button" className={`sl-chip${filter === f.key ? ' blue' : ''}`} style={{ height: 30, fontSize: 13 }} onClick={() => setFilter(f.key)}>{f.label}</button>
                  ))}
                </span>
              </div>
              {rows.length === 0 ? (
                <div className="sl-card sl-empty">{data.orders.length ? '이 조건의 빌지가 없어요' : '아직 넘긴 빌지가 없어요\n위 버튼으로 첫 빌지를 써 보세요'}</div>
              ) : rows.map((o) => {
                const st = statusView(o.status, o.refundAmount);
                const isOpen = open === o.code;
                return (
                  <div key={o.code} className="sl-item" role="button" tabIndex={0} onClick={() => setOpen(isOpen ? null : o.code)} style={{ cursor: 'pointer' }}>
                    <div className="sl-item-top">
                      <span className="sl-item-name">{o.customerName}</span>
                      <Badge tone={st.tone}>{st.label}</Badge>
                    </div>
                    <p className="sl-item-meta">
                      {dateLabel(o.weddingDate)}{o.weddingTime ? ` ${timeLabel(o.weddingTime)}` : ''}<br />
                      {o.venue}{o.customerPhone ? ` · ${o.customerPhone}` : ''}
                    </p>
                    <p className="sl-item-amount">{o.productName} · {won(o.amount)}</p>
                    <p className="sl-item-meta" style={{ marginTop: 4 }}>
                      입금자 {o.depositorName || o.customerName}
                      {(o.status === 'paid' || o.status === 'refunded') ? ` · ${ASSIGN_LABEL[o.assignStatus] ?? o.assignStatus}${o.assignedProName ? ` ${o.assignedProName}` : ''}` : ''}
                    </p>
                    {isOpen && o.detail && <p className="sl-note" style={{ marginTop: 10, whiteSpace: 'pre-line' }}>{o.detail}</p>}
                    {isOpen && o.status === 'sent' && (
                      <div className="sl-item-actions" onClick={(e) => e.stopPropagation()}>
                        <button type="button" className="sl-chip red" onClick={() => cancel(o)}>빌지 취소</button>
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
            <p className="sl-note">
              입금이 확인되면 프리티풀이 <b>7일 안에 전문사회자를 배정</b>하고 프로필·진행 영상을 고객에게 보내 드려요(불만족 시 1회 교체).
              판매 집계·수수료는 업체로 매월 정산돼요.
            </p>
          </>
        )}
      </div>
      {toast && <div className="sl-toast" role="status">{toast}</div>}
    </div>
  );
}
