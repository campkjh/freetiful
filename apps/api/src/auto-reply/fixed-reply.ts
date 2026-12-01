/**
 * 채팅 자동응답 = 고정 안내 한 줄(261201 사장).
 *
 * 예전엔 AI 가 사회자 답·학습 답·받아 두는 말 중에서 골라 보냈는데, 말이 안 맞는 상담이 남았다
 * (고객 '어떤 정보를 보내드리면 될까요?' → '말씀주신 내용 확인해보고 연락드리겠습니다').
 * 이제 고객이 처음 말을 걸면 아래 한 줄만 사회자 이름으로 나가고, 사회자에게는 직접 답하라는 알림(푸시·알림톡)이 간다.
 *  · 방마다 한 번(FIXED_REPLY_KEY 로 센다) · 사회자가 그 방에서 직접 말한 적이 있으면 안 보낸다(대화 중간에 끼어들지 않게).
 *  · 고객이 첫 말에 날짜와 시간/장소를 이미 적었으면 다시 묻지 않는 짧은 한 줄로 받는다(같은 '말이 안 맞는' 사고를 막으려고).
 */
export const FIXED_REPLY_KEY = 'fixed';

/** 사장 지정 문구 그대로(띄어쓰기 포함) */
export const FIXED_REPLY_TEXT = '날짜, 시간, 장소 정보 남겨주시면 확인하는대로 빠르게 답장드리겠습니다.';

/** 고객이 이미 날짜·시간/장소를 적어 보냈을 때 */
export const FIXED_REPLY_INFO_GIVEN_TEXT = '남겨주신 정보 확인하는대로 빠르게 답장드리겠습니다.';

const DATE_RE = /\d{2,4}\s*[./-]\s*\d{1,2}\s*[./-]\s*\d{1,2}|\d{1,2}\s*월\s*\d{1,2}\s*일|\d{1,2}\s*\/\s*\d{1,2}(?!\d)/;
const TIME_RE = /\d{1,2}\s*:\s*\d{2}|\d{1,2}\s*시(?!간)|(?:오전|오후|낮|저녁)\s*\d{1,2}/;
// 장소 = 이름 뒤에 붙는 식장 꼬리말. '웨딩'(행사 종류)·'홀파티' 는 장소가 아니다 — '3월 14일 웨딩 사회 가능하신가요?' 는 날짜만 준 말
const PLACE_RE = /[가-힣A-Za-z0-9]+(?:웨딩홀|컨벤션|호텔|홀(?!파티)|하우스|가든|채플|센터|예식장|성당|교회|스페이스|타워|클럽|레스토랑|뷔페|빌딩|스퀘어|아트|파크)|채플|컨벤션|호텔/;

/** 고객 말에 날짜 + (시간 또는 장소)가 이미 있는지 */
export function hasEventInfo(text: string): boolean {
  const body = String(text || '');
  return DATE_RE.test(body) && (TIME_RE.test(body) || PLACE_RE.test(body));
}

/**
 * 고객 말에 맞춰 보낼 한 줄 — 글자·숫자가 하나도 없는 말(이모지만)이면 null(보내지 않음).
 * alsoSaid = 같은 고객이 방금(몇 분 안에) 보낸 다른 말들 — '11시' / '대치동 트라디노이' / '27년 1월 31일' 처럼 나눠 보내는 경우가 흔하다.
 */
export function fixedReplyFor(text: string, alsoSaid = ''): string | null {
  // 마지막 말만 'ㅎㅎ'·'^^' 여도(앞 말은 인사말을 치는 동안 덮였다) 몇 분 안에 한 말에 글자가 있으면 보낸다
  const said = `${alsoSaid}\n${String(text || '').trim()}`;
  if (!/[가-힣A-Za-z0-9]/.test(said)) return null;
  return hasEventInfo(said) ? FIXED_REPLY_INFO_GIVEN_TEXT : FIXED_REPLY_TEXT;
}

/**
 * 사회자가 '직접' 보낸 메시지인지 — 자동응답(metadata.autoReply)과 방을 열 때 서버가 넣는 안내(type system, metadata 없음)는 아니다.
 * 사회자가 채팅방에서 보낸 견적서 카드는 type system 이지만 metadata.system(kind 'quote' 등)이 있는 사람 행동이라 '직접 말함' 으로 센다.
 */
export function isHumanProMessage(m: { type?: string | null; metadata?: unknown }): boolean {
  const meta = (m.metadata && typeof m.metadata === 'object' ? m.metadata : {}) as Record<string, unknown>;
  if (meta.autoReply === true) return false;
  if (m.type === 'system' && !meta.system) return false;
  return true;
}
