'use client'
/**
 * PC 프로그램 로그인 — 웹의 기존 로그인 그대로(카카오 · 네이버 = startOAuth, 이메일 = /email/login). 끝나면 보던 /desk 화면으로 돌아온다.
 * 구글은 내장 창에서 막혀 있어 두지 않는다. 비밀번호·토큰은 웹 저장소에만 있고 프로그램은 만지지 않는다.
 */
import Image from 'next/image'
import { useRouter } from 'next/navigation'
import { rememberAuthReturnTo, startOAuth } from '@/lib/auth/oauth'
import { SavedAccountsQuickList } from '@/components/AccountSwitcher'

export default function DeskLogin() {
  const router = useRouter()
  const here = () => `${window.location.pathname}${window.location.search}`
  return (
    <div className="desk-wait">
      <div className="desk-login">
        <Image src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" width={137} height={40} priority className="desk-rise" style={{ height: 36, width: 'auto', margin: '0 auto' }} />
        <div className="desk-login-title desk-rise" style={{ animationDelay: '40ms' }}>프리티풀 어드민</div>
        <div className="desk-login-desc desk-rise" style={{ animationDelay: '70ms' }}>사내에서 쓰는 계정으로 로그인해 주세요</div>
        <div className="desk-rise" style={{ animationDelay: '90ms' }}><SavedAccountsQuickList to={here} /></div>
        <div className="desk-login-btns">
          <button type="button" className="desk-rise" style={{ background: '#FEE500', color: '#191919', animationDelay: '110ms' }} onClick={() => startOAuth('kakao')}>
            <svg width="18" height="18" viewBox="0 0 18 18" fill="none" aria-hidden="true"><path fillRule="evenodd" clipRule="evenodd" d="M9 0C4.03 0 0 3.19 0 7.13c0 2.52 1.67 4.74 4.19 6.01L3.1 17.2a.3.3 0 0 0 .46.32L8.4 14a10.7 10.7 0 0 0 .6.02C13.97 14.02 18 10.83 18 6.89 18 2.94 13.97 0 9 0z" fill="#191919" /></svg>
            카카오로 로그인
          </button>
          <button type="button" className="desk-rise" style={{ background: '#03C75A', color: '#fff', animationDelay: '140ms' }} onClick={() => startOAuth('naver')}>
            <svg width="16" height="16" viewBox="0 0 18 18" fill="none" aria-hidden="true"><path d="M12.16 9.57L5.56 0H0v18h5.84V8.43L12.44 18H18V0h-5.84v9.57z" fill="white" /></svg>
            네이버로 로그인
          </button>
          <button type="button" className="desk-rise" style={{ background: '#fff', color: '#191F28', boxShadow: 'inset 0 0 0 1px #E5E8EB', animationDelay: '170ms' }}
            onClick={() => { rememberAuthReturnTo(); router.push('/email/login') }}>
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true"><rect x="2.5" y="4.5" width="19" height="15" rx="3.5" stroke="#191F28" strokeWidth="2" /><path d="M3.8 7.2l8.2 5.8 8.2-5.8" stroke="#191F28" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>
            이메일로 로그인
          </button>
        </div>
      </div>
    </div>
  )
}
