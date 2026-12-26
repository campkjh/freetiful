import assert from 'node:assert/strict';
import { test } from 'node:test';
import { adminDoor, granted, inferVia, OWNER_ID, socialLogin } from './admin-access';

const ID = '11111111-1111-4111-8111-111111111111';
const db = (u: any, m: any = null, fail = false) => ({
  user: { findUnique: async () => u },
  $queryRaw: async () => { if (fail) throw new Error('no table'); return m ? [m] : []; },
}) as any;
const user = (providers: string[], more: any = {}) => ({ id: ID, email: 'a@b.c', role: 'general', isActive: true, isBanned: false, deletedAt: null, authProviders: providers.map((provider) => ({ provider })), ...more });
const yes = { is_root: false, staff_perms: { admin: true } };

test('소셜로 한 로그인만 소셜로 본다', () => {
  for (const v of ['kakao', 'naver', 'google', 'apple']) assert.equal(socialLogin(v, ['email']), true);
  for (const v of ['email', 'guest', 'landing', 'old', '', 'KAKAO', 1]) assert.equal(socialLogin(v, ['kakao']), false);
  assert.equal(socialLogin(undefined, ['kakao', 'naver']), true);
  assert.equal(socialLogin(undefined, ['kakao', 'email']), false);
  assert.equal(socialLogin(undefined, []), false);
});
test('옛 세션', () => {
  assert.equal(inferVia(['kakao']), 'kakao');
  assert.equal(inferVia(['email', 'kakao']), 'old');
  assert.equal(inferVia([]), 'old');
  assert.equal(inferVia(['kakao'], 'landing_wedding_mc'), 'old');
});
test('허락 — 딱 true 일 때만', () => {
  assert.equal(granted(ID, yes), true);
  assert.equal(granted(ID, { is_root: true, staff_perms: null }), true);
  assert.equal(granted(OWNER_ID, null), true);
  for (const p of [null, undefined, {}, { admin: false }, { admin: 'true' }, { admin: 1 }, ['admin'], 'admin']) assert.equal(granted(ID, { is_root: false, staff_perms: p }), false);
  assert.equal(granted(ID, null), false);
});
test('문 — 허락과 소셜이 둘 다 있어야', async () => {
  assert.equal((await adminDoor(db(user(['kakao']), yes), ID, 'kakao')).ok, true);
  assert.deepEqual(await adminDoor(db(user(['kakao', 'email']), yes), ID, 'email'), { ok: false, why: 'social' });
  assert.deepEqual(await adminDoor(db(user(['kakao'])), ID, 'kakao'), { ok: false, why: 'grant' });
  // 역할 · 이메일로는 안 열린다
  assert.deepEqual(await adminDoor(db(user(['email'], { role: 'admin', email: 'admin@freetiful.com' })), ID, 'email'), { ok: false, why: 'grant' });
  assert.deepEqual(await adminDoor(db(user(['email'], { email: 'freetiful2025@admin.com' })), ID, undefined), { ok: false, why: 'grant' });
  for (const gone of [null, user(['kakao'], { isActive: false }), user(['kakao'], { isBanned: true }), user(['kakao'], { deletedAt: new Date() })])
    assert.deepEqual(await adminDoor(db(gone, yes), ID, 'kakao'), { ok: false, why: 'gone' });
});
test('사내 표를 못 읽어도 최고 관리자는 들어온다', async () => {
  assert.equal((await adminDoor(db(user(['kakao'], { id: OWNER_ID }), null, true), OWNER_ID, 'kakao')).ok, true);
  assert.equal((await adminDoor(db(user(['kakao']), null, true), ID, 'kakao')).ok, false);
});
