'use client';

/**
 * 플래너 견적 화면(261214 조앤힐컨설팅부터) — /planner/<플래너 개인 링크>.
 * 플래너가 고객(신랑·신부)·예식 정보를 넣어 견적을 만들면 결제 링크(/pay/<code>)가 생긴다 → 카톡 등으로 고객에게 보내면 고객이 바로 결제.
 * 어떤 플래너가 팔았는지는 이 링크로 만든 견적이라 자동으로 잡힌다(어드민 /admin/planner-sales · 업체 /partner).
 * 가격은 업체 상품 가격 그대로(플래너가 못 바꾼다). 결제 전 견적만 거둘 수 있다.
 */
import { useCallback, useEffect, useMemo, useState } from 'react';
import { useParams } from 'next/navigation';
import { errMsg, payUrl, salesApi, type PlannerHome, type SalesOrderView } from '@/lib/api/sales.api';
import { ASSIGN_LABEL, Badge, CheckIcon, SalesStyles, copyText, dateLabel, shareLink, statusView, timeLabel, won } from '@/components/sales/salesUi';

type Form = { productKey: string; customerName: string; customerPhone: string; weddingDate: string; weddingTime: string; venue: string; memo: string };
const EMPTY: Form = { productKey: '', customerName: '', customerPhone: '', weddingDate: '', weddingTime: '', venue: '', memo: '' };
const FILTERS = [
  { key: 'all', label: '전체' },
  { key: 'sent', label: '결제 전' },
  { key: 'paid', label: '결제 완료' },
] as const;

const phoneMask = (v: string) => {
  const d = v.replace(/[^0-9]/g, '').slice(0, 11);
  if (d.length < 4) return d;
  if (d.length < 8) return `${d.slice(0, 3)}-${d.slice(3)}`;
  return `${d.slice(0, 3)}-${d.slice(3, d.length === 10 ? 6 : 7)}-${d.slice(d.length === 10 ? 6 : 7)}`;
};

export default function PlannerPage() {
  const { token } = useParams<{ token: string }>();
  const [data, setData] = useState<PlannerHome | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [mode, setMode] = useState<'list' | 'form' | 'done'>('list');
  const [form, setForm] = useState<Form>(EMPTY);
  const [busy, setBusy] = useState(false);
  const [made, setMade] = useState<SalesOrderView | null>(null);
  const [filter, setFilter] = useState<(typeof FILTERS)[number]['key']>('all');
  const [toast, setToast] = useState<string | null>(null);

  const say = (t: string) => {
    setToast(t);
    window.setTimeout(() => setToast((x) => (x === t ? null : x)), 2200);
  };

  const load = useCallback(async () => {
    try {
      setData(await salesApi.plannerHome(token));
      setError(null);
    } catch (e) {
      setError(errMsg(e, '불러오지 못했어요'));
    }
  }, [token]);
  useEffect(() => { load(); }, [load]);

  const product = useMemo(() => {
    const list = data?.products ?? [];
    return list.find((p) => p.key === form.productKey) ?? (list.length === 1 ? list[0] : null);
  }, [data, form.productKey]);

  const rows = useMemo(() => {
    const list = data?.orders ?? [];
    if (filter === 'sent') return list.filter((o) => o.status === 'sent' || o.status === 'waiting_for_deposit');
    if (filter === 'paid') return list.filter((o) => o.status === 'paid' || o.status === 'refunded');
    return list;
  }, [data, filter]);

  const set = (k: keyof Form) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
    setForm((f) => ({ ...f, [k]: k === 'customerPhone' ? phoneMask(e.target.value) : e.target.value }));

  const submit = async () => {
    if (busy) return;
    if (!product) return say('상품을 골라 주세요');
    if (form.customerName.trim().length < 2) return say('고객 이름을 적어 주세요');
    if (!form.weddingDate) return say('예식 날짜를 골라 주세요');
    if (!form.venue.trim()) return say('예식장을 적어 주세요');
    setBusy(true);
    try {
      const o = await salesApi.createOrder(token, {
        productKey: product.key,
        customerName: form.customerName.trim(),
        customerPhone: form.customerPhone || undefined,
        weddingDate: form.weddingDate,
        weddingTime: form.weddingTime || undefined,
        venue: form.venue.trim(),
        memo: form.memo.trim() || undefined,
      });
      setMade(o);
      setMode('done');
      setForm(EMPTY);
      window.scrollTo({ top: 0 });
      load();
    } catch (e) {
      say(errMsg(e, '견적을 만들지 못했어요'));
    } finally {
      setBusy(false);
    }
  };

  const share = async (o: SalesOrderView) => {
    const url = payUrl(o.code);
    const r = await shareLink(url, '프리티풀 전문사회자 견적', `${o.customerName}님, ${data?.partner.name ?? ''} ${data?.planner.name ?? ''} 플래너가 보내 드린 프리티풀 전문사회자 견적이에요.\n${o.productName} ${won(o.amount)}\n아래 링크에서 바로 결제할 수 있어요.`);
    if (r === 'copied') say('결제 링크를 복사했어요');
  };
  const copy = async (o: SalesOrderView) => say((await copyText(payUrl(o.code))) ? '결제 링크를 복사했어요' : '복사하지 못했어요');
  const cancel = async (o: SalesOrderView) => {
    if (!window.confirm(`${o.customerName}님 견적을 취소할까요?\n고객이 링크를 열면 '취소된 견적'으로 보여요.`)) return;
    try {
      await salesApi.cancelOrder(token, o.code);
      say('견적을 취소했어요');
      load();
    } catch (e) {
      say(errMsg(e, '취소하지 못했어요'));
    }
  };

  if (error && !data) {
    return (
      <div className="sl-root white">
        <SalesStyles />
        <div className="sl-page sl-center" style={{ paddingTop: 120 }}>
          <p className="sl-h1">링크를 열 수 없어요</p>
          <p className="sl-sub">{error}<br />프리티풀 담당자에게 개인 링크를 다시 받아 주세요.</p>
        </div>
      </div>
    );
  }
  if (!data) {
    return (
      <div className="sl-root">
        <SalesStyles />
        <div className="sl-page"><p className="sl-sub" style={{ paddingTop: 60, textAlign: 'center' }}>불러오는 중…</p></div>
      </div>
    );
  }

  const s = data.summary;

  return (
    <div className={`sl-root${mode === 'form' ? ' white' : ''}`}>
      <SalesStyles />
      <div className="sl-page">
        {mode === 'form' ? (
          <div className="sl-rise">
            <button type="button" className="sl-chip" onClick={() => setMode('list')} style={{ background: 'transparent', padding: 0, height: 32, fontSize: 15 }}>‹ 돌아가기</button>
            <p className="sl-h1" style={{ marginTop: 14 }}>새 견적 만들기</p>
            <p className="sl-sub">만들면 고객에게 보낼 결제 링크가 생겨요.</p>

            <div className="sl-field">
              <span className="sl-label">상품</span>
              {data.products.length > 1 ? (
                <div style={{ display: 'grid', gap: 8 }}>
                  {data.products.map((p) => (
                    <button key={p.key} type="button" onClick={() => setForm((f) => ({ ...f, productKey: p.key }))}
                      className="sl-input" style={{ textAlign: 'left', display: 'flex', justifyContent: 'space-between', alignItems: 'center', borderColor: product?.key === p.key ? '#3182F6' : undefined, background: product?.key === p.key ? '#F2F8FF' : undefined }}>
                      <span>{p.name}</span><b>{won(p.price)}</b>
                    </button>
                  ))}
                </div>
              ) : product ? (
                <div className="sl-input" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', background: '#F9FAFB', borderColor: '#F2F4F6' }}>
                  <span style={{ fontSize: 16 }}>{product.name}</span><b>{won(product.price)}</b>
                </div>
              ) : <p className="sl-sub">등록된 상품이 없어요. 프리티풀에 문의해 주세요.</p>}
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
              <label className="sl-label" htmlFor="pl-memo">프리티풀에 전할 말<i>선택</i></label>
              <textarea id="pl-memo" className="sl-input" value={form.memo} onChange={set('memo')} placeholder="원하는 사회자 스타일, 2부 진행 여부 등" maxLength={500} />
            </div>
            <div style={{ height: 24 }} />
            <button type="button" className="sl-btn" disabled={busy || !product} onClick={submit}>{busy ? '만드는 중…' : `견적 만들기${product ? ` · ${won(product.price)}` : ''}`}</button>
          </div>
        ) : mode === 'done' && made ? (
          <div className="sl-rise">
            <div className="sl-card sl-center" style={{ paddingTop: 28, paddingBottom: 24 }}>
              <div className="sl-done-ic"><CheckIcon /></div>
              <p className="sl-h1" style={{ marginTop: 16, fontSize: 22 }}>결제 링크가 만들어졌어요</p>
              <p className="sl-sub">{made.customerName}님에게 링크를 보내 주세요.<br />고객이 링크에서 바로 결제할 수 있어요.</p>
              <div className="sl-note" style={{ textAlign: 'left', wordBreak: 'break-all' }}>{payUrl(made.code)}</div>
              <div className="sl-btns" style={{ marginTop: 16 }}>
                <button type="button" className="sl-btn weak" onClick={() => copy(made)}>링크 복사</button>
                <button type="button" className="sl-btn" onClick={() => share(made)}>고객에게 보내기</button>
              </div>
            </div>
            <div className="sl-card">
              <div className="sl-row"><span>상품</span><span>{made.productName}</span></div>
              <div className="sl-row"><span>예식</span><span>{dateLabel(made.weddingDate)}{made.weddingTime ? ` ${timeLabel(made.weddingTime)}` : ''}</span></div>
              <div className="sl-row"><span>예식장</span><span>{made.venue}</span></div>
              <div className="sl-line" />
              <div className="sl-total"><span>결제 금액</span><span>{won(made.amount)}</span></div>
            </div>
            <div style={{ height: 16 }} />
            <button type="button" className="sl-btn gray" onClick={() => { setMode('list'); setMade(null); }}>견적 목록으로</button>
          </div>
        ) : (
          <>
            <div className="sl-rise">
              <p className="sl-eyebrow">{data.partner.name}</p>
              <p className="sl-h1">{data.planner.name} 플래너님,<br />프리티풀 전문사회자 견적을 보내 보세요</p>
            </div>

            <div className="sl-sec sl-rise" style={{ animationDelay: '60ms' }}>
              <div className="sl-sec-title"><span>이번 달 판매</span></div>
              <div className="sl-stats">
                <div className="sl-stat"><p>보낸 견적</p><p>{s.sent}<small>건</small></p></div>
                <div className="sl-stat"><p>결제 완료</p><p>{s.paidCount}<small>건</small></p></div>
                <div className="sl-stat"><p>판매 금액</p><p>{Math.round(s.net / 10000).toLocaleString('ko-KR')}<small>만원</small></p></div>
              </div>
            </div>

            <div className="sl-sec sl-rise" style={{ animationDelay: '120ms' }}>
              <button type="button" className="sl-btn" onClick={() => { setMode('form'); window.scrollTo({ top: 0 }); }}>＋ 새 견적 만들기</button>
            </div>

            <div className="sl-sec sl-rise" style={{ animationDelay: '180ms' }}>
              <div className="sl-sec-title">
                <span>보낸 견적</span>
                <span style={{ display: 'flex', gap: 4 }}>
                  {FILTERS.map((f) => (
                    <button key={f.key} type="button" className={`sl-chip${filter === f.key ? ' blue' : ''}`} style={{ height: 30, fontSize: 13 }} onClick={() => setFilter(f.key)}>{f.label}</button>
                  ))}
                </span>
              </div>
              {rows.length === 0 ? (
                <div className="sl-card sl-empty">{data.orders.length ? '이 조건의 견적이 없어요' : '아직 보낸 견적이 없어요\n위 버튼으로 첫 견적을 만들어 보세요'}</div>
              ) : rows.map((o) => {
                const st = statusView(o.status, o.refundAmount);
                return (
                  <div key={o.code} className="sl-item">
                    <div className="sl-item-top">
                      <span className="sl-item-name">{o.customerName}</span>
                      <Badge tone={st.tone}>{st.label}</Badge>
                    </div>
                    <p className="sl-item-meta">
                      {dateLabel(o.weddingDate)}{o.weddingTime ? ` ${timeLabel(o.weddingTime)}` : ''}<br />
                      {o.venue}{o.customerPhone ? ` · ${o.customerPhone}` : ''}
                    </p>
                    <p className="sl-item-amount">{o.productName} · {won(o.amount)}</p>
                    {(o.status === 'paid' || o.status === 'refunded') && (
                      <p className="sl-item-meta" style={{ marginTop: 4 }}>{ASSIGN_LABEL[o.assignStatus] ?? o.assignStatus}{o.assignedProName ? ` · ${o.assignedProName}` : ''}</p>
                    )}
                    {(o.status === 'sent' || o.status === 'waiting_for_deposit') && (
                      <div className="sl-item-actions">
                        <button type="button" className="sl-chip blue" onClick={() => share(o)}>고객에게 보내기</button>
                        <button type="button" className="sl-chip" onClick={() => copy(o)}>링크 복사</button>
                        {o.status === 'sent' && <button type="button" className="sl-chip red" onClick={() => cancel(o)}>견적 취소</button>}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
            <p className="sl-note">
              고객이 결제하면 프리티풀이 <b>7일 안에 전문사회자를 배정</b>하고 프로필·진행 영상을 고객에게 보내 드려요(불만족 시 1회 교체).
              이 링크는 {data.planner.name} 플래너님 전용이에요 — 다른 사람에게 주지 마세요.
            </p>
          </>
        )}
      </div>
      {toast && <div className="sl-toast" role="status">{toast}</div>}
    </div>
  );
}
