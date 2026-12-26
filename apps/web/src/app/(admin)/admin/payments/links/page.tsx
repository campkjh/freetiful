'use client';

/* 결제 링크(261226 사장 '수강료나 뭐 등등 이제 결제페이지를 만들 수 있게끔 · 앱에서 결제링크를 보낼 수 있게 · 어드민계정들 전부').
 *  · 만들기 = 금액만 정하면 된다. 이름 · 설명 · 마감일은 적고 싶을 때만
 *  · 만들면 그 자리에서 복사하거나 보낸다 → 고객은 /pay/link/<code> 에서 토스로 결제
 *  · API: /api/v1/admin/pay-links(apps/api/src/pay-link). 상태는 서버가 준 state 를 그대로 쓴다 */
import { useEffect, useState } from 'react';
import toast from 'react-hot-toast';
import { AdminDatePop } from '../../_components/AdminDatePop';
import { formatKstDateTime, formatYmd } from '../../_components/adminEvent';
import { adminConfirm } from '../../_components/adminDialog';
import { adminFetch } from '../../_components/adminFetch';
import { Area, Cell, copyText, ErrorNote, failText, Field, Foot, Hb, Info, Input, Modal, PopMenu, Sec, Stats, Tag, Tel, won, type Tone } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch, CtlSeg } from '../../_components/ad3/controls';
import { AdminHeadActions } from '../../_components/ad3/head';
import { useAdList, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { IcMore, IcPlus } from '../../_components/ad3/icons';
import { Detail, Split } from '../../_components/ad3/split';
import { More, Table, useCols } from '../../_components/ad3/table';

type Pay = { id: string; name: string; phone: string; status: 'checking' | 'waiting' | 'paid' | 'refunded'; amount: number; method: string | null; receiptUrl: string | null; paidAt: string | null; vaDue: string | null; refundAmount: number; refundedAt: string | null; refundReason: string | null; createdAt: string };
type State = 'open' | 'waiting' | 'paid' | 'refunded' | 'closed' | 'expired';
type LinkRow = { id: string; code: string; kind: string; title: string; amount: number; detail: string | null; single: boolean; expiresOn: string | null; state: State; createdByName: string; createdAt: string; paidCount: number; paidAmount: number; payments: Pay[] };
type Extra = { month: { count: number; amount: number }; waiting: { count: number; amount: number } };

const API = '/api/v1/admin/pay-links';
const KINDS = [{ value: 'lesson', label: '수강료' }, { value: 'event', label: '행사비' }, { value: 'extra', label: '추가 비용' }, { value: 'etc', label: '기타' }];
const FILTERS = [{ value: 'all', label: '전체' }, { value: 'open', label: '결제 전' }, { value: 'paid', label: '결제한 링크' }, { value: 'closed', label: '닫힌 링크' }];
const DEFAULTS = { status: 'all', q: '', open: '' };
const PLUS = [10_000, 50_000, 100_000, 500_000];
const MIN = 1_000, MAX = 50_000_000;

const digits = (s: string) => s.replace(/\D/g, '').slice(0, 9);
const comma = (s: string) => (s ? Number(s).toLocaleString('ko-KR') : '');
const stateOf = (l: LinkRow): [string, Tone] => {
  if (!l.single && l.state === 'open') return l.paidCount ? [`${l.paidCount}명 결제`, 'green'] : ['결제 전', 'orange'];
  return ({ open: ['결제 전', 'orange'], waiting: ['입금 대기', 'orange'], paid: ['결제 완료', 'green'], refunded: ['환불', 'red'], closed: ['닫음', 'gray'], expired: ['기한 지남', 'gray'] } as Record<State, [string, Tone]>)[l.state];
};
const payOf = (p: Pay): [string, Tone] => (p.status === 'paid' ? (p.refundAmount ? ['일부 환불', 'red'] : ['결제 완료', 'green']) : p.status === 'refunded' ? ['환불', 'red'] : p.status === 'waiting' ? ['입금 대기', 'orange'] : ['확인 중', 'gray']);
const urlOf = (l: { code: string }) => `${window.location.origin}/pay/link/${l.code}`;
const messageOf = (l: LinkRow) => `[프리티풀] ${l.title} ${won(l.amount)} 결제 링크예요.\n${urlOf(l)}`;
const getId = (l: LinkRow) => l.id;
/** 휴대폰은 공유 창, 컴퓨터는 붙여 넣을 문구 복사 */
const canShare = () => typeof navigator !== 'undefined' && typeof navigator.share === 'function' && window.matchMedia('(pointer: coarse)').matches;
async function send(l: LinkRow) {
  if (!canShare()) return copyText(messageOf(l), '보낼 문구를 복사했어요');
  try { await navigator.share({ text: messageOf(l) }); } catch (e) { if ((e as Error)?.name !== 'AbortError') await copyText(messageOf(l), '보낼 문구를 복사했어요'); }
}

export default function PayLinksPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q } = url;
  const key = `${status}|${q}`;
  const list = useAdList<LinkRow, Extra>({
    key, getId,
    load: async (page, limit) => {
      const d = await adminFetch('GET', `${API}?${new URLSearchParams({ state: status, search: q, page: String(page), limit: String(limit) })}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total, extra: { month: d.month, waiting: d.waiting } };
    },
  });
  const view = useOpenRow(list, getId, link);
  const l = view.row;
  const [form, setForm] = useState<{ open: boolean; row: LinkRow | null }>({ open: false, row: null });
  const [refund, setRefund] = useState<Pay | null>(null);
  const [busy, setBusy] = useState(false);

  const act = async (fn: () => Promise<unknown>, done: string) => {
    setBusy(true);
    try { await fn(); await list.refresh(); toast.success(done); return true; } catch (e) { toast.error(failText(e, '처리하지 못했어요'), { duration: 6000 }); return false; } finally { setBusy(false); }
  };
  const remove = async (x: LinkRow) => {
    if (!(await adminConfirm({ title: '결제 링크를 지울까요?', description: '아직 아무도 결제하지 않은 링크예요. 지우면 되돌릴 수 없어요.', confirmText: '지우기' }))) return;
    setBusy(true);
    try { await adminFetch('DELETE', `${API}/${x.id}`); view.close(); list.remove(x.id); toast.success('지웠어요'); } catch (e) { toast.error(failText(e, '지우지 못했어요')); } finally { setBusy(false); }
  };

  const { cols, control: colControl } = useCols<LinkRow>('pay-links', [
    { key: 'title', head: '결제 내용', sk: 'two', cell: (x) => <Cell main={x.title} bold sub={x.payments[0] ? `${x.payments[0].name}${x.payments.length > 1 ? ` 외 ${x.payments.length - 1}명` : ''}` : x.single ? '한 명만' : '여러 명'} /> },
    { key: 'amount', head: '금액', w: 106, align: 'r', cell: (x) => <span className="ad3-c1 b ad3-num">{won(x.amount)}</span> },
    { key: 'got', head: '받은 돈', w: 124, p: 4, align: 'r', cell: (x) => (x.paidCount ? <span className="ad3-num">{won(x.paidAmount)}</span> : '—') },
    { key: 'by', head: '만든 사람', w: 132, p: 3, sk: 'two', cell: (x) => <Cell main={x.createdByName} sub={formatKstDateTime(x.createdAt)} /> },
    { key: 'state', head: '상태', w: 80, align: 'r', sk: 'tag', cell: (x) => { const [label, tone] = stateOf(x); return <Tag tone={tone}>{label}</Tag>; } },
  ]);
  const ex = list.extra;
  const filtered = status !== 'all' || !!q;

  return (
    <>
      <AdminHeadActions><Hb tone="blue" onClick={() => setForm({ open: true, row: null })}><IcPlus size={16} />링크 만들기</Hb></AdminHeadActions>
      <Split
        viewKey={key}
        count={list.total}
        unit="개"
        onReset={() => setUrl({ ...DEFAULTS, open: url.open })}
        chips={[
          status !== 'all' && { key: 'status', label: FILTERS.find((f) => f.value === status)?.label, onClear: () => setUrl({ status: 'all' }) },
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        ]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 연락처 · 결제 내용" /></Ctl>
            <Ctl title="상태"><CtlRows label="상태" value={status} options={FILTERS} onChange={(v) => setUrl({ status: v })} /></Ctl>
            {colControl}
          </>
        }
        detail={l && (
          <Detail
            id={l.id}
            title="결제 링크"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            actions={
              <PopMenu label="더 보기" items={[
                { key: 'open', label: '결제 화면 열어 보기', onClick: () => window.open(urlOf(l), '_blank', 'noopener') },
                { key: 'edit', label: '고치기', onClick: () => setForm({ open: true, row: l }) },
                l.state === 'open' || l.state === 'expired'
                  ? { key: 'shut', label: '링크 닫기', disabled: busy, onClick: () => void act(() => adminFetch('PATCH', `${API}/${l.id}`, { closed: true }), '링크를 닫았어요') }
                  : l.state === 'closed' && { key: 'reopen', label: '다시 열기', disabled: busy, onClick: () => void act(() => adminFetch('PATCH', `${API}/${l.id}`, { closed: false }), '다시 열었어요') },
                !l.payments.length && { key: 'del', label: '지우기', disabled: busy, onClick: () => void remove(l) },
              ]}
              ><IcMore size={18} /></PopMenu>
            }
            foot={l.state === 'open' ? (
              <Foot>
                <button type="button" onClick={() => void copyText(urlOf(l), '링크를 복사했어요')}>링크 복사</button>
                <button type="button" className="main" onClick={() => void send(l)}>보내기</button>
              </Foot>
            ) : undefined}
          >
            <div className="ad3-hero">
              <div>
                <p className="ad3-hero-s" style={{ margin: 0 }}>{l.title}</p>
                <p className="ad3-money">{l.amount.toLocaleString('ko-KR')}<small>원</small></p>
              </div>
              <Tag tone={stateOf(l)[1]}>{stateOf(l)[0]}</Tag>
            </div>
            {l.payments.length > 0 && (
              <Sec title="결제한 분" n={l.payments.length > 1 ? l.payments.length : undefined}>
                {l.payments.map((p) => (
                  <div key={p.id} className="ad3-payer">
                    <div className="hd"><b>{p.name}</b><Tag sm tone={payOf(p)[1]}>{payOf(p)[0]}</Tag>{p.status === 'paid' && <button type="button" onClick={() => setRefund(p)}>환불하기</button>}</div>
                    <Info rows={[
                      ['연락처', <Tel key="t" phone={p.phone} />],
                      ['결제', p.status === 'waiting' ? `가상계좌${p.vaDue ? ` · ${formatKstDateTime(p.vaDue)}까지` : ''}` : p.status === 'checking' ? '토스에 확인하고 있어요' : [p.method, p.paidAt && formatKstDateTime(p.paidAt)].filter(Boolean).join(' · ')],
                      p.refundAmount > 0 && ['환불', `${won(p.refundAmount)}${p.refundedAt ? ` · ${formatKstDateTime(p.refundedAt)}` : ''}`],
                      ['환불한 까닭', p.refundReason],
                      p.receiptUrl && ['영수증', <a key="r" className="ad3-link" href={p.receiptUrl} target="_blank" rel="noreferrer">열어 보기</a>],
                    ]}
                    />
                  </div>
                ))}
              </Sec>
            )}
            <Sec title="링크">
              <Info rows={[
                ['주소', <button key="u" type="button" className="ad3-link" onClick={() => void copyText(urlOf(l), '링크를 복사했어요')}>{`/pay/link/${l.code}`}</button>],
                ['종류', KINDS.find((k) => k.value === l.kind)?.label],
                ['받는 방식', l.single ? '한 명만' : '여러 명'],
                ['마감일', l.expiresOn && `${formatYmd(l.expiresOn)}까지`],
                ['설명', l.detail && <span style={{ whiteSpace: 'pre-line' }}>{l.detail}</span>],
                ['만든 사람', `${l.createdByName} · ${formatKstDateTime(l.createdAt)}`],
              ]}
              />
            </Sec>
          </Detail>
        )}
      >
        <Stats loading={!ex} items={[
          { label: '이번 달 받은 돈', value: ex?.month.amount ?? 0, unit: '원', sub: ex?.month.count ? `${ex.month.count}건` : undefined, help: '이번 달에 결제한 금액에서 환불을 뺀 값이에요.' },
          { label: '입금 기다리는 돈', value: ex?.waiting.amount ?? 0, unit: '원', sub: ex?.waiting.count ? `가상계좌 ${ex.waiting.count}건` : undefined },
        ]}
        />
        <ErrorNote error={list.error} what="결제 링크를" onRetry={list.reload} />
        <div className="ad3-listtop"><p className="n"><b>{list.total.toLocaleString('ko-KR')}</b>개</p></div>
        <Table
          list={list}
          cols={cols}
          getId={getId}
          openId={view.id}
          onOpen={view.open}
          isOff={(x) => x.state === 'closed' || x.state === 'expired'}
          rowLabel={(x) => `${x.title} ${won(x.amount)}`}
          empty={filtered
            ? { title: q ? `‘${q}’에 맞는 링크가 없어요` : '여기에 맞는 링크가 없어요', action: '모두 보기', onAction: () => setUrl({ status: 'all', q: '' }) }
            : { title: '아직 만든 링크가 없어요', desc: '금액만 정하면 바로 보낼 수 있어요', action: '링크 만들기', onAction: () => setForm({ open: true, row: null }) }}
        />
        <More list={list} />
      </Split>
      <LinkForm open={form.open} row={form.row} onClose={() => setForm((f) => ({ ...f, open: false }))} onSaved={list.refresh} />
      <RefundForm p={refund} onClose={() => setRefund(null)} onDone={list.refresh} />
    </>
  );
}

/** 만들기 · 고치기 — 만든 뒤에는 같은 창에서 바로 보낸다 */
function LinkForm({ open, row, onClose, onSaved }: { open: boolean; row: LinkRow | null; onClose: () => void; onSaved: () => void }) {
  const [f, setF] = useState({ kind: 'lesson', amount: '', title: '', detail: '', expiresOn: '', single: true });
  const [more, setMore] = useState(false);
  const [busy, setBusy] = useState(false);
  const [made, setMade] = useState<LinkRow | null>(null);
  useEffect(() => {
    if (!open) return;
    setMade(null);
    setF(row ? { kind: row.kind, amount: String(row.amount), title: row.title, detail: row.detail || '', expiresOn: row.expiresOn || '', single: row.single } : { kind: 'lesson', amount: '', title: '', detail: '', expiresOn: '', single: true });
    setMore(!!(row?.detail || row?.expiresOn));
  }, [open, row]);
  const n = Number(f.amount || 0);
  const bad = !!f.amount && (n < MIN || n > MAX);
  const locked = !!row?.payments.length;
  const ready = n >= MIN && n <= MAX;
  const kindName = f.kind === 'etc' ? '프리티풀 결제' : KINDS.find((k) => k.value === f.kind)?.label;
  const save = async () => {
    if (!ready || busy) return;
    setBusy(true);
    try {
      const body = { ...f, amount: n, title: f.title.trim(), expiresOn: f.expiresOn || null };
      const saved: LinkRow = await adminFetch(row ? 'PATCH' : 'POST', row ? `${API}/${row.id}` : API, body);
      onSaved();
      if (row) { toast.success('고쳤어요'); onClose(); } else setMade(saved);
    } catch (e) { toast.error(failText(e, row ? '고치지 못했어요' : '만들지 못했어요')); } finally { setBusy(false); }
  };

  if (made) {
    return (
      <Modal open={open} onClose={onClose} title="링크를 만들었어요" sub={`${made.title} ${won(made.amount)}`}
        foot={<Foot><button type="button" onClick={() => void copyText(urlOf(made), '링크를 복사했어요')}>링크 복사</button><button type="button" className="main" data-autofocus="" onClick={() => void send(made)}>{canShare() ? '보내기' : '보낼 문구 복사'}</button></Foot>}
      >
        <p className="ad3-saytext">{messageOf(made)}</p>
      </Modal>
    );
  }
  return (
    <Modal open={open} onClose={onClose} busy={busy} title={row ? '결제 링크 고치기' : '결제 링크 만들기'}
      foot={<Foot><button type="button" disabled={busy} onClick={onClose}>닫기</button><button type="button" className="main" disabled={busy || !ready} onClick={() => void save()}>{busy ? '저장하는 중' : row ? '저장' : '만들기'}</button></Foot>}
    >
      <form className="ad3-form" onSubmit={(e) => { e.preventDefault(); void save(); }}>
        <Field label="금액" as="div" count={bad ? `${won(MIN)}~${won(MAX)}` : undefined}>
          <Input className="big" unit="원" inputMode="numeric" data-autofocus="" aria-label="금액" placeholder="0" bad={bad} disabled={locked} value={comma(f.amount)} onChange={(e) => setF({ ...f, amount: digits(e.target.value) })} />
          {!locked && <div className="ad3-picks" style={{ marginTop: 8 }}>{PLUS.map((p) => <button key={p} type="button" onClick={() => setF({ ...f, amount: String(Math.min(MAX, n + p)) })}>+{p / 10_000}만</button>)}</div>}
        </Field>
        <Field label="종류" as="div">
          <div className="ad3-picks" role="radiogroup" aria-label="종류">{KINDS.map((k) => <button key={k.value} type="button" role="radio" aria-checked={f.kind === k.value} className={f.kind === k.value ? 'on' : ''} onClick={() => setF({ ...f, kind: k.value })}>{k.label}</button>)}</div>
        </Field>
        <Field label="결제 내용"><Input value={f.title} maxLength={60} placeholder={kindName} onChange={(e) => setF({ ...f, title: e.target.value })} /></Field>
        {!locked && <Field label="받는 방식" as="div" help="한 명만은 한 번 결제되면 링크가 끝나요. 여러 명은 같은 링크로 각자 결제해요."><CtlSeg label="받는 방식" value={f.single ? 'one' : 'many'} options={[{ value: 'one', label: '한 명만' }, { value: 'many', label: '여러 명' }]} onChange={(v) => setF({ ...f, single: v === 'one' })} /></Field>}
        {more ? (
          <>
            <Field label="설명"><Area minRows={2} maxLength={1000} value={f.detail} placeholder="예) 1월 화 · 목 저녁반" onChange={(e) => setF({ ...f, detail: e.target.value })} /></Field>
            <Field label="마감일" as="div"><AdminDatePop value={f.expiresOn} onChange={(v) => setF({ ...f, expiresOn: v })} placeholder="마감 없음" ariaLabel="마감일" /></Field>
          </>
        ) : <button type="button" className="ad3-link" style={{ justifySelf: 'start', fontSize: 14 }} onClick={() => setMore(true)}>설명 · 마감일 적기</button>}
        <button type="submit" hidden aria-hidden tabIndex={-1} />
      </form>
    </Modal>
  );
}

function RefundForm({ p, onClose, onDone }: { p: Pay | null; onClose: () => void; onDone: () => void }) {
  const [keep, setKeep] = useState<Pay | null>(p); // 닫히는 동안에도 글이 남게
  const [amount, setAmount] = useState('');
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => { if (p) { setKeep(p); setAmount(String(p.amount - p.refundAmount)); setReason(''); } }, [p]);
  const left = keep ? keep.amount - keep.refundAmount : 0;
  const n = Number(amount || 0);
  const byHand = keep?.method === '가상계좌';
  const ready = n > 0 && n <= left && reason.trim().length >= 2;
  const submit = async () => {
    if (!keep || !ready || busy) return;
    if (!(await adminConfirm({ title: `${won(n)}을 환불할까요?`, description: byHand ? '가상계좌 결제라 기록만 남아요. 돈은 고객 계좌로 직접 보내 주세요.' : '결제가 바로 취소되고 되돌릴 수 없어요.', confirmText: '환불하기' }))) return;
    setBusy(true);
    try { await adminFetch('POST', `${API}/payments/${keep.id}/refund`, { amount: n, reason: reason.trim() }); toast.success(byHand ? '환불로 적었어요. 돈은 직접 보내 주세요' : '환불했어요'); onClose(); } catch (e) { toast.error(failText(e, '환불하지 못했어요'), { duration: 7000 }); } finally { setBusy(false); onDone(); }
  };
  return (
    <Modal open={!!p} onClose={onClose} busy={busy} title={`${keep?.name || ''}님 결제를 환불해요`} sub={byHand ? '가상계좌라 돈은 직접 보내야 해요' : '결제가 바로 취소돼요'}
      foot={<Foot><button type="button" disabled={busy} onClick={onClose}>닫기</button><button type="button" className="main" disabled={busy || !ready} onClick={() => void submit()}>{busy ? '환불하는 중' : '환불하기'}</button></Foot>}
    >
      <div className="ad3-form">
        <Field label="환불할 금액" count={`${won(left)}까지`}><Input unit="원" inputMode="numeric" bad={n > left} value={comma(amount)} onChange={(e) => setAmount(digits(e.target.value))} /></Field>
        <Field label="환불하는 까닭" required><Area minRows={2} maxLength={200} value={reason} data-autofocus="" placeholder="예) 수강을 취소했어요" onChange={(e) => setReason(e.target.value)} /></Field>
      </div>
    </Modal>
  );
}
