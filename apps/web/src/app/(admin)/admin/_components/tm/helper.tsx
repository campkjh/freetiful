'use client';

/* 멘트 도우미 — 첫 인사 → 확인할 질문 → 고객 말에 답하기. 누르면 입력창에 들어갈 뿐, 저절로 보내지 않는다 */
import Link from 'next/link';
import { useEffect, useState } from 'react';
import { Hb, Tag } from '../ad3/bits';
import { CtlSearch } from '../ad3/controls';
import { IcCheckSm, IcChevDown } from '../ad3/icons';
import type { TmHelper } from './store';

const pack = (v: string) => v.replace(/\s/g, '');
const hits = (p: TmHelper['phrases'][number], q: string) => {
  if (p.hay.includes(pack(q)) || p.keys.some((k) => q.includes(k))) return true;
  if (!p.re) return false;
  try { return new RegExp(p.re).test(q); } catch { return false; }
};

export function Helper({ h, room, put }: { h: TmHelper; room: number; /** 입력창 고치기 — 지금 쓴 말을 받아 새 말을 돌려준다 */ put: (make: (now: string) => string) => void }) {
  const [step, setStep] = useState<number>(h.stage);
  const [q, setQ] = useState('');
  const [rules, setRules] = useState(false);
  // 다른 상담으로 옮기거나 고객 말이 새로 와서 단계가 바뀌면 그 단계를 펼친다
  useEffect(() => { setStep(h.stage); }, [room, h.stage]);
  useEffect(() => { setQ(''); }, [room]);

  const left = h.questions.filter((x) => !x.value).length;
  const find = q.trim();
  const phrases = find ? h.phrases.filter((p) => hits(p, find)).slice(0, 20) : h.suggest.map((i) => h.phrases[i]).filter(Boolean);
  const mcs = find ? h.mcs.filter((m) => m.hay.includes(pack(find))) : h.mcs;
  const line = (text: string) => put((now) => (now ? `${now}\n${text}` : text));
  const head = (n: 1 | 2 | 3, title: string, extra?: string) => (
    <button type="button" className="step" aria-expanded={step === n} onClick={() => setStep(step === n ? 0 : n)}>
      <i>{n}</i><b>{title}</b>{extra && <small>{extra}</small>}{h.stage === n && <Tag sm tone="blue">지금</Tag>}<IcChevDown size={16} />
    </button>
  );
  return (
    <div className="ad3-tm-help">
      <section>
        {head(1, '첫 인사', h.greeted ? '완료' : undefined)}
        {step === 1 && <div className="in">{h.greeted ? <p className="ok"><IcCheckSm size={14} />첫 인사를 마쳤어요</p> : <div className="say"><p>{h.greeting}</p><Hb size="sm" tone="blue" onClick={() => put(() => h.greeting)}>입력창에 넣기</Hb></div>}</div>}
      </section>
      <section>
        {head(2, '확인할 질문', left ? `남은 ${left}개` : '모두 확인')}
        {step === 2 && (
          <div className="in">
            <p className="tip">{left ? '물어보기를 누르면 입력창에 질문이 들어가요. 한 번에 1~2개만 물어보세요.' : '모두 확인했어요'}</p>
            {h.questions.map((x) => (
              <div key={x.label} className="q">
                {x.value ? <><span className="ok"><IcCheckSm size={14} />{x.label}</span><small title={x.value}>{x.value}</small></> : <><span>{x.label}</span><Hb size="sm" onClick={() => line(x.ask)}>물어보기</Hb></>}
              </div>
            ))}
          </div>
        )}
      </section>
      <section>
        {head(3, '고객 말에 답하기')}
        {step === 3 && (
          <div className="in">
            {h.lastCustomer && <p className="last">고객 마지막 말 “{h.lastCustomer}”</p>}
            <p className="tip">{h.tip}</p>
            <div className="ad3-picks sm">{h.empathy.map((e) => <button key={e} type="button" onClick={() => put((now) => `${e} ${now}`)}>{e}</button>)}</div>
            <CtlSearch value={q} onSearch={setQ} placeholder="멘트 찾기 (환불, 가격, 사회자 이름)" />
            {find && <p className="tip">찾은 것 {phrases.length + mcs.length}개</p>}
            {phrases.map((p) => (
              <div key={p.title} className="say">
                <b>{p.title}</b><p>{p.text}</p>
                <span className="ad3-tm-row"><Hb size="sm" tone="blue" onClick={() => put(() => p.text)}>입력창에 넣기</Hb>{p.link && <Hb size="sm" onClick={() => { const l = p.link; if (l) put((now) => `${now || p.text}\n${l.text}`); }}>{p.link.label}</Hb>}</span>
              </div>
            ))}
            {mcs.length > 0 && <div className="say"><b>사회자 정보 보내기</b><p>누르면 입력창에 소개와 링크가 들어가요.</p><span className="ad3-picks sm">{mcs.map((m) => <button key={m.id} type="button" onClick={() => line(m.text)}>{m.name}</button>)}</span><Link className="ad3-link" href="/admin/tm/mcs?t=people">사회자 전체 보기</Link></div>}
            {find && !phrases.length && !mcs.length && <p className="tip">찾는 멘트가 없어요</p>}
          </div>
        )}
      </section>
      <section>
        <button type="button" className="step" aria-expanded={rules} onClick={() => setRules((v) => !v)}><b>응대 원칙</b><IcChevDown size={16} /></button>
        {rules && <div className="in">{h.rules.map((r) => <p key={r.title} className="rule"><b>{r.title}</b>{r.text}</p>)}</div>}
      </section>
    </div>
  );
}
