'use client'
/**
 * 내려받기 화면 — 지금 쓰는 컴퓨터에 맞는 큰 단추 하나, 나머지는 아래에. 처음 여는 법은 실제 경고 창과 같은 글로 그려 보여 준다
 * (맥 글 = macOS 27 의 한국어 원문, 윈도 3번 = 실제 설치 화면, 윈도 1·2번 = SmartScreen 한국어).
 */
import Image from 'next/image'
import Link from 'next/link'
import { useEffect, useState, type ReactNode } from 'react'
import toast from 'react-hot-toast'

export type Computer = 'mac' | 'windows' | 'phone' | null
type OS = 'mac' | 'windows'
type Release = { version: string; url: string; sha256: string; size: number }
export type Releases = { mac?: Release & { dmg?: { url: string; sha256: string; size: number } }; windows?: Release }

const APP_STORE = 'https://apps.apple.com/kr/app/id6745000474'
const PLAY_STORE = 'https://play.google.com/store/apps/details?id=com.freetiful.freetiful&hl=ko'
const NAME = '프리티풀 어드민'
const LABEL: Record<OS, string> = { mac: 'Mac', windows: 'Windows' }
const NEEDS: Record<OS, string> = { mac: 'macOS 14 이상', windows: 'Windows 10 · 11' }

const mb = (n: number) => `${(n / 1_000_000).toFixed(1)}MB`

function fileOf(r: Releases, os: OS) {
  const it = r[os]
  if (!it) return null
  const f = os === 'mac' ? r.mac?.dmg ?? it : it
  return { version: it.version, url: f.url, size: f.size, sha256: f.sha256, name: f.url.split('/').pop() ?? '' }
}

export default function DownloadView({ computer, releases }: { computer: Computer; releases: Releases }) {
  const [on, setOn] = useState<Computer>(computer)
  const [guide, setGuide] = useState<OS>(computer === 'windows' ? 'windows' : 'mac')
  // 아이패드는 맥이라고 말한다 — 손가락으로 쓰는 맥은 없다
  useEffect(() => { if (computer === 'mac' && navigator.maxTouchPoints > 1) setOn('phone') }, [computer])

  const copy = async () => {
    try { await navigator.clipboard.writeText(`${window.location.origin}/download`); toast('주소를 복사했어요. 컴퓨터에서 열어 주세요') } catch { toast('주소창의 주소를 컴퓨터에서 열어 주세요') }
  }
  const first: OS[] = on === 'windows' ? ['windows', 'mac'] : ['mac', 'windows']
  const [a, b] = first.map((os) => ({ os, file: fileOf(releases, os) }))
  const get = (os: OS) => setGuide(os)

  return (
    <div className="dl" data-no-natural-reveal>
      <header className="dl-top">
        <Link href="/main" aria-label="프리티풀 홈"><Image src="/images/logo-freetiful-wordmark.svg" alt="Freetiful" width={103} height={30} priority /></Link>
        {on !== 'phone' && <Link href="/desk" className="dl-link">설치 없이 웹에서 열기</Link>}
      </header>

      <main>
        <section className="dl-hero">
          <div className="dl-copy">
            <Image src="/download/icon.png" alt="" width={76} height={76} priority className="dl-icon dl-rise" />
            <h1 className="dl-rise" style={{ animationDelay: '50ms' }}>{NAME}</h1>
            <p className="dl-lead dl-rise" style={{ animationDelay: '90ms' }}>톡방, 캘린더, 워크스페이스, 어드민을<br />컴퓨터에서 한 창으로 써요</p>
            {on === 'phone' ? (
              <div className="dl-get dl-rise" style={{ animationDelay: '130ms' }}>
                <button type="button" className="dl-btn" onClick={copy}>컴퓨터에서 열 주소 복사하기</button>
                <div className="dl-meta">휴대폰에서는 프리티풀 앱 › 채팅 › 사내에서 바로 쓸 수 있어요</div>
              </div>
            ) : (
              <div className="dl-get dl-rise" style={{ animationDelay: '130ms' }}>
                {a.file ? <a className="dl-btn" href={a.file.url} download onClick={() => get(a.os)}>{LABEL[a.os]}용 내려받기</a> : <span className="dl-btn off">{LABEL[a.os]}용은 준비하고 있어요</span>}
                <div className="dl-meta">{a.file ? `버전 ${a.file.version} · ${mb(a.file.size)} · ${NEEDS[a.os]}` : NEEDS[a.os]}</div>
                {b.file && <a className="dl-other" href={b.file.url} download onClick={() => get(b.os)}>{LABEL[b.os]}용 내려받기 <span>{mb(b.file.size)}</span></a>}
              </div>
            )}
          </div>
          <div className="dl-shot dl-rise" style={{ animationDelay: '120ms' }}>
            <Image src={on === 'windows' ? '/download/shot-windows.jpg' : '/download/shot-mac.jpg'} alt={`${NAME} 화면 — 왼쪽에 톡방 목록, 오른쪽에 대화`} width={1160} height={773} priority sizes="(max-width: 900px) 100vw, 640px" />
          </div>
        </section>

        <section className="dl-sec">
          <h2>처음 여는 법</h2>
          <p className="dl-sub">애플과 마이크로소프트에 개발자 등록을 아직 하지 않아서, 처음 한 번은 컴퓨터가 막아요. 이 화면에서 받은 파일일 때만 아래처럼 열어 주세요.</p>
          <div className="dl-tabs" role="tablist" aria-label="컴퓨터 고르기">
            {(['mac', 'windows'] as OS[]).map((os) => (
              <button key={os} type="button" role="tab" aria-selected={guide === os} className={guide === os ? 'on' : ''} onClick={() => setGuide(os)}>{LABEL[os]}</button>
            ))}
          </div>
          <div className="dl-steps" key={guide}>
            {guide === 'mac' ? <MacSteps /> : <WindowsSteps file={fileOf(releases, 'windows')?.name ?? 'FreetifulAdmin-windows.exe'} />}
          </div>
          <p className="dl-note">
            {guide === 'mac'
              ? '알림을 보낼지, 다운로드 폴더를 써도 될지 물으면 [허용]을 눌러 주세요. 새 글 알림과 파일 받기에 쓰여요.'
              : '관리자 비밀번호 없이 내 계정에만 설치돼요. Edge가 "일반적으로 다운로드되지 않습니다"라고 하면 받은 파일 옆 ⋯ › 유지를 눌러 주세요.'}
          </p>
        </section>

        <section className="dl-sec dl-phone">
          <div>
            <h2>휴대폰에서도 써요</h2>
            <p className="dl-sub">프리티풀 앱 › 채팅 › 사내에 같은 톡방이 있어요.</p>
          </div>
          <div className="dl-stores">
            <a className="dl-btn sub" href={APP_STORE} target="_blank" rel="noopener noreferrer">App Store</a>
            <a className="dl-btn sub" href={PLAY_STORE} target="_blank" rel="noopener noreferrer">Google Play</a>
          </div>
        </section>

        <details className="dl-hash">
          <summary>받은 파일이 그대로인지 확인하기</summary>
          <p>아래 값(SHA-256)이 받은 파일의 값과 같으면 중간에 바뀌지 않은 파일이에요.</p>
          {(['mac', 'windows'] as OS[]).map((os) => {
            const f = fileOf(releases, os)
            return f && <div key={os} className="dl-hash-row"><b>{f.name}</b><code>{f.sha256}</code></div>
          })}
        </details>
      </main>
    </div>
  )
}

function Step({ n, title, desc, children }: { n: number; title: string; desc: ReactNode; children: ReactNode }) {
  return (
    <div className="dl-step" style={{ animationDelay: `${(n - 1) * 60}ms` }}>
      <div className="dl-pic" aria-hidden="true">{children}</div>
      <h3>{n}. {title}</h3>
      <p>{desc}</p>
    </div>
  )
}

const Icon = ({ size }: { size: number }) => <Image src="/download/icon.png" alt="" width={size} height={size} />

function MacSteps() {
  return (
    <>
      <Step n={1} title="응용 프로그램 폴더로 옮겨요" desc="받은 파일을 두 번 누르고, 아이콘을 옆 폴더로 끌어다 놓아요.">
        <div className="pc-win">
          <div className="pc-bar"><i /><i /><i /><span>{NAME}</span></div>
          <div className="pc-drag">
            <div><Icon size={52} /><em>{NAME}</em></div>
            <svg width="40" height="16" viewBox="0 0 40 16" fill="none"><path d="M2 8h34M30 2l6 6-6 6" stroke="#8B95A1" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" /></svg>
            <div>
              <svg width="52" height="52" viewBox="0 0 52 52"><path d="M4 14a5 5 0 0 1 5-5h10.2c1.4 0 2.7.6 3.6 1.6l1.9 2.1c.5.5 1.2.8 1.9.8H43a5 5 0 0 1 5 5V38a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V14Z" fill="#6CB4F8" /><path d="M4 19h44v19a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V19Z" fill="#8CC8FF" /><path d="M20.5 36 26 25l5.5 11M22.4 32.4h7.2" stroke="#fff" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" fill="none" /></svg>
              <em>응용 프로그램</em>
            </div>
          </div>
        </div>
      </Step>
      <Step n={2} title="한 번 열고 [완료]를 눌러요" desc="응용 프로그램에서 열면 이 창이 떠요. 휴지통으로 옮기지 말고 [완료]만 눌러 주세요.">
        <div className="pc-alert">
          <Icon size={44} />
          <b>‘{NAME}’을(를) 열지 않음</b>
          <span>Apple은 ‘{NAME}’에 사용자의 Mac에 손상을 입히거나 사용자의 개인정보에 침입할 수 있는 악성 코드가 없음을 확인할 수 없습니다.</span>
          <u className="hit">완료</u>
          <u>휴지통으로 이동</u>
        </div>
      </Step>
      <Step n={3} title="설정에서 [그래도 열기]를 눌러요" desc="시스템 설정 › 개인정보 보호 및 보안의 맨 아래에 있어요. 다음부터는 그냥 열려요.">
        <div className="pc-win">
          <div className="pc-bar"><i /><i /><i /><span>개인정보 보호 및 보안</span></div>
          <div className="pc-set">
            <strong>보안</strong>
            <div><span>Mac을 보호하기 위해 ‘{NAME}’을(를) 차단했습니다.</span><u className="hit">그래도 열기</u></div>
          </div>
        </div>
      </Step>
    </>
  )
}

function WindowsSteps({ file }: { file: string }) {
  return (
    <>
      <Step n={1} title="받은 파일을 열고 [추가 정보]를 눌러요" desc="파란 창이 뜨면 [실행 안 함] 말고, 글 끝의 [추가 정보]를 눌러 주세요.">
        <div className="pc-smart">
          <b>Windows의 PC 보호</b>
          <span>Microsoft Defender SmartScreen에서 인식할 수 없는 앱의 시작을 차단했습니다. 이 앱을 실행하면 PC가 위험에 노출될 수 있습니다.</span>
          <s className="hit">추가 정보</s>
          <div><u>실행 안 함</u></div>
        </div>
      </Step>
      <Step n={2} title="[실행]을 눌러요" desc="아래에 새로 생긴 단추예요. 게시자가 '알 수 없는 게시자'로 나오는 것은 아직 등록 전이라 그래요.">
        <div className="pc-smart">
          <b>Windows의 PC 보호</b>
          <span className="kv"><em>앱:</em> {file}<br /><em>게시자:</em> 알 수 없는 게시자</span>
          <div><u className="hit">실행</u><u>실행 안 함</u></div>
        </div>
      </Step>
      <Step n={3} title="[다음]과 [마침]을 누르면 열려요" desc="다음부터는 바탕 화면이나 시작 메뉴에서 열면 돼요. 창을 닫아도 오른쪽 아래 아이콘으로 남아 알림을 받아요.">
        <div className="pc-inst">
          <div className="pc-bar win"><Icon size={14} /><span>설치 - {NAME}</span></div>
          <div className="pc-done"><b>{NAME} 설치 마법사 완료</b><span><svg width="14" height="14" viewBox="0 0 14 14"><rect width="14" height="14" rx="3" fill="#3182F6" /><path d="m3.6 7.2 2.3 2.3 4.6-4.8" stroke="#fff" strokeWidth="1.7" fill="none" strokeLinecap="round" strokeLinejoin="round" /></svg>{NAME} 열기</span></div>
          <div className="pc-foot"><u className="hit">마침</u></div>
        </div>
      </Step>
    </>
  )
}
