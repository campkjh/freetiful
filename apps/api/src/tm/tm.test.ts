/* 돌리기: (cd apps/api && TZ=UTC npx ts-node -T -O '{"esModuleInterop":true}' src/tm/tm.test.ts) — 어느 시간대에서 돌려도 같아야 한다 */
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { balDate, diff, open, pay, reply, sweep, type Pay, type Raw, type Room } from './state';
import { VIEWS } from './views';
import type { TmLoadQuery } from './contract';
import { dday, dt, evWall, inShift, md, mdhm } from './kst';
import { TmService } from './tm.service';
import { TmError } from './rpc';
import { SHARED, TmShared } from './tm.shared';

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

/* ── 함께 쓰는 연결 ── */

const fakeDb = (table = true) => {
  const db = { rows: {} as Record<string, { id: string; sealed: string }>, get row() { return this.rows.main ?? null; }, table, made: 0 };
  const need = () => { if (!db.table) throw Object.assign(new Error('표 없음'), { code: 'P2021' }); };
  const prisma = {
    tmLink: {
      findUnique: async ({ where }: any) => { need(); const r = db.rows[where.id]; return r ? { ...r } : null; },
      upsert: async ({ create }: any) => { need(); db.rows[create.id] = { ...create }; },
      deleteMany: async ({ where }: any) => { need(); if (where.sealed === undefined || db.rows[where.id]?.sealed === where.sealed) delete db.rows[where.id]; },
    },
    $executeRawUnsafe: async () => { db.table = true; db.made++; },
  };
  return { db, prisma: prisma as any };
};
const fakeTm = (live: Set<string>, me: object = {}) => {
  const seen: string[] = [];
  let n = 0;
  return { seen, live, tm: {
    login: async (b: any) => { if (b.password !== 'good' && b.google !== 'good') throw new TmError('login', '틀림'); const token = `t${++n}`; live.add(token); return { token, me: { admin: true, must: false, ...me } }; },
    run: async (t: string, b: any) => { seen.push(`${t}:${b.action}`); if (!live.has(t)) throw new TmError('tm_auth', '끊김'); return { ok: true }; },
  } as any };
};
const withEnv = async (env: Record<string, string>, fn: () => Promise<void>) => {
  const keep = { ...process.env };
  Object.assign(process.env, { JWT_SECRET: 'test' }, env);
  try { await fn(); } finally { process.env = keep; }
};

test('한 번 연결하면 다른 관리자도 로그인 없이 — 토큰은 잠겨서 저장', () => withEnv({}, async () => {
  const { db, prisma } = fakeDb(false), t = fakeTm(new Set());
  await assert.rejects(new TmShared(prisma, t.tm).run(SHARED, { action: 'load' }), { code: 'tm_auth' });
  const first = await new TmShared(prisma, t.tm).login({ email: 'a', password: 'good', share: true });
  assert.deepEqual([first.shared, db.made, db.row?.sealed.includes('t1')], [true, 2, false]);
  assert.ok(!('password' in first) && !JSON.stringify(db.rows).includes('good')); // 계정도 잠겨서만
  await new TmShared(prisma, t.tm).run(SHARED, { action: 'load' }); // 서버가 다시 떠도
  assert.deepEqual(t.seen, ['t1:load']);
  await assert.rejects(new TmShared(prisma, t.tm).run(SHARED, { action: 'password', password: '12345678' }), { code: 'denied' });
  process.env.JWT_SECRET = '다른 열쇠';
  await assert.rejects(new TmShared(prisma, t.tm).run(SHARED, { action: 'load' }), { code: 'tm_auth' });
}));

test('함께 쓰기를 고르지 않았거나 상담원 · 임시 비밀번호면 저장하지 않는다', () => withEnv({}, async () => {
  for (const [me, share] of [[{}, undefined], [{}, 'true'], [{ admin: false }, true], [{ must: true }, true]] as const) {
    const { db, prisma } = fakeDb();
    const r = await new TmShared(prisma, fakeTm(new Set(), me).tm).login({ email: 'a', password: 'good', share });
    assert.deepEqual([r.shared, db.row], [false, null]);
  }
}));

test('한 번 연결하면 끊겨도 잠가 둔 계정으로 스스로 다시 — 서버가 다시 떠도', () => withEnv({}, async () => {
  const { db, prisma } = fakeDb(), t = fakeTm(new Set());
  await new TmShared(prisma, t.tm).login({ email: 'a', password: 'good', share: true });
  for (let i = 0; i < 3; i++) {
    t.live.clear();
    const s = new TmShared(prisma, t.tm);
    await Promise.all([s.run(SHARED, { action: 'load' }), s.run(SHARED, { action: 'load' })]);
  }
  assert.equal(t.live.size, 1); // 한꺼번에 와도 로그인은 한 번씩
  assert.ok(db.row);
}));

test('구글 — TM 서버에서 출입표로 바꿔 tm_google 을 부르고, 등록 안 된 이메일은 돌려보낸다', async () => {
  const keep = globalThis.fetch, calls: Array<{ url: string; auth?: string; body: any }> = [];
  let reply: unknown = { email: 'who@example.com' };
  globalThis.fetch = (async (url: any, init: any) => {
    calls.push({ url: String(url).replace(/^https?:\/\/[^/]+/, ''), auth: init.headers.Authorization, body: JSON.parse(init.body) });
    return new Response(JSON.stringify(String(url).includes('/auth/') ? { access_token: 'pass' } : reply), { status: 200 });
  }) as any;
  try {
    const tm = new TmService();
    await assert.rejects(tm.login({ google: 'a.b.c', nonce: 'n1' }), (e: any) => e.code === 'login' && /who@example\.com/.test(e.message));
    assert.deepEqual(calls, [
      { url: '/auth/v1/token?grant_type=id_token', auth: undefined, body: { provider: 'google', id_token: 'a.b.c', nonce: 'n1' } },
      { url: '/rest/v1/rpc/tm_google', auth: 'Bearer pass', body: {} },
    ]);
    await assert.rejects(tm.login({ google: '엉뚱한 값', nonce: 'n1' }), { code: 'bad' });
    assert.equal(calls.length, 2); // 모양이 틀리면 밖으로 보내지도 않는다
    reply = { tok: 't9' };
    await tm.login({ google: 'a.b.c', nonce: 'n1' }).catch(() => undefined);
    assert.deepEqual(calls[4], { url: '/rest/v1/rpc/tm_load', auth: undefined, body: { p_tok: 't9' } });
  } finally { globalThis.fetch = keep; }
});

test('구글로 연결하면 토큰만 두고, 끊기면 다른 계정으로 이어지지 않고 연결 카드로', () => withEnv({}, async () => {
  const { db, prisma } = fakeDb(), t = fakeTm(new Set()), s = new TmShared(prisma, t.tm);
  await s.login({ email: 'a', password: 'good', share: true });
  const r = await s.login({ google: 'good', nonce: 'n', share: true });
  assert.deepEqual([r.shared, Object.keys(db.rows)], [true, ['main']]);
  await s.run(SHARED, { action: 'load' });
  t.live.clear();
  await assert.rejects(s.run(SHARED, { action: 'load' }), { code: 'tm_auth' });
}));

test('비밀번호가 바뀌면 지우고 연결 카드로, 내 토큰은 그대로 지나간다', () => withEnv({}, async () => {
  const { db, prisma } = fakeDb(), t = fakeTm(new Set()), s = new TmShared(prisma, t.tm);
  await s.login({ email: 'a', password: 'good', share: true });
  t.live.clear();
  t.live.add('mine');
  let tries = 0;
  t.tm.login = async () => { tries++; throw new TmError('login', '틀림'); };
  for (let i = 0; i < 3; i++) await assert.rejects(s.run(SHARED, { action: 'load' }), { code: 'tm_auth' });
  assert.deepEqual([db.rows, tries], [{}, 1]);
  await s.run('mine', { action: 'password' });
  assert.equal(t.seen.slice(-1)[0], 'mine:password');
}));

test('넣어 둔 계정이 있으면 스스로 다시 연결 — 읽기만 이어서, 바꾸는 일은 다시 보내지 않는다', () => withEnv({ TM_LOGIN_EMAIL: 'a', TM_LOGIN_PASSWORD: 'good' }, async () => {
  const { prisma } = fakeDb(), t = fakeTm(new Set()), s = new TmShared(prisma, t.tm);
  await Promise.all([s.run(SHARED, { action: 'load' }), s.run(SHARED, { action: 'ping' })]);
  assert.deepEqual([...t.live], ['t1']); // 한꺼번에 와도 로그인은 한 번
  t.live.clear();
  await s.run(SHARED, { action: 'load' });
  t.live.clear();
  await assert.rejects(s.run(SHARED, { action: 'reply' }), { code: 'unsure' });
  assert.equal(t.seen.filter((x) => x.endsWith(':reply')).length, 1);
}));

test('넣어 둔 비밀번호가 틀리면 쉬었다가', () => withEnv({ TM_LOGIN_EMAIL: 'a', TM_LOGIN_PASSWORD: 'bad' }, async () => {
  const { prisma } = fakeDb(), t = fakeTm(new Set()), s = new TmShared(prisma, t.tm);
  let tries = 0;
  const login = t.tm.login;
  t.tm.login = (b: any) => { tries++; return login(b); };
  for (let i = 0; i < 3; i++) await assert.rejects(s.run(SHARED, { action: 'load' }), { code: 'tm_auth' });
  assert.equal(tries, 1);
}));
