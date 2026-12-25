// 웹 아이콘(TSX) → iOS 에셋(Icons.xcassets). 웹과 앱이 같은 그림을 쓰게 하는 한 방향 변환기.
//   node tools/ios/gen-icons.cjs
// · 한 가지 색(currentColor) 아이콘 = SVG 벡터 템플릿(색은 앱이 입힘) · 여러 색 아이콘 = 64pt@3x PNG
const fs = require('fs');
const path = require('path');
const { transform } = require('sucrase');
const React = require('react');
const { renderToStaticMarkup } = require('react-dom/server');
const sharp = require('sharp');

const ROOT = path.resolve(__dirname, '../..');
const WEB = path.join(ROOT, 'apps/web/src');
const OUT = path.join(ROOT, 'apps/ios/Freetiful App/Resources/Icons.xcassets');

function loadTsx(file) {
  const src = fs.readFileSync(file, 'utf8');
  const { code } = transform(src, { transforms: ['typescript', 'jsx', 'imports'], jsxRuntime: 'automatic', production: true });
  const mod = { exports: {} };
  const req = (id) => {
    if (id.startsWith('@/')) return loadAny(path.join(WEB, id.slice(2)));
    if (id.startsWith('.')) return loadAny(path.resolve(path.dirname(file), id));
    return require(require.resolve(id, { paths: [path.join(ROOT, 'apps/web'), ROOT] }));
  };
  new Function('require', 'module', 'exports', code)(req, mod, mod.exports);
  return mod.exports;
}
function loadAny(base) {
  for (const ext of ['', '.tsx', '.ts', '/index.tsx', '/index.ts']) {
    if (fs.existsSync(base + ext) && fs.statSync(base + ext).isFile()) return loadTsx(base + ext);
  }
  throw new Error('없음: ' + base);
}

const clean = (svg) => svg
  .replace(/ (class|aria-hidden|aria-label|focusable|role|data-[a-z-]+)="[^"]*"/g, '')
  .replace(/<svg /, svg.includes('xmlns=') ? '<svg ' : '<svg xmlns="http://www.w3.org/2000/svg" ');

const isMono = (svg) => {
  if (/url\(|<image|<mask|<linearGradient|<radialGradient|<filter/i.test(svg)) return false;
  const colors = new Set();
  // fill="#…" 도 style="fill:#…" 도 본다
  for (const m of svg.matchAll(/(?:fill|stroke|stop-color)\s*(?:="|:)\s*([^";]+)/g)) if (m[1] !== 'none') colors.add(m[1].trim().toLowerCase());
  // 색이 하나뿐인 무채색 아이콘(검정 · 진회색 등)도 앱이 색을 입히는 템플릿으로 — 빨강 · 파랑처럼 색이 뜻인 것은 그대로
  const list = [...colors];
  if (list.length !== 1) return list.length === 0;
  const m = /^#([0-9a-f]{6}|[0-9a-f]{3})$/.exec(list[0]);
  if (!m) return list[0] === 'currentcolor' || list[0] === 'black';
  const hex = m[1].length === 3 ? m[1].replace(/./g, '$&$&') : m[1];
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(hex.slice(i, i + 2), 16));
  return Math.max(r, g, b) - Math.min(r, g, b) < 36 && Math.max(r, g, b) < 170;
};

async function emit(name, svg, mono = isMono(svg)) {
  const dir = path.join(OUT, `${name}.imageset`);
  fs.mkdirSync(dir, { recursive: true });
  const info = { author: 'xcode', version: 1 };
  if (mono) {
    fs.writeFileSync(path.join(dir, 'icon.svg'), svg.replace(/currentColor/gi, '#000000').replace(/(fill|stroke)="#[0-9a-fA-F]{3,6}"/g, '$1="#000000"'));
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', filename: 'icon.svg' }], info, properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'template' } }, null, 2));
    return 'mono';
  }
  // svg 첫 태그의 크기만 바꾼다(안쪽 도형 폭은 그대로)
  const head = svg.slice(0, svg.indexOf('>') + 1), rest = svg.slice(head.length);
  let h = head.replace(/ (width|height)="[^"]*"/g, '');
  if (!/viewBox=/.test(h)) { const w0 = / width="([\d.]+)/.exec(head), h0 = / height="([\d.]+)/.exec(head); if (w0 && h0) h = h.replace('<svg', `<svg viewBox="0 0 ${w0[1]} ${h0[1]}"`); }
  const big = (h.replace('<svg', '<svg width="192" height="192"') + rest).replace(/currentColor/gi, '#191F28');
  await sharp(Buffer.from(big)).resize(192, 192, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } }).png({ compressionLevel: 9 }).toFile(path.join(dir, 'icon@3x.png'));
  fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', scale: '3x', filename: 'icon@3x.png' }], info, properties: { 'template-rendering-intent': 'original' } }, null, 2));
  return 'color';
}

(async () => {
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  fs.writeFileSync(path.join(OUT, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2));
  const made = {};
  const sets = [
    ['ic', 'components/icons/mono.tsx'], ['ic', 'components/icons/HeaderIcons.tsx'], ['tm', 'components/icons/TossMonoIcons.tsx'],
    ['chat', 'components/icons/chat.tsx'], ['co', 'components/icons/color.tsx'], ['ic', 'components/icons/AiIcon.tsx'],
    ['ms', 'components/mission/icons.tsx'], ['pt', 'components/icons/partner.tsx'], ['biz', 'components/biz/BizTabIcons.tsx'], ['wf', 'components/community/TossIcons.tsx'],
  ];
  for (const [prefix, file] of sets) {
    const mod = loadTsx(path.join(WEB, file));
    for (const [key, Comp] of Object.entries(mod)) {
      // 기본 내보내기(AiIcon.tsx)는 파일 이름으로
      const k = key === 'default' ? path.basename(file, '.tsx') : key;
      if (typeof Comp !== 'function' && !(Comp && Comp.$$typeof)) continue;
      if (!/^[A-Z]/.test(k)) continue;
      let svg = '';
      try { svg = renderToStaticMarkup(React.createElement(Comp, {})); } catch (e) { console.log('건너뜀', prefix, k, String(e.message).slice(0, 80)); continue; }
      if (!svg.startsWith('<svg')) { console.log('svg 아님', prefix, k, svg.slice(0, 60)); continue; }
      const name = `${prefix}-${k.replace(/Icon$/, '')}`;
      made[name] = await emit(name, clean(svg));
      if (name === 'wf-TossHeart') made['wf-TossHeartFill'] = await emit('wf-TossHeartFill', clean(renderToStaticMarkup(React.createElement(Comp, { filled: true }))));
    }
  }
  // lucide — 앱 화면 코드가 실제로 쓰는 것 전부(어드민 · 랜딩 제외) + 네이티브 부품이 쓰는 것
  const lucide = require(require.resolve('lucide-react', { paths: [path.join(ROOT, 'apps/web')] }));
  const used = new Set('X ChevronLeft ChevronRight ChevronDown ChevronUp Check Plus Minus CloudOff Share2 RotateCcw Ellipsis'.split(' '));
  const walk = (dir) => {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      const f = path.join(dir, e.name);
      if (e.isDirectory()) { if (!/admin|\(dev\)|landing/.test(e.name)) walk(f); continue; }
      if (!/\.tsx?$/.test(e.name)) continue;
      const m = fs.readFileSync(f, 'utf8').matchAll(/import\s*\{([^}]+)\}\s*from\s*['"]lucide-react['"]/g);
      for (const x of m) x[1].split(',').forEach((n) => { const k = n.replace(/\btype\b/, '').split(' as ')[0].trim(); if (/^[A-Z]/.test(k)) used.add(k); });
    }
  };
  walk(WEB);
  for (const k of [...used].sort()) {
    if (!lucide[k]) { if (!/Icon$|Props$/.test(k)) console.log('lucide 없음', k); continue; }
    try { made[`lu-${k}`] = await emit(`lu-${k}`, clean(renderToStaticMarkup(React.createElement(lucide[k], { size: 24 })))); } catch (e) { console.log('건너뜀 lu', k); }
  }
  // 사장이 준 아이콘 파일(public/icons/**) — /icons/toss/alarm.svg → icon-toss-alarm
  const PUB = path.join(ROOT, 'apps/web/public/icons');
  const files = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? files(path.join(dir, e.name)) : [path.join(dir, e.name)]));
  for (const f of files(PUB).filter((x) => x.endsWith('.svg'))) {
    const name = 'icon-' + path.relative(PUB, f).replace(/\.svg$/, '').replace(/[\\/]/g, '-');
    let svg = fs.readFileSync(f, 'utf8').replace(/<\?xml[^>]*>|<!--[\s\S]*?-->|<!DOCTYPE[^>]*>/g, '').trim();
    if (!svg.startsWith('<svg')) { console.log('svg 아님', name); continue; }
    try { made[name] = await emit(name, svg); } catch (e) { console.log('건너뜀', name, String(e.message).slice(0, 60)); }
  }
  // 퀵매칭 아이콘(public/quick-match/icons) — 옅은 회색 한 가지 색이라 색은 앱이 입힌다. 전체를 덮는 클립 · 마스크는 걷어 낸다
  const QM = path.join(ROOT, 'apps/web/public/quick-match/icons');
  for (const f of files(QM).filter((x) => x.endsWith('.svg'))) {
    const name = 'qm-' + path.basename(f, '.svg');
    const svg = fs.readFileSync(f, 'utf8').trim().replace(/<defs>[\s\S]*?<\/defs>|<mask[\s\S]*?<\/mask>/g, '').replace(/ (clip-path|mask)="[^"]*"/g, '');
    made[name] = await emit(name, svg, true);
  }
  const names = Object.keys(made).sort();
  fs.writeFileSync(path.join(__dirname, 'icons.txt'), names.map((n) => n + (made[n] === 'color' ? ' *' : '')).join('\n') + '\n');
  console.log(names.length + '개(목록 tools/ios/icons.txt · * = 여러 색)');
})();
