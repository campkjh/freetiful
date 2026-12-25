// 사내(원라인에서 온) 토스 mono 아이콘 → iOS 에셋(OfficeIcons.xcassets · of-<이름>). 웹 tossIconData.ts 한 곳에서만 온다.
//   NODE_PATH=~/freetiful/node_modules node tools/ios/gen-office-icons.cjs
// gen-icons.cjs 는 Icons.xcassets 를 통째로 새로 만들어서, 섞지 않고 칸을 따로 둔다.
const fs = require('fs');
const path = require('path');
const { transform } = require('sucrase');

const ROOT = path.resolve(__dirname, '../..');
const SRC = path.join(ROOT, 'apps/web/src/office/components/employee/office-chat/tossIconData.ts');
const OUT = path.join(ROOT, 'apps/ios/Freetiful App/Resources/OfficeIcons.xcassets');

const mod = { exports: {} };
new Function('module', 'exports', transform(fs.readFileSync(SRC, 'utf8'), { transforms: ['typescript', 'imports'] }).code)(mod, mod.exports);
const info = { author: 'xcode', version: 1 };
// 피그마가 붙인 '전체 네모' 마스크 · 자르기는 그림에 영향이 없는데 벡터 템플릿은 마스크를 못 읽는다
const flat = (d) => d
  .replace(/<mask[\s\S]*?<\/mask>/g, '').replace(/<defs>[\s\S]*?<\/defs>/g, '').replace(/<clipPath[\s\S]*?<\/clipPath>/g, '')
  .replace(/ (mask|clip-path)="[^"]*"/g, '').replace(/currentColor/g, '#000000');

fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
fs.writeFileSync(path.join(OUT, 'Contents.json'), JSON.stringify({ info }, null, 2));
let n = 0;
for (const [name, icon] of Object.entries(mod.exports.TOSS_ICONS)) {
  const dir = path.join(OUT, `of-${name}.imageset`);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'icon.svg'), `<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="${icon.vb}" fill="none">${flat(icon.d)}</svg>`);
  fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', filename: 'icon.svg' }], info, properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'template' } }, null, 2));
  n++;
}
console.log(`${n}개`);
