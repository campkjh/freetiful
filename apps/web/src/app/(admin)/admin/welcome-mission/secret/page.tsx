'use client';

/* 시크릿 미션 응모(261118) — 5,000원 미션을 마친 사람이 인스타 스토리에 @freetiful_ 을 태그하고 인스타 아이디로 응모(캡처 없음). 경품 = 4만원 상당 화장품 세트(추첨).
 *  · 아이디를 눌러 인스타에서 스토리 · 태그를 확인 → 추첨 뒤 [당첨] → 사용자에게 당첨 알림. 태그가 없으면 [반려](까닭) → 사용자가 다시 응모.
 *  · API: GET/PATCH /api/v1/admin/mission/welcome/secret */
import Link from 'next/link';
import { useState } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from '../../_components/adminDialog';
import { formatKstDateTime } from '../../_components/adminEvent';
import { adminFetch } from '../../_components/adminFetch';
import { Area, Cell, ErrorNote, failText, Field, Foot, Hb, Info, Modal, num, Sec, Stats, Tag, Tel, type Tone } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch } from '../../_components/ad3/controls';
import { useAdList, useAdView, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, useCols, type Col } from '../../_components/ad3/table';
import { PhotoZoom } from '../../_components/ad3/viewer';

type Status = 'entered' | 'won' | 'rejected';
interface Entry {
  id: string; userId: string; user: { id: string; name: string | null; email: string | null; phone: string | null; role: string } | null;
  instagramId: string; imageUrl: string | null; thumbUrl: string | null; status: Status; adminNote: string | null; wonAt: string | null; createdAt: string;
}
type Summary = { total: number; entered: number; won: number; rejected: number };
const STATUS: Record<Status, [string, Tone]> = { entered: ['추첨 대상', 'orange'], won: ['당첨', 'green'], rejected: ['반려', 'red'] };
const DEFAULTS = { status: 'all', q: '', open: '' };
const BASE = '/api/v1/admin/mission/welcome/secret';
const getId = (c: Entry) => c.id;
const flat = (v?: string | null) => (v || '').replace(/[\s@-]+/g, '').toLowerCase();
const insta = (id: string) => `https://instagram.com/${encodeURIComponent(id)}`;

export default function SecretMissionAdminPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q } = url;
  const list = useAdList<Entry, Summary>({
    key: 'all',
    getId,
    limit: 100000,
    load: async () => { const d = await adminFetch('GET', BASE, undefined, { cache: false }); const rows: Entry[] = d.entries || []; return { rows, total: rows.length, extra: d.summary }; },
  });
  const k = flat(q);
  const shown = useAdView(list, `${status}|${q}`, (c) => (status === 'all' || c.status === status) && (!k || [c.instagramId, c.user?.name, c.user?.email, c.user?.phone].some((v) => flat(v).includes(k))));
  const view = useOpenRow(shown, getId, link);
  const c = view.row;
  const s = list.extra;
  const [busy, setBusy] = useState(false);
  const [no, setNo] = useState<Entry | null>(null);
  const [note, setNote] = useState('');

  const update = async (x: Entry, to: Status, adminNote?: string) => {
    if (busy) return false;
    setBusy(true);
    try {
      await adminFetch('PATCH', `${BASE}/${x.id}`, { status: to, ...(adminNote !== undefined ? { adminNote } : {}) });
      if (view.id && status !== 'all' && status !== to) { const at = shown.rows.findIndex((y) => y.id === x.id); const next = shown.rows[at + 1] || shown.rows[at - 1]; if (next) view.open(next); else view.close(); }
      list.patch(x.id, { status: to, adminNote: adminNote ?? x.adminNote, wonAt: to === 'won' ? new Date().toISOString() : null });
      void list.refresh();
      return true;
    } catch (e) {
      toast.error(failText(e, '바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요'));
      return false;
    } finally {
      setBusy(false);
    }
  };
  const win = async (x: Entry) => { if ((await adminConfirm({ title: `@${x.instagramId} 님을 당첨으로 할까요?`, description: '확인을 누르면 회원에게 당첨 알림이 가요.', confirmText: '당첨으로 하기' })) && (await update(x, 'won'))) toast.success('당첨으로 바꿨어요'); };
  const undo = async (x: Entry) => { if ((await adminConfirm({ title: '추첨 대상으로 되돌릴까요?', description: '회원에게 알림은 가지 않아요.', confirmText: '되돌리기' })) && (await update(x, 'entered'))) toast.success('추첨 대상으로 되돌렸어요'); };
  const reject = async () => { if (no && note.trim() && (await update(no, 'rejected', note.trim()))) { toast.success('반려했어요. 회원이 다시 응모할 수 있어요'); setNo(null); } };
  const askNo = (x: Entry) => { setNote(''); setNo(x); };

  const { cols, control: colControl } = useCols<Entry>('secret-mission', [
    { key: 'insta', head: '인스타그램', sk: 'two', cell: (x) => <Cell bold main={<a className="ad3-link" href={insta(x.instagramId)} target="_blank" rel="noreferrer" title="인스타그램에서 열기">@{x.instagramId}</a>} sub={x.user?.name || '이름 없음'} /> },
    { key: 'who', head: '회원', w: 210, p: 3, sk: 'two', cell: (x) => <Cell main={x.user?.name || '이름 없음'} sub={[x.user?.email, x.user?.role === 'pro' && '사회자'].filter(Boolean).join(' · ')} /> },
    { key: 'phone', head: '연락처', w: 130, p: 4, cell: (x) => (x.user?.phone ? <Tel phone={x.user.phone} /> : '—') },
    { key: 'at', head: '응모한 때', w: 122, p: 2, align: 'r', cell: (x) => <span className="ad3-num">{formatKstDateTime(x.createdAt)}</span> },
    { key: 'status', head: '상태', w: 124, sk: 'two', cell: (x) => <><Tag sm tone={STATUS[x.status][1]}>{STATUS[x.status][0]}</Tag>{x.status === 'won' && x.wonAt ? <span className="ad3-c2 ad3-num">{formatKstDateTime(x.wonAt)}</span> : x.status === 'rejected' && x.adminNote ? <span className="ad3-c2" title={x.adminNote}>{x.adminNote}</span> : null}</> },
    {
      key: 'do', head: '', name: '처리 단추', w: 128, p: 4, align: 'r', sk: 'one', cell: (x) => (x.status === 'entered'
        ? <span className="ad3-acts r"><Hb size="sm" tone="blue" disabled={busy} onClick={() => void win(x)}>당첨</Hb><Hb size="sm" tone="line" disabled={busy} onClick={() => askNo(x)}>반려</Hb></span>
        : <Hb size="sm" tone="line" disabled={busy} onClick={() => void undo(x)}>되돌리기</Hb>),
    },
  ] satisfies Col<Entry>[]);

  const n = (v?: number) => (s ? num(v) : undefined);
  return (
    <Split
      viewKey={`${status}|${q}`}
      count={shown.total}
      unit="명"
      onReset={() => setUrl({ status: 'all', q: '' })}
      chips={[
        status !== 'all' && { key: 's', label: STATUS[status as Status]?.[0], onClear: () => setUrl({ status: 'all' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="인스타 아이디 · 이름 · 연락처" /></Ctl>
          <Ctl title="상태"><CtlRows label="응모 상태" value={status} options={[{ value: 'all', label: '전체', n: n(s?.total) }, { value: 'entered', label: '추첨 대상', n: n(s?.entered) }, { value: 'won', label: '당첨', n: n(s?.won) }, { value: 'rejected', label: '반려', n: n(s?.rejected) }]} onChange={(v) => setUrl({ status: v })} /></Ctl>
          {colControl}
        </>
      }
      detail={c && (
        <Detail
          id={c.id}
          title="시크릿 미션 응모"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={c.status === 'entered'
            ? <Foot><button type="button" disabled={busy} onClick={() => askNo(c)}>반려하기</button><button type="button" className="main" disabled={busy} onClick={() => void win(c)}>{busy ? '처리하는 중' : '당첨으로 하기'}</button></Foot>
            : <Foot><button type="button" disabled={busy} onClick={() => void undo(c)}>추첨 대상으로 되돌리기</button></Foot>}
        >
          <div className="ad3-hero"><div><p className="ad3-hero-t">@{c.instagramId}</p><p className="ad3-hero-s">{c.user?.name || '이름 없음'}</p></div><Tag tone={STATUS[c.status][1]}>{STATUS[c.status][0]}</Tag></div>
          {c.status === 'rejected' && c.adminNote && <p className="ad3-note bad" style={{ marginBottom: 16 }}><b>반려한 까닭</b><br />{c.adminNote}</p>}
          <Sec title="인스타그램에서 확인" help="스토리에 @freetiful_ 을 태그했는지 보면 돼요."><a className="ad3-wide" href={insta(c.instagramId)} target="_blank" rel="noreferrer">@{c.instagramId} 열기</a></Sec>
          {(c.thumbUrl || c.imageUrl) && (
            <Sec title="보낸 사진">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <PhotoZoom photos={[c.imageUrl || c.thumbUrl || '']} name={`@${c.instagramId}`} className="wide"><img src={c.thumbUrl || c.imageUrl || ''} alt="보낸 사진" /></PhotoZoom>
            </Sec>
          )}
          <Sec title="응모한 회원" right={c.user && <Link className="ad3-hb sm" href={`/admin/users?open=${c.user.id}`}>회원 보기</Link>}>
            <Info rows={[['이름', c.user?.name], ['이메일', c.user?.email], ['연락처', c.user?.phone && <Tel key="t" phone={c.user.phone} />], ['응모한 때', formatKstDateTime(c.createdAt)], ['당첨한 때', c.wonAt && formatKstDateTime(c.wonAt)]]} />
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="응모를" onRetry={list.reload} />
      <Stats
        loading={!s}
        items={[
          { label: '응모', value: s?.total || 0, unit: '명', help: '반려한 응모까지 모두 더한 숫자예요.' },
          { label: '추첨 대상', value: s?.entered || 0, unit: '명' },
          { label: '당첨', value: s?.won || 0, unit: '명', tone: s?.won ? 'green' : undefined, help: '4만원 상당 화장품 세트를 드려요.' },
          { label: '반려', value: s?.rejected || 0, unit: '명', help: '반려해도 회원이 다시 응모할 수 있어요.' },
        ]}
      />
      <div className="ad3-listtop"><p className="n"><b>{num(shown.total)}</b>명</p></div>
      <Table
        list={shown}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `@${x.instagramId} ${STATUS[x.status][0]}`}
        empty={q || status !== 'all' ? { title: '여기에 맞는 응모가 없어요', action: '모두 보기', onAction: () => setUrl({ status: 'all', q: '' }) } : { title: '아직 응모가 없어요' }}
      />
      <Modal open={!!no} onClose={() => setNo(null)} busy={busy} title="응모를 반려할까요?" sub={no ? `@${no.instagramId} 님에게 까닭이 그대로 전해져요` : undefined} foot={<Foot><button type="button" disabled={busy} onClick={() => setNo(null)}>취소</button><button type="button" className="main" disabled={busy || !note.trim()} onClick={() => void reject()}>{busy ? '보내는 중' : '반려하기'}</button></Foot>}>
        <Field label="반려하는 까닭" count={`${note.length}/300`} required><Area minRows={3} maxLength={300} value={note} placeholder="예: 스토리에서 @freetiful_ 태그를 찾지 못했어요. 태그하고 다시 응모해 주세요." onChange={(e) => setNote(e.target.value)} /></Field>
        <div className="ad3-picks">{['스토리에서 태그를 찾지 못했어요', '계정이 비공개라 볼 수 없어요', '아이디를 다시 확인해 주세요'].map((x) => <button key={x} type="button" className={note === x ? 'on' : ''} onClick={() => setNote(x)}>{x}</button>)}</div>
      </Modal>
    </Split>
  );
}
