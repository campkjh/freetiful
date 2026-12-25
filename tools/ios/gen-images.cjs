// 웹 그림(public/images) → iOS 에셋(WebImages.xcassets). 앱을 켜자마자 보여야 하는 것 · svg(앱이 바로 못 읽음)만 넣고 나머지는 앱이 받아 온다.
//   node tools/ios/gen-images.cjs
// 이름 = web-<경로>(슬래시는 -): /images/category-icons/biz.png → web-category-icons-biz
const fs = require('fs');
const path = require('path');
const sharp = require('sharp');
const ROOT = path.resolve(__dirname, '../..');
const PUB = path.join(ROOT, 'apps/web/public/images');
const OUT = path.join(ROOT, 'apps/ios/Freetiful App/Resources/WebImages.xcassets');

// [경로(끝 * = 폴더 전부), 가장 긴 변 px]
const LIST = [
  ['category-icons/*', 144, /^(event-mc|wedding-mc)\.png$/], ['default-profiles/*', 240], ['trophy.png', 180],
  ['home/shortcut-quick-match-blue.webp', 720], ['home/shortcut-wedding-forest.webp', 720],
  // 홈 배너 · 첫 진입 팝업 · 듀오 펼침(PC 판) — 켜자마자 빈 칸이 안 보이게
  ['banners/home-top-villadegd-bg.webp', 1206], ['banners/home-top-mc-no1-8x3.webp', 1206], ['banners/home-top-wedding-run-8x3.webp', 1206],
  ['banners/home-top-chouchoumonde-bg.webp', 1206], ['banners/home-top-signup-5000-8x3.webp', 1206], ['banners/home-top-ceramique-bg.webp', 1206],
  // 친구 초대 · 미션 · 행사 기사 신청 — 원본이 1MB 넘는 그림이라 줄여서 넣는다
  ['referral-event/hero-top.png', 1850], ['referral-event/avatar-girl-main.png', 216], ['referral-event/avatar-boy-main.png', 216],
  ['referral-event/avatar-girl.png', 216], ['referral-event/avatar-boy.png', 216], ['referral-event/avatar-woman.png', 216],
  ['mission/secret-mission.webp', 1206], ['article-request/hero-tall.webp', 1514], ['article-request/sample-mc.webp', 180],
  ['icons/biz-folder.png', 168], ['popups/signup-5000.webp', 1100], ['home/pc-quick-match-tall.webp', 1040], ['home/pc-wedding-forest-tall.webp', 1040],
];
(async () => {
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  const info = { author: 'xcode', version: 1 };
  fs.writeFileSync(path.join(OUT, 'Contents.json'), JSON.stringify({ info }, null, 2));
  const jobs = [];
  for (const [p, px, skip] of LIST) {
    if (!p.endsWith('*')) { jobs.push([p, px]); continue; }
    const dir = p.slice(0, -2);
    for (const f of fs.readdirSync(path.join(PUB, dir))) if (/\.(png|webp|jpe?g|svg)$/.test(f) && !(skip && skip.test(f))) jobs.push([`${dir}/${f}`, px]);
  }
  // 앱 화면 코드가 쓰는 /images/**.svg 전부(회사 로고 묶음 · 옛 사회자 묶음 제외)
  const seen = new Set();
  const walk = (dir) => {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      const f = path.join(dir, e.name);
      if (e.isDirectory()) { if (!/admin|\(dev\)|landing/.test(e.name)) walk(f); continue; }
      if (/\.tsx?$/.test(e.name)) for (const m of fs.readFileSync(f, 'utf8').matchAll(/\/images\/([A-Za-z0-9_./-]+\.svg)/g)) seen.add(m[1]);
    }
  };
  walk(path.join(ROOT, 'apps/web/src'));
  for (const f of seen) if (!/^(company-logos|new-pros)\//.test(f) && fs.existsSync(path.join(PUB, f))) jobs.push([f, 0]);
  let bytes = 0;
  const names = [];
  for (const [p, px] of jobs) {
    const name = 'web-' + p.replace(/\.[a-z]+$/, '').replace(/\//g, '-');
    const dir = path.join(OUT, `${name}.imageset`);
    fs.mkdirSync(dir, { recursive: true });
    const src = path.join(PUB, p);
    let img;
    if (p.endsWith('.svg')) {
      const meta = await sharp(src).metadata();
      const k = Math.min(3, 1206 / Math.max(meta.width, meta.height));
      img = sharp(src, { density: 72 * k }).png({ compressionLevel: 9, palette: true, quality: 92 });
    } else img = sharp(src).resize(px, px, { fit: 'inside', withoutEnlargement: true });
    const photo = /\.(webp|jpe?g)$/.test(p) && !(await sharp(src).metadata()).hasAlpha;
    const file = photo ? 'image@3x.jpg' : 'image@3x.png';
    const buf = await (photo ? img.jpeg({ quality: 84, mozjpeg: true }) : img.png({ compressionLevel: 9, palette: true, quality: 90 })).toBuffer();
    bytes += buf.length;
    fs.writeFileSync(path.join(dir, file), buf);
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', scale: '3x', filename: file }], info }, null, 2));
    names.push(name);
  }
  fs.writeFileSync(path.join(__dirname, 'images.txt'), names.sort().join('\n') + '\n');
  console.log(`${names.length}개 · ${(bytes / 1024 / 1024).toFixed(1)}MB(목록 tools/ios/images.txt)`);
})();
