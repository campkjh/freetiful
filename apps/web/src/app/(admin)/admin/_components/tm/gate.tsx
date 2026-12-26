'use client';

/* TM 상담 문 — 토큰이 없으면 로그인 카드, 임시 비밀번호면 새 비밀번호 카드, 자리가 없으면 안내 */
import { useState, type FormEvent, type ReactNode } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import toast from 'react-hot-toast';
import { failText, Field, Foot, Input, Modal } from '../ad3/bits';
import { useTmStore } from './store';

function Card({ title, desc, children }: { title: string; desc: string; children: ReactNode }) {
  return <div className="ad3-tm-gate"><div className="card"><h2>{title}</h2><p>{desc}</p>{children}</div></div>;
}

function LoginCard() {
  const { login, why, switching, join } = useTmStore();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [bad, setBad] = useState('');
  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) { setBad('이메일과 비밀번호를 입력해 주세요'); return; }
    setBusy(true);
    setBad('');
    try { await login(email, password, !switching); } catch (x) { setBad(failText(x, '로그인하지 못했어요. 잠시 뒤 다시 시도해 주세요')); setBusy(false); }
  };
  return (
    <Card title={switching ? '다른 TM 계정으로' : 'TM 상담 연결하기'} desc={switching ? '이 브라우저에서만 그 계정으로 봐요.' : why || 'TM 관리자 계정으로 딱 한 번만 연결해 주세요. 계정은 잠가서 보관하고 끊겨도 스스로 다시 연결해서, 다음부터는 프리티풀 관리자 모두 로그인 없이 열려요.'}>
      <form onSubmit={(e) => void submit(e)}>
        <Field label="이메일"><Input type="email" autoComplete="username" value={email} placeholder="name@gmail.com" onChange={(e) => setEmail(e.target.value)} autoFocus /></Field>
        <Field label="비밀번호"><Input type="password" autoComplete="current-password" value={password} placeholder="비밀번호" onChange={(e) => setPassword(e.target.value)} /></Field>
        {bad && <p className="bad" role="alert">{bad}</p>}
        <Foot>{switching && <button type="button" disabled={busy} onClick={join}>돌아가기</button>}<button type="submit" className="main" disabled={busy}>{switching ? (busy ? '로그인하는 중' : '로그인') : busy ? '연결하는 중' : '연결하기'}</button></Foot>
      </form>
    </Card>
  );
}

/** 새 비밀번호 두 번 — 임시 비밀번호로 들어온 첫날 · 직원 화면의 [비밀번호 바꾸기] */
function PasswordForm({ onDone, onCancel }: { onDone: () => void; onCancel?: () => void }) {
  const { send } = useTmStore();
  const [a, setA] = useState('');
  const [b, setB] = useState('');
  const [busy, setBusy] = useState(false);
  const [bad, setBad] = useState('');
  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (a.length < 8) { setBad('8자 이상으로 정해 주세요'); return; }
    if (a !== b) { setBad('두 비밀번호가 달라요'); return; }
    setBusy(true);
    setBad('');
    try { await send({ action: 'password', password: a }); toast.success('비밀번호를 바꿨어요'); onDone(); } catch (x) { setBad(failText(x, '저장하지 못했어요. 다시 시도해 주세요')); setBusy(false); }
  };
  return (
    <form onSubmit={(e) => void submit(e)}>
      <Field label="새 비밀번호"><Input type="password" autoComplete="new-password" value={a} placeholder="8자 이상" onChange={(e) => setA(e.target.value)} autoFocus /></Field>
      <Field label="한 번 더"><Input type="password" autoComplete="new-password" value={b} placeholder="같은 비밀번호" onChange={(e) => setB(e.target.value)} /></Field>
      {bad && <p className="bad" role="alert">{bad}</p>}
      <Foot>{onCancel && <button type="button" disabled={busy} onClick={onCancel}>취소</button>}<button type="submit" className="main" disabled={busy}>{busy ? '바꾸는 중' : '바꾸기'}</button></Foot>
    </form>
  );
}
export function PasswordModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  return <Modal open={open} onClose={onClose} title="TM 비밀번호 바꾸기" sub="새 비밀번호를 두 번 입력해 주세요">{open && <div className="ad3-tm-pw"><PasswordForm onDone={onClose} onCancel={onClose} /></div>}</Modal>;
}

export function TmGate({ children }: { children: ReactNode }) {
  const { token, me, signOut, passed } = useTmStore();
  const path = usePathname() || '';
  if (!token) return <LoginCard />;
  const other = <button type="button" onClick={() => signOut()}>다른 TM 계정으로</button>;
  if (me?.must) return <Card title="새 비밀번호를 정해 주세요" desc="임시 비밀번호로 로그인하셨어요. 본인만 아는 비밀번호로 바꿔야 시작할 수 있어요."><PasswordForm onDone={passed} /></Card>;
  if (me && !me.seat) return <Card title="연결된 직원 자리가 없어요" desc={`${me.email} 계정에 연결된 자리가 없어요. 관리자에게 TM 상담 › 직원 화면에서 이 이메일을 등록해 달라고 요청해 주세요.`}><Foot>{other}</Foot></Card>;
  if (me && !me.admin && !path.startsWith('/admin/tm/chat')) return <Card title="상담 채팅만 볼 수 있어요" desc={`${me.label}은 상담원 자리예요. 결제 · 정산 · 설정은 TM 관리자 계정에서 봐요.`}><Foot>{other}<Link className="main" href="/admin/tm/chat">상담 채팅 열기</Link></Foot></Card>;
  return <>{children}</>;
}
