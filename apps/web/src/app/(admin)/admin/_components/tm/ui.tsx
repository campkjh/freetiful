'use client';

/* TM 상담 화면들이 같이 쓰는 조각 */
import { useEffect, useRef, useState, type InputHTMLAttributes } from 'react';
import BubbleTail, { TAIL_CORNER_CLASS } from '@/components/chat/BubbleTail';
import { formatKstDateTime, formatYmd, kstYmd } from '../adminEvent';
import { Area, Empty, Input, PopMenu, Tag } from '../ad3/bits';
import type { Range } from '../ad3/controls';
import { IcMore } from '../ad3/icons';
import { PasswordModal } from './gate';
import { useTmStore, type TmMsg, type TmTag } from './store';

const iso = (at: number) => new Date(at).toISOString();
/** '12.25 (금) 14:30' */
export const when = (at: number) => (at ? formatKstDateTime(iso(at)) : '—');
/** '12.25 (금)' */
export const day = (at: number) => (at ? formatYmd(kstYmd(iso(at))) : '—');
export const ago = (at: number) => { const m = Math.floor((Date.now() - at) / 60000); return m < 1 ? '방금' : m < 60 ? `${m}분 전` : m < 1440 ? `${Math.floor(m / 60)}시간 전` : `${Math.floor(m / 1440)}일 전`; };
export const inRange = (at: number, r: Range) => { if (!r.from && !r.to) return true; const d = at ? kstYmd(iso(at)) : ''; return !!d && (!r.from || d >= r.from) && (!r.to || d <= r.to); };
/** 찾기용 — 띄어쓰기 · 하이픈 없이 */
export const flat = (v: string) => v.replace(/[\s-]+/g, '').toLowerCase();

export const TTag = ({ t, sm = true }: { t: TmTag; sm?: boolean }) => <Tag sm={sm} tone={t.tone}>{t.text}</Tag>;

/** 다 받아 온 줄을 표(<Table>)가 받는 모양으로 — key(거르기)가 바뀔 때만 다시 떠오른다 */
export function useTmRows<T>(rows: T[] | null | undefined, key: string) {
  const turn = useRef({ key, n: 0 });
  if (turn.current.key !== key) turn.current = { key, n: turn.current.n + 1 };
  return { rows: rows || [], loading: !rows, stale: false, round: turn.current.n };
}

/** 바꾸면 바로 저장되는 칸 — 칸을 떠나거나 Enter 면 저장, Esc 면 되돌리기. 쓰는 동안엔 새로 받은 값이 덮지 않는다 */
export function SaveInput({ value, onSave, back, area, ...rest }: { value: string; onSave: (v: string) => Promise<unknown>; /** 못 바꾸면 앞 값으로 */ back?: boolean; area?: boolean } & Omit<InputHTMLAttributes<HTMLInputElement>, 'value' | 'onChange'>) {
  const [v, setV] = useState(value);
  const [bad, setBad] = useState(false);
  const on = useRef(false);
  const drop = useRef(false);
  useEffect(() => { if (!on.current) { setV(value); setBad(false); } }, [value]);
  const save = async () => {
    on.current = false;
    const next = drop.current ? value : v.trim();
    drop.current = false;
    setV(next);
    if (next === value) { setBad(false); return; }
    const ok = !!(await onSave(next));
    if (on.current) return;
    if (!ok && back) setV(value); else setBad(!ok);
  };
  const common = { value: v, bad, onFocus: () => { on.current = true; }, onBlur: () => void save() };
  if (area) return <Area {...common} minRows={3} placeholder={rest.placeholder} aria-label={rest['aria-label']} onChange={(e) => setV(e.target.value)} />;
  return (
    <Input
      {...rest}
      {...common}
      onChange={(e) => setV(e.target.value)}
      onKeyDown={(e) => {
        if (e.nativeEvent.isComposing) return;
        if (e.key === 'Enter') e.currentTarget.blur();
        if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); drop.current = true; e.currentTarget.blur(); }
      }}
    />
  );
}

/** 지금 접속 · 근무 중 한 줄 + 내 TM 계정 */
export function TmNow() {
  const { me, online, duty, label, signOut, common } = useTmStore();
  const [pw, setPw] = useState(false);
  if (!me) return null;
  return (
    <div className="ad3-tm-now">
      <p><span>지금 접속</span><b>{me.label} (나)</b>{online.map((o) => <b key={o.who}>{label(o.who)}</b>)}</p>
      <p><span>근무 중</span>{duty.length ? duty.map((id) => <b key={id}>{label(id)}</b>) : <b>없음</b>}</p>
      <PopMenu label="내 TM 계정" title={me.email} items={[...(common ? [] : [{ key: 'pw', label: '비밀번호 바꾸기', onClick: () => setPw(true) }]), { key: 'out', label: '다른 TM 계정으로', onClick: () => signOut() }]}><IcMore size={18} /></PopMenu>
      <PasswordModal open={pw} onClose={() => setPw(false)} />
    </div>
  );
}

/* ── 대화 — 앱 채팅방과 같은 말풍선. 우리(상담원 · 봇) = 오른쪽, 고객 · 사회자 = 왼쪽 ── */

const TZ = 'Asia/Seoul';
const clock = (at: number) => new Date(at).toLocaleTimeString('ko-KR', { hour: 'numeric', minute: '2-digit', hour12: true, timeZone: TZ });
const GROUP_MS = 3 * 60 * 1000;
/** 보냈지만 아직 답을 기다리는(또는 못 보낸) 말 */
export type Sending = { key: string; text: string; state: 'sending' | 'failed' | 'unsure' };

export function TmLog({ msgs, sending = [], onBack, onDrop }: { msgs: TmMsg[]; sending?: Sending[]; onBack?: (s: Sending) => void; onDrop?: (s: Sending) => void }) {
  if (!msgs.length && !sending.length) return <Empty mini title="아직 대화가 없어요" />;
  const now = Date.now();
  return (
    <div className="ad3-chat">
      {msgs.map((m, i) => {
        const prev = msgs[i - 1];
        const next = msgs[i + 1];
        const mine = m.from === 'staff' || m.from === 'bot';
        const newDay = !prev || day(prev.at) !== day(m.at);
        const joined = (a?: TmMsg, b?: TmMsg) => !!a && !!b && a.from === b.from && a.by === b.by && day(a.at) === day(b.at) && Math.abs(b.at - a.at) <= GROUP_MS;
        const start = !joined(prev, m);
        const end = !joined(m, next);
        const color = m.from === 'bot' ? '#E8F3FF' : mine ? '#3180F7' : '#F2F3F5';
        return (
          <div key={m.id} className="ad3-tm-msg">
            {newDay && <p className="day">{day(m.at)}</p>}
            {start && <p className={`from ${mine ? 'mine' : 'flat'}`}>{m.by}</p>}
            <div className={`b ${mine ? 'mine' : ''} ${m.from === 'bot' ? 'bot' : ''}`}>
              <div className="w">
                <div className={`t ${end ? (mine ? TAIL_CORNER_CLASS.mine : TAIL_CORNER_CLASS.other) : ''}`}>{m.text}</div>
                {end && <BubbleTail mine={mine} color={color} />}
              </div>
              {(end || clock(next.at) !== clock(m.at)) && <span className="at">{m.at > now + 1000 ? '곧 보냄 ' : ''}{clock(m.at)}</span>}
            </div>
          </div>
        );
      })}
      {sending.map((s) => (
        <div key={s.key} className="ad3-tm-msg">
          <div className="b mine">
            <div className="w" data-wait={s.state === 'sending' ? '' : undefined}><div className={`t ${TAIL_CORNER_CLASS.mine}`}>{s.text}</div><BubbleTail mine color="#3180F7" /></div>
            {s.state === 'sending' && <span className="at">보내는 중</span>}
          </div>
          {s.state !== 'sending' && (
            <p className="ad3-tm-fail">
              {s.state === 'unsure' ? '보내졌는지 확인하지 못했어요. 대화에 안 보이면 다시 보내 주세요' : '못 보냈어요'}
              <button type="button" onClick={() => onBack?.(s)}>입력창에 되돌리기</button>
              <button type="button" onClick={() => onDrop?.(s)}>지우기</button>
            </p>
          )}
        </div>
      ))}
    </div>
  );
}
