// PC 프로그램 시험용 가짜 서버 — 진짜 계정·DB·구글을 안 쓴다. 사람·방·글·사진 전부 지어낸 것.
//   node apps/desktop/dev/mock.mjs            (47920)
//   NEXT_PUBLIC_API_URL=http://127.0.0.1:47920 npx next dev -p 3350      ← 웹은 이 서버를 보게
//   새 글 넣기: curl -X POST http://127.0.0.1:47920/__say -d '{"room":"1111…","from":"u-cto","body":"글"}'
import http from 'node:http';

const PORT = 47920, WEB = process.env.WEB || 'http://localhost:3350';
const now = () => new Date().toISOString();
const day = (n = 0) => { const d = new Date(Date.now() + 9 * 3600e3 + n * 86400e3); return d.toISOString().slice(0, 10); };
const at = (hm, n = 0) => new Date(`${day(n)}T${hm}:00+09:00`).toISOString();

const people = [['u-ceo', '김견본', 'CEO'], ['u-coo', '박시험', 'COO'], ['u-cso', '최샘플', 'CSO'], ['u-cto', '한데모', 'CTO'], ['u-cmo', '이예시', 'CMO'], ['u-cpo', '정가상', 'CPO'], ['u-hq', '오보기', '본부장']]
  .map(([id, name, role]) => ({ id, login: `${id.slice(2)}@example.com`, name, role }));
const who = Object.fromEntries(people.map((p) => [p.id, p]));
const members = people.map(({ id, login, name }) => ({ id, login, name }));
const TOKEN = { 'mock-coo': 'u-coo', 'mock-cto': 'u-cto' };
const user = (id) => ({ id, role: id === 'u-coo' ? 'admin' : 'user', name: who[id].name, phone: null, email: who[id].login, profileImageUrl: null, referralCode: 'MOCK', isActive: true, createdAt: at('09:00', -30) });

// ── 방과 글 ──
const R = { main: '11111111-1111-4111-8111-111111111111', board: '22222222-2222-4222-8222-222222222222', tf: '33333333-3333-4333-8333-333333333333', memo: '44444444-4444-4444-8444-444444444444', dm: '55555555-5555-4555-8555-555555555555' };
let seq = 0;
const make = (room, from, body, extra = {}) => {
  const s = who[from] || { id: from, login: from, name: '워크스페이스' }, t = extra.created_at || now();
  return { id: `aaaaaaaa-0000-4000-8000-${String(++seq).padStart(12, '0')}`, room_id: room, sender_id: s.id, sender_login: s.login, sender_name: s.name, body, category: 'free', category_source: 'rule', attachment: null, attachment_url: null, image_summary: null, ai_status: 'done', created_at: t, updated_at: t, client_id: null, reply_to: null, reactions: {}, mentions: [], ...extra };
};
const photo = (n) => ({ attachment: { path: `p/${n}.svg`, name: `견본사진_${n}.svg`, size: 820_000, mime: 'image/svg+xml', kind: 'image', w: 1600, h: 1100 }, attachment_url: `${WEB}/uploads/pic-${n}.svg` });
const log = {
  [R.main]: [
    make(R.main, 'u-ceo', '오늘 오후 2시 회의실에서 만나요. 새 화면은 직접 보여 드릴게요', { created_at: at('09:02', -1), category: 'meeting' }),
    make(R.main, 'u-cto', '네, 보여 드릴 화면 준비 끝났습니다 👍', { created_at: at('09:05', -1), reactions: { '👍': ['u-ceo', 'u-coo'] } }),
    make(R.main, 'u-coo', '1월 일정표를 워크스페이스에 올려 뒀어요. 빈칸이 보이면 바로 채워 주세요', { created_at: at('09:40', -1) }),
    make(R.main, 'ws-bot', `이예시님이 사진 12장 · 영상 1개를 올렸어요\nCOO › 견본 사진첩 › 12월\n${WEB}/chat?office=workspace&ws_m=s5&ws_f=mf1&ws_t=t1`, { created_at: at('10:12', -1) }),
    make(R.main, 'u-cso', '', { created_at: at('11:20', -1), ...photo(1) }),
    make(R.main, 'u-cso', '견본 회의실 사진이에요. 다음 주부터 쓸 수 있대요', { created_at: at('11:20', -1) }),
    make(R.main, 'u-cmo', '새해 안내문 시안은 오늘 안에 올릴게요', { created_at: at('13:05', -1) }),
    make(R.main, 'u-coo', '넵 캘린더에도 넣어 둘게요 🙌', { created_at: at('14:28', -1) }),
  ],
  [R.board]: [make(R.board, 'u-ceo', '목요일 회의 안건 정리했습니다', { created_at: at('08:30', -1), category: 'notice' })],
  [R.tf]: [make(R.tf, 'u-cso', '', { created_at: at('12:10', -1), ...photo(2) })],
  [R.memo]: [make(R.memo, 'u-coo', '견적 세 곳 비교하기', { created_at: at('07:50', -1) })],
  [R.dm]: [make(R.dm, 'u-cto', '화면 시안 보내 드렸어요. 확인 부탁드려요', { created_at: at('10:45', -1) })],
};
const room = (id, name, n, extra = {}) => ({ id, name, is_default: id === R.main, is_memo: false, member_count: n, unread: 0, mention_unread: 0, favorite: false, muted: false, created_at: at('10:00', -20), created_by_name: '한데모', rev: 'r1', ...extra });
const base = [room(R.main, '프리티풀 사내', 7, { favorite: true }), room(R.board, '이사진 회의', 6), room(R.dm, '한데모', 2, { is_dm: true, dm_peer: members[3] }), room(R.tf, '견본 제휴 TF', 4), room(R.memo, '나와의 채팅', 1, { is_memo: true })];
const read = {}, pref = {};
const started = now();
const roomsOf = (uid) => base.map((r) => {
  const ms = log[r.id] || [], last = ms.at(-1), k = `${uid}:${r.id}`, since = read[k] || started;
  const fresh = ms.filter((x) => x.sender_id !== uid && x.created_at > since);
  return { ...r, ...pref[k], unread: fresh.length + (read[k] || r.id !== R.dm ? 0 : 1), mention_unread: fresh.filter((x) => x.mentions.includes(uid)).length, last: last ? { body: last.attachment ? '' : last.body.split('\n')[0], kind: last.attachment?.kind || 'text', sender_name: last.sender_name, at: last.created_at } : null };
}).filter((r) => !r.left).sort((a, b) => (b.last?.at || '').localeCompare(a.last?.at || ''));

// ── 캘린더 · 워크스페이스 ──
const event = (id, title, n, extra = {}) => ({ id, title, note: null, kind: 'manual', start_date: day(n), end_date: day(n), start_time: null, end_time: null, approximate: false, source: 'manual', source_message_id: null, created_by_login: null, created_at: now(), updated_at: now(), item_type: 'event', done: false, done_dates: [], location: null, attendees: [], remind_minutes: null, repeat: 'none', category: null, color: null, ...extra });
const events = [
  event('e1', '새 화면 보기', 0, { kind: 'meeting', category: 'meeting', start_time: '14:00', end_time: '15:00', location: '견본 회의실' }),
  event('e2', '견적 세 곳 비교', 0, { item_type: 'todo' }),
  event('e3', '주간 회의', 1, { kind: 'meeting', category: 'meeting', start_time: '09:30', end_time: '10:30' }),
  event('e4', '안내문 올리기', 3, { color: '#03A66A' }), event('e5', '견본 행사', 6, { end_date: day(8), color: '#E8830C' }), event('e6', '정산 확인', -4, { item_type: 'todo', done: true }),
];
const file = { id: 'f-coo-1', title: 'COO 업무 관리', url: 'https://example.com/f-coo-1', role: 'COO', folder: 'COO › 견본', updated_at: now(), fetched_at: now(), error: null };
const sheet = {
  name: '업무', header_row: 1, headers: ['업무명', '담당자', '상태', '우선순위', '마감일', '메모'], kinds: { 0: 'title', 1: 'owner', 2: 'status', 3: 'priority', 4: 'date', 5: 'notes' }, formulas: [], statuses: ['진행 중', '확인 필요', '대기', '완료'],
  rows: [['계약서 견본 검토', '박시험', '진행 중', '높음', -3, '의견 반영 필요'], ['교육 자료 확정', '박시험', '확인 필요', '긴급', 0, ''], ['1월 일정표 만들기', '박시험', '진행 중', '높음', 4, ''], ['안내 문서 정리', '한데모', '대기', '보통', 9, ''], ['지난달 서류 정리', '박시험', '완료', '낮음', -10, '']]
    .map((c, i) => ({ r: i + 2, cells: c.map((v) => (typeof v === 'number' ? day(v).split('-').map(Number).join('. ') : v)), d: { 4: day(c[4]) } })),
};
const refOf = (row) => ({ file_id: file.id, file_title: file.title, role: 'COO', sheet: sheet.name, r: row.r, title: row.cells[0], date: row.d[4], end_date: null, time: null, status: row.cells[2], owner: row.cells[1], location: null, notes: row.cells[5] || null });

const files = new Map();
const office = (uid, b) => {
  const me = who[uid], mine = roomsOf(uid), k = `${uid}:${b.room_id}`;
  switch (b.action) {
    case 'office_me': return { ok: true, member: true, me: { id: uid, login_id: me.login, nickname: me.name, is_root: false, perms: { chat: true, calendar: true }, exec_role: me.role } };
    case 'rooms': return { ok: true, rooms: mine, members, features: { v2: true, dm: true } };
    case 'room': {
      const r = mine.find((x) => x.id === b.room_id);
      if (!r) return { ok: false, code: 'NO_ROOM', __status: 404 };
      return { ok: true, room: { ...r, notice: null, members: r.is_dm ? members.filter((x) => x.id === uid || x.id === r.dm_peer.id) : members.slice(0, r.member_count), reads: Object.fromEntries(members.map((x) => [x.id, x.id === uid ? read[k] || started : now()])), prefs: { muted: !!r.muted, favorite: !!r.favorite, input_locked: false, wallpaper: null, bookmarks: [] }, data_bytes: 18_400_000, first_at: at('10:00', -20), can_delete: false, can_rename: true } };
    }
    case 'list': {
      const ms = log[b.room_id] || [];
      if (b.mark_read) read[k] = now();
      const out = b.after ? ms.filter((x) => x.updated_at > b.after) : ms;
      return { ok: true, messages: out, issues: [], cursor: out.at(-1)?.updated_at ?? b.after ?? null, has_more: false, room_rev: 'r1', features: { v2: true }, reads: {} };
    }
    case 'send': {
      const a = b.attachment || null, to = (log[b.room_id] || []).find((x) => x.id === b.reply_to_id);
      const m = make(b.room_id, uid, b.text || '', { client_id: b.client_id, category: b.category || 'free', category_source: b.category_source || 'auto', mentions: b.mentions || [], attachment: a, attachment_url: a ? (a.kind === 'gif' ? a.url : `http://127.0.0.1:${PORT}/files/${a.path}`) : null, reply_to: to ? { id: to.id, sender_id: to.sender_id, sender_name: to.sender_name, body: to.body, kind: 'text' } : null });
      (log[b.room_id] ||= []).push(m);
      return { ok: true, message: m };
    }
    case 'upload_url': { const path = `up-${files.size + 1}`; files.set(path, { name: b.name, mime: b.mime, data: null }); return { ok: true, path, token: 't', signedUrl: `http://127.0.0.1:${PORT}/files/${path}` }; }
    case 'file_url': { const x = Object.values(log).flat().find((y) => y.id === b.id); return x?.attachment ? { ok: true, url: x.attachment_url + (b.inline || b.mode ? '' : '?download=1'), inline_url: x.attachment_url, download_url: x.attachment_url + '?download=1', inline_safe: true, name: x.attachment.name, mime: x.attachment.mime, size: x.attachment.size, kind: x.attachment.kind } : { ok: false, error: '없는 파일이에요' }; }
    case 'read': read[k] = now(); return { ok: true };
    case 'prefs': { const p = (pref[k] ||= {}); for (const f of ['favorite', 'muted']) if (typeof b[f] === 'boolean') p[f] = b[f]; if (b.left) p.left = true; return { ok: true, prefs: { muted: !!p.muted, favorite: !!p.favorite, input_locked: false, wallpaper: null, bookmarks: [] } }; }
    case 'locate': { const x = Object.values(log).flat().find((y) => y.id === b.id); return x ? { ok: true, room_id: x.room_id, at: x.created_at } : { ok: false, code: 'NO_MESSAGE' }; }
    case 'dm_open': case 'room_create': {
      const peer = members.find((x) => x.id === b.member_id), has = peer && base.find((r) => r.dm_peer?.id === peer.id);
      if (has) return { ok: true, room_id: has.id };
      const id = `66666666-6666-4666-8666-${String(base.length).padStart(12, '0')}`;
      base.push(room(id, peer ? peer.name : b.name, peer ? 2 : 7, peer ? { is_dm: true, dm_peer: peer } : {}));
      return { ok: true, room_id: id };
    }
    case 'search': return { ok: true, hits: (log[b.room_id] || []).filter((x) => x.body.toLowerCase().includes(String(b.q || '').toLowerCase())).reverse().map((x) => ({ id: x.id, at: x.created_at })) };
    case 'react': { const x = Object.values(log).flat().find((y) => y.id === b.id); if (!x) return { ok: false }; const l = x.reactions[b.emoji] || []; x.reactions = { ...x.reactions, [b.emoji]: l.includes(uid) ? l.filter((i) => i !== uid) : [...l, uid] }; x.updated_at = now(); return { ok: true, reactions: x.reactions }; }
    case 'suggest': return { ok: true, category: 'free', source: 'rule' };
    case 'bookmark': return { ok: true, bookmarks: b.on ? [b.id] : [] };
    case 'days': return { ok: true, days: [] };
    case 'bookmarks': case 'scheduled': return { ok: true, items: [], messages: [] };
    case 'media': return { ok: true, items: (log[b.room_id] || []).filter((m) => m.attachment?.kind === (b.kind || 'image')) };
    case 'issues': return { ok: true, issues: [] };
    case 'events': return { ok: true, events };
    case 'event_search': return { ok: true, events: [] };
    case 'ws_home': return { ok: true, me: { exec_role: me.role, name: me.name, can_all: false, can_setup: false }, bridge: { connected: true, email: 'work@example.com', checked_at: now(), error: null }, roles: ['CEO', 'COO', 'CSO', 'CTO', 'CMO', 'CPO', 'CFO', '본부장'].map((r) => ({ role: r, names: people.filter((p) => p.role === r).map((p) => p.name), files: r === 'COO' ? 1 : 0, can_view: r === me.role })) };
    case 'ws_role': { const rows = b.role === 'COO' ? sheet.rows.filter((r) => r.cells[2] !== '완료').map(refOf) : []; return { ok: true, role: b.role, names: people.filter((p) => p.role === b.role).map((p) => p.name), sources: [], files: b.role === 'COO' ? [file] : [], upcoming: rows.filter((x) => x.date >= day()), assigned: [], overdue: rows.filter((x) => x.date < day()) }; }
    case 'ws_file': return { ok: true, file, sheets: [{ ...sheet, can_edit: true }] };
    case 'ws_cal_targets': return { ok: true, targets: [] };
    case 'ws_media': return { ok: true, role: b.role, albums: [] };
    default: return { ok: false, code: 'UNKNOWN', error: `가짜 서버에 없는 일: ${b.action}` };
  }
};

/** 코드로 그린 견본 사진(사람 없음) */
const pic = (n) => `<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="1100" viewBox="0 0 1600 1100"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop stop-color="${n % 2 ? '#BFD9FF' : '#FFE1C2'}"/><stop offset="1" stop-color="${n % 2 ? '#7FB2FF' : '#FFB070'}"/></linearGradient></defs><rect width="1600" height="1100" fill="url(#g)"/><circle cx="1250" cy="280" r="120" fill="#fff" opacity=".7"/><path d="M0 1100V800l380-300 330 260 270-210 620 420v130z" fill="#fff" opacity=".55"/></svg>`;

http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    const url = new URL(req.url, 'http://x'), p = url.pathname, data = Buffer.concat(chunks);
    const uid = TOKEN[(req.headers.authorization || '').replace('Bearer ', '')];
    const send = (code, body, type = 'application/json; charset=utf-8', more = {}) => { res.writeHead(code, { 'content-type': type, ...more }); res.end(type.startsWith('application/json') ? JSON.stringify(body) : body); };
    const json = () => { try { return JSON.parse(data.toString('utf8') || '{}'); } catch { return {}; } };
    if (p === '/__say') { const b = json(), m = make(b.room, b.from, b.body, { mentions: b.mentions || [] }); (log[b.room] ||= []).push(m); console.log('새 글', b.body); return send(200, m); }
    const img = /^\/uploads\/pic-(\d+)\.svg$/.exec(p);
    if (img) return send(200, pic(+img[1]), 'image/svg+xml', url.searchParams.get('download') ? { 'content-disposition': `attachment; filename*=UTF-8''${encodeURIComponent(`견본사진_${img[1]}.svg`)}` } : {});
    if (p.startsWith('/files/')) {
      const cors = { 'access-control-allow-origin': '*', 'access-control-allow-methods': '*', 'access-control-allow-headers': '*' }, f = files.get(p.slice(7));
      if (req.method === 'OPTIONS') return send(204, '', 'text/plain', cors);
      if (!f) return send(404, '', 'text/plain', cors);
      if (req.method === 'PUT') { f.data = data; console.log('올림', f.name, data.length); return send(200, '', 'text/plain', cors); }
      return send(200, f.data, f.mime || 'application/octet-stream', { ...cors, ...(url.searchParams.get('download') ? { 'content-disposition': `attachment; filename*=UTF-8''${encodeURIComponent(f.name)}` } : {}) });
    }
    if (p === '/api/v1/auth/refresh') { const t = json().refreshToken; return TOKEN[t] ? send(200, { tokens: { accessToken: t, refreshToken: t } }) : send(401, { message: '로그인이 필요해요' }); }
    if (['/api/v1/users/profile', '/api/v1/users/me', '/api/v1/auth/me'].includes(p)) return uid ? send(200, user(uid)) : send(401, { message: '로그인이 필요해요' });
    if (p === '/api/v1/office-chat' && req.method === 'POST') {
      if (!uid) return send(401, { message: '로그인이 필요해요' });
      const b = json(), out = office(uid, b), code = out.__status || 200;
      delete out.__status;
      if (!['rooms', 'list'].includes(b.action)) console.log('사내', b.action, out.ok ? 'ok' : out.code || out.error);
      return setTimeout(() => send(code, out), 60);
    }
    if (p.startsWith('/api/v1/chat')) return send(200, []);
    return send(404, { message: '가짜 서버에 없는 주소예요' });
  });
}).listen(PORT, '127.0.0.1', () => console.log(`가짜 서버 ${PORT}`));
