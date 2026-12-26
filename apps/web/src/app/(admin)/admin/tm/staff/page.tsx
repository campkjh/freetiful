'use client';

/* TM 직원 — 이메일 = 로그인 계정. 칸은 바꾸면 바로 저장된다 */
import { useMemo, useRef, useState } from 'react';
import { adminConfirm } from '../../_components/adminDialog';
import { Cell, copyText, ErrorNote, Field, Foot, Hb, Info, Modal, num, Sec, Select, Stats, Switch, Tag, type Tone } from '../../_components/ad3/bits';
import { CtlSwitch } from '../../_components/ad3/controls';
import { useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { IcPlus } from '../../_components/ad3/icons';
import { Detail, Split } from '../../_components/ad3/split';
import { Table, type Col } from '../../_components/ad3/table';
import { PasswordModal } from '../../_components/tm/gate';
import { useTm, useTmStore, type TmInvite, type TmSeat } from '../../_components/tm/store';
import { SaveInput, useTmRows } from '../../_components/tm/ui';

type Row = TmSeat & { admin: boolean };
const ACCOUNT: Record<TmSeat['account'], [string, Tone] | null> = { mine: ['내 계정', 'blue'], empty: null, none: ['계정 없음', 'red'], first: ['첫 로그인 전', 'orange'], ok: ['로그인 사용 중', 'green'] };
const pad = (n: number) => String(n).padStart(2, '0');
const clock = (v: string) => { const [h, m] = v.split(':').map(Number); return `${h < 12 ? '오전' : '오후'} ${h === 0 ? 12 : h > 12 ? h - 12 : h}:${pad(m)}`; };
/** 30분 단위 + 지금 값이 그 사이면 그 값도 */
const times = (v: string) => Array.from(new Set([...Array.from({ length: 48 }, (_, i) => `${pad(Math.floor(i / 2))}:${i % 2 ? '30' : '00'}`), v])).sort().map((x) => ({ value: x, label: clock(x) }));
const shift = (s: TmSeat) => (s.h24 ? '24시간' : `${clock(s.start)} ~ ${clock(s.end)}`);

export default function TmStaffPage() {
  const link = useUrlState({ open: '' });
  const { me, duty, label, signOut, common } = useTmStore();
  const { data, error, act, busy, reload } = useTm({ view: 'staff' });
  const rows = useMemo<Row[] | null>(() => data && [...data.admins.map((s) => ({ ...s, admin: true })), ...data.tms.map((s) => ({ ...s, admin: false }))], [data]);
  const list = useTmRows(rows, '');
  const view = useOpenRow(list, (s: Row) => s.id, link);
  const s = view.row;
  const [invite, setInvite] = useState<TmInvite | null>(null);
  // 창이 닫히는 동안에도 제목은 그대로
  const whose = useRef('');
  if (invite) whose.current = invite.label;
  const [pw, setPw] = useState(false);

  const save = (id: string, key: 'name' | 'phone' | 'start' | 'end', value: string) => act({ action: 'staffSet', id, key, value });
  const flip = (id: string, key: 'h24' | 'on', value: boolean) => void act({ action: 'staffSet', id, key, value });
  const add = async (admin: boolean) => { const r = await act({ action: 'staffAdd', admin }, { ok: admin ? '관리자 자리를 더했어요' : 'TM 직원 자리를 더했어요' }); if (r?.seat) link[1]({ open: r.seat }, view.id ? 'replace' : 'push'); };
  const email = async (x: Row, value: string) => {
    if (x.email && x.account !== 'none' && !(await adminConfirm({ title: value ? '로그인 이메일을 바꿀까요?' : '로그인 계정을 지울까요?', description: `${x.email} 계정은 지워져서 더는 로그인할 수 없어요.${value ? `\n${value}로 새 계정과 임시 비밀번호를 만들어요.` : ''}`, confirmText: value ? '바꾸기' : '지우기' }))) return false;
    const r = await act({ action: 'staffEmail', id: x.id, email: value });
    if (r?.invite) setInvite(r.invite);
    return r;
  };
  const reissue = async (x: Row) => {
    if (x.account !== 'none' && !(await adminConfirm({ title: '비밀번호를 새로 만들까요?', description: `${x.email}의 지금 비밀번호는 더 이상 못 쓰고, 로그인돼 있던 기기도 로그아웃돼요.`, confirmText: '새로 만들기' }))) return;
    const r = await act({ action: 'staffReissue', id: x.id });
    if (r?.invite) setInvite(r.invite);
  };
  const remove = async (x: Row) => {
    if (!(await adminConfirm({ title: `${x.name || x.id} 자리를 지울까요?`, description: `${x.email && x.account !== 'none' ? `${x.email} 로그인 계정도 같이 지워져요.\n` : ''}되돌릴 수 없어요.`, confirmText: '지우기' }))) return;
    const r = await act({ action: 'staffDel', id: x.id });
    if (r && !r.notice) view.close();
  };

  const cols: Col<Row>[] = [
    { key: 'who', head: '계정', sk: 'two', cell: (x) => <Cell bold main={x.name || x.id} sub={x.name ? `${x.id} · ${x.admin ? '관리자' : '상담원'}` : x.admin ? '관리자 · 이름 없음' : '상담원 · 이름 없음'} sm={shift(x)} /> },
    { key: 'phone', head: '전화번호', w: 134, p: 4, cell: (x) => <span className="ad3-num">{x.phone || '—'}</span> },
    { key: 'mail', head: '이메일(로그인)', w: 210, p: 3, sk: 'two', cell: (x) => <Cell main={x.email || '—'} sub={ACCOUNT[x.account]?.[0] || '계정이 없어요'} /> },
    { key: 'time', head: '근무시간', w: 178, p: 2, cell: (x) => <span className="ad3-num">{shift(x)}</span> },
    { key: 'on', head: '알림', w: 66, cell: (x) => <Switch on={x.on} label={`${x.id} 알림`} onChange={(v) => flip(x.id, 'on', v)} /> },
    { key: 'duty', head: '지금', w: 84, sk: 'tag', cell: (x) => <Tag sm tone={x.duty ? 'green' : 'gray'}>{x.duty ? '근무 중' : '근무 외'}</Tag> },
  ];
  const mine = s?.account === 'mine';
  const acc = s && ACCOUNT[s.account];
  return (
    <Split
      detail={s && (
        <Detail
          id={s.id}
          title={s.admin ? '관리자' : 'TM 직원'}
          onClose={view.close}
          onPrev={view.onPrev}
          onNext={view.onNext}
          foot={!mine && <Foot><button type="button" disabled={busy} onClick={() => void remove(s)}>자리 지우기</button></Foot>}
        >
          <div className="ad3-hero"><div><p className="ad3-hero-t">{s.name || s.id}</p><p className="ad3-hero-s">{s.id} · {s.admin ? '모든 메뉴를 볼 수 있어요' : '채팅 상담만 볼 수 있어요'}</p></div><Tag tone={s.duty ? 'green' : 'gray'}>{s.duty ? '근무 중' : '근무 외'}</Tag></div>
          <Sec title="연락처" help="칸을 바꾸고 다른 곳을 누르면 바로 저장돼요.">
            <Field label="이름"><SaveInput key={`${s.id}n`} value={s.name} placeholder="이름" onSave={(v) => save(s.id, 'name', v)} /></Field>
            <Field label="전화번호" help="알림톡을 받을 번호예요."><SaveInput key={`${s.id}p`} type="tel" value={s.phone} placeholder="010-0000-0000" onSave={(v) => save(s.id, 'phone', v)} /></Field>
          </Sec>
          <Sec title="로그인" help="이메일이 로그인 계정이에요. 넣으면 계정과 임시 비밀번호가 만들어지고, 바꾸면 앞 계정은 지워져요." right={acc && <Tag sm tone={acc[1]}>{acc[0]}</Tag>}>
            <Field label="이메일"><SaveInput key={`${s.id}e`} back type="email" value={s.email} disabled={mine} placeholder="name@gmail.com" onSave={(v) => email(s, v.toLowerCase())} /></Field>
            {mine ? <p className="ad3-tm-hint">내 계정 이메일은 바꿀 수 없어요</p> : !s.email ? <p className="ad3-tm-hint">이메일을 넣으면 로그인 계정이 생겨요</p> : <div className="ad3-tm-row"><Hb tone="blue" disabled={busy} onClick={() => void reissue(s)}>{s.account === 'none' ? '계정 만들기' : '비밀번호 재발급'}</Hb></div>}
          </Sec>
          <Sec title="근무시간" help="근무시간에 신규 고객이 들어오면 알림톡 · 이메일이 가요. 근무시간 밖에 들어온 신청은 알림톡 기록에 ‘대기’로 남아요.">
            <CtlSwitch label="신규 고객 알림 받기"><Switch on={s.on} label="신규 고객 알림 받기" onChange={(v) => flip(s.id, 'on', v)} /></CtlSwitch>
            {s.admin && <CtlSwitch label="24시간" help="켜면 시간과 상관없이 알림을 받아요."><Switch on={s.h24} label="24시간" onChange={(v) => flip(s.id, 'h24', v)} /></CtlSwitch>}
            {!(s.admin && s.h24) && (
              <div className="ad3-tm-shift">
                <Select ariaLabel="시작 시각" value={s.start} options={times(s.start)} onChange={(v) => void save(s.id, 'start', v)} />
                <span>~</span>
                <Select ariaLabel="끝 시각" value={s.end} options={times(s.end)} onChange={(v) => void save(s.id, 'end', v)} />
              </div>
            )}
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={error} what="직원을" onRetry={() => void reload()} />
      <Stats
        loading={!data}
        items={[
          { label: '등록된 직원', value: data ? data.admins.length + data.tms.length : null, unit: '명', sub: data && `관리자 ${data.admins.length} · TM ${data.tms.length}` },
          { label: '지금 알림 받는 사람', value: data ? duty.length : null, unit: '명', sub: duty.map(label).join(', ') || '없음', help: '알림을 켜 두고 지금 근무시간인 사람이에요. 새 신청이 들어오면 이 사람들에게 알림이 가요.' },
          { label: '알림 받는 번호', value: data ? data.phones : null, unit: '개', help: '알림을 켠 사람 기준이에요.' },
          { label: '알림 받는 이메일', value: data ? data.mails : null, unit: '개', help: '실제 이메일 발송은 TM 서비스에 메일 발송을 연결하면 시작돼요. 지금은 알림 대상만 보여 줘요.' },
        ]}
      />
      <div className="ad3-listtop">
        <p><b>{num(list.rows.length)}</b>명</p>
        <span className="r"><Hb size="sm" disabled={busy || !data} onClick={() => void add(true)}><IcPlus size={14} />관리자</Hb><Hb size="sm" tone="blue" disabled={busy || !data} onClick={() => void add(false)}><IcPlus size={14} />TM 직원</Hb></span>
      </div>
      <Table list={list} cols={cols} getId={(x) => x.id} openId={view.id} onOpen={view.open} rowLabel={(x) => `${x.id} ${x.name}`} skeleton={5} empty={{ title: '등록된 직원이 없어요' }} />
      {me && (
        <section className="ad3-block ad3-tm-mine">
          <h2 className="ad3-block-t">내 TM 계정</h2>
          <Info rows={[['이메일', me.email], ['자리', me.label]]} />
          <div className="ad3-tm-row">{!common && <Hb onClick={() => setPw(true)}>비밀번호 바꾸기</Hb>}<Hb onClick={() => signOut()}>다른 TM 계정으로</Hb></div>
        </section>
      )}
      <PasswordModal open={pw} onClose={() => setPw(false)} />
      <Modal
        open={!!invite}
        onClose={() => setInvite(null)}
        title={`${whose.current} 로그인 계정이 만들어졌어요`}
        sub="임시 비밀번호는 지금 한 번만 보여요. 아래 내용을 직원에게 카톡으로 보내 주세요."
        foot={<Foot><button type="button" onClick={() => setInvite(null)}>닫기</button><button type="button" className="main" onClick={() => invite && void copyText(invite.message, '복사했어요. 카톡에 붙여넣으세요')}>안내 문구 복사</button></Foot>}
      >
        {invite && <><Info rows={[['주소', invite.url], ['이메일', invite.email]]} /><p className="ad3-tm-pwbig"><small>임시 비밀번호</small><b>{invite.password}</b></p><p className="ad3-tm-hint">직원이 처음 로그인하면 본인 비밀번호로 바꾸게 돼요.</p></>}
      </Modal>
    </Split>
  );
}
