// 사내 톡방 공감 그림(웹 lib/ym-talk/ym-emoji.ts · public/ym-emoji/*.svg) → iOS 에셋(Emoji.xcassets · em-<파일>) + 이름 · 찾기 낱말 표(OtEmojiTable.swift).
//   NODE_PATH=~/freetiful/node_modules node tools/ios/gen-emoji.cjs [public 폴더]
// 여러 색 그림이라 템플릿 벡터로 못 쓴다 → 가장 크게 그리는 34pt 의 세 배(102px) PNG
const fs = require('fs');
const path = require('path');
const sharp = require('sharp');
const { transform } = require('sucrase');

const ROOT = path.resolve(__dirname, '../..');
const PUB = path.join(process.argv[2] || path.join(ROOT, 'apps/web/public'), 'ym-emoji');
const SRC = path.join(ROOT, 'apps/web/src/office/lib/ym-talk/ym-emoji.ts');
const OUT = path.join(ROOT, 'apps/ios/Freetiful App/Resources/Emoji.xcassets');
const TABLE = path.join(ROOT, 'apps/ios/Freetiful App/Native/Screens/Office/Talk/OtEmojiTable.swift');
const PX = 102;

const mod = { exports: {} };
new Function('module', 'exports', transform(fs.readFileSync(SRC, 'utf8'), { transforms: ['typescript', 'imports'] }).code)(mod, mod.exports);
const info = { author: 'xcode', version: 1 };
(async () => {
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  fs.writeFileSync(path.join(OUT, 'Contents.json'), JSON.stringify({ info }, null, 2));
  const files = new Set(mod.exports.YM_EMOJI_GROUPS.flatMap((g) => g.items.map((i) => i[1])));
  let bytes = 0;
  for (const f of files) {
    const dir = path.join(OUT, `em-${f}.imageset`);
    fs.mkdirSync(dir, { recursive: true });
    const svg = path.join(PUB, `${f}.svg`);
    const { width } = await sharp(svg).metadata();
    const png = await sharp(svg, { density: (72 * PX) / width }).resize(PX, PX, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } }).png({ compressionLevel: 9, palette: true, quality: 92 }).toBuffer();
    fs.writeFileSync(path.join(dir, 'image@3x.png'), png);
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ idiom: 'universal', scale: '3x', filename: 'image@3x.png' }], info }, null, 2));
    bytes += png.length;
  }
  const q = (s) => JSON.stringify(s);
  const rows = mod.exports.YM_EMOJI_GROUPS.map((g) => `${g.key}\t${g.title}\n` + g.items.map((i) => i.join('\t')).join('\n')).join('\n\n');
  fs.writeFileSync(TABLE, `/// 공감 그림 표 — tools/ios/gen-emoji.cjs 가 웹 lib/ym-talk/ym-emoji.ts 에서 만든다(손으로 고치지 않는다)
enum OtEmojiTable {
    /// 찾기 칩
    static let chips = [${mod.exports.YM_EMOJI_CHIPS.map(q).join(', ')}]
    /// 묶음마다 '열쇠 ⇥ 이름' 다음 줄부터 '글자 ⇥ 그림 ⇥ 이름 ⇥ 찾기 낱말'
    static let rows = """
${rows.split('\n').map((l) => (l ? '    ' + l : '')).join('\n')}
    """
}
`);
  console.log(`${files.size}개 · ${Math.round(bytes / 1024)}KB`);
})();
