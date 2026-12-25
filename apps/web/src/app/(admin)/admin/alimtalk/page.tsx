'use client';

import Link from 'next/link';
import { adminFetch } from '../_components/adminFetch';
import { formatKstDateTime, formatPhone, formatYmd, kstToday } from '../_components/adminEvent';
import { Cell, copyText, Empty, ErrorNote, Foot, Info, num, Sec, Select, Sk, Stats, Tag, Tel, type Tone } from '../_components/ad3/bits';
import { Ctl, CtlRange, CtlRows, CtlSearch, PRESET, rangeText } from '../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { roleName } from '../_components/ad3/people';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';

/* 알림톡 발송(261207 사장 "알림톡이 제대로 발송이 되었는지 어드민에서 확인할 수 있게끔").
 * 대행사(NCP · Solapi) 기록을 그대로 읽어 누구에게 · 무엇이 · 카카오톡에 닿았는지 · 못 받았으면 왜인지 보여 준다.
 * 줄을 누르면 받은 사람의 카카오톡에 보인 모양 그대로. API GET /admin/alimtalk — 하루씩 대행사 조회 + 캐시, 최대 31일. */

type Result = 'success' | 'fail' | 'pending';
type Audience = 'customer' | 'pro' | 'admin' | 'unknown';
type Provider = 'ncp' | 'solapi' | 'none';
type AlimRow = {
  id: string; provider: Provider; templateCode: string; label: string; audience: Audience; title: string | null; to: string;
  requestedAt: string; completedAt: string | null; result: Result; code: string | null; reason: string | null; content: string;
  user: { id: string; name: string; role: string } | null; accounts: number; adminPhone: boolean;
};
type Count = { total: number; success: number; fail: number; pending: number };
type Meta = {
  range: { startDate: string; endDate: string; clamped: boolean; maxDays: number };
  providers: { ncp: boolean; solapi: boolean };
  warnings: string[];
  summary: Count;
  kinds: Array<Count & { code: string; label: string; audience: Audience; provider: Provider }>;
  reasons: { reason: string; count: number }[];
  counts: { all: number; success: number; fail: number; pending: number };
};

const PROVIDER: Record<Provider, string> = { ncp: 'NCP', solapi: 'Solapi', none: '보내기 전' };
const AUDIENCE: Record<Audience, string> = { customer: '고객', pro: '사회자', admin: '운영자', unknown: '' };
const RESULT: Record<Result, [string, Tone]> = { success: ['도착', 'green'], fail: ['못 받음', 'red'], pending: ['확인 중', 'orange'] };
const PRESETS = [PRESET.today, PRESET.yesterday, PRESET.d7, PRESET.d30, PRESET.thisMonth];
const DEFAULTS = { result: 'all', kind: '', reason: '', q: '', from: '', to: '', open: '' };
const getId = (r: AlimRow) => r.id;

/** 못 받은 까닭 → 운영자가 할 일 */
function hintOf(reason: string) {
  if (/72시간|미사용/.test(reason)) return '최근 3일 카카오톡을 안 썼거나 알림톡을 막았어요. 앱 알림으로만 받아요';
  if (/수신 차단/.test(reason)) return '카카오톡에서 알림톡 받기를 막아 뒀어요. 앱 알림으로만 받아요';
  if (/차단/.test(reason)) return '프리티풀 카카오 채널을 차단했어요. 앱 알림으로만 받아요';
  if (/전화번호 형식/.test(reason)) return '휴대폰 번호가 아니에요. 회원 정보에서 번호를 고쳐 주세요';
  if (/전송경로 없음/.test(reason)) return '카카오톡을 쓰지 않는 번호예요';
  if (/템플릿|설정|대행사|오류/.test(reason)) return '우리 쪽 설정이나 템플릿 문제예요. 개발 확인이 필요해요';
  return '';
}
const pct = (a: number, b: number) => (b > 0 ? Math.round((a / b) * 1000) / 10 : 0);
const days = (r: { startDate: string; endDate: string }) => (r.startDate === r.endDate ? formatYmd(r.startDate) : `${formatYmd(r.startDate)} ~ ${formatYmd(r.endDate)}`);
const clock = (iso: string | null) => (iso ? formatKstDateTime(iso).split(' ').pop() || '' : '');
const whoOf = (r: AlimRow) => r.user?.name || (r.adminPhone ? '운영자 번호' : '회원이 아니에요');

export default function AdminAlimtalkPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { result, kind, reason, q } = url;
  const today = kstToday();
  // 비워 두면 오늘
  const range = { from: url.from || today, to: url.to || today };
  const key = [result, kind, reason, q, range.from, range.to].join('|');
  const list = useAdList<AlimRow, Meta>({
    key,
    getId,
    limit: 50,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit), startDate: range.from, endDate: range.to });
      if (result !== 'all') sp.set('result', result);
      if (kind) sp.set('template', kind);
      if (reason) sp.set('reason', reason);
      if (q) sp.set('q', q);
      const d = await adminFetch('GET', `/api/v1/admin/alimtalk?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0, extra: d };
    },
  });
  const view = useOpenRow(list, getId, link);
  const r = view.row;
  const m = list.extra;
  const s = m?.summary;
  const c = m?.counts;
  const kindName = m?.kinds.find((k) => k.code === kind)?.label;
  const dated = !!(url.from || url.to);

  const { cols, control: colControl } = useCols<AlimRow>('alimtalk', [
    { key: 'who', head: '받는 사람', sk: 'two', cell: (x) => <Cell main={whoOf(x)} sub={<span className="ad3-num">{formatPhone(x.to) || '번호 없음'}{x.accounts > 1 ? ` · 같은 번호 계정 ${x.accounts}개` : ''}</span>} bold sm={x.label} /> },
    { key: 'role', head: '구분', w: 84, p: 4, sk: 'tag', cell: (x) => (x.user ? <Tag>{roleName(x.user.role)}</Tag> : '—') },
    { key: 'kind', head: '알림톡', w: 190, p: 2, sk: 'two', cell: (x) => <Cell main={x.label} sub={x.title && x.title !== x.label ? x.title : AUDIENCE[x.audience] ? `${AUDIENCE[x.audience]}에게` : x.templateCode} /> },
    { key: 'result', head: '결과', w: 200, sk: 'two', cell: (x) => <><Tag sm tone={RESULT[x.result][1]}>{RESULT[x.result][0]}</Tag><span className="ad3-c2" title={x.reason || undefined}>{x.result === 'success' ? `${clock(x.completedAt)} 도착` : x.result === 'fail' ? x.reason : '카카오 결과를 기다려요'}</span></> },
    { key: 'at', head: '보낸 때', w: 134, p: 3, align: 'r', sk: 'two', cell: (x) => <Cell main={<span className="ad3-num">{formatKstDateTime(x.requestedAt)}</span>} sub={PROVIDER[x.provider]} /> },
  ] satisfies Col<AlimRow>[]);

  const notes = m ? [
    !m.providers.ncp && !m.providers.solapi && '알림톡 대행사 키가 서버에 없어서 기록을 볼 수 없어요',
    ...m.warnings,
    m.range.clamped && `한 번에 ${m.range.maxDays}일까지 볼 수 있어서 ${days(m.range)}만 보여요`,
  ].filter(Boolean) as string[] : [];

  return (
    <Split
      viewKey={key}
      count={list.total}
      onReset={() => setUrl({ ...DEFAULTS, open: url.open })}
      chips={[
        { key: 'range', label: rangeText(range, PRESETS), onClear: dated ? () => setUrl({ from: '', to: '' }) : undefined },
        result !== 'all' && { key: 'result', label: RESULT[result as Result]?.[0], onClear: () => setUrl({ result: 'all', reason: '' }) },
        kind && { key: 'kind', label: kindName || '알림톡', onClear: () => setUrl({ kind: '' }) },
        reason && { key: 'reason', label: reason, onClear: () => setUrl({ reason: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="보낸 날" help="한 번에 31일까지 볼 수 있어요."><CtlRange value={range} presets={PRESETS} onChange={(v) => setUrl(v.from === today && v.to === today ? { from: '', to: '' } : v)} /></Ctl>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 번호 뒷자리 · 내용" /></Ctl>
          <Ctl title="결과">
            <CtlRows
              label="결과"
              value={result}
              options={[
                { value: 'all', label: '전체', n: c && num(c.all) }, { value: 'success', label: '도착', n: c && num(c.success) },
                { value: 'fail', label: '못 받음', n: c && num(c.fail) }, { value: 'pending', label: '확인 중', n: c && num(c.pending) },
              ]}
              onChange={(v) => setUrl({ result: v, ...(v !== 'fail' ? { reason: '' } : {}) })}
            />
          </Ctl>
          <Ctl title="종류">
            <Select value={kind} ariaLabel="알림톡 종류" options={[{ value: '', label: '모든 알림톡' }, ...(m?.kinds || []).map((k) => ({ value: k.code, label: `${k.label}${AUDIENCE[k.audience] ? ` · ${AUDIENCE[k.audience]}` : ''} (${PROVIDER[k.provider]})` }))]} onChange={(v) => setUrl({ kind: v })} />
          </Ctl>
          {colControl}
        </>
      }
      detail={r && (
        <Detail
          id={r.id}
          title="알림톡"
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={r.user && <Foot>{r.content && <button type="button" onClick={() => void copyText(r.content, '내용을 복사했어요')}>내용 복사</button>}<Link className="main" href={`/admin/users?open=${r.user.id}`}>회원 보기</Link></Foot>}
        >
          <div className="ad3-hero">
            <div><p className="ad3-hero-t">{whoOf(r)}</p><p className="ad3-hero-s">{r.label}</p></div>
            <Tag tone={RESULT[r.result][1]}>{RESULT[r.result][0]}</Tag>
          </div>
          {r.result === 'fail' && r.reason && <p className="ad3-note warn"><b>{r.reason}</b>{hintOf(r.reason) && <><br />{hintOf(r.reason)}</>}</p>}
          <Sec title={r.content ? '카카오톡에 보인 모양' : '보낸 글'}>
            {r.content ? (
              <div className="ad3-kakao">
                <div>
                  <p className="k">알림톡 도착</p>
                  {r.title && <p className="t">{r.title}</p>}
                  <p className="c">{r.content}</p>
                </div>
                <span className="ad3-num">{clock(r.completedAt || r.requestedAt)}</span>
              </div>
            ) : <p className="ad3-c2" style={{ margin: 0 }}>대행사까지 가지 않아서 보낸 글이 없어요</p>}
          </Sec>
          <Sec title="보낸 기록">
            <Info rows={[
              ['받는 번호', r.to ? <Tel phone={r.to} /> : '번호 없음'],
              ['같은 번호', r.accounts > 1 && `계정 ${r.accounts}개`],
              ['보낸 때', formatKstDateTime(r.requestedAt)],
              ['닿은 때', r.completedAt && formatKstDateTime(r.completedAt)],
              ['대행사', PROVIDER[r.provider]],
              ['템플릿', r.templateCode],
              ['결과 코드', r.code],
            ]}
            />
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="알림톡 기록을" onRetry={list.reload} />
      <Stats
        loading={!s}
        items={[
          { label: '보낸 알림톡', value: s?.total || 0, unit: '건', sub: m && days(m.range) },
          { label: '도착', value: s?.success || 0, unit: '건', sub: s && `도착률 ${pct(s.success, s.total)}%`, tone: s?.total ? 'green' : undefined },
          { label: '못 받음', value: s?.fail || 0, unit: '건', sub: m?.reasons[0] ? m.reasons[0].reason : s?.total ? '모두 닿았어요' : undefined, tone: s?.fail ? 'red' : undefined },
          { label: '확인 중', value: s?.pending || 0, unit: '건', help: '카카오가 결과를 알려 주기를 기다리고 있어요.', tone: s?.pending ? 'orange' : undefined },
        ]}
      />
      {notes.map((n) => <p key={n} className="ad3-note warn">{n}</p>)}
      <div className="ad3-cols">
        <section className="ad3-block">
          <h2 className="ad3-block-t">종류별 도착</h2>
          {!m ? <Sk h={150} style={{ borderRadius: 16 }} /> : !m.kinds.length ? <Empty mini title="이 기간에 보낸 알림톡이 없어요" /> : (
            <div className="ad3-bars">
              {m.kinds.map((k) => (
                <button key={k.code} type="button" className={kind === k.code ? 'on' : ''} aria-pressed={kind === k.code} title="이 알림톡만 보기" onClick={() => setUrl({ kind: kind === k.code ? '' : k.code })}>
                  <span className="l">{k.label}<small>{[AUDIENCE[k.audience], PROVIDER[k.provider]].filter(Boolean).join(' · ')}</small></span>
                  <span className="n">{num(k.total)}<small className={k.fail ? 'bad' : ''}>{k.fail ? `못 받음 ${num(k.fail)}` : k.pending ? `확인 중 ${num(k.pending)}` : '모두 도착'}</small></span>
                  <i aria-hidden="true"><b style={{ width: `${pct(k.success, k.total)}%` }} /></i>
                </button>
              ))}
            </div>
          )}
        </section>
        <section className="ad3-block">
          <h2 className="ad3-block-t">못 받은 까닭</h2>
          {!m ? <Sk h={150} style={{ borderRadius: 16 }} /> : !m.reasons.length ? <Empty mini title={m.summary.total ? '모두 잘 도착했어요' : '이 기간에 보낸 알림톡이 없어요'} /> : (
            <div className="ad3-bars red">
              {m.reasons.map((x) => (
                <button key={x.reason} type="button" className={reason === x.reason ? 'on' : ''} aria-pressed={reason === x.reason} title="이 까닭만 보기" onClick={() => setUrl(reason === x.reason ? { reason: '' } : { reason: x.reason, result: 'fail' })}>
                  <span className="l">{x.reason}<small>{hintOf(x.reason)}</small></span>
                  <span className="n">{num(x.count)}<small>{pct(x.count, m.summary.fail)}%</small></span>
                  <i aria-hidden="true"><b style={{ width: `${pct(x.count, m.summary.fail)}%` }} /></i>
                </button>
              ))}
            </div>
          )}
        </section>
      </div>
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>건</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${whoOf(x)} ${x.label} ${RESULT[x.result][0]}`}
        empty={result !== 'all' || kind || reason || q
          ? { title: '여기에 맞는 알림톡이 없어요', desc: '거르기를 풀면 모두 볼 수 있어요', action: '모두 보기', onAction: () => setUrl({ result: 'all', kind: '', reason: '', q: '' }) }
          : { title: '이 기간에 보낸 알림톡이 없어요', desc: '기간을 넓혀 볼까요?', action: '최근 7일 보기', onAction: () => setUrl(PRESET.d7.range()) }}
      />
      <More list={list} />
    </Split>
  );
}
