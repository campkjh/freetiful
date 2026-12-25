// 비즈 하위 화면(뉴스 · 기업소개 · 상담 채팅 · 자주 묻는 질문 · 연혁 · 고객사 · 완료)과 채용 — 웹의 네 언어 글 · 로고를 앱으로(한 방향).
//   node tools/ios/gen-biz-pages.cjs [text] [images]      (그림 폴더가 이 작업 폴더에 없으면 FT_PUBLIC=<apps/web/public 경로>)
//   node tools/ios/gen-biz-pages.cjs list <웹 파일>        그 파일의 네 언어 글을 차례로 보기(이름 붙일 때)
// · 글   = 웹 화면 안 { ko, en, ja, zh } 와 바깥 상수 → Native/Screens/Biz/**/*Copy.swift · 뉴스 기사는 양이 많아 JSON 데이터 에셋(bizp-news)
// · 로고 = public/images 의 고객사 · 웨딩 파트너 svg → Resources/BizPages.xcassets(iOS 가 svg 주소를 바로 못 읽는다)
const fs = require('fs');
const path = require('path');
const { transform } = require('sucrase');

const ROOT = path.resolve(__dirname, '../..');
const WEB = path.join(ROOT, 'apps/web/src');
const PUB = process.env.FT_PUBLIC || path.join(ROOT, 'apps/web/public');
const APP = path.join(ROOT, 'apps/ios/Freetiful App');
const BIZ = path.join(APP, 'Native/Screens/Biz');
const SETS = path.join(APP, 'Resources/BizPages.xcassets');

const info = { author: 'xcode', version: 1 };

// ───────── 웹 파일 읽기
/** 무엇을 불러도 되는 빈 모듈 — 화면 부품은 부르지 않고 글만 꺼낸다 */
const ghost = new Proxy(function () {}, { get: (_, k) => (k === Symbol.toPrimitive ? () => '' : k === Symbol.iterator ? undefined : ghost), apply: () => ghost, construct: () => ({}) });
const flat = (c) => (Array.isArray(c) ? c.map(flat).join('') : typeof c === 'string' || typeof c === 'number' ? String(c) : '');
const el = (type, props) => (type === 'br' ? '\n' : flat(props && props.children));
const runtime = { jsx: el, jsxs: el, Fragment: 'fragment' };

/** `{ ko: …}` 하나의 끝까지(따옴표 안 괄호는 세지 않는다) */
function block(src, from) {
  let depth = 0, quote = '';
  for (let i = from; i < src.length; i++) {
    const c = src[i];
    if (quote) { if (c === '\\') i++; else if (c === quote) quote = ''; continue; }
    if (c === "'" || c === '"' || c === '`') quote = c;
    else if (c === '{') depth++;
    else if (c === '}' && --depth === 0) return src.slice(from, i + 1);
  }
  return '';
}
const cache = {};
/** 웹 파일 하나 — 내보내지 않은 바깥 상수(names)와 화면 안 네 언어 글(texts, 소스 차례)까지 */
function web(rel, names = []) {
  const key = rel + names;
  if (cache[key]) return cache[key];
  const file = path.join(WEB, rel);
  let code = transform(fs.readFileSync(file, 'utf8'), { transforms: ['typescript', 'jsx', 'imports'], jsxRuntime: 'automatic', production: true }).code;
  const thunks = [...code.matchAll(/\{\s*ko:/g)].map((m) => block(code, m.index)).filter(Boolean).map((b) => `() => (${b})`);
  code += `\nmodule.exports.__top = { ${names.join(', ')} };\nmodule.exports.__texts = [${thunks.join(',\n')}];`;
  const need = (id) => {
    if (id === 'react/jsx-runtime') return runtime;
    const base = id.startsWith('@/') ? id.slice(2) : id.startsWith('.') ? path.relative(WEB, path.resolve(path.dirname(file), id)) : '';
    // 글 · 자료 파일만 진짜로 읽는다
    if (/(^|\/)content$|lib\/biz\/news$|lib\/notice-art$|lib\/biz\/phone$/.test(base) && fs.existsSync(path.join(WEB, base + '.ts'))) return web(base + '.ts').raw;
    return ghost;
  };
  const mod = { exports: {} };
  new Function('require', 'module', 'exports', code)(need, mod, mod.exports);
  const texts = [];
  for (const f of mod.exports.__texts) { try { const o = f(); if (isTr(o)) texts.push(o); } catch { /* 화면 안 변수를 끼운 글은 앱에서 짓는다 */ } }
  /** 한국어 앞머리로 찾기(같은 말이 여럿이면 en 까지) */
  const find = (ko, en) => { const o = texts.find((x) => x.ko.startsWith(ko) && (!en || x.en.startsWith(en))); if (!o) throw new Error(`${rel} 에 없는 글: ${ko}`); return o; };
  return (cache[key] = { raw: mod.exports, top: mod.exports.__top, texts, find });
}
const isTr = (o) => !!o && typeof o === 'object' && typeof o.ko === 'string' && typeof o.en === 'string';

// ───────── 스위프트로 쓰기
const q = (s) => JSON.stringify(s).replace(/[\u00A0\u2009\u200A\u200B\u2060]/g, (c) => `\\u{${c.charCodeAt(0).toString(16).toUpperCase()}}`);
const tr = (o) => (o.ko === o.en && o.ko === o.ja && o.ko === o.zh ? `BizText(${q(o.ko)})` : `BizText(${['ko', 'en', 'ja', 'zh'].map((k) => q(o[k] ?? o.ko)).join(', ')})`);
/** 값 하나의 스위프트 타입과 쓰는 법 */
function kind(v) {
  if (isTr(v)) return ['BizText', tr];
  if (typeof v === 'string') return ['String', q];
  if (typeof v === 'number') return [Number.isInteger(v) ? 'Int' : 'Double', String];
  if (typeof v === 'boolean') return ['Bool', String];
  if (Array.isArray(v) && v.length) {
    const k = kind(v[0]);
    if (k && k[0] === 'Int' && v.some((x) => !Number.isInteger(x))) return ['[Double]', (x) => `[${x.join(', ')}]`];
    return k && [`[${k[0]}]`, (x) => `[${x.map(k[1]).join(', ')}]`];
  }
  if (v && typeof v === 'object') return tuple([v]);
  return null;
}
function tuple(rows) {
  const keys = [...new Set(rows.flatMap((o) => Object.keys(o)))];
  const types = keys.map((k) => {
    const got = rows.map((o) => o[k]).filter((x) => x !== null && x !== undefined && !(Array.isArray(x) && !x.length));
    const objects = got.every((x) => Array.isArray(x) && x[0] && typeof x[0] === 'object' && !isTr(x[0]));
    const t = objects ? listOf(got.flat()) : got.every((x) => typeof x === 'object' && !Array.isArray(x) && !isTr(x)) ? tuple(got) : kind(got[0]);
    if (!t) throw new Error('모양을 모름: ' + k);
    return [k, t, rows.some((o) => o[k] === null || o[k] === undefined)];
  });
  return [`(${types.map(([k, t, opt]) => `${k}: ${t[0]}${opt ? '?' : ''}`).join(', ')})`, (o) => `(${types.map(([k, t]) => (o[k] === null || o[k] === undefined ? 'nil' : t[1](o[k]))).join(', ')})`];
}
function listOf(rows) { const t = tuple(rows); return [`[${t[0]}]`, (x) => `[${x.map(t[1]).join(', ')}]`]; }
function line(name, v, pad = '    ') {
  if (Array.isArray(v) && v.length && typeof v[0] === 'object' && !isTr(v[0]) && !Array.isArray(v[0])) {
    const t = tuple(v);
    return [`${pad}static let ${name}: [${t[0]}] = [`, ...v.map((o) => `${pad}    ${t[1](o)},`), `${pad}]`];
  }
  const k = kind(v);
  if (!k) throw new Error('모양을 모름: ' + name);
  return [`${pad}static let ${name}${k[0] === 'BizText' || k[0] === 'String' ? '' : `: ${k[0]}`} = ${k[1](v)}`];
}
/** { 이름: 값 } → enum 하나 */
const copy = (name, note, all) => [`/// ${note}`, `enum ${name} {`, ...Object.entries(all).flatMap(([k, v]) => line(k, v)), '}', ''];
function save(rel, blocks) {
  const out = path.join(BIZ, rel);
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, ['// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz-pages.cjs text 가 만든다)', '', ...blocks.flat()].join('\n'));
  console.log(path.relative(ROOT, out));
}
module.exports = { web, copy, save, isTr };

if (process.argv[2] === 'list') {
  web(process.argv[3]).texts.forEach((o, i) => console.log(String(i).padStart(3), JSON.stringify(o.ko).slice(0, 90), '|', JSON.stringify(o.en).slice(0, 60)));
  process.exit(0);
}

// ───────── 글
const pageOf = (name) => `app/(main)/biz/${name}/page.tsx`;
const texts = {
  more() {
    const F = web(pageOf('faq'), ['CATEGORIES', 'FAQS']), H = web(pageOf('history'), ['HISTORY', 'GLANCE']), C = web(pageOf('clients'), ['WEDDING_FEATURED', 'TESTIMONIALS']), D = web(pageOf('complete'), ['STEPS']);
    const toss = web('components/biz/toss/content.ts').raw;
    save('More/BizMoreCopy.swift', [
      copy('BizFaqCopy', '자주 묻는 질문(웹 biz/faq)', {
        categories: F.top.CATEGORIES, items: F.top.FAQS,
        eyebrow: F.find('자주 묻는 질문'), title: F.find('궁금한 점을'), lead: F.find('웨딩홀 · 기업행사 사회자 섭외부터'), searchLabel: F.find('질문 검색'), searchHint: F.find('궁금한 내용을'), clear: F.find('검색어 지우기'),
        emptyTitle: F.find('찾는 질문이 없어요'), emptyDesc: F.find('다른 말로 검색'), askTitle: F.find('찾으시는 답변이'), askDesc: F.find('웨딩홀 · 기업행사 담당자라면'), ask: F.find('문의하기', 'Contact us'), mail: F.find('이메일 보내기'),
      }),
      copy('BizHistoryCopy', '연혁(웹 biz/history)', {
        years: H.top.HISTORY.map((y) => ({ year: y.year, events: y.events.map((e) => ({ month: Number(e.month), title: e.title, desc: e.desc, partners: !!e.logos })) })),
        glance: H.top.GLANCE,
        eyebrow: H.find('연혁', 'Milestones'), title: H.find('프리티풀이\n걸어온 길'), lead: H.find('법인 설립부터'), next: H.find('웨딩홀과 기업행사의'), nextDesc: H.find('프리티풀의 다음 이야기를'), ask: H.find('웨딩홀 · 기업행사 문의'), clients: H.find('함께한 고객사 보기'),
      }),
      copy('BizClientsCopy', '고객사(웹 biz/clients · toss/content)', {
        eyebrow: C.find('고객사'), title: toss.CLIENTS.title, lead: toss.CLIENTS.desc, stats: toss.SCALE.stats.map(({ value, suffix, label }) => ({ value, suffix, label })),
        hallEyebrow: C.find('웨딩홀', 'Wedding halls'), hallTitle: C.find('웨딩홀 · 웨딩 파트너와'), hallDesc: C.find('빌라드지디 웨딩홀 · 한국웨딩협회와'), partnerNames: C.top.WEDDING_FEATURED.map((w) => w.name), since: C.find('2026.06 제휴'),
        eventEyebrow: C.find('기업행사'), eventTitle: C.find('기업 · 공공기관 · 방송사'), eventDesc: C.find('기업과 공공기관'), hallLogos: C.find('웨딩 파트너 로고'), eventLogos: C.find('함께한 기업 · 기관 로고'),
        reviewEyebrow: C.find('고객 후기'), reviewTitle: C.find('행사를 마친'), reviews: C.top.TESTIMONIALS, closing: toss.MOMENTS.closing, ask: C.find('웨딩홀 · 기업행사 문의'), about: C.find('기업소개 보기'),
      }),
      copy('BizCompleteCopy', '문의 접수 완료(웹 biz/complete)', {
        steps: D.top.STEPS, title: D.find('접수가 완료되었습니다'), lead: D.find('프리티풀 전문 매니저가\n'), home: D.find('비즈 홈으로'), faq: D.find('자주 묻는 질문 보기'),
      }),
    ]);
  },
};

/** 기사(웹 lib/biz/news.ts) → 데이터 에셋 하나. 앱이 바로 쓰게 자리 · 비율 · 색을 숫자로 바꿔 둔다 */
texts.news = () => {
  const { BIZ_NEWS, BIZ_NEWS_TAGS } = web('lib/biz/news.ts').raw;
  const point = (p = '50% 35%') => p.split(' ').map((x) => parseFloat(x) / 100);
  const veil = (v) => (v === undefined ? undefined : Array.isArray(v) ? v : [0.42, v]);
  const items = BIZ_NEWS.map(({ image: g, ...n }) => ({
    ...n,
    image: { src: g.src, bg: parseInt(g.bg.slice(1), 16), at: point(g.position), veil: veil(g.veil), ratio: g.aspectRatio ? g.aspectRatio.split('/').reduce((a, b) => a / b) : undefined, caption: g.caption, description: g.description },
    photos: n.photos && n.photos.map(({ width, height, ...p }) => ({ ...p, ratio: +(width / height).toFixed(4) })),
    videos: n.videos && n.videos.map(({ width, height, ...p }) => ({ ...p, ratio: +(width / height).toFixed(4) })),
  }));
  const dir = path.join(SETS, 'bizp-news.dataset');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'news.json'), JSON.stringify({ tags: BIZ_NEWS_TAGS, items }, null, 1));
  fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ data: [{ idiom: 'universal', filename: 'news.json' }], info }, null, 2));
  console.log(`기사 ${items.length}개 → ${path.relative(ROOT, dir)}`);
  const F = web('components/biz/BizNewsFeed.tsx'), P = web(pageOf('news'));
  save('News/BizNewsCopy.swift', [copy('BizNewsCopy', '뉴스(웹 biz/news · BizNewsFeed) — 기사 글은 데이터 에셋 bizp-news', {
    title: P.find('뉴스'), filter: F.find('소식 거르기'), close: F.find('닫기'), sources: F.find('자료 및 관련 보도'), photos: F.find('행사 현장 사진'), videos: F.find('행사 현장 영상'), journey: F.find('프리티풀이 걸어온 길'),
  })]);
};

/** 상담 채팅(웹 BizInquiryChat · BizInquiryPros) */
texts.ask = () => {
  const { S, TYPE_LABEL, prosDoneOf, prosAnswerOf, botTextOf } = web('components/biz/BizInquiryChat.tsx', ['S', 'TYPE_LABEL', 'prosDoneOf', 'prosAnswerOf', 'botTextOf']).top;
  const P = web('components/biz/BizInquiryPros.tsx', ['L', 'careerOf', 'totalOf', 'profileAria', 'TAG_LABEL', 'TAG_PRIORITY']).top;
  // PC 팝업에만 쓰는 말은 뺀다
  const { close, pill, sub, ...chat } = S;
  const { prev, next, ...row } = P.L;
  save('Inquiry/BizAskCopy.swift', [
    copy('BizAskCopy', '상담 채팅(웹 BizInquiryChat) — {n} · {names} 는 앱이 채운다', { ...chat, prosDone: prosDoneOf('{n}'), prosAnswer: prosAnswerOf('{names}') }),
    copy('BizAskKindCopy', '문의유형 이름', { hall: TYPE_LABEL['wedding-hall'], enterprise: TYPE_LABEL.enterprise, festival: TYPE_LABEL.festival, wedding: TYPE_LABEL.wedding, partnership: TYPE_LABEL.partnership, other: TYPE_LABEL.other }),
    copy('BizAskSayCopy', '상대(프리티풀 비즈) 말', {
      greet: botTextOf('greet'), type: botTextOf('type'), pros: botTextOf('pros'), companyHall: botTextOf('company', 'wedding-hall'), companyMust: botTextOf('company', 'enterprise'), company: botTextOf('company', 'other'),
      name: botTextOf('name'), phone: botTextOf('phone'), messageHall: botTextOf('message', 'wedding-hall'), messageEvent: botTextOf('message', 'enterprise'), messageWedding: botTextOf('message', 'wedding'), message: botTextOf('message', 'other'),
      file: botTextOf('file'), fileTooBig: botTextOf('fileTooBig'), failedNet: botTextOf('failed', null, 'net'), failed: botTextOf('failed', null, 'server'), unsure: botTextOf('unsure'), done: botTextOf('done'),
    }),
    copy('BizAskProsCopy', '사회자 고르기 줄(웹 BizInquiryPros) — {n} · {name} 은 앱이 채운다', {
      ...row, career: P.careerOf('{n}'), total: P.totalOf('{n}'), profileOf: P.profileAria('{name}'),
      tags: Object.entries(P.TAG_LABEL).map(([key, label]) => ({ key, label })), enterprise: P.TAG_PRIORITY.enterprise, wedding: P.TAG_PRIORITY.wedding, festival: P.TAG_PRIORITY.festival,
    }),
  ]);
};

/** 상담 상대 프로필(프리티풀 f 마크) — 웹 BizBotAvatar 의 도형 그대로 */
function mark() {
  const src = fs.readFileSync(path.join(WEB, 'components/biz/BizInquiryChat.tsx'), 'utf8');
  const part = src.slice(src.indexOf('function BizBotAvatar'), src.indexOf('function TintIcon'));
  const [, x, y, w, h] = part.match(/viewBox="([-\d.]+) ([-\d.]+) ([\d.]+) ([\d.]+)"/);
  const paths = [...part.matchAll(/d="([^"]+)"\s+fill="([^"]+)"/g)].map(([, d, fill]) => `<path d="${d}" fill="${fill}"/>`);
  if (paths.length !== 2) throw new Error('f 마크 도형을 못 찾음');
  const dir = path.join(SETS, 'bizp-mark.imageset');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'mark.svg'), `<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 ${w} ${h}" fill="none"><g transform="translate(${-x} ${-y})">${paths.join('')}</g></svg>\n`);
  fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', filename: 'mark.svg' }], info, properties: { 'preserves-vector-representation': true } }, null, 2));
}

// ───────── 로고
async function images() {
  const sharp = require('sharp');
  const C = web(pageOf('clients'), ['WEDDING_FEATURED', 'WEDDING_PARTNERS']), { LOGOS } = web('components/biz/toss/content.ts').raw;
  let bytes = 0, n = 0;
  /** 화면에서 가장 크게 놓이는 크기(pt)의 3배로 굽는다 */
  const put = async (name, src, w, h) => {
    const file = path.join(PUB, decodeURIComponent(src));
    const meta = await sharp(file).metadata();
    const k = Math.min((w * 3) / meta.width, (h * 3) / meta.height);
    const img = src.endsWith('.svg') ? sharp(file, { density: Math.max(1, Math.min(2400, 72 * k * 2)), limitInputPixels: false }) : sharp(file);
    const buf = await img.resize(w * 3, h * 3, { fit: 'inside' }).png({ compressionLevel: 9, palette: true, quality: 92 }).toBuffer();
    const dir = path.join(SETS, `${name}.imageset`);
    fs.rmSync(dir, { recursive: true, force: true });
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'image@3x.png'), buf);
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', scale: '3x', filename: 'image@3x.png' }], info }, null, 2));
    bytes += buf.length; n++;
  };
  const two = (i) => String(i).padStart(2, '0');
  for (const [i, src] of LOGOS.entries()) await put(`bizp-logo-${two(i)}`, src, 116, 32);
  for (const [i, src] of C.top.WEDDING_PARTNERS.entries()) await put(`bizp-hall-${two(i)}`, src, 126, 46);
  for (const [i, w] of C.top.WEDDING_FEATURED.entries()) await put(`bizp-partner-${i}`, w.src, 300, 152);
  console.log(`로고 ${n}개 · ${(bytes / 1024).toFixed(0)}KB → ${path.relative(ROOT, SETS)}`);
}

if (require.main === module) (async () => {
  const want = process.argv.slice(2);
  fs.mkdirSync(SETS, { recursive: true });
  fs.writeFileSync(path.join(SETS, 'Contents.json'), JSON.stringify({ info }, null, 2));
  if (!want.length || want.includes('text')) for (const f of Object.values(texts)) f();
  if (!want.length || want.includes('images')) { mark(); await images(); }
})();
