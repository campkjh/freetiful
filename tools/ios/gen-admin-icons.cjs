// 어드민 유입 경로 아이콘(public/admin-icons/src-*.svg) → iOS 에셋(AdminIcons.xcassets · src-<이름>). 앱은 svg 주소를 바로 못 읽는다.
//   NODE_PATH=~/freetiful/node_modules node tools/ios/gen-admin-icons.cjs [public 폴더]
// gen-icons.cjs 는 Icons.xcassets 를 통째로 새로 만들어서, 섞지 않고 칸을 따로 둔다.
const fs = require('fs');
const path = require('path');
const sharp = require('sharp');

const ROOT = path.resolve(__dirname, '../..');
const SRC = path.join(process.argv[2] || path.join(ROOT, 'apps/web/public'), 'admin-icons');
const OUT = path.join(ROOT, 'apps/ios/Freetiful App/Resources/AdminIcons.xcassets');
const info = { author: 'xcode', version: 1 };

(async () => {
  const files = fs.readdirSync(SRC).filter((f) => /^src-.*\.svg$/.test(f));
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  fs.writeFileSync(path.join(OUT, 'Contents.json'), JSON.stringify({ info }, null, 2));
  for (const f of files) {
    const dir = path.join(OUT, `${path.basename(f, '.svg')}.imageset`);
    fs.mkdirSync(dir, { recursive: true });
    await sharp(path.join(SRC, f), { density: 300 }).resize(108, 108, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } }).png({ compressionLevel: 9 }).toFile(path.join(dir, 'icon@3x.png'));
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', scale: '3x', filename: 'icon@3x.png' }], info, properties: { 'template-rendering-intent': 'original' } }, null, 2));
  }
  console.log(`${files.length}개`);
})();
