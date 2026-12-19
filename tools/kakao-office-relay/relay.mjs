#!/usr/bin/env node
// 카톡 '프리티풀 임원 단톡방' → 프리티풀 사내 채팅 '프리티풀 사내' 방 실시간 옮기기
// (261219 사장 '원라인에서 카톡 단톡방 내용을 앱으로 옮기던 것 — 실시간 연결'. 원라인 브릿지 ~/oneline-kakao-bridge 와 같은 읽기 방식)
//
// · 읽기만 한다: 이 맥 카톡 앱 로컬 DB(kakaocli query · 경로·열쇠는 ~/oneline-kakao-bridge/kread.mjs 에서 빌림). 카톡으로는 아무것도 안 보낸다.
// · 넣는 곳: 운영 DB office.office_chat_messages(12/8 CSV 이관 import.js 와 같은 꼴). DB 주소는 railway CLI 로 그때그때 받아 메모리에만 둔다.
// · client_id = 'kakao-<logId>' — 몇 번을 다시 돌려도 겹치지 않는다(unique sender_id+client_id). 되돌릴 땐 이 표지로 지운다.
// · 원래 시각(created_at = 카톡 보낸 시각) · updated_at = 넣은 시각(앱 3초 폴이 updated_at 으로 새 글을 집는다).
// · 폰 알림·AI 분석 안 함(카톡에서 이미 알림을 받음 · 노션 판 'AI로 정리'가 나중에 읽는다).
// · 카톡에서 지운 글(type ≥ 16384)은 앱에서도 지운다(30초마다).
// · 사진 = 진짜 사진(261219 사장 '사진도 넣어줘라'): 카톡 사진 주소는 3일이면 만료되므로 옮길 때 바로 받아 1600px JPEG 로 줄여 office.office_files 에 넣는다.
//   '사진 4장' 묶음은 첫 장을 그 글에, 나머지는 바로 뒤 글로(client_id 'kakao-<logId>-<n>'). 못 받으면(만료) 종전처럼 '사진' 글.
// · 동영상·파일·이모티콘은 글로('동영상' · '파일: 이름') — 12/8 이관과 같은 모양.
//
//   node relay.mjs            상주(3초마다)
//   node relay.mjs --dry      넣을 것만 세어 보고 끝(DB 안 바꿈)
//   node relay.mjs --once     한 번만 옮기고 끝
//   node relay.mjs --photos   이미 옮긴 '사진' 글 중 사진을 아직 받을 수 있는 것(media/ 에 미리 받은 것 · 주소 안 끝난 것)에 사진 붙이기
import { readFileSync, writeFileSync, existsSync, mkdirSync, readdirSync } from 'node:fs'
import { randomUUID } from 'node:crypto'
import { execFile } from 'node:child_process'
import { createRequire } from 'node:module'

const HOME = process.env.HOME
const require = createRequire(HOME + '/freetiful/apps/api/package.json')
const { Client } = require('pg')
const sharp = require('sharp')

const KAKAO_CHAT = '432613298306879' // 카톡 프리티풀 임원 단톡방(보낸 사람 = 서나웅·김수연·김정훈·문정인·임하람·신동혁·권·박수용·김솔·김명옥·한지원)
const ROOM = '00000000-0000-0000-0000-0000000000c1' // 사내 채팅 '프리티풀 사내'
const START_AFTER = Date.parse('2026-12-08T05:21:42Z') / 1000 // 12/8 CSV 이관의 마지막 글 — 이 뒤부터
const DIR = HOME + '/freetiful-kakao-relay'
const STATE = DIR + '/state.json'
const POLL_MS = 3000
const WINDOW_SEC = 3600 // 카톡 DB 가 늦게 채워져도 놓치지 않게 — 최근 1시간을 매번 다시 본다(이미 옮긴 logId 는 건너뜀)
const DELETE_EVERY_MS = 30000
const RAILWAY = HOME + '/.nvm/versions/node/v20.20.2/bin/railway'
const API_DIR = HOME + '/freetiful/apps/api'

const DRY = process.argv.includes('--dry')
const ONCE = process.argv.includes('--once')
const PHOTOS = process.argv.includes('--photos')
const MEDIA = DIR + '/media' // 만료 전에 미리 받아 둔 사진(<logId>-<n>.<확장자>)

// 카톡 이름 → 사람(12/8 import.js 와 같은 표)
const NAME = { '서나웅 프리티풀 대표님': '서나웅', '김수연 프리티풀 이사님': '김수연', 김정훈: '김정훈', '문정인 프리티풀 이사님': '문정인', '임하람 프리티풀 이사님': '임하람', '프리티풀 신동혁 이사님': '신동혁', 권: '권경근', 박수용: '박수용', 김명옥: '김명옥', '아나운서 김솔': '김솔', 한지원: '한지원' }
const MEMBER = { 서나웅: 'CEO', 권경근: 'COO', 김정훈: 'CTO', 김수연: 'CPO', 김명옥: 'CFO', 박수용: '본부장' }
const OTHER = { 임하람: '임하람이사', 문정인: '문정인이사', 신동혁: '신동혁이사', 김솔: '김솔 아나운서', 한지원: '한지원' }

const t = () => new Date().toLocaleTimeString('ko-KR', { hour12: false, timeZone: 'Asia/Seoul' })
const log = (...a) => console.log(t(), ...a)

// ── 카톡 읽기 ──
const src = readFileSync(HOME + '/oneline-kakao-bridge/kread.mjs', 'utf8')
const pick = (n) => src.match(new RegExp(`const ${n} = '([^']+)'`))[1]
const KCLI = pick('KCLI'), DYLD = pick('DYLD'), KDB = pick('DB'), KEY = pick('KEY')
const kq = (sql) => new Promise((res, rej) => execFile(KCLI, ['query', sql, '--db', KDB, '--key', KEY], { env: { ...process.env, DYLD_LIBRARY_PATH: DYLD }, maxBuffer: 64 << 20, timeout: 45000 }, (e, so, se) => (e ? rej(new Error(String(e.killed ? 'kakaocli 시간 초과' : se || so || e.message).slice(0, 200))) : res(JSON.parse(so)))))
const WHO = `(SELECT COALESCE(NULLIF(u.friendNickName,''),NULLIF(u.nickName,''),NULLIF(u.displayName,''),'') FROM NTUser u WHERE u.userId=m.authorId LIMIT 1)`

// ── 상태(옮긴 logId · 지운 logId) ──
let st = { seen: [], deleted: [] }
if (existsSync(STATE)) try { st = { seen: [], deleted: [], ...JSON.parse(readFileSync(STATE, 'utf8')) } } catch {}
const seen = new Set(st.seen)
const deleted = new Set(st.deleted)
const save = () => { if (DRY) return; mkdirSync(DIR, { recursive: true }); writeFileSync(STATE, JSON.stringify({ seen: [...seen].slice(-5000), deleted: [...deleted].slice(-2000) })) }

// ── 운영 DB ──
let db = null
let who = null // 사람 → { id, login, name }
function dbUrl() {
  return new Promise((res, rej) => execFile(RAILWAY, ['variables', '--service', 'Postgres', '--kv'], { cwd: API_DIR, timeout: 30000, env: { ...process.env, PATH: `${HOME}/.nvm/versions/node/v20.20.2/bin:/usr/bin:/bin` } }, (e, so) => {
    const line = String(so || '').split('\n').find((l) => l.startsWith('DATABASE_PUBLIC_URL='))
    if (e || !line) return rej(new Error('railway 로 DB 주소를 못 받음'))
    res(line.slice('DATABASE_PUBLIC_URL='.length).trim())
  }))
}
async function connect() {
  if (db) return db
  const url = process.env.DATABASE_URL || (await dbUrl())
  const c = new Client({ connectionString: url, ssl: { rejectUnauthorized: false } })
  c.on('error', () => { db = null })
  await c.connect()
  db = c
  who = await loadWho(c)
  return c
}
async function loadWho(c) {
  const m = await c.query(`select id, login_id, nickname, exec_role from office.office_members where is_active and deleted_at is null`)
  const byRole = Object.fromEntries(m.rows.filter((x) => x.exec_role).map((x) => [x.exec_role, x]))
  const out = {}
  for (const [name, role] of Object.entries(MEMBER)) {
    const x = byRole[role]
    if (x) out[name] = { id: x.id, login: x.login_id, name: x.nickname }
  }
  return out
}
async function personOf(c, raw) {
  const name = NAME[raw] ?? (raw || '(알 수 없음)')
  if (who[name]) return who[name]
  const r = await c.query(`select md5('kakao-import:' || $1)::uuid as id`, [name])
  who[name] = { id: r.rows[0].id, login: `kakao:${name}`, name: OTHER[name] ?? name }
  return who[name]
}

// 카톡 글 → 앱 글(없으면 null = 옮기지 않음)
function bodyOf(type, message, attachment) {
  const msg = String(message ?? '').replace(/\r/g, '').trim()
  if (type === 0 || type >= 16384) return null // 알림 줄(들어옴·나감·가림) · 지워진 글
  if (type === 1 || type === 26) return msg || null
  if (type === 2) return '사진'
  if (type === 27) return msg || '사진'
  if (type === 3) return '동영상'
  if (type === 18) {
    let name = msg
    try { name = JSON.parse(attachment || '{}').name || msg } catch {}
    return `파일: ${name || '파일'}`
  }
  if (type === 12 || type === 20 || type === 25) return msg || '이모티콘'
  return msg || null
}
// 답장 원문 logId — JSON.parse 하면 19자리 숫자가 깨지므로 글자 그대로 뽑는다
const replySrc = (attachment) => String(attachment || '').match(/"src_logId"\s*:\s*"?(\d+)/)?.[1] ?? null

async function relayOnce() {
  const since = Math.max(START_AFTER, Math.floor(Date.now() / 1000) - WINDOW_SEC)
  const first = seen.size === 0
  const from = first ? START_AFTER : since // 처음엔 12/8 이관 뒤 전부
  const rows = await kq(`SELECT CAST(m.logId AS TEXT), m.type, m.sentAt, ${WHO}, m.message, m.attachment FROM NTChatMessage m
    WHERE m.chatId=${KAKAO_CHAT} AND m.sentAt > ${from} ORDER BY m.sentAt, m.logId`)
  const fresh = rows.filter((r) => !seen.has(r[0]))
  if (!fresh.length) return 0
  const plan = []
  for (const [logId, type, sentAt, raw, message, attachment] of fresh) {
    const body = bodyOf(Number(type), message, attachment)
    if (body == null) { seen.add(logId); continue }
    plan.push({ logId, type: Number(type), attachment, sentAt: Number(sentAt), raw, body: body.slice(0, 4000), reply: Number(type) === 26 ? replySrc(attachment) : null })
  }
  if (DRY) {
    const by = {}
    for (const p of plan) by[NAME[p.raw] ?? p.raw] = (by[NAME[p.raw] ?? p.raw] || 0) + 1
    const iso = (s) => new Date(s * 1000).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' })
    log(`[연습] 옮길 글 ${plan.length} (${plan.length ? iso(plan[0].sentAt) + ' ~ ' + iso(plan.at(-1).sentAt) : '-'}) · 답장 ${plan.filter((p) => p.reply).length}`)
    log('[연습] 보낸 사람', Object.entries(by).map(([k, v]) => `${k} ${v}`).join(' · '))
    const unknown = [...new Set(plan.map((p) => p.raw).filter((r) => !(r in NAME)))]
    if (unknown.length) log('[연습] 표에 없는 이름', unknown.join(', '))
    return plan.length
  }
  const c = await connect()
  let n = 0
  for (const p of plan) {
    const person = await personOf(c, p.raw)
    let replyId = null
    if (p.reply) {
      const r = await c.query(`select id from office.office_chat_messages where room_id = $1 and client_id = $2 and deleted_at is null limit 1`, [ROOM, 'kakao-' + p.reply])
      replyId = r.rows[0]?.id ?? null
    }
    // 사진 — 받아서 줄여 저장(못 받으면 글 그대로)
    const atts = await photosOf(c, p.logId, p.type, p.attachment, p.sentAt)
    const r = await c.query(`insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, ai_status, client_id, reply_to_id, created_at, updated_at, attachment)
        values ($1, $2, $3, $4, $5, 'free', 'default', 'skipped', $6, $7, to_timestamp($8), now(), $9::jsonb)
        on conflict (sender_id, client_id) where client_id is not null do nothing`,
      [ROOM, person.id, person.login, person.name, atts.length ? '' : p.body, 'kakao-' + p.logId, replyId, p.sentAt, atts[0] ? JSON.stringify(atts[0]) : null])
    n += r.rowCount
    if (r.rowCount) await insertExtraPhotos(c, person, p.logId, p.sentAt, atts)
    seen.add(p.logId)
  }
  // 첫 이어 붙이기(밀린 글)만 — 사내 계정 전원 이 방 읽음 = 지금(12/8 이관과 같이 '안 읽음 400'이 뜨지 않게). 그 뒤 새 글은 평소처럼 안 읽음.
  if (first && n) await c.query(`insert into office.office_chat_reads (room_id, member_id, last_read_at)
      select $1, id, now() from office.office_members where is_active and deleted_at is null
      on conflict (room_id, member_id) do update set last_read_at = greatest(office.office_chat_reads.last_read_at, now())`, [ROOM])
  save()
  return n
}

// ── 사진 ──
function photoSrcs(type, attachment) {
  let a = {}
  try { a = JSON.parse(attachment || '{}') } catch {}
  if (type === 2) return a.url ? [{ url: a.url, mt: a.mt }] : []
  if (type === 27) return (a.imageUrls || []).map((u, i) => ({ url: u, mt: (a.mtl || [])[i] }))
  return []
}
async function photoBytes(logId, i, src) {
  const pre = existsSync(MEDIA) ? readdirSync(MEDIA).find((f) => f.startsWith(`${logId}-${i}.`)) : null
  if (pre) return readFileSync(`${MEDIA}/${pre}`)
  const res = await fetch(src.url, { signal: AbortSignal.timeout(30000) })
  if (!res.ok) throw new Error(`사진 받기 ${res.status}`)
  return Buffer.from(await res.arrayBuffer())
}
/** 카톡 사진 글 → 사내 사진 붙임 목록(한 장이라도 못 받으면 그 장은 빼고, 다 못 받으면 빈 목록 = 글로) */
async function photosOf(c, logId, type, attachment, sentAt) {
  const out = []
  const srcs = photoSrcs(type, attachment)
  for (let i = 0; i < srcs.length; i++) {
    try {
      const buf = await photoBytes(logId, i, srcs[i])
      const gif = /gif/i.test(srcs[i].mt || '') && buf.length <= 8 << 20
      let data, w, h, mime
      if (gif) {
        const m = await sharp(buf).metadata()
        data = buf; w = m.width; h = m.pageHeight || m.height; mime = 'image/gif'
      } else {
        const r = await sharp(buf).rotate().resize({ width: 1600, height: 1600, fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 82, mozjpeg: true }).toBuffer({ resolveWithObject: true })
        data = r.data; w = r.info.width; h = r.info.height; mime = 'image/jpeg'
      }
      const month = new Date((sentAt + 9 * 3600) * 1000).toISOString().slice(0, 7)
      const name = `kakao-${logId}-${i + 1}.${gif ? 'gif' : 'jpg'}`
      const path = `office/${month}/${randomUUID()}/${name}`
      await c.query(`insert into office.office_files (path, mime, size, data) values ($1, $2, $3, $4)`, [path, mime, data.length, data])
      out.push({ path, name, size: data.length, mime, kind: 'image', w, h })
    } catch (e) {
      log(`사진 못 받음(${logId} ${i + 1}/${srcs.length}): ${e.message}`)
    }
  }
  return out
}
/** 묶음의 2장째부터 — 같은 사람 · 같은 시각(+n ms, 순서 유지) 사진 글 */
async function insertExtraPhotos(c, person, logId, sentAt, atts) {
  for (let i = 1; i < atts.length; i++) {
    await c.query(`insert into office.office_chat_messages (room_id, sender_id, sender_login, sender_name, body, category, category_source, ai_status, client_id, created_at, updated_at, attachment)
        values ($1, $2, $3, $4, '', 'free', 'default', 'skipped', $5, to_timestamp($6) + make_interval(secs => $7::double precision / 1000), now(), $8::jsonb)
        on conflict (sender_id, client_id) where client_id is not null do nothing`,
      [ROOM, person.id, person.login, person.name, `kakao-${logId}-${i + 1}`, sentAt, i, JSON.stringify(atts[i])])
  }
}
/** --photos: 이미 '사진' 글로 옮긴 것 중 지금 사진을 받을 수 있는 것에 붙이기 */
async function backfillPhotos() {
  const c = await connect()
  const rows = await kq(`SELECT CAST(m.logId AS TEXT), m.type, m.sentAt, ${WHO}, m.attachment FROM NTChatMessage m
    WHERE m.chatId=${KAKAO_CHAT} AND m.type IN (2, 27) AND m.sentAt > ${START_AFTER} ORDER BY m.sentAt, m.logId`)
  let done = 0, extra = 0
  for (const [logId, type, sentAt, raw, attachment] of rows) {
    const cur = await c.query(`select id, sender_id from office.office_chat_messages where room_id = $1 and client_id = $2 and attachment is null and deleted_at is null`, [ROOM, 'kakao-' + logId])
    if (!cur.rows[0]) continue
    const atts = await photosOf(c, logId, Number(type), attachment, Number(sentAt))
    if (!atts.length) continue
    await c.query(`update office.office_chat_messages set attachment = $2::jsonb, body = '', updated_at = now() where id = $1`, [cur.rows[0].id, JSON.stringify(atts[0])])
    await insertExtraPhotos(c, await personOf(c, raw), logId, Number(sentAt), atts)
    done++; extra += atts.length - 1
  }
  log(`사진 붙임 ${done}글 · 묶음 뒤 장 ${extra}`)
}

async function syncDeletes() {
  const rows = await kq(`SELECT CAST(m.logId AS TEXT) FROM NTChatMessage m WHERE m.chatId=${KAKAO_CHAT} AND m.type >= 16384 AND m.sentAt > ${Math.floor(Date.now() / 1000) - 3 * 86400}`)
  const todo = rows.map((r) => r[0]).filter((id) => seen.has(id) && !deleted.has(id))
  if (!todo.length || DRY) return 0
  const c = await connect()
  // 'kakao-<logId>' 와 묶음 사진 'kakao-<logId>-<n>' 함께(12/8 것 'kakao-20261208-…' 은 두 번째 칸이 8자리라 안 겹침)
  const r = await c.query(`update office.office_chat_messages set deleted_at = now(), updated_at = now() where room_id = $1 and client_id like 'kakao-%' and split_part(client_id, '-', 2) = any($2::text[]) and deleted_at is null`, [ROOM, todo])
  for (const id of todo) deleted.add(id)
  save()
  return r.rowCount
}

let lastDel = 0
let ticks = 0
async function tick() {
  try {
    const n = await relayOnce()
    if (n && !DRY) log(`옮김 ${n}`)
    if (Date.now() - lastDel > DELETE_EVERY_MS) {
      lastDel = Date.now()
      const d = await syncDeletes()
      if (d) log(`지움 ${d}(카톡에서 지운 글)`)
    }
  } catch (e) {
    log('차례 실패(다음 차례에 다시):', e.message)
    if (db) { db.end().catch(() => {}); db = null }
  }
  if (++ticks % 1200 === 0) log(`살아있음 (차례 ${ticks} · 옮긴 글 ${seen.size})`)
}

// 한 대만 — 앱(프리티풀 카톡 옮기기.app)이 다시 켜져도 이미 도는 것이 있으면 조용히 끝낸다
const LOCK = DIR + '/relay.pid'
if (!DRY && !ONCE && !PHOTOS) {
  try {
    const old = Number(readFileSync(LOCK, 'utf8'))
    if (old && old !== process.pid) { process.kill(old, 0); log(`이미 도는 중(pid ${old}) — 끝냄`); process.exit(0) }
  } catch {}
  writeFileSync(LOCK, String(process.pid))
}
log(`시작 ${DRY ? '[연습]' : ''} · 카톡 ${KAKAO_CHAT} → 사내 방 · 기억한 글 ${seen.size}`)
// 앱(do shell script)은 0 이 아닌 끝을 오류 창으로 띄운다 — 끄기·뜻밖의 오류도 0 으로 끝내고 다시 켜기는 LaunchAgent 가 한다
for (const sig of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(sig, () => process.exit(0))
process.on('uncaughtException', (e) => { log('뜻밖의 오류로 끝냄:', e?.message); process.exit(0) })
process.on('unhandledRejection', (e) => { log('뜻밖의 오류로 끝냄:', e?.message ?? e); process.exit(0) })
if (PHOTOS) { await backfillPhotos(); if (db) await db.end(); process.exit(0) }
if (DRY || ONCE) { await tick(); if (db) await db.end(); process.exit(0) }
for (;;) { await tick(); await new Promise((r) => setTimeout(r, POLL_MS)) }
