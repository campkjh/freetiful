'use client';

/* TM 챗봇 — 자동답변 단계 · 상담시간. 고르면 바로 저장되고 6초 동안 되돌릴 수 있다 */
import { ErrorNote, Help, Sk, toastUndo } from '../../_components/ad3/bits';
import { CtlSeg } from '../../_components/ad3/controls';
import { IcCheck } from '../../_components/ad3/icons';
import { Split } from '../../_components/ad3/split';
import { useTm, type TmBot } from '../../_components/tm/store';

export default function TmBotPage() {
  const { data: d, error, act, busy, reload } = useTm({ view: 'bot' });
  const level = async (value: number) => {
    if (!d || busy || value === d.level) return;
    const was = d.level;
    if (await act({ action: 'config', key: 'botLevel', value })) toastUndo(`자동답변을 ${value}단계로 바꿨어요`, async () => { await act({ action: 'config', key: 'botLevel', value: was }); });
  };
  const time = async (value: TmBot['time']) => {
    if (!d || busy || value === d.time) return;
    const was = d.time;
    if (await act({ action: 'config', key: 'time', value })) toastUndo('상담시간 기준을 바꿨어요', async () => { await act({ action: 'config', key: 'time', value: was }); });
  };
  return (
    <Split>
      <ErrorNote error={error} what="챗봇 설정을" onRetry={() => void reload()} />
      <div className="ad3-tm-read">
        <section className="ad3-block">
          <h2 className="ad3-block-t">자동답변 단계 <Help label="자동답변 단계">고르면 바로 저장돼요. 지금부터 들어오는 신청에 이 단계로 답해요.</Help></h2>
          {!d ? <Sk h={220} style={{ borderRadius: 16 }} /> : (
            <div className="ad3-tm-pick" role="radiogroup" aria-label="자동답변 단계">
              {d.levels.map((l) => <button key={l.value} type="button" role="radio" aria-checked={l.value === d.level} disabled={busy} onClick={() => void level(l.value)}><IcCheck size={16} /><span><b>{l.label}</b><small>{l.desc}</small></span></button>)}
            </div>
          )}
        </section>
        <section className="ad3-block">
          <h2 className="ad3-block-t">상담시간 <span className="n">테스트용</span><Help label="상담시간">실제는 현재 시각 기준으로 09~20시가 상담시간이에요. 밤 상황을 보려면 ‘심야로 가정’으로 바꿔 보세요. 보고 나면 꼭 ‘현재 시각’으로 되돌려 주세요.</Help></h2>
          {!d ? <Sk h={36} style={{ borderRadius: 10 }} /> : <CtlSeg label="상담시간" value={d.time} options={d.times} onChange={(v) => void time(v)} />}
          {d && d.time !== 'auto' && <p className="ad3-note warn" style={{ marginTop: 12 }}>지금은 실제 시각이 아니라 고른 시간대로 답하고 있어요. 확인이 끝나면 ‘현재 시각’으로 되돌려 주세요.</p>}
        </section>
        <section className="ad3-block">
          <h2 className="ad3-block-t">자동 상담은 이렇게 움직여요 <Help label="자동 상담">2단계(심야)와 3단계에서 봇이 하는 일이에요. AI 없이 정해 둔 규칙으로만 답해요.</Help></h2>
          {!d ? <Sk h={280} style={{ borderRadius: 16 }} /> : (
            <dl className="ad3-tm-steps">
              {d.steps.map((s) => <div key={s.title}><dt>{s.title}</dt><dd>{s.text}</dd></div>)}
              <div><dt>봇이 하지 않는 것</dt><dd>{d.never}</dd></div>
              <div><dt>말이 없을 때</dt><dd>{d.quiet}</dd></div>
            </dl>
          )}
        </section>
      </div>
    </Split>
  );
}
