'use client'
/**
 * PC 프로그램 로그인 — 소셜만(261226 사장 '각 소셜계정으로 … 들어올 수 있게'). 카카오 · 네이버 = startOAuth, 끝나면 보던 /desk 화면으로 돌아온다.
 * ?go=kakao|naver 로 열면(맥 로그인 창의 버튼) 고르는 화면 없이 바로 그 로그인으로 간다. 구글은 내장 창에서 막혀 있어 두지 않는다. 비밀번호·토큰은 웹 저장소에만 있고 프로그램은 만지지 않는다.
 */
import Image from 'next/image'
import { useEffect } from 'react'
import { KakaoMark, NaverMark } from '@/components/icons/SocialMarks'
import { startOAuth } from '@/lib/auth/oauth'
import { SavedAccountsQuickList } from '@/components/AccountSwitcher'

export default function DeskLogin() {
  const here = () => `${window.location.pathname}${window.location.search}`
  useEffect(() => {
    const url = new URL(window.location.href)
    const go = url.searchParams.get('go')
    if (go !== 'kakao' && go !== 'naver') return
    url.searchParams.delete('go') // 로그인을 그만두고 돌아오면 고르는 화면이 보이게
    window.history.replaceState(window.history.state, '', url)
    startOAuth(go)
  }, [])
  return (
    <div className="desk-wait">
      <div className="desk-login">
        <Image src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" width={137} height={40} priority className="desk-rise" style={{ height: 36, width: 'auto', margin: '0 auto' }} />
        <div className="desk-login-title desk-rise" style={{ animationDelay: '40ms' }}>프리티풀 어드민</div>
        <div className="desk-login-desc desk-rise" style={{ animationDelay: '70ms' }}>사내에서 쓰는 카카오 · 네이버 계정으로 들어와 주세요</div>
        <div className="desk-rise" style={{ animationDelay: '90ms' }}><SavedAccountsQuickList to={here} /></div>
        <div className="desk-login-btns">
          <button type="button" className="desk-rise" style={{ background: '#FEE500', color: '#191919', animationDelay: '110ms' }} onClick={() => startOAuth('kakao')}>
            <KakaoMark />
            카카오로 로그인
          </button>
          <button type="button" className="desk-rise" style={{ background: '#03C75A', color: '#fff', animationDelay: '140ms' }} onClick={() => startOAuth('naver')}>
            <NaverMark />
            네이버로 로그인
          </button>
        </div>
      </div>
    </div>
  )
}
