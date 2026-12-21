/**
 * 사내 워크스페이스 구글 '다리'(261221) — 업무용 구글 계정에 붙이는 Apps Script 웹 앱 코드 + 서버에서 부르는 법.
 *  · 사람이 script.google.com 에 붙여 넣고 '웹 앱(실행: 나 · 액세스: 모든 사용자)'으로 배포 → 그 주소를 앱 설정에 넣는다.
 *  · 다리는 그 계정 권한으로 드라이브 구글 시트를 읽고(표시 값 · 날짜 · 수식 칸) 고친다. 모든 요청은 비밀값이 맞아야.
 *  · 비밀값은 코드에 없다(사람·AI 가 비밀을 옮겨 붙이지 않게) — 배포 뒤 서버가 처음 연결할 때 'claim' 으로 다리가 만든 값을 한 번 받아 간다.
 *    그 뒤 claim 은 막힌다(CLAIMED). 다시 연결하려면 스크립트 편집기에서 resetLink_ 를 한 번 실행.
 *  · 고치기는 '고치기 전 값(expect)'이 지금 시트와 같을 때만 — 누가 먼저 고쳤으면 CONFLICT 로 지금 줄을 돌려준다.
 *  · 수식 칸은 고치지 않는다(FORMULA) · '=' 로 시작하는 글은 글자로 넣는다(수식 끼워 넣기 막기).
 */

/** Apps Script 코드(비밀값 없음 — 누구에게 보여도 된다) */
export function bridgeScript(): string {
  return `/**
 * 프리티풀 사내 워크스페이스 다리 — 이 구글 계정 드라이브의 구글 시트를 프리티풀 사내 앱이 보고 고칠 수 있게 합니다.
 * 배포: 오른쪽 위 [배포] › [새 배포] › 유형 '웹 앱' › 실행: 나 · 액세스 권한: 모든 사용자 › [배포] → 권한 승인 → 웹 앱 주소 복사.
 * 비밀값은 프리티풀 서버가 처음 연결할 때 한 번 받아 갑니다(코드에 없음). 다시 연결하려면 resetLink_ 를 한 번 실행하세요.
 */
const MAX_ROWS = 1500, MAX_COLS = 30, MAX_SHEETS = 12;

function doPost(e) {
  var req;
  try { req = JSON.parse(e.postData.contents); } catch (x) { return out_({ ok: false, error: 'BAD_JSON' }); }
  if (!req) return out_({ ok: false, error: 'BAD_JSON' });
  var props = PropertiesService.getScriptProperties();
  if (req.op === 'claim') return out_(claim_(props));
  var secret = props.getProperty('FT_SECRET');
  if (!secret) return out_({ ok: false, error: 'NOT_CLAIMED' });
  if (req.secret !== secret) return out_({ ok: false, error: 'FORBIDDEN' });
  try { return out_(handle_(req)); } catch (x) { return out_({ ok: false, error: String((x && x.message) || x).slice(0, 300) }); }
}
/** 처음 한 번만 — 비밀값을 만들어 서버에 준다 */
function claim_(props) {
  var lock = LockService.getScriptLock(); lock.waitLock(15000);
  try {
    if (props.getProperty('FT_SECRET')) return { ok: false, error: 'CLAIMED' };
    var secret = (Utilities.getUuid() + Utilities.getUuid()).replace(/-/g, '');
    props.setProperty('FT_SECRET', secret);
    return { ok: true, secret: secret, email: Session.getEffectiveUser().getEmail() };
  } finally { lock.releaseLock(); }
}
/** 다시 연결할 때 편집기에서 한 번 실행(서버가 받아 간 비밀값을 지움) */
function resetLink_() { PropertiesService.getScriptProperties().deleteProperty('FT_SECRET'); }
function doGet() { return out_({ ok: true, app: 'freetiful-workspace' }); }
function out_(o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); }

function handle_(req) {
  switch (req.op) {
    case 'ping': return { ok: true, email: Session.getEffectiveUser().getEmail(), tz: Session.getScriptTimeZone() };
    case 'file': return file_(req.id);
    case 'list': return list_(req.folderId);
    case 'sheets_in': return sheetsIn_(req.folderId, Math.min(Number(req.depth) || 3, 4));
    case 'meta': return meta_(req.ids || []);
    case 'read': return read_(req.id);
    case 'write': return write_(req);
    case 'append': return append_(req);
    case 'delete': return delete_(req);
    case 'token': return { ok: true, token: ScriptApp.getOAuthToken() };
  }
  return { ok: false, error: 'UNKNOWN_OP' };
}

function kindOf_(mime) {
  if (mime === MimeType.FOLDER) return 'folder';
  if (mime === MimeType.GOOGLE_SHEETS) return 'sheet';
  if (mime === MimeType.MICROSOFT_EXCEL || mime === MimeType.MICROSOFT_EXCEL_LEGACY || String(mime).indexOf('spreadsheetml') >= 0) return 'excel';
  return 'other';
}
var SHORTCUT = 'application/vnd.google-apps.shortcut';
/** 바로가기면 원본으로 — { f } 파일 · { folder } 폴더 · null = 휴지통·못 엶 */
function target_(f) {
  if (f.isTrashed()) return null;
  if (f.getMimeType() !== SHORTCUT) return { f: f };
  try {
    var id = f.getTargetId();
    if (f.getTargetMimeType() === MimeType.FOLDER) { var fo = DriveApp.getFolderById(id); return fo.isTrashed() ? null : { folder: fo }; }
    var t = DriveApp.getFileById(id);
    return t.isTrashed() ? null : { f: t };
  } catch (x) { return null; }
}
function file_(id) {
  var t;
  try { t = target_(DriveApp.getFileById(id)); } catch (x) { t = null; }
  if (!t) { try { var fo = DriveApp.getFolderById(id); if (!fo.isTrashed()) t = { folder: fo }; } catch (y) { t = null; } }
  if (!t) throw new Error('NOT_FOUND');
  return { ok: true, file: t.folder ? folderInfo_(t.folder) : info_(t.f, null) };
}
function info_(f, folder) {
  return { id: f.getId(), title: f.getName(), kind: kindOf_(f.getMimeType()), url: f.getUrl(), updated: f.getLastUpdated().toISOString(), folder: folder };
}
function folderInfo_(f) {
  return { id: f.getId(), title: f.getName(), kind: 'folder', url: f.getUrl(), updated: f.getLastUpdated().toISOString(), folder: null };
}

function list_(folderId) {
  var folder = folderId ? DriveApp.getFolderById(folderId) : DriveApp.getRootFolder();
  var items = [];
  var fs = folder.getFolders();
  while (fs.hasNext() && items.length < 300) { var fo = fs.next(); if (!fo.isTrashed()) items.push(folderInfo_(fo)); }
  var files = folder.getFiles(), seen = {};
  while (files.hasNext() && items.length < 600) {
    var t = target_(files.next());
    if (!t) continue;
    var it = t.folder ? folderInfo_(t.folder) : info_(t.f, null);
    if (seen[it.id]) continue;
    seen[it.id] = 1; items.push(it);
  }
  return { ok: true, folder: { id: folder.getId(), title: folder.getName(), url: folder.getUrl() }, items: items };
}

function sheetsIn_(folderId, depth) {
  var out = [], seen = {}, walked = {};
  var add = function (f, path) { if (!seen[f.getId()]) { seen[f.getId()] = 1; out.push(info_(f, path || null)); } };
  var walk = function (folder, path, d) {
    if (walked[folder.getId()]) return;
    walked[folder.getId()] = 1;
    var files = folder.getFilesByType(MimeType.GOOGLE_SHEETS);
    while (files.hasNext() && out.length < 200) { var fi = files.next(); if (!fi.isTrashed()) add(fi, path); }
    // 바로가기 — 원본이 시트면 넣고, 폴더면 안으로(한 번씩만)
    var subFolders = [];
    var links = folder.getFilesByType(SHORTCUT);
    while (links.hasNext() && out.length < 200) {
      var t = target_(links.next());
      if (!t) continue;
      if (t.folder) subFolders.push(t.folder);
      else if (t.f.getMimeType() === MimeType.GOOGLE_SHEETS) add(t.f, path);
    }
    if (d <= 1) return;
    var subs = folder.getFolders();
    while (subs.hasNext()) { var s = subs.next(); if (!s.isTrashed()) subFolders.push(s); }
    for (var i = 0; i < subFolders.length && out.length < 200; i++) walk(subFolders[i], path ? path + ' › ' + subFolders[i].getName() : subFolders[i].getName(), d - 1);
  };
  var root = DriveApp.getFolderById(folderId);
  walk(root, '', depth);
  return { ok: true, folder: { id: root.getId(), title: root.getName(), url: root.getUrl() }, files: out };
}

function meta_(ids) {
  var files = [];
  for (var i = 0; i < ids.length && i < 200; i++) {
    try { var f = DriveApp.getFileById(ids[i]); files.push({ id: ids[i], title: f.getName(), updated: f.getLastUpdated().toISOString(), trashed: f.isTrashed() }); }
    catch (x) { files.push({ id: ids[i], error: 'NOT_FOUND' }); }
  }
  return { ok: true, files: files };
}

var ARR_RE = /^=\\s*(\\{|ARRAYFORMULA|QUERY|FILTER|SORT|SORTN|UNIQUE|IMPORTRANGE|FLATTEN|MAP|BYROW|BYCOL|MAKEARRAY|SEQUENCE|TRANSPOSE|SPLIT)/i;
function read_(id) {
  var updated = DriveApp.getFileById(id).getLastUpdated().toISOString();
  var ss = SpreadsheetApp.openById(id);
  var tz = ss.getSpreadsheetTimeZone();
  var sheets = [];
  var all = ss.getSheets();
  for (var i = 0; i < all.length && sheets.length < MAX_SHEETS; i++) {
    var sh = all[i];
    if (sh.isSheetHidden()) continue;
    var lastRow = sh.getLastRow(), lastCol = sh.getLastColumn();
    var rows = Math.min(lastRow, MAX_ROWS), cols = Math.min(lastCol, MAX_COLS);
    var one = { name: sh.getName(), rows: lastRow, cols: lastCol, display: [], dates: {}, formulas: [] };
    if (rows > 0 && cols > 0) {
      var rng = sh.getRange(1, 1, rows, cols);
      one.display = rng.getDisplayValues();
      var values = rng.getValues(), fx = rng.getFormulas();
      var spill = {};
      for (var r = 0; r < rows; r++) for (var c = 0; c < cols; c++) {
        var v = values[r][c];
        if (v instanceof Date) one.dates[r + ',' + c] = Utilities.formatDate(v, tz, "yyyy-MM-dd'T'HH:mm");
        if (fx[r][c]) { one.formulas.push((r + 1) + ',' + c); if (ARR_RE.test(fx[r][c]) && spill[c] == null) spill[c] = r; }
        else if (spill[c] != null && r > spill[c]) one.formulas.push((r + 1) + ',' + c);
      }
    }
    sheets.push(one);
  }
  return { ok: true, id: id, title: ss.getName(), url: ss.getUrl(), updated: updated, tz: tz, sheets: sheets };
}

function sheet_(req) {
  var sh = SpreadsheetApp.openById(req.id).getSheetByName(req.sheet);
  if (!sh) throw new Error('NO_SHEET');
  return sh;
}
function rowOut_(sh, r) {
  var cols = Math.min(Math.max(sh.getLastColumn(), 1), MAX_COLS);
  var rng = sh.getRange(r, 1, 1, cols);
  var disp = rng.getDisplayValues()[0], vals = rng.getValues()[0];
  var tz = sh.getParent().getSpreadsheetTimeZone(), dates = {};
  for (var c = 0; c < cols; c++) if (vals[c] instanceof Date) dates[c] = Utilities.formatDate(vals[c], tz, "yyyy-MM-dd'T'HH:mm");
  return { r: r, cells: disp, dates: dates };
}
function put_(cell, v) {
  var s = String(v == null ? '' : v);
  var num = /^[-+]?[₩$]?\\s?(\\d{1,3}(,\\d{3})+|\\d*)(\\.\\d+)?%?$/.test(s) && /\\d/.test(s);
  if (/^[=+\\-@]/.test(s) && !num) s = "'" + s;
  cell.setValue(s);
}
function spilled_(sh, r, c) {
  if (r <= 1) return false;
  var fx = sh.getRange(1, c, r - 1, 1).getFormulas();
  for (var i = 0; i < fx.length; i++) if (ARR_RE.test(fx[i][0])) return true;
  return false;
}
function write_(req) {
  var lock = LockService.getScriptLock(); lock.waitLock(15000);
  try {
    var sh = sheet_(req), r = Number(req.row);
    if (!(r >= 1)) throw new Error('BAD_ROW');
    var cells = req.cells || [], guard = req.guard || [];
    if (r > sh.getLastRow()) return { ok: false, error: 'CONFLICT', row: { r: r, cells: [], dates: {} } };
    for (var g = 0; g < guard.length; g++) {
      if (sh.getRange(r, Number(guard[g].c) + 1).getDisplayValue() !== String(guard[g].expect == null ? '' : guard[g].expect)) return { ok: false, error: 'CONFLICT', row: rowOut_(sh, r) };
    }
    for (var i = 0; i < cells.length; i++) {
      var cell = sh.getRange(r, Number(cells[i].c) + 1);
      if (cell.getFormula() || spilled_(sh, r, Number(cells[i].c) + 1)) return { ok: false, error: 'FORMULA', row: rowOut_(sh, r) };
      if (cell.getDisplayValue() !== String(cells[i].expect == null ? '' : cells[i].expect)) return { ok: false, error: 'CONFLICT', row: rowOut_(sh, r) };
    }
    for (var j = 0; j < cells.length; j++) put_(sh.getRange(r, Number(cells[j].c) + 1), cells[j].v);
    SpreadsheetApp.flush();
    return { ok: true, row: rowOut_(sh, r) };
  } finally { lock.releaseLock(); }
}
function append_(req) {
  var lock = LockService.getScriptLock(); lock.waitLock(15000);
  try {
    var sh = sheet_(req), r = sh.getLastRow() + 1, cells = req.cells || [];
    if (r > sh.getMaxRows()) sh.insertRowsAfter(sh.getMaxRows(), 1);
    for (var i = 0; i < cells.length; i++) put_(sh.getRange(r, Number(cells[i].c) + 1), cells[i].v);
    SpreadsheetApp.flush();
    return { ok: true, row: rowOut_(sh, r) };
  } finally { lock.releaseLock(); }
}
function delete_(req) {
  var lock = LockService.getScriptLock(); lock.waitLock(15000);
  try {
    var sh = sheet_(req), r = Number(req.row);
    var now = rowOut_(sh, r), expect = req.expect || [];
    for (var c = 0; c < Math.max(now.cells.length, expect.length); c++) {
      if (String(now.cells[c] == null ? '' : now.cells[c]) !== String(expect[c] == null ? '' : expect[c])) return { ok: false, error: 'CONFLICT', row: now };
    }
    sh.deleteRow(r);
    return { ok: true };
  } finally { lock.releaseLock(); }
}
`
}

export type BridgeSettings = { url: string; secret: string }

export class BridgeError extends Error {
  constructor(public code: string, message: string) { super(message) }
}

/** 다리 부르기 — Apps Script 는 POST 를 302 로 넘겨 googleusercontent 에서 답한다(fetch 가 따라간다) */
export async function callBridge<T extends Record<string, unknown>>(st: BridgeSettings, op: string, args: Record<string, unknown> = {}, ms = 40_000): Promise<T> {
  const ctl = new AbortController()
  const timer = setTimeout(() => ctl.abort(), ms)
  let text = ''
  try {
    const res = await fetch(st.url, {
      method: 'POST',
      headers: { 'Content-Type': 'text/plain;charset=utf-8' },
      body: JSON.stringify({ ...args, secret: st.secret, op }),
      redirect: 'follow',
      signal: ctl.signal,
    })
    text = await res.text()
  } catch (e) {
    throw new BridgeError((e as Error)?.name === 'AbortError' ? 'BRIDGE_TIMEOUT' : 'BRIDGE_DOWN', (e as Error)?.name === 'AbortError' ? '구글 응답이 늦어요 — 잠시 뒤 다시' : '구글 다리에 닿지 못했어요')
  } finally {
    clearTimeout(timer)
  }
  let j: Record<string, unknown> | null = null
  try { j = JSON.parse(text) } catch { j = null }
  if (!j || typeof j !== 'object') {
    // 로그인 화면·권한 화면(HTML)이 오면 = 배포 '액세스: 모든 사용자'가 아니거나 승인 전
    throw new BridgeError('BRIDGE_HTML', '구글 다리가 답하지 않아요 — 웹 앱 액세스를 \'모든 사용자\'로 배포했는지 확인해 주세요')
  }
  if (j.ok !== true) {
    const err = String(j.error ?? 'ERROR')
    if (err === 'FORBIDDEN') throw new BridgeError('BRIDGE_SECRET', '구글 다리와 비밀값이 맞지 않아요 — 설정에서 다시 연결해 주세요')
    if (err === 'NOT_CLAIMED') throw new BridgeError('BRIDGE_UNCLAIMED', '구글 다리가 아직 연결 전이에요 — 설정에서 [연결]을 눌러 주세요')
    if (err === 'CLAIMED') throw new BridgeError('BRIDGE_CLAIMED', '이 다리는 이미 다른 곳과 연결됐어요 — 스크립트 편집기에서 resetLink_ 를 한 번 실행한 뒤 다시 연결해 주세요')
    if (err === 'CONFLICT' || err === 'FORMULA') return j as T
    if (/NO_SHEET/.test(err)) throw new BridgeError('NO_SHEET', '시트 탭을 찾지 못했어요 — 이름이 바뀌었을 수 있어요')
    if (/not found|찾을 수 없|No item with the given ID|Requested entity was not found/i.test(err)) throw new BridgeError('NOT_FOUND', '드라이브에서 찾지 못했어요(지웠거나 권한 없음)')
    if (/permission|권한|Access denied/i.test(err)) throw new BridgeError('NO_ACCESS', '그 파일에 권한이 없어요')
    throw new BridgeError('BRIDGE_ERROR', `구글 쪽 오류: ${err.slice(0, 120)}`)
  }
  return j as T
}
