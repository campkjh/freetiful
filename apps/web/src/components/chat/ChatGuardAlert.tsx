'use client';

/**
 * 채팅 경고창(261208 사장 '전화번호도 전달 안 되게, 경고창 넣어줘') — 서버가 막은 글을 보낸 사람에게만 알린다.
 *  · 연락처·외부 유도(CHAT_CONTACT_BLOCKED): 무엇 때문에 막혔는지 + 지금까지 경고 횟수 + 약관(제12·13조) 안내
 *  · 거래 정지 방(PRO_SUSPENDED): 보낼 수 없다는 안내 + 고객센터
 * 레이아웃에 하나 두고 'freetiful:chat-guard' 를 듣는다(보내는 길이 여럿이라 한곳에서 띄운다).
 */
import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { useBodyScrollLock } from '@/lib/hooks/useBodyScrollLock';
import { CHAT_GUARD_EVENT, type ChatGuardInfo } from '@/lib/chat/chat-guard';

export default function ChatGuardAlert() {
  const router = useRouter();
  const [info, setInfo] = useState<ChatGuardInfo | null>(null);
  const [closing, setClosing] = useState(false);
  useBodyScrollLock(!!info);

  useEffect(() => {
    const on = (e: Event) => {
      const detail = (e as CustomEvent<ChatGuardInfo>).detail;
      if (!detail?.code) return;
      setClosing(false);
      setInfo(detail);
      try { navigator.vibrate?.(30); } catch { /* 진동 없는 기기 */ }
    };
    window.addEventListener(CHAT_GUARD_EVENT, on);
    return () => window.removeEventListener(CHAT_GUARD_EVENT, on);
  }, []);

  if (!info) return null;
  const close = () => {
    setClosing(true);
    window.setTimeout(() => { setInfo(null); setClosing(false); }, 230);
  };
  const suspended = info.code === 'PRO_SUSPENDED';
  const warnings = info.warnings ?? 0;

  return (
    <div className={`ft-scrim ft-sheet-scrim${closing ? ' out' : ''}`} onClick={close} style={{ zIndex: 900 }}>
      <div className="ft-sheet" role="alertdialog" aria-modal="true" aria-labelledby="chat-guard-title" onClick={(e) => e.stopPropagation()}>
        <div className="ft-grab" />
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/icons/chat-notice/warning.svg" alt="" width={28} height={28} style={{ flex: 'none' }} />
          <h2 id="chat-guard-title" className="ft-title">{suspended ? '메시지를 보낼 수 없어요' : '메시지가 전달되지 않았어요'}</h2>
        </div>
        <p className="ft-desc">{info.message}</p>
        {!suspended && (
          <div style={{ marginTop: 16, padding: '14px 16px', borderRadius: 16, background: '#FFF4F4', color: '#C9252D', fontSize: 14.5, lineHeight: 1.55, letterSpacing: '-0.2px' }}>
            <div style={{ fontWeight: 700 }}>{warnings > 0 ? `경고 ${warnings}회` : '경고'}{info.label ? ` · ${info.label}` : ''}</div>
            <div style={{ marginTop: 4, color: '#B4373E' }}>
              전화번호·SNS 아이디 공유와 외부 연락·직거래 유도는 이용약관 제12조 금지행위예요. 반복되면 제13조에 따라 거래가 정지될 수 있어요.
            </div>
          </div>
        )}
        <div className="ft-actions" style={{ marginTop: 20 }}>
          {suspended && (
            <button type="button" className="ft-btn secondary" onClick={() => { close(); router.push('/my/support'); }}>고객센터</button>
          )}
          <button type="button" className="ft-btn primary" onClick={close} autoFocus>확인</button>
        </div>
      </div>
    </div>
  );
}
