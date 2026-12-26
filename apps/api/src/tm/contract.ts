/* ─────────────────────────────────────────────────────────────
 * TM 상담 — 어드민(웹 · 아이폰)과 우리 서버 사이의 약속
 *  · 자료는 따로 떠 있는 'TM 서비스'(Supabase)와 같은 것을 함께 쓴다. 우리 서버는 베껴 두지 않고 지나가기만 한다.
 *  · 화면 글 · 금액 · 이름표는 서버가 다 계산해 준다. 앱은 거르기 · 찾기 · 순서만 스스로 한다.
 *
 * [부르는 법]
 *   모든 요청 = 어드민 로그인(Authorization: Bearer …). 어드민이 아니면 401 · 403(기존 어드민과 같다).
 *   POST /api/v1/admin/tm/login   { google, nonce, share? } | { email, password, share? }              → TmLoginResult
 *   POST /api/v1/admin/tm         머리글 x-tm-token: <token> + TmRequest   → TmLoad · TmDone · TmPing
 *   성공은 늘 200.
 *
 * [토큰] 처음에는 머리글에 'freetiful-shared' 를 보낸다 = 우리 관리자 모두가 함께 쓰는 연결(서버가 잠가서 갖고 있음 · tm.shared.ts).
 *   아직 연결 전이면 tm_auth → 연결 카드에서 { share: true } 로 로그인하면 다음부터 모두 로그인 없이 열린다(shared: true 가 오면 계속 'freetiful-shared').
 *   자기 TM 계정으로 따로 들어가면 그 토큰은 서버가 저장하지 않는다. 웹 = localStorage, 앱 = 키체인. 로그아웃 = 토큰을 지우기 + ping { off:true }.
 *
 * [오류] { code: TmErrorCode, message: 한국어 한 줄 } — message 는 그대로 보여 줘도 된다.
 *   tm_auth(419) 가 오면 토큰을 지우고 TM 로그인 카드로. 어드민 로그인이 끊긴 401 과는 다른 것이다.
 *   unsure(504) = 저장하는 중에 답이 끊겼다. 됐는지 모르니 저절로 다시 보내지 말고(손님 알림이 두 번 갈 수 있다) load 로 확인.
 *
 * [기다리는 시간] TM 서버 한 번에 10초. 저장은 읽기 + 저장이라 길면 20초 → 앱 · 웹은 25초까지 기다릴 것.
 *
 * [시각] at · …At 은 모두 1970년부터의 밀리초(숫자). 서버가 글로 주는 시각은 한국 시각.
 * ──────────────────────────────────────────────────────────── */

export type TmErrorCode =
  | 'tm_auth' // 419 토큰이 없거나 끊김 → 로그인 카드
  | 'login' // 422 이메일 또는 비밀번호가 다름
  | 'bad' // 422 보낸 값이 잘못됨(message 에 까닭)
  | 'denied' // 422 상담원(TM) 자리라 못 하는 일 · 못 보는 화면
  | 'gone' // 422 그 상담 · 직원 · 결제가 이제 없음
  | 'closed' // 422 종료된 상담이라 못 씀
  | 'already' // 422 이미 처리된 일(다른 사람이 먼저 배정 · 확인)
  | 'conflict' // 409 저장이 다섯 번 겹침 → 다시 누르기
  | 'unsure' // 504 저장됐는지 모름 → 다시 읽어 확인
  | 'slow' // 504 TM 서버가 10초 안에 답이 없음
  | 'down'; // 502 TM 서버 오류
export interface TmErrorBody { code: TmErrorCode; message: string }

/* ── 로그인 ── */

/** TM 의 원래 로그인은 구글이다(261226 사장) — google = 구글 버튼이 준 ID 토큰, nonce = 버튼을 그릴 때 쓴 값. 이메일 · 비밀번호는 보조 */
export type TmLogin = ({ google: string; nonce: string } | { email: string; password: string }) & { share?: boolean };
export interface TmLoginResult { token: string; me: TmMe; /** 우리 관리자 모두가 쓰는 연결로 저장됐다 */ shared?: boolean }

/** 나 */
export interface TmMe {
  email: string;
  /** 로그인 계정의 종류 */
  role: 'admin' | 'tm';
  /** true = 임시 비밀번호로 들어옴 → 새 비밀번호를 정하는 화면(action 'password')만 보여 준다 */
  must: boolean;
  /** 내 자리('관리자' · '관리자2' · 'TM1' …). '' = 연결된 자리가 없음 → 안내만 */
  seat: string;
  /** 자리 이름표('이서연 (관리자)' · 'TM1 김하나') */
  label: string;
  /** 직원 이름(안 적었으면 '') */
  name: string;
  /** true = 모든 화면. false(상담원) = 채팅 화면만 */
  admin: boolean;
}

/* ── 읽기 ── */

export type TmView = 'home' | 'chat' | 'customers' | 'payments' | 'settlements' | 'staff' | 'alimtalk' | 'bot' | 'mcs';

/** 어느 화면을 읽을지. 바꾸는 일(action)의 then 에도 같은 모양을 쓴다 */
export interface TmLoadQuery {
  view: TmView;
  /** chat — 펼친 상담 번호. 비우거나 없는 번호면 목록 첫 상담 */
  room?: number;
  /** customers — 상세를 볼 고객 연락처 · mcs — 상세를 볼 사회자 id */
  open?: string;
  /** alimtalk — 발송 기록을 이 종류만(그 종류의 최근 60건) */
  kind?: string;
  /** 지난번에 받은 seen. 바뀐 게 없으면 { same:true } 만 온다 */
  seen?: string;
}

export interface TmSame { same: true }
export interface TmLoaded<V extends TmView = TmView> {
  same: false;
  /** 다음 load 에 그대로 넣어 보낸다 */
  seen: string;
  view: V;
  me: TmMe;
  /** 모든 직원 자리 — ping 이 주는 who 를 이름표로 바꿀 때 */
  seats: { id: string; label: string }[];
  /** 지금 근무 중(새 신청 알림을 받는 사람)의 자리 */
  duty: string[];
  /** 가장 최근 신청. count 가 지난번보다 늘었으면 '새 신청이 들어왔어요 · 이름' 을 띄운다 */
  latest: { count: number; name: string };
  /** 자리가 없거나(me.seat '') 상담원 자리가 볼 수 없는 화면이면 null */
  data: TmData[V] | null;
}
export type TmLoad = TmSame | TmLoaded;
export interface TmData {
  home: TmHome;
  chat: TmChat;
  customers: TmCustomers;
  payments: TmPayments;
  settlements: TmSettlements;
  staff: TmStaff;
  alimtalk: TmAlimtalk;
  bot: TmBot;
  mcs: TmMcs;
}

/* ── 바꾸기 ── */

export type TmRequest = ({ action: 'load' } & TmLoadQuery) | TmPingRequest | (TmAct & { /** 바꾼 뒤 이 화면을 새로 받아 fresh 로 함께 준다 */ then?: TmLoadQuery });

/** 버튼 하나에 하나씩 */
export type TmAct =
  /** 답장 — 봇이 예약해 둔 말은 지워지고, 손님에게 '답변 도착' 알림톡 한 줄이 쌓인다 */
  | { action: 'reply'; room: number; text: string }
  /** 상담 종료 — 되돌릴 수 없다(손님도 상담원도 못 쓴다). 물어보고 부를 것 */
  | { action: 'close'; room: number }
  /** 상담 정보 한 칸 고치기 — key 는 TmRoom.brief 의 key 또는 'memo' */
  | { action: 'info'; room: number; key: string; value: string }
  /** 결제 · 입금 확인 — TmPayment.confirm 의 값을 그대로. 예약이 확정되고 손님 · 직원에게 알림이 간다 */
  | { action: 'payConfirm'; room: number; ts: number }
  /** 사회자 배정 — 지원한 사회자 모두에게 선정 · 미선정 알림이 간다 */
  | { action: 'assign'; room: number; mc: string }
  /** 직원 자리 더하기 — 결과 seat = 새 자리 */
  | { action: 'staffAdd'; admin: boolean }
  /** 직원 칸 고치기 — phone 은 서버가 하이픈을 맞춰 결과 value 로 준다 */
  | { action: 'staffSet'; id: string; key: 'name' | 'phone' | 'start' | 'end'; value: string }
  | { action: 'staffSet'; id: string; key: 'h24' | 'on'; value: boolean }
  /** 이메일 = 로그인 계정. 넣으면 계정이 생기고 결과 invite(임시 비밀번호)가 온다. 바꾸면 앞 계정은 지워진다. '' = 계정 지우기 */
  | { action: 'staffEmail'; id: string; email: string }
  /** 계정 만들기 · 비밀번호 재발급 — 결과 invite. 이미 계정이 있으면 지금 비밀번호와 로그인된 기기가 끊기니 물어보고 부를 것 */
  | { action: 'staffReissue'; id: string }
  /** 직원 자리 지우기(로그인 계정도 같이) */
  | { action: 'staffDel'; id: string }
  /** 설정 — 챗봇 단계 1 · 2 · 3 / 상담시간 / 응대 정원 3 · 4 · 5 / 수수료 0.1 · 0.2 · 0.3 */
  | { action: 'config'; key: 'botLevel' | 'mcCap' | 'feeRate'; value: number }
  | { action: 'config'; key: 'time'; value: 'auto' | 'day' | 'night' }
  /** 배정 알림톡에 나갈 사회자 실명(20자) */
  | { action: 'mcName'; mc: string; name: string }
  /** 새 신청 이메일을 받을 어드민 주소(0 · 1번 칸) */
  | { action: 'mailAdmin'; index: 0 | 1; email: string }
  /** 내 비밀번호 바꾸기(8자 이상) */
  | { action: 'password'; password: string };

export interface TmDone {
  ok: true;
  /** 저장은 됐지만 알려 줄 말('전화번호를 010-0000-0000 형식으로 입력해주세요') */
  notice?: string;
  /** staffSet phone — 하이픈을 맞춘 값 */
  value?: string;
  /** staffAdd — 새 자리 */
  seat?: string;
  /** 임시 비밀번호 — 이 응답에 한 번만 온다. 저장하지 말고 창으로 보여 줄 것 */
  invite?: TmInvite;
  /** then 을 보냈을 때만 */
  fresh?: TmLoaded;
}
export interface TmInvite { label: string; url: string; email: string; password: string; /** [안내 문구 복사] 에 쓸 글 */ message: string }

/** 접속 표시 — 3초마다(TM 화면이 열려 있는 동안). 채팅 화면이면 room = 보고 있는 상담, 다른 화면이면 0. 나갈 때 off */
export interface TmPingRequest { action: 'ping'; /** me.seat */ who: string; room?: number; off?: boolean }
/** 지금 접속한 다른 직원(나는 뺀다). room 이 같으면 '님도 지금 이 대화를 보고 있어요' */
export interface TmPing { online: { who: string; room: number }[] }

/* ── 이름표 색 ── */

export type TmTone = 'blue' | 'green' | 'red' | 'orange' | 'gray';
export interface TmTag { text: string; tone: TmTone }

/* ── 홈 ── */

export interface TmHome {
  /** 오늘 신청 / 전체 신청 */
  today: number;
  total: number;
  /** 응대 대기(신규) */
  waiting: number;
  /** 상품 매출(결제 완료) */
  sales: number;
  /** 정산 대기 — 사회자에게 보낼 금액 */
  settle: { count: number; amount: number };
  todo: { waiting: number; noAnswer: number; toAssign: number; payWaiting: number };
  funnel: { landing: number; applied: number; answered: number; contracted: number };
  traffic: {
    visits: number;
    applied: number;
    /** 랜딩 신청 전환 % */
    landingRate: number;
    /** 모바일 비율 % */
    mobileRate: number;
    /** 최근 7일 */
    days: { label: string; count: number }[];
    pages: { page: string; kind: '메인' | '서브' | '마이너'; visits: number; applies: number; rate: number }[];
  };
}

/* ── 상담 채팅 ── */

/** 상담 상태 */
export type TmStatus = '신규' | '응대중' | '답변대기' | '계약' | '종료';

export interface TmChat {
  /** 서버 순서 그대로(최근 신청이 위). '답장 필요' = unread > 0 */
  rooms: TmRoomRow[];
  room: TmRoom | null;
}
export interface TmRoomRow {
  id: number;
  name: string;
  status: TmTag;
  /** 아직 답장 안 한 고객 말 수 */
  unread: number;
  /** 마지막으로 답장한 직원('' = 답장 전) */
  lastBy: string;
  /** 신청한 때 */
  at: number;
  /** 마지막 말 한 줄 */
  lastText: string;
}
export interface TmRoom {
  id: number;
  name: string;
  phone: string;
  status: TmTag;
  /** 종료된 상담 — 답장 칸 대신 안내. by = 종료한 직원 */
  closed: { at: number; by: string } | null;
  /** 위 고객 정보 칸. value '' = 미정. badge = D-day. auto = 대화에서 저절로 채운 값 */
  info: { label: string; value: string; badge?: string; auto?: boolean }[];
  msgs: TmMsg[];
  /** 직원별 답장 수 */
  answers: { label: string; count: number }[];
  /** 상담 기록(오래된 것부터) */
  log: { at: number; text: string }[];
  /** 상담 정보 수정 칸 — options 가 있으면 고르기('' = 선택 안 함). from = 저절로 채운 곳 */
  brief: { key: string; label: string; value: string; options?: string[]; from: '' | '자동' | '신청서' }[];
  memo: string;
  /** 멘트 도우미. 종료된 상담이면 null */
  helper: TmHelper | null;
}
export interface TmMsg {
  id: string;
  /** customer 손님 · staff 상담원 · mc 사회자 · bot 봇 */
  from: 'customer' | 'staff' | 'mc' | 'bot';
  /** 보낸 사람 이름표('고객' · 'TM1 김하나' · '권도현 사회자' · '봇') */
  by: string;
  text: string;
  /** 봇 말은 지금보다 뒤(예약)일 수 있다 */
  at: number;
}
/** 멘트 도우미 — 1 첫 인사 → 2 확인할 질문 → 3 고객 말에 답하기 */
export interface TmHelper {
  /** 지금 단계. 바뀌면 그 단계를 펼친다 */
  stage: 1 | 2 | 3;
  /** 첫 인사를 이미 했나 / 넣을 말(입력창을 갈아 끼운다) */
  greeted: boolean;
  greeting: string;
  /** value 가 '' 이면 [물어보기] → ask 를 입력창 끝에 한 줄로 붙인다 */
  questions: { label: string; value: string; ask: string }[];
  /** 고객 마지막 말(40자) · 그 말에 맞는 팁 */
  lastCustomer: string;
  tip: string;
  /** 공감 한마디 — 입력창 맨 앞에 붙인다(뒤에 한 칸) */
  empathy: string[];
  /** 멘트. text = 입력창을 갈아 끼울 말. link 가 있으면 (입력창에 쓴 말이 있으면 그 말, 없으면 text) + 줄바꿈 + link.text */
  phrases: {
    title: string;
    text: string;
    link?: { label: string; text: string };
    /** 찾기 — 띄어쓰기를 뺀 찾는 말이 hay 에 들어 있거나, 찾는 말 안에 keys 중 하나가 있거나, re(정규식)에 맞으면 보인다. 스무 개까지 */
    hay: string;
    keys: string[];
    re?: string;
  }[];
  /** 찾는 말이 없을 때 보일 멘트(phrases 의 차례) */
  suggest: number[];
  /** 사회자 정보 보내기 — text 를 입력창 끝에 한 줄로 붙인다. 찾기는 hay 로만 */
  mcs: { id: string; name: string; hay: string; text: string }[];
  /** 응대 원칙 */
  rules: { title: string; text: string }[];
}

/* ── 고객 ── */

export interface TmCustomers {
  /** 연락처 기준 한 줄, 첫 신청이 최근인 순서 */
  customers: TmCustomerRow[];
  mcs: TmMcCard[];
  /** open 을 보냈을 때만 */
  detail: TmCustomer | null;
}
export interface TmCustomerRow {
  phone: string;
  name: string;
  /** 신청 · 계약 수 */
  count: number;
  paid: number;
  /** 첫 신청일(기간 거르기도 이 값) */
  firstAt: number;
  /** 최근 신청 */
  last: { room: number; ev: string; region: string; status: TmTag; lastBy: string };
}
export interface TmCustomer {
  phone: string;
  name: string;
  count: number;
  paid: number;
  paidAmount: number;
  firstAt: number;
  rooms: { room: number; at: number; when: string; place: string; lastBy: string; status: TmTag; mc: string }[];
  pays: { product: string; amount: string; method: string; when: string; status: TmTag }[];
  alims: { at: number; kind: string; result: TmTag }[];
  /** 가장 최근 상담 — [채팅 열어서 응대하기] 는 이 번호 */
  chat: { room: number; ev: string; region: string; msgs: TmMsg[] };
}
/** 등록 사회자(카드) */
export interface TmMcCard { id: string; name: string; photo: string; area: string; years: number; rate: number; reviews: number; tags: string[] }

/* ── 결제 ── */

export interface TmPayments {
  /** 이번 달 결제 완료 */
  month: { label: string; amount: number; count: number };
  waiting: number;
  refunded: number;
  rows: TmPayment[];
}
export interface TmPayment {
  id: string;
  customer: string;
  /** 마지막 답장한 직원 자리('—' = 없음) */
  staff: string;
  /** '' = 미배정 */
  mc: string;
  event: string;
  product: string;
  amount: number;
  method: string;
  at: number;
  /** '12.25 14:30' */
  when: string;
  refund: string;
  /** 거르기 값 */
  status: '완료' | '입금대기' | '대기' | '실패' | '환불';
  tag: TmTag;
  /** 있으면 [label](결제 확인 · 입금 확인) 버튼 → payConfirm { room, ts } */
  confirm: { room: number; ts: number; label: string } | null;
  /** 정산 이름표 */
  settle: TmTag | null;
}

/* ── 정산 ── */

export interface TmSettlements {
  /** 수수료율 0.1 · 0.2 · 0.3 → config feeRate */
  fee: number;
  fees: number[];
  waiting: { count: number; amount: number };
  done: { count: number; amount: number };
  /** 사회자별 — 예식이 있는 달마다(이른 달부터) */
  months: { key: string; label: string; people: TmMcMonth[] }[];
  /** 계약별 */
  rows: TmSettlement[];
}
export interface TmMcMonth { mc: string; count: number; gross: number; fee: number; net: number; state: TmTag; rows: TmSettlement[] }
export interface TmSettlement {
  id: string;
  customer: string;
  /** '' = 미배정 */
  mc: string;
  event: string;
  at: number;
  /** '' = 모름 */
  when: string;
  gross: number;
  fee: number;
  net: number;
  done: boolean;
}

/* ── 직원 ── */

export interface TmStaff {
  /** 알림 켠 사람 중 번호 · 이메일이 있는 수 */
  phones: number;
  mails: number;
  admins: TmSeat[];
  tms: TmSeat[];
}
export interface TmSeat {
  id: string;
  name: string;
  phone: string;
  email: string;
  /** '09:00' — 30분 단위 */
  start: string;
  end: string;
  /** 24시간(관리자만) */
  h24: boolean;
  /** 알림 켬 */
  on: boolean;
  /** 지금 근무 중 */
  duty: boolean;
  /** mine 내 계정(이메일 · 지우기 잠금) · empty 이메일 없음 · none 계정 없음([계정 만들기]) · first 첫 로그인 전 · ok 로그인 사용 중([비밀번호 재발급]) */
  account: 'mine' | 'empty' | 'none' | 'first' | 'ok';
}

/* ── 알림톡 ── */

export interface TmAlimtalk {
  sent: number;
  ok: number;
  bad: number;
  waiting: number;
  /** 도착률 % */
  rate: number;
  /** '12.21 (월) ~ 12.26 (토)' */
  range: string;
  kinds: { kind: string; to: string; count: number; ok: number; bad: number }[];
  /** 못 받은 이유(많은 순서) */
  reasons: { title: string; help: string; count: number; percent: string }[];
  /** 최근 60건(kind 를 보내면 그 종류만) */
  log: { id: string; at: number; to: string; kind: string; result: TmTag; /** 손님 · 사회자가 받은 링크('' = 없음) */ url: string; /** 직원에게 간 알림이면 true → 상담 채팅으로 */ chat: boolean }[];
  /** 이메일 최근 40건 */
  mails: { id: string; at: number; to: string; kind: string; subject: string; body: string; result: TmTag }[];
  mailFrom: string;
  /** 새 신청 이메일을 받을 주소 두 칸 → mailAdmin */
  mailAdmins: [string, string];
  templates: TmTemplate[];
}
export interface TmTemplate {
  name: string;
  to: string;
  toTone: TmTone;
  when: string;
  /** 솔라피 상태 */
  review: '승인' | '심사중' | '미등록';
  used: boolean;
  /** 코드에서 발송 기록이 남는지 */
  linked: boolean;
  sent: number;
  id: string;
  title: string;
  subtitle: string;
  /** #{변수} 그대로 */
  body: string;
  /** 변수 이름 → 견본 값(미리보기) */
  vars: { name: string; sample: string }[];
  button: string;
  note: string;
}

/* ── 챗봇 ── */

export interface TmBot {
  level: number;
  /** desc = 고른 단계의 설명 */
  levels: { value: number; label: string; desc: string }[];
  time: 'auto' | 'day' | 'night';
  times: { value: 'auto' | 'day' | 'night'; label: string }[];
  /** 자동 상담이 하는 일 */
  steps: { title: string; text: string }[];
  /** 봇이 하지 않는 것 · 말이 없을 때 */
  never: string;
  quiet: string;
}

/* ── 사회자 ── */

export interface TmMcs {
  /** 응대 관리 */
  desk: {
    /** 결제 완료 · 배정 대기 / 응대 모집 중 / 응대 마감 / 배정 완료 */
    toAssign: number;
    open: number;
    full: number;
    assigned: number;
    /** 응대 정원 → config mcCap */
    cap: number;
    caps: number[];
    /** 사회자가 보는 선점 화면 */
    pageUrl: string;
    /** 사회자 이름 → mcName */
    names: { mc: string; name: string }[];
    /** 결제 완료 고객 — claimedBy 가 '' 이면 apps 에서 골라 assign */
    paid: { room: number; name: string; region: string; ev: string; place: string; claimedBy: string; apps: string[] }[];
    /** 결제 전 — 최근 신청이 위 */
    before: { room: number; name: string; product: string; region: string; ev: string; at: number; apps: string[] }[];
  };
  /** 현황 */
  people: TmMcStat[];
  /** open 을 보냈을 때만 */
  detail: TmMcDetail | null;
}
export interface TmMcStat extends TmMcCard {
  applied: number;
  won: number;
  /** 선정률 % */
  winRate: number;
  pending: { count: number; amount: number };
  done: { count: number; amount: number };
}
export interface TmMcDetail extends TmMcStat {
  line: string;
  intro: string;
  career: string[];
  photos: string[];
  videos: { title: string; url: string }[];
  /** 고객에게 보이는 카드 */
  cardUrl: string;
  /** 지금 진행(지원 중) 건수 */
  running: number;
  feePercent: number;
  history: { event: string; customer: string; amount: number; run: TmTag; state: TmTag }[];
  live: { name: string; ev: string; region: string; result: TmTag }[];
  settlements: TmSettlement[];
}
