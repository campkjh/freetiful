/**
 * 사내 채팅 — **규칙 판정**(AI 가 없거나 402·시간 초과일 때의 바닥 + AI 앞단). 순수 TS · 클라이언트(입력 중 칩 미리보기)도 쓴다.
 *  · classifyCategory  — 글 → 카테고리(계정 > 버그 > 미팅 > 공지 > 추가개발 > 자유)
 *  · extractCredentials — 글 → [{login, secret}] (이메일+다음 낱말 · 아이디/비번 표식(조사 '은·는' 허용) · 줄 넘김 짝 · 'id/pw: a / b')
 *      줄 넘김 짝: **로그인만 있는 줄**(이메일·'id: x' — 이름표·말이 같은 줄에 없음) 바로 다음 줄이 **비번 꼴 낱말 하나**(숫자·기호 섞임 · 한글·주소·날짜·전화 아님)면 짝
 *      — 261116 운영 글이 전부 이 꼴이었다('이름표\n아이디@aa.aa\n비번' · '아이디@aa.aa\n비번\n이름표'). 한글 앞자리 이메일(유앤미@aa.aa)도 로그인.
 *      로그인 줄에 말이 붙으면('…@aa.aa 계정 로그인 오류\nERR_502' 같은 버그제보) 일반 판정은 짝짓지 않는다 — 카테고리가 계정으로 바뀌던 것(리뷰 T3-3)
 *  · accountCredentials — **계정 글(카테고리 account)일 때만** 더 넓게: 표식 없는 'abc / 123'·'abc 123' 한 줄 · 낱말 두 줄 · 로그인만(비번 '' — 화면 '비번 없음')
 *  · joinSplitCredential — 아이디만 보낸 글 바로 뒤(같은 사람·같은 방·3분 안) 비번 낱말 하나만 보낸 글 = 한 짝(서버는 양쪽 방향 — 앞 글 분석이 늦게 끝나도)
 *  · redactSecrets     — AI 로 보내기 전 비번을 ⟦PW1⟧ 로 가린다(비번은 Gemini 로 나가지 않는다) · extra = 앞 글과 이은 비번처럼 글만 봐선 모르는 값
 *      표식·짝 없는 넓은 꼴('semi01 semi1234!' · 'semi01\nsemi1234!' · '세미 semi@aa.aa\nsemi1234!')도 가린다 — 단 버그·미팅·공지·추가개발 낌새가 있는 글은
 *      넓은 꼴을 안 가린다(오류코드·기종·시각이 ⟦PW⟧ 가 되면 AI 가 계정 쪽으로 끌린다). 가린 자리는 전부 **번호 표식**(되돌릴 수 있다 — 맞춤법·번역)
 *  · redactForAi       — 글의 카테고리를 아는 곳: 계정 글이면 넓은 판정의 비번 전부 + 비번 하나뿐인 글까지 가린다(요약·묻기·자동응답도 이걸 쓰면 된다)
 *  · credentialKey / mergeCredentials — 같은 로그인+비번은 하나(대소문자·앞뒤 공백 무시 로그인, 비번은 그대로)
 *  · ruleFolder        — 어떤 계정인지 폴더 이름(세미 회사웹 · 유앤미 직원앱 · Vercel …)
 *  · extractSchedule   — KST 메시지 시각 기준 날짜/기간 추출(내일·모레·다음주 화요일·11월 20일·다음주중 → 대략 기간)
 */
import type { OfficeCategory, OfficeEventKind } from './contract'

// ── 카테고리 ────────────────────────────────────────────────────────────────

const RX_ACCOUNT_WORD = /(비번|비밀번호|패스워드|password|passwd|\bpw\b|아이디\s*[:：/]|계정\s*(정보|공유)|로그인\s*정보)/i
const RX_BUG = /(버그|오류|에러|error|안\s?돼|안\s?됨|안\s?되(요|네|는|고)|먹통|깨져|깨짐|튕(겨|김)|멈춰|멈춤|안\s?나와|안\s?떠|이상해|이상하|크래시|crash|\b50[0-9]\b|\b40[34]\b|실패해|실패함|느려|렉)/i
const RX_MEETING = /(미팅|회의|만나(요|서|기|자|는)|방문|화상|줌\b|zoom|구글\s?밋|통화\s?(일정|약속)|콜\s?(일정|잡)|일정\s?(공유|잡|확정))/i
const RX_NOTICE = /(공지|필독|안내\s?(드립|합니|사항)|알려\s?드립|전달\s?드립|참고\s?바랍|모두\s?(확인|참고))/i
const RX_FEATURE = /(추가\s?개발|추가해\s?(줘|주세요|주시|달라)|기능\s?(추가|요청|개발|개선)|만들어\s?(줘|주세요|주시)|개발\s?(요청|해\s?주)|구현|넣어\s?(줘|주세요|주시)|바꿔\s?(줘|주세요|주시)|변경\s?(요청|해\s?주)|개선\s?(요청|해\s?주)|있으면\s?좋겠)/i

export function classifyCategory(text: string): OfficeCategory {
  const t = String(text ?? '')
  if (!t.trim()) return 'free'
  if (extractCredentials(t).length > 0 || RX_ACCOUNT_WORD.test(t)) return 'account'
  if (RX_BUG.test(t)) return 'bug'
  if (RX_MEETING.test(t)) return 'meeting'
  if (RX_NOTICE.test(t)) return 'notice'
  if (RX_FEATURE.test(t)) return 'feature'
  return 'free'
}

/** 계정 말고 다른 카테고리 낌새(버그·미팅·공지·추가개발) — 넓은 가림을 끈다(오류코드·기종·시각을 비번으로 가리지 않게, 리뷰 T3-3) */
function otherCategorySignal(t: string): boolean {
  return RX_BUG.test(t) || RX_MEETING.test(t) || RX_NOTICE.test(t) || RX_FEATURE.test(t)
}

// ── 계정 ────────────────────────────────────────────────────────────────────

export type RawCredential = { login: string; secret: string; line: string }

const RX_EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/
/** 앞자리가 한글인 로그인(운영: '유앤미@aa.aa') — 영문 꼴이 없을 때만 · 앞이 줄 처음·빈칸·문장부호일 때만('로그인은master@…' 는 위 영문 꼴이 먼저 잡는다) */
const RX_EMAIL_KO = /(?:^|[^가-힣A-Za-z0-9._%+-])([가-힣][가-힣A-Za-z0-9._%+-]*@[A-Za-z0-9.-]+\.[A-Za-z]{2,})/
/** 영문 표식은 낱말 경계(android·valid 의 id, passport 의 pass 를 안 잡게) — lookbehind 없이(옛 iOS 사파리 파싱 오류 방지) · 한글 표식 뒤 조사(은·는·이·가·을·를) 허용 */
const RX_LOGIN_KEY = /(?:아이디|계정|로그인|(?:^|[^A-Za-z])(?:id|login|user(?:name)?)(?![A-Za-z0-9_]))(?:은|는|이|가|을|를)?\s*[:：=]?\s*([^\s/|,]+)/i
const RX_PW_KEY = /(?:비번|비밀번호|패스워드|암호(?!화)|(?:^|[^A-Za-z])(?:password|passwd|pass|pwd?)(?![A-Za-z]))(?:은|는|이|가|을|를)?\s*[:：=]?\s*([^\s|,]+)/i
/** 'id/pw: abc / 123' · '아이디/비번 abc/123' */
const RX_PAIR_KEY = /(?:아이디|(?:^|[^A-Za-z])id)\s*\/\s*(?:비번|비밀번호|패스워드|pw|password)\s*[:：=]?\s*([^\s/|,]+)\s*\/\s*([^\s|,]+)/i
const STOP_TOKENS = /^(비번|비밀번호|패스워드|password|passwd|pass|pw|아이디|id|계정|입니다|이에요|예요|이고|그리고|\/|-|:|입니다\.?)$/i
const HANGUL = /[가-힣ㄱ-ㅎㅏ-ㅣ]/
const HANGUL_ONLY = /^[가-힣ㄱ-ㅎㅏ-ㅣ]+$/

function cleanToken(s: string): string {
  return s.replace(/^[\s"'`“”‘’(<\[]+|[\s"'`“”‘’)>\],.。]+$/g, '').replace(/(입니다|이에요|예요|이고|요)$/u, '')
}

function looksLikeSecret(s: string): boolean {
  if (!s || s.length < 3 || s.length > 64) return false
  if (/^https?:/i.test(s)) return false
  if (STOP_TOKENS.test(s)) return false
  if (/^[가-힣]+$/.test(s)) return false // 한글 낱말은 비번이 아니라 말
  return true
}

/**
 * 표식 없이 한 줄에 홀로 온 낱말이 비번 꼴인가(줄 넘김 짝 · 앞 글과 잇기). 좁게 — 말·주소·날짜·시각·전화·금액·버전·멘션은 아니다.
 * 숫자나 기호가 섞여야 한다(영문 낱말만 = 'thanks' 같은 말일 수 있다). 숫자만 4자 이상('1234')은 테스트 계정에 흔해 받는다.
 */
export function looksLikeBareSecret(s: string): boolean {
  if (!looksLikeSecret(s) || s.length < 4) return false
  if (HANGUL.test(s)) return false
  if (!/[A-Za-z0-9]/.test(s)) return false // 기호·이모지뿐
  if (/^[@#]/.test(s)) return false // 멘션·해시태그·번호표
  if (RX_EMAIL.test(s) || /^www\./i.test(s) || /^[\w-]+(\.[\w-]+)*\.(com|net|org|kr|io|co|app|dev|me)(\/|$)/i.test(s)) return false
  if (/^\d{1,4}([-./:]\d{1,4}){1,3}$/.test(s)) return false // 날짜·시각
  if (/^v?\d+(\.\d+)+$/i.test(s)) return false // 버전
  if (/^0\d{8,10}$/.test(s) || /^0\d{1,2}-\d{3,4}-\d{4}$/.test(s)) return false // 전화
  if (/^[\d,]+(\.\d+)?[%원]?$/.test(s) && /[,%원]/.test(s)) return false // 금액·비율
  if (!/\d/.test(s) && !/[^A-Za-z0-9]/.test(s)) return false // 영문 낱말만
  return true
}

/** 로그인 꼴 낱말(계정 글 넓은 판정 전용) — 영문·숫자로 시작하는 3~64자, 또는 이메일(한글 앞자리 포함) */
function looksLikeLogin(s: string): boolean {
  if (!s || s.length > 200) return false
  if (emailIn(s) === s) return true
  return /^[A-Za-z0-9][A-Za-z0-9._@+-]{2,63}$/.test(s) && !/^https?:/i.test(s) && !/^\d{1,4}([-./:]\d{1,4}){1,3}$/.test(s)
}

function emailIn(line: string): string | null {
  const a = RX_EMAIL.exec(line)?.[0]
  if (a) return a
  return RX_EMAIL_KO.exec(line)?.[1] ?? null
}

/** 줄의 로그인(이메일 > 아이디 표식) — 표식으로 잡은 한글 낱말('계정 정보'의 '정보')은 로그인이 아니다 */
function loginIn(line: string): string | null {
  const email = emailIn(line)
  if (email) return email
  const key = RX_LOGIN_KEY.exec(line)
  if (!key) return null
  const login = cleanToken(key[1])
  if (!login || STOP_TOKENS.test(login) || HANGUL_ONLY.test(login) || /^https?:/i.test(login)) return null
  return login
}

/**
 * 로그인 줄(또는 글)에서 로그인·아이디 표식(조사 포함)·멘션(@이름)·목록 머리표(1. · 1) · - · •)·문장부호를 뺀 나머지.
 * '' 이면 **로그인만 있는** 줄 — 표식 없는 비번 낱말을 다음 줄과 짝지을 수 있다. 영문 표식 앞 글자는 남긴다(lookbehind 없이).
 */
function loginRest(text: string, login: string): string {
  return String(text ?? '').split(login).join(' ')
    .replace(/(?:아이디|계정|로그인)(?:은|는|이|가|을|를)?/g, ' ')
    .replace(/(^|[^A-Za-z])(?:id|login|user(?:name)?)(?![A-Za-z0-9_])/gi, '$1 ')
    .replace(/(^|\s)@[^\s@]+(?=\s|$)/g, '$1 ')
    .replace(/(^|\s)\d{1,2}[.)](?=\s|$)/g, '$1 ')
    .replace(/[\s:：=/|,.\-·•~*()[\]>]+/g, '')
}

/** 글에서 로그인·비번 짝을 뽑는다. 같은 줄 우선, 아이디만 있고 비번이 다음 줄에 오면 짝짓는다. */
export function extractCredentials(text: string): RawCredential[] {
  const out: RawCredential[] = []
  const lines = String(text ?? '').split(/\r?\n/)
  let pendingLogin: { login: string; line: string } | null = null
  /** 바로 앞(빈 줄 빼고) 줄이 로그인만 있던 줄인가(loginRest '') — 표식 없는 비번 낱말은 바로 다음 줄에서만 짝 */
  let prevLoginOnly: { login: string; line: string } | null = null
  for (const raw of lines) {
    const line = raw.trim()
    if (!line) continue
    const pair = RX_PAIR_KEY.exec(line)
    if (pair) {
      const login = cleanToken(pair[1])
      const secret = cleanToken(pair[2])
      if (login && looksLikeSecret(secret) && login !== secret && !HANGUL_ONLY.test(login)) {
        out.push({ login, secret, line })
        pendingLogin = null
        prevLoginOnly = null
        continue
      }
    }
    const email = emailIn(line)
    const login = loginIn(line)
    const pwKey = RX_PW_KEY.exec(line)
    let secret: string | null = pwKey ? cleanToken(pwKey[1]) : null
    if (secret && !looksLikeSecret(secret)) secret = null
    if (!secret && email) {
      // "semi@aa.aa qwer1234!" · "semi@aa.aa / qwer1234!"
      const after = line.slice(line.indexOf(email) + email.length).split(/[\s/|,]+/).map(cleanToken).filter(Boolean)
      const cand = after.find((x) => !STOP_TOKENS.test(x))
      if (cand && looksLikeSecret(cand) && !RX_EMAIL.test(cand)) secret = cand
    }
    if (login && secret && login !== secret) {
      out.push({ login, secret, line })
      pendingLogin = null
      prevLoginOnly = null
      continue
    }
    if (!login && secret && pendingLogin) {
      out.push({ login: pendingLogin.login, secret, line: `${pendingLogin.line}\n${line}` })
      pendingLogin = null
      prevLoginOnly = null
      continue
    }
    // 표식 없는 비번 낱말 하나뿐인 줄 — 바로 앞 줄이 로그인**만** 있던 줄일 때만(261116 운영 글 모양).
    // 로그인 줄에 이름표·말이 붙은 꼴('세미 semi@aa.aa' · '…@aa.aa 계정 로그인 오류')은 여기서 안 짓는다 — 계정 글이면 accountCredentials ③ 이 짓고, 가림은 넓은 꼴이 맡는다
    if (!login && !secret && prevLoginOnly) {
      const bare = cleanToken(line)
      if (!/\s/.test(line) && looksLikeBareSecret(bare) && bare !== prevLoginOnly.login) {
        out.push({ login: prevLoginOnly.login, secret: bare, line: `${prevLoginOnly.line}\n${line}` })
        pendingLogin = null
        prevLoginOnly = null
        continue
      }
    }
    pendingLogin = login ? { login, line } : pendingLogin
    prevLoginOnly = login && !secret && loginRest(line, login) === '' ? { login, line } : null
  }
  return dedupeRaw(out)
}

/** 넓은 판정용 낱말 — 꾸밈 기호를 떼고, 한글 낱말(이름표·조사)·멘션(@이름)·구분 기호는 버린다 */
function looseTokens(line: string): string[] {
  return line.split(/[\s/|,]+/).map(cleanToken).filter((x) => x && !HANGUL_ONLY.test(x) && !/^[-:：=~>·•*]+$/.test(x) && !STOP_TOKENS.test(x) && !/^@[^@]*$/.test(x))
}

/**
 * 넓은 판정 ②③ — 표식 없는 짝(strict 가 쓴 줄은 건너뜀).
 *  ② 짝을 못 뽑은 줄: 한글 이름표를 뗀 낱말이 딱 둘(로그인 꼴 + 비번 꼴) — 'abc / 123' · '세미 회사웹 abc 123'
 *  ③ 낱말 하나뿐인 줄 두 개가 잇달아(로그인 꼴 → 비번 꼴) — 'semi01\nsemi1234!' · '세미 semi@aa.aa\nsemi1234!'
 */
function widePairs(text: string, strict: RawCredential[]): RawCredential[] {
  const used = new Set(strict.flatMap((c) => c.line.split('\n').map((l) => l.trim())))
  const out: RawCredential[] = []
  const lines = String(text ?? '').split(/\r?\n/).map((l) => l.trim()).filter(Boolean)
  let single: { tok: string; line: string } | null = null
  for (const line of lines) {
    if (used.has(line)) { single = null; continue }
    const toks = looseTokens(line)
    if (toks.length === 2 && looksLikeLogin(toks[0]) && looksLikeSecret(toks[1]) && !HANGUL.test(toks[1]) && !emailIn(toks[1]) && toks[0] !== toks[1]) {
      out.push({ login: toks[0], secret: toks[1], line })
      single = null
      continue
    }
    if (toks.length === 1 && single && looksLikeLogin(single.tok) && looksLikeSecret(toks[0]) && !HANGUL.test(toks[0]) && !emailIn(toks[0]) && single.tok !== toks[0]) {
      out.push({ login: single.tok, secret: toks[0], line: `${single.line}\n${line}` })
      single = null
      continue
    }
    single = toks.length === 1 ? { tok: toks[0], line } : null
  }
  return out
}

/**
 * 계정 글(카테고리 account — 사람이 고르거나 AI 가 정한 것)일 때의 추출. 오탐을 막으려고 **계정 글에만** 쓴다(일반 글은 extractCredentials 만).
 *  ① extractCredentials 짝 전부
 *  ②③ widePairs(표식 없는 한 줄 짝 · 낱말 두 줄)
 *  ④ 그래도 짝이 하나도 없으면 로그인만(이메일·아이디 표식) — secret '' (화면 '비번 없음'). 글 하나에 3개까지
 */
export function accountCredentials(text: string): RawCredential[] {
  const strict = extractCredentials(text)
  const out: RawCredential[] = [...strict, ...widePairs(text, strict)]
  if (out.length) return dedupeRaw(out)
  const logins: RawCredential[] = []
  for (const line of String(text ?? '').split(/\r?\n/).map((l) => l.trim()).filter(Boolean)) {
    const login = loginIn(line)
    if (login && !logins.some((x) => x.login.toLowerCase() === login.toLowerCase())) logins.push({ login, secret: '', line })
    if (logins.length >= 3) break
  }
  return logins
}

/**
 * 이 글이 '아이디 하나만' 보낸 글인가 — 그렇다면 그 로그인(뒤에 비번만 보낸 글과 이을 값어치가 있다).
 * 짝이 이미 있는 글(일반·넓은 판정 모두)·로그인이 둘 이상인 글은 아니다 — 'semi@aa.aa qwer1234!' 뒤 'zzzz9999' 를 또 짝짓지 않게.
 */
export function splitLoginOf(body: string): string | null {
  const pb = String(body ?? '').trim()
  if (!pb || accountCredentials(pb).some((c) => c.secret)) return null
  const logins = [...new Set(pb.split(/\r?\n/).map((l) => loginIn(l.trim())).filter((x): x is string => !!x))]
  return logins.length === 1 ? logins[0] : null
}

/**
 * 두 글로 나눠 보낸 계정 — 앞 글(같은 사람·같은 방·3분 안 · 부르는 쪽이 고른다)이 **로그인만**이고 이 글이 비번 하나뿐이면 한 짝.
 *  이 글 = 비번 꼴 낱말 하나('abcd1234!') 또는 로그인 없는 비번 표식 한 줄('비번 abcd1234').
 *  앞 글 = 로그인 + 표식·기호뿐('semi@aa.aa' · 'id: semi01')이거나, 한글 이름표가 붙었으면 계정 글(category account)이어야 한다
 *  — 'master@aa.aa 로 들어가서 확인해 주세요' 뒤 'v2test1' 같은 건 짓지 않는다.
 *  앞 글 분석(Gemini)이 아직이면 category 는 보낼 때 규칙값이라 이름표 붙은 앞 글은 여기서 못 잇는다 — 서버가 앞 글 분석이 끝날 때 거꾸로 한 번 더 본다(server.joinFollowing).
 */
export function joinSplitCredential(prev: { body: string; category?: string | null } | null | undefined, body: string): RawCredential | null {
  const secret = splitSecretOf(body)
  if (!secret || !prev) return null
  const pb = String(prev.body ?? '').trim()
  const login = splitLoginOf(pb)
  if (!login || login === secret) return null
  if (loginRest(pb, login) && prev.category !== 'account') return null
  return { login, secret, line: `${pb}\n${String(body ?? '').trim()}` }
}

/**
 * 앞 글이 계정 얘기였나(로그인이 있거나 · 계정 낱말 · 계정 글) — 뒤에 비번 하나만 온 글을 AI 로 보내기 전에 가릴지(짝을 못 지어도 가린다, 리뷰 T3-1).
 * 앞 글이 아무 말('몇 호실이에요?')이면 'A-301' 같은 답을 가리지 않는다.
 */
export function prevHintsAccount(prev: { body: string; category?: string | null } | null | undefined): boolean {
  if (!prev) return false
  if (prev.category === 'account') return true
  const pb = String(prev.body ?? '')
  return RX_ACCOUNT_WORD.test(pb) || pb.split(/\r?\n/).some((l) => !!loginIn(l.trim()))
}

/** 이 글이 '비번 하나뿐'인 글인가 — 그렇다면 그 비번(앞 글을 찾아볼 값어치가 있다). 서버는 이게 있을 때만 앞 글을 읽는다 */
export function splitSecretOf(body: string): string | null {
  const cur = String(body ?? '').trim()
  if (!cur || cur.length > 80 || /\n/.test(cur) || extractCredentials(cur).length || loginIn(cur)) return null
  if (!/\s/.test(cur)) {
    const bare = cleanToken(cur)
    return looksLikeBareSecret(bare) ? bare : null
  }
  const m = RX_PW_KEY.exec(cur)
  const v = m ? cleanToken(m[1]) : ''
  return v && looksLikeSecret(v) ? v : null
}

function dedupeRaw(list: RawCredential[]): RawCredential[] {
  const seen = new Map<string, RawCredential>()
  for (const c of list) seen.set(credentialKey(c.login, c.secret), c)
  return [...seen.values()]
}

/** 병합 열쇠 — 로그인은 소문자·공백 제거, 비번은 그대로(대소문자 다르면 다른 비번) */
export function credentialKey(login: string, secret: string): string {
  return `${String(login).trim().toLowerCase()}\n${String(secret).trim()}`
}

export type MergedCredential = { key: string; login: string; secret: string; folder: string; count: number }

/** 같은 열쇠는 하나로 — count 를 더하고 먼저 정해진 폴더를 둔다(규칙 '기타'는 나중 것이 이긴다) */
export function mergeCredentials(list: Array<{ login: string; secret: string; folder: string }>): MergedCredential[] {
  const map = new Map<string, MergedCredential>()
  for (const c of list) {
    const key = credentialKey(c.login, c.secret)
    const cur = map.get(key)
    if (!cur) map.set(key, { key, login: c.login.trim(), secret: c.secret.trim(), folder: c.folder, count: 1 })
    else {
      cur.count++
      if (cur.folder === FOLDER_ETC && c.folder !== FOLDER_ETC) cur.folder = c.folder
    }
  }
  return [...map.values()]
}

export function maskSecret(secret: string): string {
  const s = String(secret ?? '')
  if (s.length <= 2) return '••••'
  return `${s[0]}${'•'.repeat(Math.min(8, Math.max(4, s.length - 2)))}${s[s.length - 1]}`
}

/**
 * AI 로 보내기 전 비번 자리를 ⟦PW1⟧ ⟦PW2⟧ 로 — 같은 비번은 같은 표식. extra = 글만 봐선 모르는 비번(앞 글과 이은 짝 — joinSplitCredential).
 * 가리는 것: ① 일반 판정 짝 ② extra ③ 넓은 꼴(widePairs 중 비번 꼴 낱말 — 버그·미팅·공지·추가개발 낌새가 없는 글만) ④ 표식 뒤 값(조사 포함) ⑤ 'a / b' 오른쪽.
 * 모든 자리가 **번호 표식**이고 refs 에 원래 값이 있다 — 맞춤법·번역(room-server.redactReversible)이 되돌린다(예전 '⟦PW?⟧' 는 되돌릴 수 없어
 * 그쪽이 옛 규칙으로 다시 짜다가 '비번은 X'·'a / b' 를 원문으로 보냈다, 리뷰 T3).
 */
export function redactSecrets(text: string, extra: readonly string[] = []): { text: string; refs: Map<string, string> } {
  const src = String(text ?? '')
  const creds = extractCredentials(src)
  const loose = otherCategorySignal(src) ? [] : widePairs(src, creds).map((c) => c.secret).filter((s) => looksLikeBareSecret(s))
  // 글 전체가 영문+숫자+특수기호 섞인 낱말 하나('kim1234!' — 아이디를 앞 글로 보내고 비번만 따로 보낸 꼴)면 앞 글을 몰라도 가린다.
  // 요약·묻기·자동응답처럼 글을 하나씩 가리는 곳(글 카테고리·앞 글을 안 읽음)에서 운영 비번 꼴('aaaa9999!')이 새지 않게. 'ERR_502'·'A-301'·'iPhone15' 는 아님
  const lone = strongLoneSecret(src)
  if (lone) loose.push(lone)
  const refs = new Map<string, string>()
  const refOf = new Map<string, string>()
  const refFor = (s: string): string => {
    let ref = refOf.get(s)
    if (!ref) {
      ref = `⟦PW${refOf.size + 1}⟧`
      refOf.set(s, ref)
      refs.set(ref, s)
    }
    return ref
  }
  let out = src
  const secrets = [...new Set([...creds.map((c) => c.secret), ...extra.map((x) => String(x ?? '').trim()), ...loose].filter(Boolean))].sort((a, b) => b.length - a.length)
  for (const s of secrets) out = out.split(s).join(refFor(s))
  // 표식 뒤에 오는 비번 꼴도 마저 가린다(짝을 못 지은 비번)
  // 조사가 낀 꼴('비번은 abcd1234')도 — 표식 뒤 조사 하나는 표식에 붙여 둔다
  out = out.replace(/((?:비번|비밀번호|패스워드|password|passwd|pw)(?:은|는|이|가|을|를)?\s*[:：=]?\s*)(?!⟦PW)([^\s|,]{3,64})/gi, (_m, k: string, s: string) => `${k}${refFor(s)}`)
  // 표식 없는 'semi01 / semi1234' 짝(알림 미리보기 RX_SECRET_PAIR 와 같은 꼴) — 오른쪽만 가린다. 계정 글이면 accountCredentials 가 원문에서 짝을 뽑는다.
  // 오른쪽이 날짜·버전·금액·말이면 그대로('API / v2.0', '10/20')
  out = out.replace(/(^|[\s(])([A-Za-z][\w.@+-]{2,63})(\s*\/\s*)(?!⟦PW)([^\s/|,]{4,64})/g,
    (m: string, pre: string, l: string, sep: string, r: string) => (looksLikeLogin(l) && looksLikeBareSecret(cleanToken(r)) ? `${pre}${l}${sep}${refFor(r)}` : m))
  return { text: out, refs }
}

/** 글 전체가 비번 꼴 낱말 하나이고 영문·숫자·특수기호(!@#$%^&*?~+=)가 다 섞였나(6자 이상) — 앞 글 없이도 비번으로 본다 */
function strongLoneSecret(text: string): string | null {
  const cur = text.trim()
  if (!cur || /\s/.test(cur) || cur.length > 64) return null
  const s = cleanToken(cur)
  return s.length >= 6 && looksLikeBareSecret(s) && /[A-Za-z]/.test(s) && /\d/.test(s) && /[!@#$%^&*?~+=]/.test(s) ? s : null
}

/**
 * AI 로 보낼 글 가림 — 글의 카테고리를 아는 곳(분석·다시 분석 · 요약·묻기·자동응답·제보함 근거가 글 행의 category 를 같이 읽으면 같은 것을 쓸 수 있다).
 *  · category 'account'(사람이 고름·AI 판정·규칙) = 넓은 판정(accountCredentials)의 비번 전부 + 비번 하나뿐인 글(splitSecretOf)까지 — 낌새 낱말이 있어도
 *  · extra = 앞 글과 이은 비번 · 앞 글이 계정 얘기였던 비번 하나뿐인 글(서버가 고른다)
 * 보낼 때 계정 글(사람이 '계정정보공유' 칩을 고름 · 규칙 계정)이면 저장될 넓은 꼴 비번도 다 가려진다(리뷰 T3-2).
 * 남는 틈: 보낼 때 계정 글이 아니고 낌새 낱말(오류·미팅…)이 있는데 AI 가 계정으로 본 넓은 꼴('semi01 semi1234! 로그인 안 돼요') — 옛 규칙과 같다.
 */
export function redactForAi(text: string, opts: { category?: string | null; extra?: ReadonlyArray<string | null | undefined> } = {}): { text: string; refs: Map<string, string> } {
  const extra: string[] = (opts.extra ?? []).map((x) => String(x ?? '').trim()).filter(Boolean)
  if (opts.category === 'account') {
    for (const c of accountCredentials(text)) if (c.secret) extra.push(c.secret)
    const lone = splitSecretOf(text)
    if (lone) extra.push(lone)
  }
  return redactSecrets(text, extra)
}

// ── 폴더 ────────────────────────────────────────────────────────────────────

export const FOLDER_ETC = '기타 계정'

const SYSTEMS: Array<[RegExp, string]> = [
  [/세미|semi/i, '세미'],
  [/워라벨|worabel/i, '워라벨'],
  [/유앤미|youandme|\bym\b/i, '유앤미'],
  [/텐카페|tencafe/i, '텐카페'],
  [/도깨비|dokkaebi/i, '도깨비'],
  [/임페리얼|imperial/i, '임페리얼'],
  [/마블|marble/i, '마블'],
  [/프리티풀|freetiful/i, '프리티풀'],
  [/교장|headmaster/i, '교장'],
  [/인포/i, '인포'],
  [/워크키퍼|workkeeper/i, '워크키퍼'],
  [/세연주류|주류/i, '주류도매'],
  [/vercel|버셀/i, 'Vercel'],
  [/supabase|수파베이스/i, 'Supabase'],
  [/railway|레일웨이/i, 'Railway'],
  [/github|깃허브/i, 'GitHub'],
  [/apple|애플|앱스토어|testflight/i, 'Apple'],
  [/google|구글|gmail|플레이\s?콘솔/i, 'Google'],
  [/notion|노션/i, 'Notion'],
  [/onesignal|원시그널/i, 'OneSignal'],
  [/페이히어|payhere/i, '페이히어'],
  [/카카오|kakao/i, '카카오'],
  [/네이버|naver/i, '네이버'],
  [/master@aa\.aa|onelinemaster|플랫폼\s?마스터/i, '원라인 마스터'],
]

const SURFACES: Array<[RegExp, string]> = [
  [/회사\s?웹|company/i, '회사웹'],
  [/직원\s?앱|employee/i, '직원앱'],
  [/프리랜서\s?앱|아가씨\s?앱/i, '프리랜서앱'],
  [/어드민|admin|관리자/i, '어드민'],
  [/통합\s?관리자|\/hub/i, '통합관리자'],
  [/데스크/i, '데스크'],
]

/** 줄(과 앞뒤 글)에서 시스템·화면을 찾아 '세미 회사웹' 꼴. 못 찾으면 로그인 꼴(@aa.aa 앞)로 시스템을 짐작, 그래도 없으면 기타. */
export function ruleFolder(context: string, login?: string): string {
  const hay = `${context}\n${login ?? ''}`
  const sys = SYSTEMS.find(([rx]) => rx.test(hay))?.[1] ?? null
  const surface = SURFACES.find(([rx]) => rx.test(context))?.[1] ?? null
  if (sys && surface) return `${sys} ${surface}`
  if (sys) return sys
  if (surface) return surface
  return FOLDER_ETC
}

// ── 일정 ────────────────────────────────────────────────────────────────────

export type ScheduleGuess = {
  kind: Exclude<OfficeEventKind, 'manual'>
  start_date: string
  end_date: string
  start_time: string | null
  approximate: boolean
  phrase: string
}

const KST_MS = 9 * 3600_000
const DOW: Record<string, number> = { 일: 0, 월: 1, 화: 2, 수: 3, 목: 4, 금: 5, 토: 6 }

/** ISO 시각 → KST 달력 날짜(UTC 자정 Date 로 표현 — 날짜 셈 전용) */
export function kstDay(iso: string | Date): Date {
  const t = (iso instanceof Date ? iso : new Date(iso)).getTime() + KST_MS
  const d = new Date(t)
  return new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()))
}

export function ymd(d: Date): string {
  return d.toISOString().slice(0, 10)
}

const addDays = (d: Date, n: number) => new Date(d.getTime() + n * 86_400_000)
/** 그 주 월요일(월~일 주) */
const mondayOf = (d: Date) => addDays(d, -((d.getUTCDay() + 6) % 7))

const RX_ETA = /(끝날|끝낼|끝나|완료|마무리|마칠|배포|오픈|출시|반영|납품|전달\s?드릴|드릴\s?수|까지\s?(할|해|드|끝|완)|걸릴)/
const RX_MEET = /(미팅|회의|만나|방문|화상|줌\b|zoom|통화|콜\b|약속|면담|인터뷰|일정)/i

function parseTime(text: string): string | null {
  const ampm = /(오전|오후|아침|저녁|밤|낮)\s*(\d{1,2})\s*시\s*(?:(\d{1,2})\s*분|(반))?/.exec(text)
  if (ampm) {
    let h = Number(ampm[2])
    const pm = ampm[1] === '오후' || ampm[1] === '저녁' || ampm[1] === '밤' || (ampm[1] === '낮' && h < 6)
    if (pm && h < 12) h += 12
    if (ampm[1] === '오전' && h === 12) h = 0
    const m = ampm[4] ? 30 : Number(ampm[3] ?? 0)
    if (h <= 23 && m <= 59) return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`
  }
  const hm = /(?:^|[^\d])([01]?\d|2[0-3])[:시]\s?([0-5]\d)(?!\d)/.exec(text)
  if (hm) return `${hm[1].padStart(2, '0')}:${hm[2]}`
  const bare = /(?:^|[^\d])(\d{1,2})\s*시(?:\s*(반|(\d{1,2})\s*분))?/.exec(text)
  if (bare) {
    let h = Number(bare[1])
    if (h >= 1 && h <= 7) h += 12 // '3시 미팅' = 보통 오후
    const m = bare[2] === '반' ? 30 : Number(bare[3] ?? 0)
    if (h <= 23 && m <= 59) return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`
  }
  return null
}

/**
 * 글에서 일정 하나를 짐작한다(KST, sentAt 기준). 없으면 null.
 *  · 미팅 말(미팅·회의·통화…) + 날짜 → meeting
 *  · 끝날·완료·배포·까지 + 날짜/기간 → eta (기간·'중으로'·'쯤'·'까지'는 approximate)
 */
export function extractSchedule(text: string, sentAt: string | Date): ScheduleGuess | null {
  const t = String(text ?? '')
  if (!t.trim()) return null
  const base = kstDay(sentAt)
  const isMeet = RX_MEET.test(t)
  const isEta = RX_ETA.test(t)
  if (!isMeet && !isEta) return null

  let start: Date | null = null
  let end: Date | null = null
  let approximate = false
  let phrase = ''

  const weekWord = /(이번\s?주|금주|다음\s?주|담주|차주|다다음\s?주)\s*(?:([월화수목금토일])요일)?\s*(중(?:으로|에)?|내(?:로|에)?|안(?:으로|에)?|쯤|까지|초|말)?/.exec(t)
  const monthDay = /(\d{1,2})\s*월\s*(\d{1,2})\s*일/.exec(t) ?? /(?:^|[^\d/])(\d{1,2})\/(\d{1,2})(?![\d/])/.exec(t)
  const rel = /(오늘|금일|내일|명일|모레|글피)/.exec(t)
  const dowOnly = /(?:^|[^가-힣])([월화수목금토일])요일/.exec(t)
  const monthEnd = /(이번\s?달|이달|금월)\s*(말|안|중|내)|월말/.exec(t)
  const nDays = /(\d{1,2})\s*일\s*(?:정도|쯤)?\s*(?:뒤|후|걸)/.exec(t)

  if (monthDay) {
    const m = Number(monthDay[1])
    const d = Number(monthDay[2])
    if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      let y = base.getUTCFullYear()
      let cand = new Date(Date.UTC(y, m - 1, d))
      if (cand.getTime() < addDays(base, -60).getTime()) { y += 1; cand = new Date(Date.UTC(y, m - 1, d)) }
      start = cand
      phrase = monthDay[0].trim()
      if (/쯤|경|까지|전후/.test(t.slice(monthDay.index, monthDay.index + monthDay[0].length + 6))) approximate = isEta
    }
  } else if (weekWord) {
    const w = weekWord[1].replace(/\s/g, '')
    const offsetWeeks = w === '이번주' || w === '금주' ? 0 : w === '다다음주' ? 2 : 1
    const mon = addDays(mondayOf(base), offsetWeeks * 7)
    phrase = weekWord[0].trim()
    if (weekWord[2]) {
      start = addDays(mon, (DOW[weekWord[2]] + 6) % 7)
      if (weekWord[3] && /쯤|까지/.test(weekWord[3])) approximate = isEta
    } else {
      // 주 단위 — '다음주중' = 그 주 월~금(대략) · '이번주까지' = 오늘~금
      const tail = weekWord[3] ?? ''
      const fri = addDays(mon, 4)
      if (/말/.test(tail)) { start = addDays(mon, 3); end = fri }
      else if (/초/.test(tail)) { start = mon; end = addDays(mon, 2) }
      else { start = offsetWeeks === 0 ? base : mon; end = fri.getTime() >= start.getTime() ? fri : start }
      approximate = true
    }
  } else if (rel) {
    const n = { 오늘: 0, 금일: 0, 내일: 1, 명일: 1, 모레: 2, 글피: 3 }[rel[1]] ?? 0
    start = addDays(base, n)
    phrase = rel[1]
  } else if (dowOnly) {
    const target = DOW[dowOnly[1]]
    const diff = (target - base.getUTCDay() + 7) % 7
    start = addDays(base, diff)
    phrase = `${dowOnly[1]}요일`
  } else if (monthEnd) {
    const y = base.getUTCFullYear()
    const m = base.getUTCMonth()
    const last = new Date(Date.UTC(y, m + 1, 0))
    start = /안|내|중/.test(monthEnd[2] ?? '') ? base : addDays(last, -4)
    end = last
    approximate = true
    phrase = monthEnd[0]
  } else if (nDays && isEta) {
    start = addDays(base, Number(nDays[1]))
    approximate = true
    phrase = nDays[0]
  }

  if (!start) return null
  if (isEta && !isMeet && /쯤|정도|것\s?같|듯|예상|아마|대략|내외/.test(t)) approximate = true
  const kind: ScheduleGuess['kind'] = isMeet && !(isEta && !/미팅|회의|만나|방문|통화|콜/.test(t)) ? 'meeting' : 'eta'
  return {
    kind,
    start_date: ymd(start),
    end_date: ymd(end && end.getTime() >= start.getTime() ? end : start),
    start_time: kind === 'meeting' ? parseTime(t) : null,
    approximate: kind === 'eta' ? approximate || !!end : approximate,
    phrase,
  }
}

/** 제목 — 첫 줄 40자 */
export function shortTitle(text: string, max = 40): string {
  const line = String(text ?? '').split(/\r?\n/).map((s) => s.trim()).find(Boolean) ?? ''
  return line.length > max ? `${line.slice(0, max - 1)}…` : line
}
