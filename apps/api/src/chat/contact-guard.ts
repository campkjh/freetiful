/**
 * 채팅 연락처·외부 유도 거르기(261208 사장 지시) — 프리티풀 밖으로 빼내려는 글은 저장도 전달도 하지 않는다.
 *  · 막는 것: 전화번호 · 이메일 · 인스타 아이디(@아이디·instagram 링크) · 인스타/유튜브 DM 유도 · 카톡 아이디·오픈채팅 ·
 *    텔레그램·라인·위챗·네이버 톡톡 · 연락처/번호 달라는 말 · 직거래·계좌 유도
 *  · 그냥 두는 것: '인스타 보고 연락드렸어요' 같은 말, 유튜브 영상 링크(사회자 진행 영상은 포트폴리오다)
 *  · 결제가 끝난 방은 연락처 종류는 허용(직거래·계좌는 계속 막음) — 판정은 chat.service guardOutbound.
 *  · 판정은 규칙만(빠르고 늘 같은 결과) — 띄어쓰기·기호로 쪼갠 말('인 스 타', '카.톡')은 붙여 본 글로 한 번 더 본다.
 */

export type ContactKind = 'phone' | 'email' | 'instagram' | 'youtube' | 'kakao' | 'messenger' | 'contact_request' | 'direct_deal' | 'account';

export type ContactHit = { kind: ContactKind; label: string };

const LABEL: Record<ContactKind, string> = {
  phone: '전화번호',
  email: '이메일 주소',
  instagram: '인스타그램 아이디·DM',
  youtube: '유튜브 DM·메시지',
  kakao: '카카오톡 아이디·오픈채팅',
  messenger: '외부 메신저',
  contact_request: '개인 연락처 요청',
  direct_deal: '직거래 유도',
  account: '계좌 직접 거래',
};

const hit = (kind: ContactKind): ContactHit => ({ kind, label: LABEL[kind] });

/** 한글 숫자 말(공일공 일이삼사…)을 숫자로 — '공일공'·'010' 처럼 0·1 로 시작하는 덩이만 바꾼다(보통 글의 '이사'·'일이' 는 그대로) */
function koreanDigitsToNumbers(s: string): string {
  const map: Record<string, string> = { 공: '0', 영: '0', 일: '1', 이: '2', 삼: '3', 사: '4', 오: '5', 육: '6', 륙: '6', 칠: '7', 팔: '8', 구: '9' };
  return s.replace(/(?:[공영0]\s*[일1]\s*[공영0-9])(?:[\s\-.·]*[0-9공영일이삼사오육륙칠팔구]){4,10}/g, (m) => m.replace(/[^\s\-.·]/g, (c) => map[c] ?? c));
}

/** 전각 숫자·문자 → 반각, 보이지 않는 글자 지우기 */
function baseNormalize(s: string): string {
  return s
    .normalize('NFKC')
    .replace(/[​-‍⁠﻿]/g, '')
    .toLowerCase();
}

// 숫자 사이에 끼우는 구분자(띄어쓰기·하이픈·점·괄호 등) 0~3 글자
const SEP = '[\\s\\-.·~_/()\\[\\]*,]{0,3}';
const D = (n: number) => `(?:${SEP}\\d){${n}}`;
const PHONE_RES = [
  // 휴대폰 010·011·016~019 (+82 포함)
  new RegExp(`(?<!\\d)(?:\\+?82${SEP}0?|0)${SEP}1${SEP}[016789]${D(7)}(?:${SEP}\\d)?(?!\\d)`),
  // 지역번호 02 · 031~064 · 070 · 050x
  new RegExp(`(?<!\\d)0${SEP}(?:2|[3-6]${SEP}[1-5]|7${SEP}0|5${SEP}0${SEP}\\d)${D(7)}(?:${SEP}\\d)?(?!\\d)`),
  // 대표번호 15xx·16xx·18xx-xxxx
  new RegExp(`(?<!\\d)1${SEP}[568]${SEP}\\d${SEP}\\d${SEP}[\\-.\\s]${D(4)}(?!\\d)`),
];

const EMAIL_RE = /[a-z0-9._%+-]{2,}\s*(?:@|＠|\(at\)|\[at\]|골뱅이)\s*[a-z0-9-]+(?:\s*(?:\.|dot|닷|점)\s*[a-z]{2,}){1,3}/i;
const EMAIL_DOMAIN_RE = /(?:naver|gmail|daum|hanmail|nate|kakao|hotmail|outlook|icloud|yahoo)\s*(?:\.|닷|점|dot)\s*(?:com|net|co\.?kr)/i;

const INSTA_LINK_RE = /(?:instagram\.com|instagr\.am|ig\.me)\s*\/\s*[a-z0-9._]/i;
// 이메일 앞부분이 아닌 @아이디 (영문·숫자·._ 3~30자, 바로 뒤가 .com 같은 도메인이 아닐 것)
const AT_HANDLE_RE = /(?<![a-z0-9._%+-])[@＠]\s?[a-z0-9._]{3,30}(?![a-z0-9._]*\s*(?:\.|닷)\s*(?:com|net|kr|co)\b)/i;
const KAKAO_LINK_RE = /(?:open\.kakao\.com|pf\.kakao\.com|qr\.kakao\.com|kakao\.me|talk\.naver\.com|t\.me\/|line\.me\/|wa\.me\/)/i;
const YT_ID_RE = /(?:^|[^a-z])(?:yt|youtube)\s*(?:id|아이디)/i;

// 붙여 본 글(띄어쓰기·기호 뺀 것)에서 보는 말
const SQ_RULES: Array<[RegExp, ContactKind]> = [
  // 인스타 + 아이디·DM·팔로우·친추·계정 알려 달라
  [/(?:인스타|인스타그램|인스타그렘|insta|instagram|인별|인친).{0,8}(?:아이디|아디|id|디엠|dm|메시지|메세지|팔로|맞팔|친추|친구추가|검색해|검색하|으로연락|로연락|으로대화|로대화|으로얘기|로얘기)/, 'instagram'],
  [/(?:인스타|인스타그램|insta|instagram).{0,6}계정.{0,6}(?:알려|주세요|주시|남겨|드릴|드려|있으세|있으신|있나요|뭐예|뭐에|어떻게|추가|팔로|검색)/, 'instagram'],
  // DM·디엠 하라는 말(어느 플랫폼이든)
  [/(?:디엠|dm)(?:으로|로|주|보내|남겨|드릴|드려|부탁|주시|줘|해주|해주세|확인|하셔|해요|할게|드리|가능|문의|연락|주실|요청)/, 'instagram'],
  // 유튜브 DM·메시지·댓글·메일로 연락
  [/(?:유튜브|유투브|유튭|youtube|youtub).{0,10}(?:디엠|dm|메시지|메세지|댓글로연락|댓글남겨|댓글주|커뮤니티로|메일|이메일|으로연락|로연락|으로문의|로문의|으로대화|로대화)/, 'youtube'],
  // 카톡 아이디·오픈채팅·친추·카톡으로 연락
  [/(?:카톡|카카오톡|카카오|kakao|katalk|kakaotalk|깨톡|까톡|ㅋㅌ|ㅋ톡|k톡).{0,8}(?:아이디|아디|id|친추|친구추가|추가해|추가부|추가주|오픈|플친|플러스친구|으로연락|로연락|으로대화|로대화|으로얘기|로얘기|으로문의|로문의|주세요|주시면|드릴게|드려요|드릴께|보내|남겨|검색|프로필|채널로|채널추가|할까요|하실래|가능하|하시죠|해요|해주)/, 'kakao'],
  [/(?:오픈채팅|오픈카톡|오픈톡|오카방|오픈채팅방|오픈단톡)/, 'kakao'],
  // 다른 메신저
  [/(?:텔레그램|텔레그렘|telegram|텔레아이디|텔레로연락|텔레로대화|텔레id|위챗|wechat|왓츠앱|whatsapp|네이버톡톡|톡톡으로|톡톡문의|라인아이디|라인id|lineid|라인으로연락|라인으로대화|라인친추|디스코드|discord|페메|페이스북메시지|페북메시지|블로그쪽지|블로그비밀댓글|블로그댓글로연락|쪽지주|쪽지로연락|쪽지보내)/, 'messenger'],
  // 개인 연락처·번호를 달라·드리겠다
  [/(?:연락처|전화번호|전번|폰번호|폰번|핸드폰번호|휴대폰번호|휴대전화번호|핸폰번호|개인번호|(?<!예약|주문|계약|좌석|테이블|객실|사업자|등록|결제|승인|인증|카드|계좌|대기|접수|문의|송장|차량|트랙|곡|순|호|몇|방)번호|메일주소|이메일주소).{0,6}(?<!못|안|않)(?:알려|남겨|주세요|주시면|주실|드릴게|드릴께|드려요|드리겠|드릴까|보내|부탁|좀주|주라|공유|교환|받을수|여쭤|여쭈|따로|드려도)/, 'contact_request'],
  [/(?:문자|전화|통화)(?:로|으로)?(?:연락|문의)?(?:주세요|주시면|부탁|드릴게|드릴께|드리겠|주실|해주세요|남겨)/, 'contact_request'],
  // 직거래·수수료 피하기·밖에서 결제
  [/직거래(?!(?:는|은)?(?:안|금지|불가|못|하지마|노노|절대))/, 'direct_deal'],
  [/(?:수수료(?:없이|안내|안나|빼|아끼|아껴|피하|떼지|안떼|안들)|플랫폼밖|앱밖|어플밖|어플없이|앱없이|밖에서(?:거래|결제|계약|진행|만나|연락)|외부(?:에서)?(?:결제|거래|계약)|따로(?:결제|입금|계약|거래|송금|진행하|연락)|직접(?:결제|입금|송금|거래|계약)|현금(?:으로)?(?:결제|거래|입금|드리|주시|받)|(?<!가상)계좌(?:로|이체로)(?:바로|직접|따로)?(?:입금|송금|결제|이체)(?:해주|하시|하세|부탁|주시|해달|해요|할게|하면|드릴|해드|해도)|(?<!가상)계좌(?:로|이체로)(?:보내주|보내드|주시|드릴))/, 'direct_deal'],
  [/(?<!가상)(?:계좌번호|입금계좌|계좌).{0,6}(?<!못|안|않)(?:알려|남겨|주세요|주시면|드릴게|드릴께|드려요|보내|부탁|공유)/, 'account'],
];

const BANK = '(?:국민|신한|우리|하나|농협|nh|kb|ibk|기업|카카오뱅크|카뱅|토스뱅크|토스|케이뱅크|k뱅크|새마을|우체국|sc제일|제일|씨티|수협|신협|부산|대구|경남|광주|전북|제주|산업|수협|저축)';
const ACCOUNT_RE = new RegExp(`(?:${BANK}(?:은행)?|계좌(?:번호)?|입금)\\s*[:：]?\\s*(?:\\d[\\s\\-]*){10,14}(?!\\d)`, 'i');

// 회사 계좌(우리은행 · 주식회사 커넥트풀) — 현금영수증·계좌이체 결제 안내는 회사 계좌로 받는다. 이 계좌 안내는 계좌·입금 규칙에서 뺀다.
const COMPANY_ACCOUNT_RE = /1005[\s\-]*904[\s\-]*854295/g;
const COMPANY_PAY_RE = /커넥트풀|회사계좌표시/;

/** 보낼 글이 막을 글이면 무엇 때문인지, 아니면 null */
export function checkOutboundContact(raw: string | null | undefined): ContactHit | null {
  if (!raw) return null;
  const text = baseNormalize(String(raw)).slice(0, 4000).replace(COMPANY_ACCOUNT_RE, ' 회사계좌표시 ');
  if (!text.trim()) return null;
  const companyPay = COMPANY_PAY_RE.test(text);

  const withNumbers = koreanDigitsToNumbers(text);
  for (const re of PHONE_RES) if (re.test(withNumbers)) return hit('phone');
  if (!companyPay && ACCOUNT_RE.test(withNumbers)) return hit('account');

  if (INSTA_LINK_RE.test(text)) return hit('instagram');
  if (KAKAO_LINK_RE.test(text)) return hit(/talk\.naver|t\.me|line\.me|wa\.me/i.test(text) ? 'messenger' : 'kakao');
  if (EMAIL_RE.test(text) || EMAIL_DOMAIN_RE.test(text)) return hit('email');
  if (AT_HANDLE_RE.test(text)) return hit('instagram');
  if (YT_ID_RE.test(text)) return hit('youtube');

  // 띄어쓰기·기호를 빼고 붙여서 본다('인 스 타 아 이 디', '카.톡.아.이.디')
  const squashed = text.replace(/[^0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ]/g, '');
  for (const [re, kind] of SQ_RULES) {
    if (companyPay && (kind === 'account' || kind === 'direct_deal')) continue;
    if (re.test(squashed)) return hit(kind);
  }
  // 숫자만 뽑아 휴대폰 번호 꼴이면(01 0 1 2 3 4 … 처럼 길게 쪼갠 것)
  const digitsOnly = withNumbers.replace(/[^0-9]/g, '');
  if (/01[016789]\d{7,8}/.test(digitsOnly) && /0\D{0,6}1\D{0,6}[016789]/.test(withNumbers) && digitsOnly.length <= 14) return hit('phone');
  return null;
}

/** 결제가 끝난 방에서 허용하는 것 — 예식 준비용 연락처. 직거래(direct_deal)·계좌(account)는 결제 뒤에도 막는다(261208) */
export const CONTACT_KINDS_ALLOWED_AFTER_PAYMENT: ReadonlySet<ContactKind> = new Set<ContactKind>([
  'phone', 'email', 'instagram', 'youtube', 'kakao', 'messenger', 'contact_request',
]);

export const CONTACT_BLOCK_CODE = 'CHAT_CONTACT_BLOCKED';
export const PRO_SUSPENDED_CODE = 'PRO_SUSPENDED';

/** 막혔을 때 보낸 사람에게 보여 줄 말 */
export function contactBlockMessage(h: ContactHit): string {
  return `${h.label}처럼 프리티풀 밖으로 연락을 옮기는 내용은 보낼 수 없어요. 상담·예약·결제는 프리티풀 채팅에서 진행해 주세요.`;
}
