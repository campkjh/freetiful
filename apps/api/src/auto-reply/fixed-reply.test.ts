import assert from 'node:assert/strict';
import { test } from 'node:test';
import { FIXED_REPLY_INFO_GIVEN_TEXT, FIXED_REPLY_TEXT, fixedReplyFor, hasEventInfo, isHumanProMessage } from './fixed-reply';

test('fixed reply keeps the owner wording verbatim', () => {
  assert.equal(FIXED_REPLY_TEXT, '날짜, 시간, 장소 정보 남겨주시면 확인하는대로 빠르게 답장드리겠습니다.');
});

test('questions without event info get the owner line (real production messages)', () => {
  for (const said of [
    '어떤 정보를 보내드리면 될까요?',
    '견적 문의 드립니다🙇‍♀️',
    '안녕하세요! 문의드려요. 😊',
    '혹시 예식 날짜와 시간 예약이 가능한가요?',
    '사회자님 혹시 혜택과 비용을 알 수 있을까요?',
    '섭외 진행하고 싶습니다!',
    '네 12시 스페이스남산 1부진행입니다.',
    '사회자님 계약 진행하려고 합니다',
    '12월에 가능한가요',
  ]) {
    assert.equal(fixedReplyFor(said), FIXED_REPLY_TEXT, said);
  }
});

test('messages that already carry date + time/place are not asked again', () => {
  for (const said of [
    '27년 3월 13일 토요일 12:30분 서울 서초구 오드힐하우스 일정 가능하신지 여쭤봅니다!',
    '27/03/20 13:00 의정부 더 마리포사 웨딩홀 입니다',
    '2027.01.31 11시 대치동 트라디노이',
    '12월 13일 오후 2시 예식이에요',
    '5월 2일 더채플앳청담에서 해요',
  ]) {
    assert.equal(hasEventInfo(said), true, said);
    assert.equal(fixedReplyFor(said), FIXED_REPLY_INFO_GIVEN_TEXT, said);
  }
});

test('emoji-only messages get nothing', () => {
  assert.equal(fixedReplyFor('👍'), null);
  assert.equal(fixedReplyFor('   '), null);
  assert.equal(fixedReplyFor('🙏😊'), null);
});

test('a time alone or a duration does not count as a date', () => {
  assert.equal(hasEventInfo('2시간 정도 걸리나요?'), false);
  assert.equal(hasEventInfo('11시'), false);
});

test('info split over several recent messages counts', () => {
  assert.equal(fixedReplyFor('대치동 트라디노이', '11시\n27년 1월 31일'), FIXED_REPLY_INFO_GIVEN_TEXT);
  assert.equal(fixedReplyFor('감사합니다', '27/03/20 13:00 의정부 더 마리포사 웨딩홀 입니다'), FIXED_REPLY_INFO_GIVEN_TEXT);
  assert.equal(fixedReplyFor('견적 문의 드립니다', '안녕하세요'), FIXED_REPLY_TEXT);
});

test('the event word 웨딩 or a 홀파티 is not a venue', () => {
  for (const said of ['3월 14일 웨딩 사회 가능하신가요?', '27년 5월 10일 웨딩입니다 견적 부탁드려요', '3월 14일 30명 홀파티']) {
    assert.equal(fixedReplyFor(said), FIXED_REPLY_TEXT, said);
  }
  assert.equal(fixedReplyFor('12월 3일 아펠가모 웨딩홀'), FIXED_REPLY_INFO_GIVEN_TEXT);
  assert.equal(fixedReplyFor('5월 2일 롯데호텔'), FIXED_REPLY_INFO_GIVEN_TEXT);
});

test('a jamo/emoji-only last message still answers when an earlier recent message had words', () => {
  assert.equal(fixedReplyFor('ㅎㅎ', '안녕하세요 3월 14일 사회 문의드려요'), FIXED_REPLY_TEXT);
  assert.equal(fixedReplyFor('^^', ''), null);
});

test('human pro message = not auto, not the room-open notice; a quote card the pro sent counts', () => {
  assert.equal(isHumanProMessage({ type: 'text', metadata: null }), true);
  assert.equal(isHumanProMessage({ type: 'text', metadata: { autoReply: true, autoReplyId: 'greeting' } }), false);
  assert.equal(isHumanProMessage({ type: 'system', metadata: null }), false);
  assert.equal(isHumanProMessage({ type: 'system', metadata: { system: { kind: 'quote' } } }), true);
  assert.equal(isHumanProMessage({ type: 'system', metadata: { autoReply: true, system: { kind: 'quote' } } }), false);
  assert.equal(isHumanProMessage({ type: 'image', metadata: {} }), true);
});
