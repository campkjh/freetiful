'use client';

/* TM 알림톡 — 발송(카카오 · 이메일 기록) | 템플릿 */
import Link from 'next/link';
import { useMemo, useState } from 'react';
import { AdminCollapse } from '../../_components/AdminCollapse';
import { Cell, copyText, Empty, ErrorNote, Field, Help, Info, num, Sec, Sk, Stats, Tag, type Tone } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSeg } from '../../_components/ad3/controls';
import { useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { IcCopy } from '../../_components/ad3/icons';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, type Col } from '../../_components/ad3/table';
import { useTm, type Act, type TmAlimtalk, type TmTemplate } from '../../_components/tm/store';
import { SaveInput, TTag, useTmRows, when } from '../../_components/tm/ui';

type Log = TmAlimtalk['log'][number];
const REVIEW: Record<TmTemplate['review'], Tone> = { 승인: 'green', 심사중: 'blue', 미등록: 'orange' };
const NONE = { rows: [], loading: true, stale: false };

function Sent({ d, kind, setKind, fresh, act }: { d: TmAlimtalk | null; kind: string; setKind: (k: string) => void; fresh: boolean; act: Act }) {
  const [mail, setMail] = useState('');
  const list = { ...useTmRows(d?.log, kind), stale: !!d && !fresh };
  const cols: Col<Log>[] = [
    { key: 'at', head: '보낸 시각', w: 'min(144px, 33vw)', sk: 'one', cell: (a) => <span className="ad3-num">{when(a.at)}</span> },
    { key: 'to', head: '받는 사람', w: 160, p: 2, cell: (a) => <span className="ad3-c1">{a.to}</span> },
    { key: 'kind', head: '종류', cell: (a) => <Cell main={a.kind} sm={a.to} /> },
    { key: 'res', head: '결과', w: 'min(150px, 28vw)', sk: 'tag', cell: (a) => <TTag t={a.result} /> },
    { key: 'go', head: '', name: '열기', w: 74, p: 3, align: 'r', cell: (a) => (a.chat ? <Link className="ad3-link" href="/admin/tm/chat">상담</Link> : a.url ? <a className="ad3-link" href={a.url} target="_blank" rel="noreferrer">열기</a> : null) },
  ];
  return (
    <>
      <Stats
        loading={!d}
        items={[
          { label: '보낸 알림톡', value: d ? d.sent : null, unit: '건', sub: d?.range },
          { label: '카카오톡 도착', value: d ? d.ok : null, unit: '건', tone: d?.sent ? 'green' : undefined, sub: d && `도착률 ${d.rate}%` },
          { label: '못 받음', value: d ? d.bad : null, unit: '건', tone: d?.bad ? 'red' : undefined, sub: d && (d.reasons[0] ? `가장 많은 이유 · ${d.reasons[0].title}` : '못 받은 알림톡이 없어요') },
          { label: '확인 중', value: d ? d.waiting : null, unit: '건', tone: d?.waiting ? 'orange' : undefined, help: '카카오 결과를 기다리는 중이에요. 근무시간 밖에 들어온 신청의 알림도 여기에 남아요.' },
        ]}
      />
      <div className="ad3-cols">
        <section className="ad3-block">
          <h2 className="ad3-block-t">종류별 도착 <Help label="종류별 도착">누르면 아래 발송 기록을 그 종류만 봐요.</Help></h2>
          {!d ? <Sk h={150} style={{ borderRadius: 16 }} /> : !d.kinds.length ? <Empty mini title="보낸 알림톡이 없어요" /> : (
            <div className="ad3-bars">
              {d.kinds.map((k) => (
                <button key={k.kind} type="button" className={kind === k.kind ? 'on' : ''} aria-pressed={kind === k.kind} onClick={() => setKind(kind === k.kind ? '' : k.kind)}>
                  <span className="l">{k.kind}<small>{k.to} · Solapi</small></span>
                  <span className="n">{num(k.count)}건<small className={k.bad ? 'bad' : ''}>{k.bad ? `못 받음 ${num(k.bad)}` : k.ok === k.count ? '모두 도착' : `확인 중 ${num(k.count - k.ok)}`}</small></span>
                  <i aria-hidden="true"><b style={{ width: `${(k.ok / k.count) * 100}%` }} /></i>
                </button>
              ))}
            </div>
          )}
        </section>
        <section className="ad3-block">
          <h2 className="ad3-block-t">못 받은 이유 <Help label="못 받은 이유">대행사 · 카카오가 알려 준 실패 사유예요. 비율은 보낸 알림톡 전체에서 차지하는 몫이에요.</Help></h2>
          {!d ? <Sk h={150} style={{ borderRadius: 16 }} /> : !d.reasons.length ? <Empty mini title="못 받은 알림톡이 없어요" /> : (
            <div className="ad3-tm-lines">{d.reasons.map((r) => <div key={r.title}><span><b>{r.title}</b><small className="wrap">{r.help}</small></span><span className="r"><b>{num(r.count)}건</b><small>{r.percent}</small></span></div>)}</div>
          )}
        </section>
      </div>
      <section className="ad3-block">
        <h2 className="ad3-block-t">발송 기록 {kind && <span className="n">{kind}</span>}<Help label="발송 기록">최근 60건이에요. ‘열기’를 누르면 고객이 받은 링크가 새 창으로 열려요.</Help>{kind && <span className="r"><button type="button" className="ad3-hb sm" onClick={() => setKind('')}>전체 보기</button></span>}</h2>
        <Table list={list} cols={cols} getId={(a) => a.id} rowLabel={(a) => `${a.to} ${a.kind}`} empty={kind ? { title: '이 종류로 보낸 기록이 없어요', action: '전체 보기', onAction: () => setKind('') } : { title: '아직 보낸 알림톡이 없어요' }} />
      </section>
      <section className="ad3-block">
        <h2 className="ad3-block-t">이메일 발송 기록 <Help label="이메일 발송 기록">{`보내는 사람은 ${d?.mailFrom || ''}(Gmail)이에요. TM 서비스가 아직 실제로 보내지는 않고 기록만 남겨요. 고객은 신청서에 이메일을 적었을 때만 받아요. 최근 40건이에요.`}</Help></h2>
        {d && (
          <div className="ad3-tm-two">
            {([0, 1] as const).map((i) => <Field key={i} label={`새 신청을 받을 어드민 이메일 ${i + 1}`}><SaveInput type="email" value={d.mailAdmins[i]} placeholder={`admin${i + 1}@example.com`} onSave={(email) => act({ action: 'mailAdmin', index: i, email }, { ok: email ? '받을 이메일을 저장했어요' : '받을 이메일을 비웠어요' })} /></Field>)}
          </div>
        )}
        {!d ? <Sk h={120} style={{ borderRadius: 16 }} /> : !d.mails.length ? <Empty mini title="아직 보낸 이메일이 없어요" /> : (
          <div className="ad3-tm-mails">
            {d.mails.map((m) => (
              <div key={m.id}>
                <button type="button" aria-expanded={mail === m.id} onClick={() => setMail(mail === m.id ? '' : m.id)}><span><b>{m.subject}</b><small>{m.to} · {m.kind} · {when(m.at)}</small></span><TTag t={m.result} /></button>
                <AdminCollapse open={mail === m.id}><p>{m.body}</p></AdminCollapse>
              </div>
            ))}
          </div>
        )}
      </section>
    </>
  );
}

function Preview({ t }: { t: TmTemplate }) {
  const [raw, setRaw] = useState('sample');
  const sample = new Map(t.vars.map((v) => [v.name, v.sample]));
  const now = new Date().toLocaleTimeString('ko-KR', { hour: 'numeric', minute: '2-digit', hour12: true, timeZone: 'Asia/Seoul' });
  return (
    <>
      <CtlSeg label="미리보기 값" value={raw} options={[{ value: 'sample', label: '견본 값' }, { value: 'raw', label: '변수 그대로' }]} onChange={setRaw} />
      <div className="ad3-kakao" style={{ marginTop: 12 }}>
        <div>
          <p className="k">알림톡 도착</p>
          {t.title && <p className="t">{t.title}</p>}
          {t.subtitle && <p className="ad3-tm-ks">{t.subtitle}</p>}
          <p className="c">{t.body.split(/(#\{[^}]+\})/).map((x, i) => { const v = /^#\{([^}]+)\}$/.exec(x)?.[1]; return v ? <b key={i} className="ad3-tm-var">{raw === 'raw' ? x : sample.get(v) || x}</b> : x; })}</p>
          <p className="ad3-tm-kb">{t.button}</p>
        </div>
        <span className="ad3-num">{now}</span>
      </div>
    </>
  );
}

export default function TmAlimtalkPage() {
  const link = useUrlState({ t: '', kind: '', rv: 'all', use: 'all', open: '' });
  const [url, setUrl] = link;
  const tpl = url.t === 'tpl';
  const { data, fresh, error, act, reload } = useTm({ view: 'alimtalk', ...(url.kind && !tpl ? { kind: url.kind } : {}) });
  const all = data?.templates;
  const rows = useMemo(() => all && all.filter((x) => (url.rv === 'all' || x.review === url.rv) && (url.use === 'all' || x.used === (url.use === 'on'))), [all, url.rv, url.use]);
  const list = useTmRows(rows, `${url.rv}|${url.use}`);
  const view = useOpenRow(tpl ? list : NONE, (x: TmTemplate) => x.name, link);
  const x = view.row;
  const n = (f: (t: TmTemplate) => boolean) => all?.filter(f).length;
  const count = (f: (t: TmTemplate) => boolean) => n(f) ?? null;

  const cols: Col<TmTemplate>[] = [
    { key: 'name', head: '템플릿', sk: 'two', cell: (t) => <Cell bold main={t.name} sub={t.when} /> },
    { key: 'to', head: '받는 사람', w: 90, p: 3, sk: 'tag', cell: (t) => <Tag sm tone={t.toTone}>{t.to}</Tag> },
    { key: 'btn', head: '버튼', w: 130, p: 5, cell: (t) => <span className="ad3-c1">{t.button}</span> },
    { key: 'rv', head: '솔라피', w: 80, sk: 'tag', cell: (t) => <Tag sm tone={REVIEW[t.review]}>{t.review}</Tag> },
    { key: 'use', head: '사용', w: 80, p: 4, sk: 'tag', cell: (t) => <Tag sm tone={t.used ? 'blue' : 'gray'}>{t.used ? '사용' : '미사용'}</Tag> },
    { key: 'link', head: '코드 연결', w: 84, p: 5, help: '지금 코드에서 발송 기록이 남는지예요.', cell: (t) => <span className={t.linked ? 'ad3-c1' : 'ad3-c2'}>{t.linked ? '연결됨' : '없음'}</span> },
    { key: 'sent', head: '누적 발송', w: 84, p: 2, align: 'r', cell: (t) => <span className="ad3-num">{num(t.sent)}건</span> },
  ];
  return (
    <Split
      viewKey={tpl ? `${url.rv}|${url.use}` : 'sent'}
      count={tpl ? list.rows.length : undefined}
      unit="종"
      onReset={() => setUrl({ kind: '', rv: 'all', use: 'all' })}
      chips={tpl ? [url.rv !== 'all' && { key: 'rv', label: url.rv, onClear: () => setUrl({ rv: 'all' }) }, url.use !== 'all' && { key: 'u', label: url.use === 'on' ? '사용' : '미사용', onClear: () => setUrl({ use: 'all' }) }] : undefined}
      controls={tpl ? (
        <>
          <Ctl title="솔라피 심사" help="‘승인’은 2026-12-01에 솔라피에서 조회한 상태, ‘심사중’은 2026-12-22에 카카오 심사를 요청한 것, ‘미등록’은 아직 솔라피에 올리지 않은 초안이에요."><CtlRows label="솔라피 심사" value={url.rv} options={[{ value: 'all', label: '전체', n: n(() => true) }, ...(['승인', '심사중', '미등록'] as const).map((r) => ({ value: r as string, label: r, n: n((t) => t.review === r) }))]} onChange={(rv) => setUrl({ rv })} /></Ctl>
          <Ctl title="사용" help="‘사용’은 우리 서비스에서 쓰기로 한 것, ‘미사용’은 쓰지 않기로 한 것이에요."><CtlRows label="사용" value={url.use} options={[{ value: 'all', label: '전체', n: n(() => true) }, { value: 'on', label: '사용', n: n((t) => t.used) }, { value: 'off', label: '미사용', n: n((t) => !t.used) }]} onChange={(use) => setUrl({ use })} /></Ctl>
        </>
      ) : undefined}
      detail={x && (
        <Detail id={x.name} title="템플릿" onClose={view.close} onPrev={view.onPrev} onNext={view.onNext}>
          <div className="ad3-hero"><div><p className="ad3-hero-t">{x.name}</p><p className="ad3-hero-s">{x.when}</p></div></div>
          <div className="ad3-tm-row" style={{ marginBottom: 14 }}><Tag tone={x.toTone}>{x.to}</Tag><Tag tone={REVIEW[x.review]}>솔라피 {x.review}</Tag>{!x.used && <Tag>미사용</Tag>}</div>
          {x.note && <p className="ad3-note">{x.note}</p>}
          <Sec title="카카오톡에 보일 모양" help="미리보기예요. 실제 화면은 카카오 심사 · 승인 뒤에 정해져요."><Preview key={x.name} t={x} /></Sec>
          <Sec title="정보">
            <Info rows={[
              ['템플릿 ID', x.id ? <button key="id" type="button" className="ad3-copy" title="눌러서 복사" onClick={() => void copyText(x.id, '템플릿 ID를 복사했어요')}><span className="ad3-tm-id">{x.id}</span><IcCopy size={13} /></button> : 'ID 없음(미등록)'],
              ['변수', x.vars.map((v) => `#{${v.name}}`).join(' ')],
              ['버튼', x.button],
              ['코드 연결', x.linked ? '연결됨' : '없음'],
              ['누적 발송', `${num(x.sent)}건`],
            ]}
            />
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={error} what="알림톡을" onRetry={() => void reload()} />
      {tpl ? (
        <>
          <Stats
            grid
            loading={!data}
            items={[
              { label: '전체', value: count(() => true), unit: '종' },
              { label: '승인', value: count((t) => t.review === '승인'), unit: '종', sub: '솔라피 등록 · 승인' },
              { label: '심사중', value: count((t) => t.review === '심사중'), unit: '종', sub: '카카오 심사 대기' },
              { label: '미등록', value: count((t) => t.review === '미등록'), unit: '종', sub: '솔라피 등록 전' },
              { label: '사용', value: count((t) => t.used), unit: '종' },
              { label: '미사용', value: count((t) => !t.used), unit: '종' },
            ]}
          />
          <Table list={list} cols={cols} getId={(t) => t.name} openId={view.id} onOpen={view.open} rowLabel={(t) => t.name} empty={{ title: '여기에 맞는 템플릿이 없어요', action: '모두 보기', onAction: () => setUrl({ rv: 'all', use: 'all' }) }} />
        </>
      ) : <Sent d={data} kind={url.kind} setKind={(kind) => setUrl({ kind })} fresh={fresh} act={act} />}
    </Split>
  );
}
