/* 돌리기: (cd apps/api && TZ=UTC npx ts-node -T -O '{"esModuleInterop":true}' src/tm/tm.test.ts) — 어느 시간대에서 돌려도 같아야 한다 */
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { balDate, diff, open, pay, reply, sweep, type Pay, type Raw, type Room } from './state';
import { VIEWS } from './views';
import type { TmLoadQuery } from './contract';
import { dday, dt, evWall, inShift, md, mdhm } from './kst';
import { TmService } from './tm.service';

const NOW = Date.UTC(2026, 11, 25, 16, 5); // 한국 12월 26일 오전 1:05
const room = (more: Partial<Room> = {}): Room => ({ id: 5, name: '김하나', phone: '010-1111-2222', st: '신규', ev: '2027-04-17', region: '서울', plan: 'standard', ts: NOW, tok: 'k5', msgs: [{ f: 'c', x: '문의', t: NOW - 60000 }], 모르는칸: { a: 1 }, ...more });
const raw = (r = room()): Raw => ({ data: { cfg: {}, pays: [], setl: [], alim: [], ev: [], seq: 5, 새칸: [1] } as Raw['data'], ver: 3, rooms: [{ ver: 7, data: r }], me: { email: 'a@b.co', role: 'admin' }, members: [] });

test('날짜 · 시각은 한국 기준', () => {
  assert.deepEqual([dt(NOW), mdhm(NOW)], ['12.26 01:05', '12월 26일 오전 1:05']);
  assert.deepEqual(['2027-04-17', '2027.4.17', '2027-04-17(토)'].map(md), Array(3).fill('4월 17일(토)'));
  assert.equal(evWall('6월 14일'), null);
  assert.deepEqual([balDate('2027-04-17'), balDate('날짜 미정')], ['4월 3일', '예식 2주 전']);
  assert.deepEqual([dday('2026-12-26', NOW), dday('2026-12-27', NOW)], ['D-day', 'D-1']);
  assert.ok(inShift({ start: '22:00', end: '06:00' }, NOW));
});

test('바뀐 것만 보내고, 모르는 칸은 그대로', () => {
  const snap = open(raw());
  const s = JSON.parse(JSON.stringify(snap.s));
  assert.equal(diff(snap, JSON.parse(JSON.stringify(open(raw()).s))), null);
  reply(s, s.rooms[0], '안녕하세요', 'TM1', NOW);
  const p = diff(snap, s);
  assert.deepEqual([p?.rooms?.[0].ver, p?.state?.ver, p?.del], [7, 3, undefined]);
  assert.deepEqual([p?.rooms?.[0].data.모르는칸, p?.state?.data.새칸], [{ a: 1 }, [1]]);
  assert.ok(!('rooms' in (p?.state?.data || {})));
});

test('답장 = 예약된 봇 말 취소 + 답변 도착 한 줄', () => {
  const { s } = open(raw(room({ msgs: [{ f: 'b', x: '예약', t: NOW + 9999 }] })));
  reply(s, s.rooms[0], '네', 'TM1', NOW);
  assert.deepEqual(s.rooms[0].msgs, [{ f: 't', x: '네', t: NOW, by: 'TM1' }]);
  assert.deepEqual(s.alim, [{ ts: NOW, to: '김하나', kind: '답변 도착', res: '도착', link: 'chat.html?room=5&k=k5', tpl: '사회자 메시지 도착', vars: { 고객명: '김하나', 사회자명: '프리티풀 전문상담원', 예식일: '2027-04-17' } }]);
});

test('결제 확인 = 대기 줄을 완료 · 잔금 두 줄로', () => {
  const { s } = open(raw(room({ pend: { plan: 'premium', method: '카드', ts: 1 } })));
  s.pays = [['김하나', '—', '', '120,000', '카드', '', '대기', '', '', '', 1]];
  pay(s, s.rooms[0], 'premium', '카드', NOW);
  assert.deepEqual(s.pays.map((p) => [p[3], p[6]]), [['280,000', '입금대기'], ['120,000', '완료']]);
  assert.deepEqual([s.rooms[0].st, s.rooms[0].pend, s.setl.length], ['계약', null, 1]);
});

test('결제 번호는 다른 결제가 확인돼도 밀리지 않는다', () => {
  const { s } = open(raw(room({ pend: { plan: 'premium', method: '카드', ts: 1 } })));
  const row = (name: string, amount: string, state: string, ts: number): Pay => [name, '—', '', amount, '카드', '', state, '', '', '', ts];
  s.pays = [row('이둘', '280,000', '입금대기', 9), row('이둘', '120,000', '완료', 9), row('김하나', '120,000', '대기', 1), row('박셋', '100,000', '완료', 0), row('최넷', '100,000', '완료', 0)];
  const ids = () => VIEWS.payments({ s, members: [], email: '', now: NOW, q: {} as TmLoadQuery }).rows.map((r) => `${r.id} ${r.customer} ${r.amount}`);
  const before = ids();
  assert.deepEqual(before, ['9-2 이둘 280000', '9-1 이둘 120000', '1-1 김하나 120000', '0-2 박셋 100000', '0-1 최넷 100000']);
  pay(s, s.rooms[0], 'premium', '카드', NOW);
  assert.deepEqual(ids().slice(2), before.filter((x) => !x.startsWith('1-')));
});

test('24시간 답 없음 알림은 한 번만', () => {
  const { s } = open(raw(room({ msgs: [{ f: 't', x: '네', t: NOW - 25 * 3600000 }] })));
  sweep(s, NOW);
  sweep(s, NOW + 1000);
  assert.deepEqual(s.alim.map((a) => a.kind), ['대화 멈춤']);
});

test('저장 답이 끊기면 다시 보내지 않고 unsure', async () => {
  const keep = globalThis.fetch;
  const calls: string[] = [];
  globalThis.fetch = (async (url: string) => {
    const fn = String(url).split('/').pop() || '';
    calls.push(fn);
    if (fn === 'tm_save') throw new Error('끊김');
    return new Response(JSON.stringify(raw()));
  }) as typeof fetch;
  try {
    await assert.rejects(new TmService().run('tok', { action: 'reply', room: 5, text: '네' }), { code: 'unsure' });
    assert.equal(calls.filter((c) => c === 'tm_save').length, 1);
  } finally { globalThis.fetch = keep; }
});
