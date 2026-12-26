import assert from 'node:assert/strict'
import test from 'node:test'
import { handleWorkspaceAction } from './workspace-server'

// 가짜 DB — 시트 하나(COO) · 사람 넷. 구글은 부르지 않는다(연결 설정이 없다)
const FILE = '1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789abcd'
const people: Record<string, { exec_role: string | null; nickname: string }> = {
  cto: { exec_role: 'CTO', nickname: '김이사' }, coo: { exec_role: 'COO', nickname: '이하나' }, cso: { exec_role: 'CSO', nickname: '박두리' }, none: { exec_role: null, nickname: '최일반' },
}
const at = (n: number) => new Date(Date.now() + 9 * 3600_000 + n * 86400_000).toISOString().slice(0, 10)
const day = at(3)
const data = { sheets: [{ name: '배정표', display: [
  ['순번', '예식 일정', '고객 연락처', '신랑&신부', '담당자', '진행 상태', '사회자에게 대본전달'],
  ['1', `${day} 13:00`, '010-0000-0001', '가 & 나', '이하나', '계약', 'O'],
  ['2', `${day} 15:00`, '010-0000-0002', '다 & 라', '박두리', '협의', ''],
  ['3', `${day} 17:00`, '010-0000-0003', '마 & 바', '이하나', '계약', ''],
  ['4', `${day} 18:00`, '010-0000-0004', '사 & 아', '이하나', '협의', ''],
  ['5', `${at(-5)} 13:00`, '010-0000-0005', '자 & 차', '박두리', '', ''],
  ['6', `${at(-4)} 13:00`, '010-0000-0006', '카 & 타', '박두리', '협의', ''],
  ['7', `${at(80)} 13:00`, '010-0000-0007', '파 & 하', '박두리', '협의', ''],
] }] }
const db: any = {
  async query(sql: string, params: unknown[] = []) {
    const meta = { file_id: FILE, title: '12월 배정표', url: 'https://docs.google.com/x', drive_updated_at: '2026-12-26T00:00:00Z', fetched_at: '2026-12-26T01:00:00Z', synced_at: null, error: null }
    if (/from office\.office_members where id/.test(sql)) return { rows: [people[String(params[0])]] }
    if (/from office\.office_members where is_active/.test(sql)) return { rows: Object.values(people).filter((p) => p.exec_role) }
    if (/data is not null as has_data/.test(sql)) return { rows: [{ ...meta, has_data: true }] }
    if (/from office\.office_ws_cache/.test(sql)) return { rows: [{ ...meta, data }] }
    if (/distinct on/.test(sql)) return { rows: params[0] === 'COO' ? [] : [{ file_id: FILE, exec_role: 'COO' }] }
    if (/from office\.office_ws_files f left join/.test(sql)) return { rows: params[0] === 'COO' ? [{ ...meta, exec_role: 'COO', folder: null }] : [] }
    if (/from office\.office_ws_files where file_id/.test(sql)) return { rows: [{ exec_role: 'COO', folder: null }] }
    return { rows: [] }
  },
}
const ask = async (who: string, action: string, body: Record<string, unknown>) => {
  const r = await handleWorkspaceAction(action, db, { accountId: who, name: people[who].nickname } as any, body)
  return { status: r.status, j: (await r.json()) as any }
}
const row = (who: string, r: number) => ask(who, 'ws_row', { file_id: FILE, sheet: '배정표', r })

test('줄 하나 — 시트 주인과 CTO 는 어느 줄이든 · 고를 값은 시트 전체에서', async () => {
  for (const who of ['cto', 'coo']) {
    const { status, j } = await row(who, 3)
    assert.equal(status, 200); assert.equal(j.sheet.rows.length, 1); assert.equal(j.sheet.rows[0].r, 3)
    assert.deepEqual([...j.sheet.uses[4].options].sort(), ['박두리', '이하나'])
    assert.equal(j.limited, false)
  }
})
test('다른 직함은 내 담당 줄만 · 남의 줄 값은 고르기에도 안 나온다', async () => {
  const mine = await row('cso', 3)
  assert.equal(mine.status, 200); assert.equal(mine.j.limited, true)
  assert.deepEqual(mine.j.sheet.uses[4].options, ['박두리'])
  assert.deepEqual((await ask('cso', 'ws_file', { file_id: FILE })).j.sheets[0].uses[4].options, ['박두리'])
  assert.equal((await row('cso', 2)).status, 403)
  assert.ok(!JSON.stringify((await row('cso', 2)).j).includes('이하나'))
})
test('이사가 아니면 못 본다 · 없는 줄과 이상한 값', async () => {
  assert.equal((await row('none', 3)).status, 403)
  assert.equal((await row('coo', 99)).status, 404)
  assert.equal((await ask('coo', 'ws_row', { file_id: FILE, sheet: '배정표', r: 0 })).status, 400)
  assert.equal((await ask('coo', 'ws_row', { file_id: FILE, sheet: '없는 탭', r: 3 })).status, 404)
})
test('홈 — 다가오는 일정에 체크 · 전화가 같이 온다', async () => {
  const { j } = await ask('coo', 'ws_role', { role: 'COO' })
  assert.equal(j.upcoming.length, 4)
  assert.deepEqual(j.upcoming[0].steps, [{ c: 6, label: '사회자에게 대본전달', v: 'O', done: true, on: 'O', off: '' }])
  assert.equal(j.upcoming[1].phone, '010-0000-0002'); assert.equal(j.upcoming[1].steps[0].done, false)
  const other = await ask('cso', 'ws_role', { role: 'CSO' })
  // 지난 줄은 아직 안 끝났다고 적힌 것만(순번 6 = 7행) · 상태가 빈 지난 줄(순번 5)과 먼 날짜(순번 7)는 할 일이 아니다
  assert.deepEqual(other.j.assigned.map((x: any) => x.r), [3, 7])
})
