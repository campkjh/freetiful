'use client';

/* TM 상담 문 — 토큰이 없으면 연결 카드(구글), 임시 비밀번호면 새 비밀번호 카드, 자리가 없으면 안내 */
import { useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import toast from 'react-hot-toast';
import { failText, Field, Foot, Input, Modal } from '../ad3/bits';
import { useTmStore } from './store';

function Card({ title, desc, children }: { title: string; desc: string; children: ReactNode }) {
  return <div className="ad3-tm-gate"><div className="card"><h2>{title}</h2><p>{desc}</p>{children}</div></div>;
}

/** TM 서비스의 구글 로그인 id(원본 login.html 에 그대로 나오는 공개 값). 구글 쪽 '승인된 자바스크립트 원본'에 우리 주소가 있어야 단추가 그려진다 */
const GOOGLE_ID = process.env.NEXT_PUBLIC_TM_GOOGLE_ID || '705229662056-860b0heilhfm905sc0ncjk4ud7veqms9.apps.googleusercontent.com';
type Gsi = { initialize: (o: Record<string, unknown>) => void; renderButton: (el: HTMLElement, o: Record<string, unknown>) => void };
const gsi = () => (window as unknown as { google?: { accounts?: { id?: Gsi } } }).google?.accounts?.id;
let script: Promise<void> | null = null;
const loadGoogle = () => (script ??= new Promise<void>((ok, no) => {
  if (gsi()) { ok(); return; }
  const s = document.createElement('script');
  s.src = 'https://accounts.google.com/gsi/client';
  s.async = true;
  s.onload = () => ok();
  s.onerror = () => { script = null; no(new Error('구글을 불러오지 못했어요')); };
  document.head.append(s);
}));

/** 구글이 그려 주는 단추 — 구글을 못 불러와 빈 칸으로 남으면 알려 준다(주소가 등록되지 않은 경우는 누른 뒤 구글 창이 알려 준다) */
function GoogleButton({ onPass }: { onPass: (google: string, nonce: string) => void }) {
  const box = useRef<HTMLDivElement>(null);
  const pass = useRef(onPass);
  pass.current = onPass;
  const [state, setState] = useState<'wait' | 'ok' | 'off'>('wait');
  useEffect(() => {
    let stop = false;
    let timer = 0;
    void (async () => {
      try {
        await loadGoogle();
        const nonce = crypto.randomUUID();
        const hash = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(nonce))), (b) => b.toString(16).padStart(2, '0')).join('');
        const g = gsi();
        if (stop || !box.current || !g) return;
        g.initialize({ client_id: GOOGLE_ID, nonce: hash, callback: (r: { credential?: string }) => { if (r.credential) pass.current(r.credential, nonce); } });
        g.renderButton(box.current, { theme: 'outline', size: 'large', text: 'signin_with', width: Math.min(352, box.current.clientWidth || 320), locale: 'ko' });
        let left = 20;
        const look = () => {
          if (stop) return;
          // 구글은 먼저 보통 단추([role=button])를 그리고, 브라우저에 따라 iframe 은 끝까지 높이 0 이다 — 둘 중 하나만 보이면 된 것
          if ([...(box.current?.querySelectorAll('iframe, [role="button"]') ?? [])].some((x) => x.getBoundingClientRect().height > 10)) { setState('ok'); return; }
          left -= 1;
          if (left) timer = window.setTimeout(look, 300); else setState('off');
        };
        look();
      } catch { if (!stop) setState('off'); }
    })();
    return () => { stop = true; window.clearTimeout(timer); };
  }, []);
  return (
    <>
      <div ref={box} className="google" hidden={state === 'off'} aria-busy={state === 'wait'} />
      {state === 'off' && <p className="bad" role="alert">구글 버튼을 띄우지 못했어요. 새로고침하거나 아래 ‘이메일로 연결’을 눌러 주세요.</p>}
    </>
  );
}

/** TM 은 구글로 들어가는 서비스다(261226 사장) — 구글 단추가 먼저, 이메일은 접어 둔다 */
function LoginCard() {
  const { login, why, switching, join } = useTmStore();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [mail, setMail] = useState(false);
  const [busy, setBusy] = useState(false);
  const [bad, setBad] = useState('');
  const go = async (by: Parameters<typeof login>[0]) => {
    setBusy(true);
    setBad('');
    try { await login(by, !switching); } catch (x) { setBad(failText(x, '연결하지 못했어요. 잠시 뒤 다시 시도해 주세요')); setBusy(false); }
  };
  const submit = (e: FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) { setBad('이메일과 비밀번호를 입력해 주세요'); return; }
    void go({ email, password });
  };
  return (
    <Card title={switching ? '다른 TM 계정으로' : 'TM 상담 연결하기'} desc={switching ? '이 브라우저에서만 그 계정으로 봐요.' : why || 'TM 관리자의 구글 계정으로 한 번만 연결해 주세요. 그다음부터는 프리티풀 관리자 모두 TM 로그인 없이 열려요.'}>
      <GoogleButton onPass={(google, nonce) => void go({ google, nonce })} />
      {busy && !mail && <p className="wait" role="status">연결하는 중이에요</p>}
      {mail && (
        <form onSubmit={submit}>
          <Field label="이메일"><Input type="email" autoComplete="username" value={email} placeholder="name@gmail.com" onChange={(e) => setEmail(e.target.value)} autoFocus /></Field>
          <Field label="비밀번호"><Input type="password" autoComplete="current-password" value={password} placeholder="비밀번호" onChange={(e) => setPassword(e.target.value)} /></Field>
          <Foot><button type="submit" className="main" disabled={busy}>{busy ? '연결하는 중' : switching ? '로그인' : '연결하기'}</button></Foot>
        </form>
      )}
      {bad && <p className="bad" role="alert">{bad}</p>}
      <div className="more">
        {switching && <button type="button" className="ad3-link" disabled={busy} onClick={join}>돌아가기</button>}
        {!mail && <button type="button" className="ad3-link" disabled={busy} onClick={() => setMail(true)}>이메일로 연결</button>}
      </div>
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
