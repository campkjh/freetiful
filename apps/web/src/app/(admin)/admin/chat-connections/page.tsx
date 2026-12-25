'use client';

import { useMemo, useState } from 'react';
import Link from 'next/link';
import { formatKstDateTime, formatYmd, kstYmd } from '../_components/adminEvent';
import { adminFetch } from '../_components/adminFetch';
import { AdminCollapse } from '../_components/AdminCollapse';
import { RollingNumber } from '../_components/AdminNumber';
import { Cell, ErrorNote, Foot, Help, Info, num, Sec, Sk, Stats, Tag, Tel, won, type Tone } from '../_components/ad3/bits';
import { ChatLog, type ChatMsg } from '../_components/ad3/chat';
import { Ctl, CtlRange, CtlRows, CtlSearch, CtlWide, rangeText } from '../_components/ad3/controls';
import { useAdList, useAdOne, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcChevDown } from '../_components/ad3/icons';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';

/* 채팅 매칭 — 숫자(맨 위) → 사회자별 응답 현황(늘 펼침 · '갈리오<' 만 접힘) → 대화 목록. 줄을 누르면 오른쪽에 대화가 나온다.
 * 주소 : ?q=이름 · ?mr=퀵매칭 요청 하나(홈 '새로운 퀵매칭') · ?open=방 */

type ConnRow = {
  id: string;
  userId: string | null;
  userName: string;
  userContact: string;
  proProfileId: string | null;
  proName: string;
  matchType: 'multi' | 'single';
  landingSource: { label: string; path: string | null } | null;
  eventLabel: string | null;
  eventDate: string | null;
  eventTime: string | null;
  eventLocation: string | null;
  messageCount: number;
  twoWay: boolean;
  quotationStatus: string | null;
  quotationAmount: number | null;
  paid: boolean;
  createdAt: string;
  firstCustomerAt: string | null;
  firstProReplyAt: string | null;
  matchStatus: string | null;
  responseMs: number | null;
};
type ConnStats = { totalConnections: number; chatted: number; chatRate: number; quoted: number; quoteRate: number; paid: number; paidRate: number };
type RespStat = { proProfileId: string; proName: string; totalRooms: number; repliedCount: number; medianSec: number | null; category?: 'good' | 'attention' };

const STATUS = [{ value: 'all', label: '전체' }, { value: 'chatted', label: '대화함' }, { value: 'quoted', label: '견적 보냄' }, { value: 'paid', label: '결제 완료' }];
const QUOTE: Record<string, string> = { pending: '견적 대기', accepted: '수락', paid: '결제 완료', cancelled: '취소', refunded: '환불', expired: '만료' };
const DEFAULTS = { status: 'all', q: '', from: '', to: '', mr: '', open: '' };
const getId = (r: ConnRow) => r.id;

const at = (s: string | null) => formatKstDateTime(s) || '—';
/** 답장한 때 — 요청과 같은 날이면 시각만 */
const replyAt = (asked: string, s: string) => (kstYmd(asked) === kstYmd(s) ? formatKstDateTime(s).split(' ').pop() : formatYmd(kstYmd(s)));
function span(ms: number | null) {
  if (ms == null) return '—';
  const sec = Math.round(ms / 1000);
  if (sec < 60) return '바로';
  const min = Math.round(sec / 60);
  if (min < 60) return `${min}분`;
  const hr = Math.floor(min / 60);
  if (hr < 24) return min % 60 ? `${hr}시간 ${min % 60}분` : `${hr}시간`;
  return hr % 24 ? `${Math.floor(hr / 24)}일 ${hr % 24}시간` : `${Math.floor(hr / 24)}일`;
}
/** 번호가 없는 고객은 이메일이 온다 */
const contact = (s: string) => (s && !s.includes('@') ? <Tel phone={s} /> : s);
/** 행사일 · 시각 — 고객이 적은 값 그대로. 날짜만 있는 칸이라 UTC 로 읽어야 하루가 밀리지 않는다 */
function eventWhen(s: string | null, time: string | null): [string, string] {
  const d = s ? new Date(s) : null;
  const t = time ? new Date(time) : null;
  return [d && !Number.isNaN(d.getTime()) ? formatYmd(d.toISOString().slice(0, 10)) : '', t && !Number.isNaN(t.getTime()) ? t.toISOString().slice(11, 16) : ''];
}
/** 응답 등급(통상 시간 기준 · 사장 결정) */
function grade(ms: number): [string, Tone] {
  const min = ms / 60000;
  if (min < 5) return ['최고', 'green'];
  if (min < 20) return ['양호', 'blue'];
  if (min < 30) return ['관심', 'gray'];
  if (min < 60) return ['유저이탈', 'orange'];
  if (min < 120) return ['주의', 'red'];
  return ['단도리', 'red'];
}
const GRADE_HELP = '고객이 묻고 사회자가 처음 답하기까지 걸린 시간이에요.\n5분 안 최고 · 20분 안 양호 · 30분 안 관심 · 1시간 안 유저이탈 · 2시간 안 주의 · 그 뒤 단도리';

function Resp({ r }: { r: ConnRow }) {
  if (r.responseMs != null) { const [label, tone] = grade(r.responseMs); return <Tag tone={tone}>{span(r.responseMs)} · {label}</Tag>; }
  if (r.matchStatus === 'declined') return <Tag tone="orange">거절</Tag>;
  return <span className="ad3-c2" style={{ margin: 0 }}>{r.twoWay ? '—' : r.messageCount > 0 ? '답장 없음' : '대화 없음'}</span>;
}

export default function ChatConnectionsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q, from, to, mr } = url;
  const range = { from, to };
  const key = [status, q, from, to, mr].join('|');
  const list = useAdList<ConnRow, ConnStats>({
    key,
    getId,
    limit: 20,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
      if (q) sp.set('search', q);
      if (status !== 'all') sp.set('status', status);
      if (from) sp.set('startDate', from);
      if (to) sp.set('endDate', to);
      if (/^[0-9a-z-]{8,40}$/i.test(mr)) sp.set('matchRequestId', mr);
      const d = await adminFetch('GET', `/api/v1/admin/chat-connections?${sp}`, undefined, { cache: false });
      const rows = Array.isArray(d?.data) ? d.data : [];
      return { rows, total: Number(d?.total ?? rows.length), extra: d?.stats };
    },
  });
  const view = useOpenRow(list, getId, link, true);
  const log = useAdOne<ChatMsg[]>(view.id || null, async (id) => { const d = await adminFetch('GET', `/api/v1/admin/chat-connections/${id}/messages`, undefined, { cache: false }); return Array.isArray(d?.messages) ? d.messages : []; });
  const st = list.extra;

  const { cols, control: colControl } = useCols<ConnRow>('chats', [
    { key: 'who', head: '고객', sk: 'two', cell: (r) => <Cell main={r.userName} sub={contact(r.userContact)} bold sm={<>{r.proName} · <Resp r={r} /></>} /> },
    { key: 'pro', head: '사회자', w: 78, p: 2, cell: (r) => <span className="ad3-c1">{r.proName}</span> },
    { key: 'kind', head: '문의', w: 92, p: 4, sk: 'tag', help: '모두에게 = 견적 요청 한 번으로 여러 사회자에게, 1:1 문의 = 고른 사회자에게만 보낸 거예요.', cell: (r) => <Tag tone={r.matchType === 'multi' ? 'blue' : 'orange'}>{r.matchType === 'multi' ? '모두에게' : '1:1 문의'}</Tag> },
    { key: 'src', head: '들어온 곳', w: 104, p: 5, cell: (r) => <span className={r.landingSource ? 'ad3-c1' : 'ad3-c2'} style={{ margin: 0 }} title={r.landingSource?.path || undefined}>{r.landingSource?.label || '기록 없음'}</span> },
    { key: 'event', head: '행사', w: 140, p: 3, sk: 'two', cell: (r) => { const [day, time] = eventWhen(r.eventDate, r.eventTime); return day || r.eventLabel ? <Cell main={<span className="ad3-num">{day || '날짜 미정'}</span>} sub={[time, r.eventLabel, r.eventLocation].filter(Boolean).join(' · ')} /> : '—'; } },
    { key: 'when', head: '요청 · 답장', w: 132, p: 3, sk: 'two', cell: (r) => <Cell main={<span className="ad3-num">{at(r.firstCustomerAt || r.createdAt)}</span>} sub={r.firstProReplyAt ? `답장 ${replyAt(r.firstCustomerAt || r.createdAt, r.firstProReplyAt)}` : '아직 답장 전'} /> },
    { key: 'resp', head: '응답', w: 132, p: 2, sk: 'tag', help: GRADE_HELP, cell: (r) => <Resp r={r} /> },
    { key: 'quote', head: '견적 · 결제', w: 98, align: 'r', sk: 'two', cell: (r) => (r.paid || r.quotationStatus ? <><Tag sm tone={r.paid ? 'green' : 'gray'}>{r.paid ? '결제 완료' : QUOTE[r.quotationStatus || ''] || r.quotationStatus}</Tag>{!!r.quotationAmount && <span className="ad3-c2 ad3-num">{won(r.quotationAmount)}</span>}</> : <span className="ad3-c2" style={{ margin: 0 }}>—</span>) },
  ] satisfies Col<ConnRow>[]);

  const r = view.row;
  return (
    <Split
      viewKey={key}
      count={list.total}
      onReset={() => setUrl({ ...DEFAULTS, open: url.open })}
      detailWidth={480}
      chips={[
        mr && { key: 'mr', label: '퀵매칭 한 건만', onClear: () => setUrl({ mr: '' }) },
        status !== 'all' && { key: 'status', label: STATUS.find((s) => s.value === status)?.label, onClear: () => setUrl({ status: 'all' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
        rangeText(range) && { key: 'range', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
      ]}
      controls={
        <>
          {mr && <Ctl title="퀵매칭 한 건만" help="한 번의 견적 요청에서 생긴 대화만 모아 보고 있어요."><CtlWide onClick={() => setUrl({ mr: '' })}>모두 보기</CtlWide></Ctl>}
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="고객 이름 · 연락처 · 사회자" /></Ctl>
          <Ctl title="상태"><CtlRows label="대화 상태" value={status} options={STATUS} onChange={(v) => setUrl({ status: v })} /></Ctl>
          <Ctl title="요청한 날" help="기간을 바꾸면 맨 위 숫자도 같이 바뀌어요."><CtlRange value={range} onChange={(v) => setUrl(v)} /></Ctl>
          {colControl}
        </>
      }
      detail={view.id && (
        <Detail
          id={view.id}
          title="대화"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={r && (r.userId || r.proProfileId) && <Foot>{r.proProfileId && <Link href={`/admin/pros?open=${r.proProfileId}`}>사회자 보기</Link>}{r.userId && <Link className="main" href={`/admin/users?open=${r.userId}`}>고객 보기</Link>}</Foot>}
        >
          {r && (
            <>
              <div className="ad3-hero">
                <div>
                  <p className="ad3-hero-t">{r.userName}<span className="ad3-to" aria-label="와"> ↔ </span>{r.proName}</p>
                  <p className="ad3-hero-s">{[r.matchType === 'multi' ? '모두에게' : '1:1 문의', eventWhen(r.eventDate, r.eventTime).filter(Boolean).join(' '), r.eventLabel, r.eventLocation].filter(Boolean).join(' · ')}</p>
                </div>
              </div>
              <Sec>
                <Info rows={[
                  ['고객 연락처', contact(r.userContact)],
                  ['들어온 곳', r.landingSource?.label],
                  ['요청한 때', at(r.firstCustomerAt || r.createdAt)],
                  ['첫 답장', <span key="r" className="ad3-inline">{r.firstProReplyAt && at(r.firstProReplyAt)}<Resp r={r} /></span>],
                  ['견적', r.quotationStatus && [QUOTE[r.quotationStatus] || r.quotationStatus, r.quotationAmount && won(r.quotationAmount)].filter(Boolean).join(' · ')],
                  ['결제', r.paid && <Link className="ad3-link" href={`/admin/payments?q=${encodeURIComponent(r.userName)}`}>결제 완료 — 결제 보기</Link>],
                ]}
                />
              </Sec>
            </>
          )}
          <Sec title="대화" n={log.data ? num(log.data.length) : undefined}>
            <ErrorNote error={log.error} what="대화를" onRetry={log.reload} />
            {!log.error && <ChatLog msgs={log.data} customer={r?.userName || '고객'} pro={r?.proName || '사회자'} />}
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="대화를" onRetry={list.reload} />
      {/* 숫자는 맨 위(261005 사장) */}
      <Stats
        loading={!st}
        items={[
          { label: '전체 연결', value: st?.totalConnections || 0, unit: '건', help: '고객과 사회자가 이어진 채팅방 수예요.' },
          { label: '대화가 오감', value: st?.chatRate || 0, unit: '%', decimals: Number.isInteger(st?.chatRate || 0) ? 0 : 1, sub: `${num(st?.chatted)}건`, tone: 'blue' },
          { label: '견적까지', value: st?.quoteRate || 0, unit: '%', decimals: Number.isInteger(st?.quoteRate || 0) ? 0 : 1, sub: `${num(st?.quoted)}건` },
          { label: '결제까지', value: st?.paidRate || 0, unit: '%', decimals: Number.isInteger(st?.paidRate || 0) ? 0 : 1, sub: `${num(st?.paid)}건`, tone: 'green' },
        ]}
      />
      <Responses picked={q} onPick={(name) => setUrl({ q: q === name ? '' : name })} />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>건</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${x.userName} ${x.proName} 대화`}
        empty={key !== 'all||||' ? { title: '여기에 맞는 대화가 없어요', desc: '거르기를 풀면 모두 볼 수 있어요', action: '모두 보기', onAction: () => setUrl({ ...DEFAULTS, open: '' }) } : { title: '아직 이어진 대화가 없어요' }}
      />
      <More list={list} />
    </Split>
  );
}

/** 사회자별 응답 현황 — 통상 답장(median) 5분 기준 두 묶음, 요청만 받고 답장이 없는 '갈리오<' 는 접어 둔다. 이름을 누르면 그 사회자 대화만 */
function Responses({ picked, onPick }: { picked: string; onPick: (name: string) => void }) {
  const { data, error, reload } = useAdOne<RespStat[]>('resp', async () => { const d = await adminFetch('GET', '/api/v1/admin/chat-response-stats?limit=15', undefined, { cache: false }); return Array.isArray(d?.data) ? d.data : []; });
  const [open, setOpen] = useState(false);
  const g = useMemo(() => {
    const all = data || [];
    const good = (r: RespStat) => (r.category ? r.category === 'good' : r.medianSec != null && r.medianSec <= 300);
    const galio = (r: RespStat) => r.repliedCount === 0 && r.totalRooms > 0;
    // 통상 답장이 빠른 사회자부터, 답장 기록이 없으면 맨 뒤
    const fast = (a: RespStat, b: RespStat) => (a.medianSec ?? 1e9) - (b.medianSec ?? 1e9) || b.repliedCount - a.repliedCount;
    return {
      good: all.filter(good).sort(fast),
      attention: all.filter((r) => !good(r) && !galio(r)).sort(fast),
      galio: all.filter(galio).sort((a, b) => b.totalRooms - a.totalRooms),
    };
  }, [data]);
  const cell = (r: RespStat) => (
    <button key={r.proProfileId} type="button" className={picked === r.proName ? 'on' : ''} aria-pressed={picked === r.proName} onClick={() => onPick(r.proName)} title={`${r.proName}님 대화만 보기`}>
      <b>{r.proName}</b>
      <span>{r.repliedCount > 0 ? `보통 ${span((r.medianSec ?? 0) * 1000)} · ${r.repliedCount}건` : r.totalRooms === 0 ? '요청 없음' : `요청 ${r.totalRooms}건`}</span>
    </button>
  );
  if (error) return <ErrorNote error={error} what="응답 현황을" onRetry={reload} />;
  return (
    <section className="ad3-block">
      <h2 className="ad3-block-t">사회자별 응답 현황<Help label="사회자별 응답 현황">{'최근 1주일 동안 견적 요청이 닿고 첫 답장까지 걸린 통상 시간(가운데 값)이에요.\n5분 안이면 잘하고 있음, 넘거나 요청이 없으면 단도리 필요예요.'}</Help></h2>
      {!data ? <div className="ad3-resp"><div><Sk h={120} style={{ borderRadius: 16 }} /></div><div><Sk h={120} style={{ borderRadius: 16 }} /></div></div> : (
        <>
          <div className="ad3-resp">
            <div className="good">
              <p className="h">잘하고 있음<b><RollingNumber value={g.good.length} />명</b></p>
              <div className="cells">{g.good.length ? g.good.map(cell) : <p className="none">아직 없어요</p>}</div>
            </div>
            <div className="bad">
              <p className="h">단도리 필요<b><RollingNumber value={g.attention.length} />명</b></p>
              <div className="cells">{g.attention.length ? g.attention.map(cell) : <p className="none">아직 없어요</p>}</div>
            </div>
          </div>
          {g.galio.length > 0 && (
            <div className="ad3-resp one">
              <div>
                <button type="button" className="h" aria-expanded={open} onClick={() => setOpen((v) => !v)}>갈리오&lt;<b><RollingNumber value={g.galio.length} />명</b><small>요청 받고 답장 0</small><IcChevDown size={16} className={open ? 'up' : ''} /></button>
                <AdminCollapse open={open}><div className="cells" style={{ paddingTop: 10 }}>{g.galio.map(cell)}</div></AdminCollapse>
              </div>
            </div>
          )}
        </>
      )}
    </section>
  );
}
