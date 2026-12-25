// 비즈 홈(/biz) — 웹의 네 언어 글과 그림을 앱으로(한 방향). 글은 손으로 베끼지 않고 여기서만 뽑는다.
//   node tools/ios/gen-biz.cjs [text] [images]      (그림 폴더가 이 작업 폴더에 없으면 FT_PUBLIC=<apps/web/public 경로>)
// · 글   = components/biz/toss/content.ts + 장면 · 페이지 안 { ko, en, ja, zh } → Native/Screens/Biz/Home/BizHomeText.swift
// · 그림 = public/images/biz-v2 원본(webp · jpg) 그대로 데이터 에셋으로 → Resources/BizImages.xcassets(풀 때 화면 크기로 줄인다)
const fs = require('fs');
const path = require('path');
const { transform } = require('sucrase');
const sharp = require('sharp');

const ROOT = path.resolve(__dirname, '../..');
const WEB = path.join(ROOT, 'apps/web/src');
const PUB = process.env.FT_PUBLIC || path.join(ROOT, 'apps/web/public');
const APP = path.join(ROOT, 'apps/ios/Freetiful App');
const TOSS = path.join(WEB, 'components/biz/toss');

const js = (file) => transform(fs.readFileSync(file, 'utf8'), { transforms: ['typescript', 'jsx', 'imports'], jsxRuntime: 'automatic', production: true }).code;
function load(file) {
  const mod = { exports: {} };
  new Function('require', 'module', 'exports', js(file))((id) => { throw new Error('부르지 않는 모듈: ' + id); }, mod, mod.exports);
  return mod.exports;
}

// ───────── 스위프트로 쓰기
const q = (s) => '"' + s.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n').replace(/\u00A0/g, '\\u{A0}') + '"';
const isTr = (o) => !!o && typeof o === 'object' && typeof o.ko === 'string' && typeof o.en === 'string';
const same = (o) => o.ko === o.en && o.ko === o.ja && o.ko === o.zh;
const tr = (o) => (same(o) ? `BizText(${q(o.ko)})` : `BizText(${['ko', 'en', 'ja', 'zh'].map((k) => q(o[k])).join(', ')})`);
/** 웹 그림 주소 → 앱 안 이름 */
const asset = (s) => {
  let m = /^\/images\/biz-v2\/photos\/event-(\d+)\.webp$/.exec(s); if (m) return `biz-event-${m[1]}`;
  m = /^\/images\/biz-v2\/screens\/(.+)\.webp$/.exec(s); if (m) return `biz-screen-${m[1]}`;
  return s;
};
const cap = (s) => s[0].toUpperCase() + s.slice(1);
const KEYWORDS = new Set(['in', 'is', 'as', 'for', 'default', 'case', 'let', 'var']);
const id = (k) => (KEYWORDS.has(k) ? '`' + k + '`' : k);

function kind(v) {
  if (isTr(v)) return ['BizText', tr];
  if (typeof v === 'string') return ['String', (x) => q(asset(x))];
  if (typeof v === 'number') return ['Double', String];
  if (typeof v === 'boolean') return ['Bool', String];
  if (Array.isArray(v) && v.length && v.every(isTr)) return ['[BizText]', (x) => `[${x.map(tr).join(', ')}]`];
  if (Array.isArray(v) && v.length && v.every((x) => typeof x === 'string')) return ['[String]', (x) => `[${x.map((y) => q(asset(y))).join(', ')}]`];
  if (Array.isArray(v) && v.length && v.every((x) => typeof x === 'number')) return ['[Double]', (x) => `[${x.join(', ')}]`];
  return null;
}
function emit(name, v, pad, byKey, skip) {
  if (v === null || v === undefined || skip.has(name)) return [];
  const k = kind(v);
  if (k) return [`${pad}static let ${id(name)}${k[0] === 'BizText' || k[0] === 'String' ? '' : `: ${k[0]}`} = ${k[1](v)}`];
  if (Array.isArray(v)) {
    if (byKey.has(name)) return [`${pad}enum ${cap(name)} {`, ...v.flatMap((o) => emit(cap(o.key), o, pad + '    ', byKey, skip)), `${pad}}`];
    const keys = [...new Set(v.flatMap((o) => Object.keys(o)))].filter((x) => !skip.has(x));
    const types = keys.map((x) => { const got = v.map((o) => o[x]).find((y) => y !== null && y !== undefined); const t = kind(got); if (!t) throw new Error(`모양을 모름: ${name}.${x}`); return [x, t, v.some((o) => o[x] === null || o[x] === undefined)]; });
    const rows = v.map((o) => `${pad}    (${types.map(([x, t, opt]) => (o[x] === null || o[x] === undefined ? 'nil' : t[1](o[x]))).join(', ')}),`);
    return [`${pad}static let ${id(name)}: [(${types.map(([x, t, opt]) => `${id(x)}: ${t[0]}${opt ? '?' : ''}`).join(', ')})] = [`, ...rows, `${pad}]`];
  }
  return [`${pad}enum ${cap(name)} {`, ...Object.entries(v).flatMap(([x, y]) => emit(x, y, pad + '    ', byKey, skip)), `${pad}}`];
}

// ───────── 글
/** 소스 안 네 언어 글 전부 — `{ ko: …, en: …, ja: …, zh: … }` 와 l4('…','…','…','…') */
function inline(file) {
  const src = js(file);
  const out = [];
  const grab = (from, open, close) => {
    let depth = 0, quote = '';
    for (let i = from; i < src.length; i++) {
      const c = src[i];
      if (quote) { if (c === '\\') i++; else if (c === quote) quote = ''; continue; }
      if (c === "'" || c === '"' || c === '`') { quote = c; continue; }
      if (c === open) depth++; else if (c === close && --depth === 0) return src.slice(from, i + 1);
    }
    return '';
  };
  for (const m of src.matchAll(/\{\s*ko:/g)) { try { const o = new Function(`return (${grab(m.index, '{', '}')})`)(); if (isTr(o)) out.push(o); } catch { /* 변수를 끼운 글은 앱에서 짓는다 */ } }
  for (const m of src.matchAll(/\bl4\(/g)) { try { const o = new Function('l4', `return l4${grab(m.index + 2, '(', ')')}`)((ko, en, ja, zh) => ({ ko, en, ja, zh })); if (isTr(o)) out.push(o); } catch { /* 정의 줄 */ } }
  /** 이름 붙은 배열 상수 */
  const list = (name) => { const at = src.search(new RegExp(`const ${name}\\s*=\\s*\\[`)); if (at < 0) throw new Error('없음: ' + name); return new Function(`return ${grab(src.indexOf('[', at), '[', ']')}`)(); };
  /** 한국어로 찾기(en 을 주면 그것까지 맞는 것) */
  const find = (ko, en) => { const o = out.find((x) => x.ko.startsWith(ko) && (!en || x.en.startsWith(en))); if (!o) throw new Error(`${path.basename(file)} 에 없는 글: ${ko}`); return o; };
  return { list, find };
}

function text() {
  const c = load(path.join(TOSS, 'content.ts'));
  const ceo = (() => { const src = js(path.join(WEB, 'components/biz/ceo/content.ts')); const mod = { exports: {} }; new Function('require', 'module', 'exports', src)(() => ({}), mod, mod.exports); return mod.exports; })();
  const page = inline(path.join(WEB, 'app/(main)/biz/page.tsx'));
  const events = inline(path.join(TOSS, 'SceneEvents.tsx'));
  const career = inline(path.join(TOSS, 'SceneCareer.tsx'));
  const byKey = new Set(['cards']);
  const skip = new Set(['heroVideo', 'heroPoster', 'heroVideoTall', 'heroPosterTall', 'heroPos', 'frames', 'gradient', 'thumbs', 'eyebrows']);
  const flat = new Set();
  const L = ['// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz.cjs text 가 만든다)', '', '/// 비즈 홈 장면 글(웹 components/biz/toss/content.ts) — 네 언어', 'enum BizCopy {'];
  const add = (name, v, keys = byKey) => L.push(...emit(name, v, '    ', keys, skip));
  add('dock', c.DOCK, flat);
  add('Intro', c.INTRO, flat);
  add('Match', c.MATCH);
  add('Career', { ...c.CAREER, body: ['외국인 손님이', '개회부터 시상', '서울에서 부산'].map((k) => career.find(k)) });
  add('Door', c.DOOR);
  add('Book', c.BOOK, flat);
  add('Events', {
    ...c.EVENTS,
    sub: events.find('공식행사부터 축제까지'), metaHost: events.find('진행자'), metaVerified: events.find('검증 완료'), metaPay: events.find('결제'), metaSafe: events.find('안전결제'),
    status: events.find('섭외 상태'), statuses: ['섭외 가능', '일정 조율', '섭외 마감'].map((k) => events.find(k)),
  }, flat);
  add('Scale', c.SCALE, flat);
  add('Clients', { ...c.CLIENTS, more: inline(path.join(TOSS, 'SceneClients.tsx')).find('자세히 보기') }, flat);
  add('Stage', { ...c.STAGE, close: inline(path.join(TOSS, 'SceneStage.tsx')).find('닫기') }, flat);
  add('Moments', { ...c.MOMENTS, desc2: inline(path.join(TOSS, 'SceneMoments.tsx')).find('행사 기획부터') }, flat);
  const P = (ko, en) => page.find(ko, en);
  add('History', { eyebrow: P('연혁'), title: [P('웨딩홀 · 기업행사와'), P('함께 걸어온 길')], lead: P('주식회사 커넥트풀 설립부터') }, flat);
  L.push(`    static let years: [(year: String, events: [BizText])] = [`, ...page.list('HISTORY_DATA').map((h) => `        (${q(h.year)}, [\n${h.events.map((e) => `            ${tr(e)},`).join('\n')}\n        ]),`), '    ]');
  add('Roadmap', { eyebrow: P('로드맵'), title: P('앞으로의 프리티풀'), steps: page.list('ROADMAP') }, flat);
  add('Resources', {
    eyebrow: P('자료실'), title: [P('제휴에 필요한 자료를'), P('한곳에 모았어요')], lead: P('웨딩홀 · 기업행사 담당자를 위한'), bi: P('BI 가이드라인'), guide: P('서비스 이용가이드'), guideDesc: P('웹 가이드'),
    proposal: P('파트너 제안서'), proposalDesc: P('상담으로 요청'), privacy: P('개인정보처리방침'), download: P('다운로드'), close: P('닫기'),
  }, flat);
  add('Location', {
    eyebrow: P('오시는길'), title: [P('프리티풀을'), P('찾아오시는 길')], name: { ko: '프리티풀', en: 'Freetiful', ja: 'Freetiful', zh: 'Freetiful' }, address: ceo.FOOTER.address, openMap: P('지도에서 보기'), hint: P('눌러서 지도 움직이기'), copy: P('복사'),
    addressLabel: P('주소'), phoneLabel: P('대표전화'), emailLabel: P('이메일'), hoursLabel: P('업무시간'), hours: P('평일 09:00'),
    transit: P('교통편 안내'), subway: P('지하철'), subwayDesc: P('1호선·3호선'), bus: P('버스'), busDesc: P('종로6가'),
  }, flat);
  add('Footer', {
    news: P('뉴스·소식'), about: P('기업소개'), contact: P('문의하기'), history: P('연혁'), clients: P('고객사'), faq: P('자주묻는질문'), careers: P('인재채용'), privacy: P('개인정보처리방침'), blog: P('블로그'), toApp: P('프리티풀로'), ceoLabel: P('대표', 'CEO'), ceo: ceo.CEO_NAME,
  }, flat);
  L.push('}', '');
  const out = path.join(APP, 'Native/Screens/Biz/Home/BizHomeText.swift');
  fs.writeFileSync(out, L.join('\n'));
  console.log(`글 ${L.length}줄 → ${path.relative(ROOT, out)}`);
}

// ───────── 그림
async function images() {
  const OUT = path.join(APP, 'Resources/BizImages.xcassets');
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  const info = { author: 'xcode', version: 1 };
  fs.writeFileSync(path.join(OUT, 'Contents.json'), JSON.stringify({ info }, null, 2));
  let bytes = 0, n = 0;
  const put = (name, buf, ext) => {
    const dir = path.join(OUT, `${name}.dataset`);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, `data.${ext}`), buf);
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ data: [{ idiom: 'universal', filename: `data.${ext}` }], info }, null, 2));
    bytes += buf.length; n++;
  };
  const V2 = path.join(PUB, 'images/biz-v2');
  const raw = (name, file) => put(name, fs.readFileSync(path.join(V2, file)), path.extname(file).slice(1));
  raw('biz-hero-poster', 'hero-cmc-poster.jpg');
  raw('biz-hero-poster-tall', 'hero-cmc-poster-tall.jpg');
  for (const s of ['pros-tall', 'profile-tall', 'ai-review-tall', 'ai-review', 'profile', 'checkout', 'paid']) raw(`biz-screen-${s}`, `screens/${s}.webp`);
  for (const i of ['01', '02', '03', '05', '07', '09', '10', '11', '12', '13']) raw(`biz-event-${i}`, `photos/event-${i}.webp`);
  // hall-59 는 웹도 쓰지 않는다(다른 장면이 섞인 장)
  for (let i = 0; i < 59; i++) raw(`biz-hall-${String(i).padStart(2, '0')}`, `seq/hall-${String(i).padStart(2, '0')}.webp`);
  for (let i = 0; i < 72; i++) raw(`biz-stage-${String(i).padStart(2, '0')}`, `seq/stage-${String(i).padStart(2, '0')}.webp`);
  const c = load(path.join(TOSS, 'content.ts'));
  // 예약 장면이 쓰는 사진 두 장(원본 avif 그대로 — iOS 가 바로 읽는다)
  for (const i of [0, 1]) put(`biz-thumb-${i}`, fs.readFileSync(path.join(PUB, c.BOOK.thumbs[i])), 'avif');
  // 로고 벽 — 줄마다 긴 띠 한 장(칸 136×48pt · 로고 88×26pt 안 · 3배). 회색 + 반투명까지 미리 입혀 흐를 때 겹쳐 그릴 일이 없다
  const rows = [c.LOGOS.slice(0, 18), c.LOGOS.slice(18, 35), c.LOGOS.slice(35)];
  for (const [r, row] of rows.entries()) {
    const W = 408, H = 144, parts = [];
    for (const [i, src] of row.entries()) {
      const file = path.join(PUB, src), svg = src.endsWith('.svg');
      const meta = await sharp(file).metadata();
      const k = Math.min(264 / meta.width, 78 / meta.height);
      const img = svg ? sharp(file, { density: Math.min(2400, 72 * k * 2) }) : sharp(file);
      const { data, info: im } = await img.resize(264, 78, { fit: 'inside' }).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
      for (let p = 0; p < data.length; p += 4) {
        const g = Math.round(data[p] * 0.2126 + data[p + 1] * 0.7152 + data[p + 2] * 0.0722);
        data[p] = data[p + 1] = data[p + 2] = g; data[p + 3] = Math.round(data[p + 3] * 0.5);
      }
      parts.push({ input: data, raw: { width: im.width, height: im.height, channels: 4 }, left: i * W + Math.round((W - im.width) / 2), top: Math.round((H - im.height) / 2) });
    }
    const strip = await sharp({ create: { width: W * row.length, height: H, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } }).composite(parts).png({ compressionLevel: 9 }).toBuffer();
    put(`biz-logos-${r}`, strip, 'png');
  }
  console.log(`그림 ${n}개 · ${(bytes / 1024 / 1024).toFixed(1)}MB → ${path.relative(ROOT, OUT)}`);
}

(async () => {
  const want = process.argv.slice(2);
  if (!want.length || want.includes('text')) text();
  if (!want.length || want.includes('images')) await images();
})();
