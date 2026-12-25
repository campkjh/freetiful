'use client';

/* TM 상담 채팅 — 상담 목록 | 대화 | 멘트 도우미 · 상담 정보 · 기록.
 *  · 2.5초마다 새로 받는다(창이 보일 때만). 보낸 말은 바로 화면에 뜨고, 못 보내면 그 자리에 남는다.
 *  · 쓰던 말은 상담마다 따로 남는다 — 다른 상담을 눌러도 엉뚱한 고객에게 가지 않게. */
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { adminConfirm } from '../../_components/adminDialog';
import { Empty, ErrorNote, Field, Hb, num, Sec, Select, Sk, Tag, Tel } from '../../_components/ad3/bits';
import { CtlSearch, CtlSeg } from '../../_components/ad3/controls';
import { useUrlState, useWidth } from '../../_components/ad3/hooks';
import { IcBack, IcEdit, IcX } from '../../_components/ad3/icons';
import { Helper } from '../../_components/tm/helper';
import { tmCode, useTm, useTmStore, type TmRoom, type TmRoomRow } from '../../_components/tm/store';
import { ago, flat, SaveInput, TmLog, TmNow, TTag, when, type Sending } from '../../_components/tm/ui';

type Wait = Sending & { room: number; /** 보낼 때 이미 있던 말 — 새로 온 같은 글이면 도착한 것 */ had: Set<string> };
const SIDES = [{ value: 'help', label: '멘트 도우미' }, { value: 'info', label: '상담 정보' }, { value: 'log', label: '기록' }];

export default function TmChatPage() {
  const [url, setUrl, shut] = useUrlState({ tab: 'all', q: '', room: '' });
  const width = useWidth();
  const { online, label, watch } = useTmStore();
  const asked = Number(url.room) || 0;
  const { data, fresh, error, act, reload } = useTm({ view: 'chat', ...(asked ? { room: asked } : {}) }, 2500);
  const got = data?.room || null;
  // 고른 상담과 다른 것이 아직 보이면(받는 중) 비워 둔다 — 앞 고객 창에 답장하지 않게
  const slim = width === 'slim';
  const room = got && (fresh || got.id === asked) && !(slim && !asked) ? got : null;
  const id = room?.id || 0;
  // 처음 연 상담을 붙들어 둔다 — 새 신청이 와서 목록 맨 위가 바뀌어도 쓰던 상담이 그대로 있게
  const first = fresh && got && !(slim && !asked) ? got.id : 0;
  useEffect(() => { if (first && first !== asked) setUrl({ room: String(first) }); }, [first, asked, setUrl]);
  useEffect(() => { watch(id); }, [id, watch]);
  useEffect(() => () => watch(0), [watch]);
  // 입력창 · 도우미를 가리지 않게 떠다니는 구슬을 숨긴다
  useEffect(() => { document.body.setAttribute('data-ad3-edit', ''); return () => document.body.removeAttribute('data-ad3-edit'); }, []);

  const k = flat(url.q);
  const rooms = useMemo(() => data?.rooms.filter((r) => (url.tab !== 'need' || r.unread > 0) && (!k || flat(r.name + r.lastText).includes(k))), [data, url.tab, k]);
  const need = data?.rooms.filter((r) => r.unread > 0).length;
  const seen = (r: number) => online.filter((o) => o.room === r);

  const [side, setSide] = useState(false);
  const [pane, setPane] = useState('help');
  const [drafts, setDrafts] = useState<Record<number, string>>({});
  const box = useRef<HTMLTextAreaElement>(null);
  const put = useCallback((make: (now: string) => string) => {
    setDrafts((d) => ({ ...d, [id]: make(d[id] || '') }));
    setSide(false);
    window.setTimeout(() => { const el = box.current; if (el) { el.focus(); el.setSelectionRange(el.value.length, el.value.length); el.scrollTop = el.scrollHeight; } }, 30);
  }, [id]);

  // 보내기 — 한 줄로 서서 차례대로. 답을 기다리는 동안에도 다음 말을 쓸 수 있다
  const [waits, setWaits] = useState<Wait[]>([]);
  const line = useRef(Promise.resolve());
  const n = useRef(0);
  const send = () => {
    const text = (drafts[id] || '').trim();
    if (!text || !room || room.closed) return;
    const key = `w${++n.current}`;
    const to = id;
    setWaits((w) => [...w, { key, room: to, text, state: 'sending', had: new Set(room.msgs.map((m) => m.id)) }]);
    setDrafts((d) => ({ ...d, [to]: '' }));
    line.current = line.current.then(async () => {
      let state: Sending['state'] | null = null;
      await act({ action: 'reply', room: to, text }, { quiet: (e) => { state = tmCode(e) && tmCode(e) !== 'unsure' ? 'failed' : 'unsure'; } });
      setWaits((w) => (state ? w.map((x) => (x.key === key ? { ...x, state: state as Sending['state'] } : x)) : w.filter((x) => x.key !== key)));
    });
  };
  const here = useMemo(() => {
    const used = new Set<string>();
    return waits.filter((w) => {
      if (w.room !== id || !room) return false;
      const hit = room.msgs.find((m) => m.from === 'staff' && m.text === w.text && !w.had.has(m.id) && !used.has(m.id));
      if (hit) used.add(hit.id);
      return !hit;
    });
  }, [waits, id, room]);

  // 새 말이 오면 맨 아래로 — 위를 읽는 중이면 그대로 둔다
  const log = useRef<HTMLDivElement>(null);
  const stick = useRef(true);
  const last = room?.msgs[room.msgs.length - 1]?.id;
  useLayoutEffect(() => { stick.current = true; }, [id]);
  const sent = here.map((x) => x.state).join(); // '못 보냈어요' 줄이 새로 붙어도 따라 내려간다
  useLayoutEffect(() => { const el = log.current; if (el && stick.current) el.scrollTop = el.scrollHeight; }, [id, last, sent]);

  const end = async (r: TmRoom) => {
    if (!(await adminConfirm({ title: `${r.name}님 상담을 종료할까요?`, description: '종료하면 이 대화방은 고객도 상담원도 더 쓸 수 없고, 안 읽은 표시도 사라져요. 고객이 다시 상담하려면 신청 폼을 새로 내야 해요.', confirmText: '종료하기' }))) return;
    void act({ action: 'close', room: r.id }, { ok: '상담을 종료했어요' });
  };
  const open = (r: TmRoomRow) => setUrl({ room: String(r.id) }, slim && !asked ? 'push' : 'replace');
  const viewers = seen(id);
  const wide = width === 'wide';

  return (
    <div className="ad3-tmc" data-room={asked ? '' : undefined} data-side={side && !wide ? '' : undefined}>
      <aside className="list" aria-label="상담 목록">
        <div className="top">
          <CtlSeg label="상담 거르기" value={url.tab} options={[{ value: 'all', label: `전체 ${data ? num(data.rooms.length) : ''}` }, { value: 'need', label: `답장 필요 ${need != null ? num(need) : ''}` }]} onChange={(tab) => setUrl({ tab })} />
          <CtlSearch value={url.q} onSearch={(q) => setUrl({ q })} placeholder="신청자 이름 · 마지막 말" />
        </div>
        <div className="rows">
          {!rooms ? Array.from({ length: 7 }, (_, i) => <Sk key={i} h={58} style={{ borderRadius: 14, margin: '4px 0' }} />) : !rooms.length ? <Empty mini title={url.tab === 'need' ? '답장할 상담이 없어요' : url.q ? '찾는 상담이 없어요' : '아직 들어온 상담이 없어요'} /> : rooms.map((r) => (
            <button key={r.id} type="button" className={r.id === (id || asked) ? 'on' : ''} aria-current={r.id === (id || asked) || undefined} onClick={() => open(r)}>
              <span className="a"><b>{r.name}</b>{r.unread > 0 && <em title="아직 답장 안 한 고객 말">{r.unread}</em>}{seen(r.id).length > 0 && <Tag sm tone="orange" title={seen(r.id).map((o) => label(o.who)).join(', ')}>보는 중</Tag>}<TTag t={r.status} /></span>
              <span className="b">{r.lastText || '아직 대화가 없어요'}</span>
              <span className="c">{r.lastBy ? `${r.lastBy} 답장` : '답장 전'} · {ago(r.at)}</span>
            </button>
          ))}
        </div>
      </aside>

      <section className="talk" aria-label="대화">
        {!slim && <TmNow />}
        <ErrorNote error={error} what="상담을" onRetry={() => void reload()} />
        {!room ? (error && !data ? null : data && !data.rooms.length ? <Empty title="아직 들어온 상담이 없어요" desc="새 신청이 들어오면 여기에서 바로 답할 수 있어요" /> : <div className="wait"><Sk w="40%" h={22} /><Sk h={64} style={{ borderRadius: 14 }} /><Sk w="56%" h={42} style={{ borderRadius: 20 }} /><Sk w="44%" h={42} style={{ borderRadius: 20 }} /></div>) : (
          <>
            <header>
              {slim && <button type="button" className="ad3-ib" aria-label="상담 목록으로" onClick={() => shut({ room: '' })}><IcBack size={22} /></button>}
              <div><b>{room.name}</b><Tel phone={room.phone} /></div>
              <TTag t={room.status} />
              {!wide && <Hb size="sm" tone="blue" onClick={() => setSide(true)}><IcEdit size={14} />도우미</Hb>}
              {!room.closed && <Hb size="sm" onClick={() => void end(room)}>상담 종료</Hb>}
            </header>
            <div className="info">{room.info.map((x) => <div key={x.label}><small>{x.label}{x.auto && ' · 대화에서'}</small><b className={x.value ? '' : 'none'} title={x.value || undefined}>{x.value || '미정'}{x.badge && <em>{x.badge}</em>}</b></div>)}</div>
            {viewers.length > 0 && <p className="ad3-note warn">{viewers.map((o) => label(o.who)).join(', ')}님도 지금 이 대화를 보고 있어요. 답장이 겹치지 않게 확인해 주세요.</p>}
            <div ref={log} className="log" onScroll={(e) => { const el = e.currentTarget; stick.current = el.scrollHeight - el.scrollTop - el.clientHeight < 80; }}>
              <TmLog
                msgs={room.msgs}
                sending={here}
                onBack={(s) => { setDrafts((d) => ({ ...d, [id]: d[id] ? `${d[id]}\n${s.text}` : s.text })); setWaits((w) => w.filter((x) => x.key !== s.key)); box.current?.focus(); }}
                onDrop={(s) => setWaits((w) => w.filter((x) => x.key !== s.key))}
              />
            </div>
            {room.closed ? (
              <p className="closed"><b>상담이 종료된 고객이에요 · {when(room.closed.at)}{room.closed.by && ` · ${room.closed.by}`}</b>이 대화방은 더 쓸 수 없어요. 고객이 신청 폼을 새로 내면 새 상담으로 들어와요.</p>
            ) : (
              <div className="write">
                <div>
                  <textarea
                    ref={box}
                    rows={2}
                    value={drafts[id] || ''}
                    placeholder={slim ? '답변 입력' : '답변 입력 (Enter 보내기, Shift+Enter 줄바꿈)'}
                    aria-label="답변"
                    onChange={(e) => { const v = e.target.value; setDrafts((d) => ({ ...d, [id]: v })); }}
                    // 한글을 조합하는 중의 Enter 는 글자를 마치는 것 — 보내지 않는다. 폰 자판의 Enter 는 줄바꿈
                    onKeyDown={(e) => { if (!slim && e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) { e.preventDefault(); send(); } }}
                  />
                  <button type="button" disabled={!(drafts[id] || '').trim()} onClick={send}>보내기</button>
                </div>
                <p>고객이 5분 동안 답이 없으면 ‘답변 도착’ 알림이 나가요. 고객이 답장할 때까지 한 번만 가요.</p>
              </div>
            )}
          </>
        )}
      </section>

      {side && !wide && <button type="button" className="veil" aria-label="닫기" onClick={() => setSide(false)} />}
      <aside className="side" aria-label="도우미">
        <div className="top"><CtlSeg label="도우미" value={pane} options={SIDES} onChange={setPane} />{!wide && <button type="button" className="ad3-ib" aria-label="닫기" onClick={() => setSide(false)}><IcX size={18} /></button>}</div>
        <div className="rows">
          {!room ? <Sk h={240} style={{ borderRadius: 16 }} /> : pane === 'help' ? (
            room.helper ? <Helper h={room.helper} room={room.id} put={put} /> : <Empty mini title="종료된 상담이에요" desc="상담 정보와 기록만 볼 수 있어요" />
          ) : pane === 'info' ? (
            <div key={room.id}>
              <p className="ad3-tm-hint">고객 말에서 저절로 채워져요. 맞는지 확인하고 틀리면 고쳐 주세요. 결제 뒤 사회자가 보는 선점 화면에 그대로 나가요.</p>
              {room.brief.map((b) => (
                <Field key={b.key} label={<>{b.label}{b.from && <Tag sm tone={b.from === '자동' ? 'blue' : 'gray'}>{b.from}</Tag>}</>}>
                  {b.options
                    ? <Select ariaLabel={b.label} value={b.value} options={[...b.options, ...(b.options.includes(b.value) ? [] : [b.value])].map((o) => ({ value: o, label: o || '선택 안 함' }))} onChange={(value) => void act({ action: 'info', room: room.id, key: b.key, value })} />
                    : <SaveInput value={b.value} onSave={(value) => act({ action: 'info', room: room.id, key: b.key, value })} />}
                </Field>
              ))}
              <Field label="TM 메모" help="고객 실명 · 연락처는 쓰지 마세요. 사회자에게 보여요."><SaveInput area value={room.memo} placeholder="하객 수, 축가 · 축사, 이벤트, 주의할 점" onSave={(value) => act({ action: 'info', room: room.id, key: 'memo', value })} /></Field>
            </div>
          ) : (
            <>
              <Sec title="직원별 답장">{room.answers.length ? <div className="ad3-tm-lines">{room.answers.map((a) => <div key={a.label}><span><b>{a.label}</b></span><small>{num(a.count)}건</small></div>)}</div> : <p className="ad3-tm-hint">아직 상담원이 답장하지 않았어요</p>}</Sec>
              <Sec title="상담 기록" n={room.log.length || undefined}>{room.log.length ? <div className="ad3-tm-lines">{room.log.map((l, i) => <div key={i}><span><b className="wrap">{l.text}</b><small>{when(l.at)}</small></span></div>)}</div> : <p className="ad3-tm-hint">기록이 없어요</p>}</Sec>
            </>
          )}
        </div>
      </aside>
    </div>
  );
}
