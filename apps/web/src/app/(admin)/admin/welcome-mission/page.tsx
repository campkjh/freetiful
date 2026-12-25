'use client';

/* 신규 가입 5,000원 미션 신청(261110) — 미션(출석 2번 · 웨딩숲 글 · 견적)을 마치고 계좌를 낸 사람.
 *  · 돈은 운영팀이 직접 보낸 뒤 [보냈어요] → 사용자에게 알림. [반려]는 까닭을 적어 보내면 사용자가 미션 화면에서 다시 신청할 수 있다.
 *  · 같은 연락처 · 계좌로 두 계정이 받는 건 서버가 신청 때 막는다(반려된 신청은 제외).
 *  · 한 건을 처리하면 다음 '보낼 차례'가 이어서 열린다. API: GET/PATCH /api/v1/admin/mission/welcome/claims */
import Link from 'next/link';
import { useState } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from '../_components/adminDialog';
import { formatKstDateTime, formatPhone } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { Area, Cell, copyText, ErrorNote, failText, Field, Foot, Hb, Info, Modal, num, Sec, Stats, Tag, Tel, won, type Tone } from '../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch } from '../_components/ad3/controls';
import { useAdList, useAdView, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcCopy } from '../_components/ad3/icons';
import { Detail, Split } from '../_components/ad3/split';
import { Table, useCols, type Col } from '../_components/ad3/table';

type Status = 'pending' | 'paid' | 'rejected';
interface Claim {
  id: string; userId: string; user: { id: string; name: string | null; email: string | null; role: string; createdAt: string } | null; rewardAmount: number; phone: string;
  bankName: string; accountNumber: string; accountHolder: string; status: Status; adminNote: string | null; paidAt: string | null; createdAt: string;
}
type Summary = { participants: number; pending: number; paid: number; rejected: number };

const STATUS: Record<Status, [string, Tone]> = { pending: ['보낼 차례', 'orange'], paid: ['보냄', 'green'], rejected: ['반려', 'red'] };
const DEFAULTS = { status: 'pending', q: '', open: '' };
const BASE = '/api/v1/admin/mission/welcome/claims';
const getId = (c: Claim) => c.id;
const flat = (v?: string | null) => (v || '').replace(/[\s-]+/g, '').toLowerCase();
const nameOf = (c: Claim) => c.user?.name || c.accountHolder || '이름 없음';
/** 회원 이름과 예금주가 다르면 한 번 더 보게 한다 */
const differs = (c: Claim) => !!c.user?.name && flat(c.user.name) !== flat(c.accountHolder);

export default function WelcomeMissionAdminPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q } = url;
  const list = useAdList<Claim, Summary>({
    key: 'all',
    getId,
    limit: 100000,
    load: async () => { const d = await adminFetch('GET', BASE, undefined, { cache: false }); const rows: Claim[] = d.claims || []; return { rows, total: rows.length, extra: d.summary }; },
  });
  const k = flat(q);
  const shown = useAdView(list, `${status}|${q}`, (c) => (status === 'all' || c.status === status) && (!k || [c.user?.name, c.user?.email, c.accountHolder, c.phone, c.accountNumber].some((v) => flat(v).includes(k))));
  const view = useOpenRow(shown, getId, link);
  const c = view.row;
  const s = list.extra;
  const [busy, setBusy] = useState(false);
  const [no, setNo] = useState<Claim | null>(null);
  const [note, setNote] = useState('');

  const update = async (x: Claim, to: Status, adminNote?: string) => {
    if (busy) return false;
    setBusy(true);
    try {
      await adminFetch('PATCH', `${BASE}/${x.id}`, { status: to, ...(adminNote !== undefined ? { adminNote } : {}) });
      // 거른 목록에서 빠질 줄이면 다음 줄을 이어서 연다
      if (view.id && status !== 'all' && status !== to) { const at = shown.rows.findIndex((y) => y.id === x.id); const next = shown.rows[at + 1] || shown.rows[at - 1]; if (next) view.open(next); else view.close(); }
      list.patch(x.id, { status: to, adminNote: adminNote ?? x.adminNote, paidAt: to === 'paid' ? new Date().toISOString() : null });
      void list.refresh();
      return true;
    } catch (e) {
      toast.error(failText(e, '바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요'));
      return false;
    } finally {
      setBusy(false);
    }
  };
  const paid = async (x: Claim) => {
    if (!(await adminConfirm({ title: `${x.accountHolder}님께 ${won(x.rewardAmount)} 보냈어요?`, description: `${x.bankName} ${x.accountNumber}${differs(x) ? `\n회원 이름은 ${x.user?.name}이에요. 예금주와 달라요.` : ''}\n확인을 누르면 회원에게 입금 알림이 가요.`, confirmText: '보냈어요' }))) return;
    if (await update(x, 'paid')) toast.success(`${x.accountHolder}님께 보낸 걸로 표시했어요`);
  };
  const undo = async (x: Claim) => {
    if (!(await adminConfirm({ title: '보낼 차례로 되돌릴까요?', description: x.status === 'paid' ? '보낸 기록이 지워져요. 회원에게 알림은 가지 않아요.' : '회원 화면에는 다시 확인 중으로 보여요.', confirmText: '되돌리기' }))) return;
    if (await update(x, 'pending')) toast.success('보낼 차례로 되돌렸어요');
  };
  const reject = async () => { if (no && note.trim() && (await update(no, 'rejected', note.trim()))) { toast.success('반려했어요. 회원이 다시 신청할 수 있어요'); setNo(null); } };
  const askNo = (x: Claim) => { setNote(''); setNo(x); };

  const { cols, control: colControl } = useCols<Claim>('welcome-mission', [
    { key: 'who', head: '회원', sk: 'two', cell: (x) => <Cell bold main={nameOf(x)} sub={[x.user?.email, x.user?.role === 'pro' && '사회자'].filter(Boolean).join(' · ')} sm={`${x.bankName} ${x.accountNumber}`} /> },
    { key: 'bank', head: '보낼 계좌', w: 220, p: 2, sk: 'two', cell: (x) => <Cell main={<button type="button" className="ad3-copy ad3-num" title="눌러서 복사" onClick={() => void copyText(`${x.bankName} ${x.accountNumber}`, '계좌를 복사했어요')}>{x.bankName} {x.accountNumber}<IcCopy size={13} /></button>} sub={<>{x.accountHolder}{differs(x) && <span className="ad3-red"> · 회원 이름과 달라요</span>}</>} /> },
    { key: 'phone', head: '연락처', w: 130, p: 4, cell: (x) => <Tel phone={x.phone} /> },
    { key: 'at', head: '신청한 때', w: 122, p: 3, align: 'r', cell: (x) => <span className="ad3-num">{formatKstDateTime(x.createdAt)}</span> },
    { key: 'status', head: '상태', w: 124, sk: 'two', cell: (x) => <><Tag sm tone={STATUS[x.status][1]}>{STATUS[x.status][0]}</Tag>{x.status === 'paid' && x.paidAt ? <span className="ad3-c2 ad3-num">{formatKstDateTime(x.paidAt)}</span> : x.status === 'rejected' && x.adminNote ? <span className="ad3-c2" title={x.adminNote}>{x.adminNote}</span> : null}</> },
    {
      key: 'do', head: '', name: '처리 단추', w: 142, p: 4, align: 'r', sk: 'one', cell: (x) => (x.status === 'pending'
        ? <span className="ad3-acts r"><Hb size="sm" tone="blue" disabled={busy} onClick={() => void paid(x)}>보냈어요</Hb><Hb size="sm" tone="line" disabled={busy} onClick={() => askNo(x)}>반려</Hb></span>
        : <Hb size="sm" tone="line" disabled={busy} onClick={() => void undo(x)}>되돌리기</Hb>),
    },
  ] satisfies Col<Claim>[]);

  const n = (v?: number) => (s ? num(v) : undefined);
  return (
    <Split
      viewKey={`${status}|${q}`}
      count={shown.total}
      onReset={() => setUrl({ status: 'pending', q: '' })}
      chips={[
        { key: 's', label: status === 'all' ? '전체' : STATUS[status as Status]?.[0], onClear: status === 'pending' ? undefined : () => setUrl({ status: 'pending' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 연락처 · 계좌" /></Ctl>
          <Ctl title="상태">
            <CtlRows label="신청 상태" value={status} options={[{ value: 'pending', label: '보낼 차례', n: n(s?.pending) }, { value: 'paid', label: '보냄', n: n(s?.paid) }, { value: 'rejected', label: '반려', n: n(s?.rejected) }, { value: 'all', label: '전체', n: n((s?.pending || 0) + (s?.paid || 0) + (s?.rejected || 0)) }]} onChange={(v) => setUrl({ status: v })} />
          </Ctl>
          {colControl}
        </>
      }
      detail={c && (
        <Detail
          id={c.id}
          title="5,000원 신청"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={c.status === 'pending'
            ? <Foot><button type="button" disabled={busy} onClick={() => askNo(c)}>반려하기</button><button type="button" className="main" disabled={busy} onClick={() => void paid(c)}>{busy ? '처리하는 중' : '보냈어요'}</button></Foot>
            : <Foot><button type="button" disabled={busy} onClick={() => void undo(c)}>보낼 차례로 되돌리기</button></Foot>}
        >
          <div className="ad3-hero"><div><p className="ad3-hero-s">{nameOf(c)}</p><p className="ad3-hero-t ad3-num">{won(c.rewardAmount)}</p></div><Tag tone={STATUS[c.status][1]}>{STATUS[c.status][0]}</Tag></div>
          {differs(c) && c.status === 'pending' && <p className="ad3-note warn" style={{ marginBottom: 16 }}>회원 이름({c.user?.name})과 예금주({c.accountHolder})가 달라요</p>}
          {c.status === 'rejected' && c.adminNote && <p className="ad3-note bad" style={{ marginBottom: 16 }}><b>반려한 까닭</b><br />{c.adminNote}</p>}
          <Sec title="보낼 계좌" right={<Hb size="sm" onClick={() => void copyText(`${c.bankName} ${c.accountNumber} ${c.accountHolder}`, '계좌를 복사했어요')}>한 번에 복사</Hb>}>
            <Info rows={[['은행', c.bankName], ['계좌번호', <button key="a" type="button" className="ad3-copy ad3-num" title="눌러서 복사" onClick={() => void copyText(c.accountNumber, '계좌번호를 복사했어요')}>{c.accountNumber}<IcCopy size={13} /></button>], ['예금주', c.accountHolder], ['보낸 때', c.paidAt && formatKstDateTime(c.paidAt)]]} />
          </Sec>
          <Sec title="신청한 회원" right={c.user && <Link className="ad3-hb sm" href={`/admin/users?open=${c.user.id}`}>회원 보기</Link>}>
            <Info rows={[['이름', c.user?.name], ['이메일', c.user?.email], ['연락처', c.phone && <Tel key="t" phone={c.phone} />], ['가입한 날', c.user && formatKstDateTime(c.user.createdAt)], ['신청한 때', formatKstDateTime(c.createdAt)]]} />
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="신청을" onRetry={list.reload} />
      <Stats
        loading={!s}
        items={[
          { label: '출석한 신규 가입자', value: s?.participants || 0, unit: '명', help: '미션 화면에 한 번이라도 들어온 사람이에요.' },
          { label: '보낼 차례', value: s?.pending || 0, unit: '건', tone: s?.pending ? 'orange' : undefined, sub: s && won(s.pending * 5000) },
          { label: '보냄', value: s?.paid || 0, unit: '건', sub: s && won(s.paid * 5000) },
          { label: '반려', value: s?.rejected || 0, unit: '건', help: '반려해도 회원이 미션 화면에서 다시 신청할 수 있어요.' },
        ]}
      />
      <div className="ad3-listtop"><p className="n"><b>{num(shown.total)}</b>건</p></div>
      <Table
        list={shown}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${nameOf(x)} ${STATUS[x.status][0]}`}
        empty={q ? { title: '찾는 신청이 없어요', action: '찾는 말 지우기', onAction: () => setUrl({ q: '' }) } : status === 'pending' ? { title: '보낼 신청이 없어요', desc: '새 신청이 오면 여기에 쌓여요', action: '모두 보기', onAction: () => setUrl({ status: 'all' }) } : { title: '아직 신청이 없어요' }}
      />
      <Modal open={!!no} onClose={() => setNo(null)} busy={busy} title="신청을 반려할까요?" sub={no ? `${nameOf(no)}님에게 까닭이 그대로 전해져요` : undefined} foot={<Foot><button type="button" disabled={busy} onClick={() => setNo(null)}>취소</button><button type="button" className="main" disabled={busy || !note.trim()} onClick={() => void reject()}>{busy ? '보내는 중' : '반려하기'}</button></Foot>}>
        <Field label="반려하는 까닭" count={`${note.length}/300`} required><Area minRows={3} maxLength={300} value={note} placeholder="예: 예금주 이름이 회원님과 달라요. 본인 계좌로 다시 신청해 주세요." onChange={(e) => setNote(e.target.value)} /></Field>
        <div className="ad3-picks">{['본인 계좌로 다시 신청해 주세요', '계좌번호를 다시 확인해 주세요', '이미 받은 적이 있어요'].map((x) => <button key={x} type="button" className={note === x ? 'on' : ''} onClick={() => setNote(x)}>{x}</button>)}</div>
      </Modal>
    </Split>
  );
}
