import assert from 'node:assert/strict'
import test from 'node:test'
import { parseSheet } from './workspace-parse'
import { dayFormat, dayText, phoneOf, stepsOf, usesOf, sheetDay } from './workspace-use'

const TODAY = '2026-12-26'
const sheet = (head: string[], rows: string[][]) => parseSheet({ name: 't', display: [head, ...rows] }, TODAY)

test('배정표 — 대본 전달 칸은 체크, 옆 칸이 쓰는 글자를 따른다', () => {
  const s = sheet(['순번', '예식 일정', '고객 연락처', '신랑&신부', '소통 담당자', '사회자에게 대본전달', '늘봄에게 대본 전달(메일)', '구글드라이브 대본 업로드', '특이사항', '식순'], [
    ['1', '2026-12-27 13:00', '010-1111-2222', '가 & 나', '김하나', '✓', '', '', '', ''],
    ['2', '2026-12-28 15:00', '010-1111-3333', '다 & 라', '김하나', '✓', '✓', '', '주차 확인', ''],
    ['3', '2027-01-03 12:00', '010-1111-4444', '마 & 바', '박두리', '', '', '', '', ''],
  ])
  const u = usesOf(s, TODAY)
  assert.deepEqual(u[0], { use: 'auto' })
  assert.equal(u[2].use, 'phone')
  assert.deepEqual([u[5], u[6], u[7]].map((x) => x.use === 'check' && x.on), ['✓', '✓', '✓'])
  assert.equal(u[4].use, 'choice', '담당자는 쓰던 이름에서 고른다')
  assert.equal(u[8], undefined, '특이사항은 글')
  assert.deepEqual(stepsOf(s, s.rows[1], TODAY).map((x) => [x.label, x.done]), [['사회자에게 대본전달', true], ['늘봄에게 대본 전달', true], ['구글드라이브 대본 업로드', false]])
  assert.equal(phoneOf(s, s.rows[0]), '010-1111-2222')
})

test('구글 체크박스(TRUE/FALSE)는 TRUE · FALSE 로 쓴다', () => {
  const s = sheet(['업무', '자료 확인', '비고'], [['가', 'TRUE', ''], ['나', 'FALSE', ''], ['다', 'FALSE', '']])
  assert.deepEqual(usesOf(s, TODAY)[1], { use: 'check', on: 'TRUE', off: 'FALSE' })
})

test('영업 목록 — 콜상태는 고르기, 통화일은 적던 모양, 제목은 업체 이름', () => {
  const states = ['부재', '거절', '관심', '부재', '부재', '재통화']
  const s = sheet(['점수', '지역/자치구', '웨딩홀명', '홀명', '전화번호', '홈페이지', '콜상태', '통화일', '메모'],
    states.map((x, i) => [String(5 - (i % 3)), i % 2 ? '강남구' : '서초구', `웨딩홀 ${i}`, `홀 ${i}`, `02-123-45${10 + i}`, `https://a${i}.kr`, x, `12/${20 + i}`, `메모 ${i}`]))
  const u = usesOf(s, TODAY)
  assert.equal(s.kinds[2], 'title')
  assert.deepEqual(u[6], { use: 'choice', options: ['부재', '거절', '관심', '재통화'] })
  assert.deepEqual(u[7], { use: 'day', fmt: 'M/d' })
  assert.equal(u[4].use, 'phone'); assert.equal(u[5].use, 'link'); assert.equal(u[0], undefined); assert.equal(u[8], undefined)
})

test('머리글도 값도 없는 칸은 뺀다 · 값이 있으면 남긴다', () => {
  const s = sheet(['업무명', '', '담당', ''], [['가', '', '김', '메모'], ['나', '', '이', '']])
  assert.deepEqual(usesOf(s, TODAY)[1], { use: 'none' })
  assert.notEqual(usesOf(s, TODAY)[3]?.use, 'none')
})

test('날짜 모양 — 읽은 그대로 다시 쓴다', () => {
  for (const v of ['12/5', '2026-12-05', '2026. 12. 5', '26.12.05', '12월 5일', '2026년 12월 5일', '12.05']) {
    const f = dayFormat(v); assert.ok(f, v); assert.equal(dayText('2026-12-05', f as string), v)
  }
  assert.equal(dayFormat('다음 주'), null)
})

test('상태 칸은 쓰던 값, 아직 비었으면 기본 셋 · 긴 글이 섞인 칸은 고르기가 아니다', () => {
  assert.deepEqual(usesOf(sheet(['업무', '상태'], [['가', ''], ['나', '']]), TODAY)[1], { use: 'choice', options: ['대기', '진행 중', '완료'] })
  const s = sheet(['업무', '진행 방법'], [['가', '전화로 먼저 확인하고 자료를 보낸 다음 다시 연락하기'], ['나', '메일'], ['다', '방문해서 직접 보여 드리고 계약서까지 받아 오기']])
  assert.equal(usesOf(s, TODAY)[1], undefined)
})

test('전화 — 여러 모양을 알아보고, 사회자 이름 옆 번호로는 걸지 않는다', () => {
  for (const v of ['010-1234-5678', '(02)123-4567', '(0507)1234-5678', '0507-1234-5678', '1588-1234', '(031)1234-5678', '김 010-1234-5678'])
    assert.equal(phoneOf(sheet(['업체명', '전화번호'], [['가', v], ['나', v]]), { r: 2, cells: ['가', v] }), v.replace('김 ', ''), v)
  const s = sheet(['신랑&신부', '정시우 사회자'], [['가', '김 010-1234-5678'], ['나', '이 010-1234-5679']])
  assert.equal(usesOf(s, TODAY)[1].use, 'phone'); assert.equal(phoneOf(s, s.rows[0]), null)
})

test('한 가지 글자로만 표시하던 전달 칸은 체크 · 날짜와 말이 섞였으면 그대로 고르기', () => {
  const s = sheet(['업무', '자료전달', '대본 업로드'], [['가', '1', ''], ['나', '1', ''], ['다', '', '']])
  assert.deepEqual(usesOf(s, TODAY)[1], { use: 'check', on: '1', off: '' })
  assert.equal(stepsOf(s, s.rows[0], TODAY)[0].done, true)
  assert.equal(usesOf(sheet(['업무', '자료전달'], ['10/15', '거절', '10/15', '통화', '거절', '통화', '10/15'].map((v, i) => [`업체 ${i}`, v])), TODAY)[1].use, 'choice')
})

test('시각까지 고른 날짜는 시트가 날짜로 알아보는 모양으로 보낸다', () => {
  assert.equal(sheetDay('2027-01-05T13:00'), '2027-01-05 13:00')
  assert.equal(sheetDay('2027-01-05'), '2027-01-05')
  assert.equal(sheetDay('회의 2027-01-05T13:00 메모'), '회의 2027-01-05T13:00 메모')
})

test('연락처 칸에 시각이 섞여 있거나 번호가 둘이어도 첫 번호 하나만', () => {
  const s = sheet(['예식 일정', '고객 연락처', '신랑&신부'], [['2026-12-27', '10시', '가'], ['2026-12-28', '3:30', '나'], ['2026-12-29', '신랑 010-1234-5678\n신부 01022223333', '다'], ['2026-12-30', '11시', '라']])
  assert.equal(phoneOf(s, s.rows[0]), null)
  assert.equal(phoneOf(s, s.rows[2]), '010-1234-5678')
})
