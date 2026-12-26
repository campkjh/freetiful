#!/bin/zsh
# 만든 설치 파일을 웹(apps/web/public/download)에 넣고 version.json 을 새로 쓴다 — 크기와 sha256 은 여기서만 계산한다.
#   ./release.sh mac     <Mac 나온 폴더>       ["바뀐 점 한 줄"]     버전 = mac/version.txt
#   ./release.sh windows <설치 파일이 있는 폴더> ["바뀐 점 한 줄"]     버전 = version.txt
# 두 프로그램은 따로 나온다 — 고른 쪽만 바꾸고 다른 쪽은 그대로 둔다.
# 이 파일들이 배포되면 켜져 있는 프로그램들이 6시간 안에 새 버전을 알린다.
set -euo pipefail
HERE="${0:A:h}"
WHAT=${1:?mac 또는 windows}; FROM=${2:?나온 폴더}; NOTES=${3:-}
OUT="$HERE/../web/public/download"
mkdir -p "$OUT"
case $WHAT in
  mac)     VER=$(tr -d '[:space:]' < "$HERE/mac/version.txt"); MIN=$(sed -n 's/.*MIN=\([0-9.]*\).*/\1/p' "$HERE/mac/build.sh" | head -1); FILES=("FreetifulAdmin-mac-$VER.zip" "FreetifulAdmin-mac-$VER.dmg") ;;
  windows) VER=$(tr -d '[:space:]' < "$HERE/version.txt"); MIN=""; FILES=("FreetifulAdmin-windows-$VER.exe") ;;
  *) echo "mac 또는 windows 를 적어 주세요"; exit 1 ;;
esac
[[ $WHAT != mac || -n $MIN ]] || { echo "build.sh 에서 MIN 을 못 찾음"; exit 1; }
for F in $FILES; do [[ -s "$FROM/$F" ]] || { echo "없음: $FROM/$F"; exit 1; }; done
find "$OUT" -maxdepth 1 -name "FreetifulAdmin-$WHAT-*" -delete
for F in $FILES; do cp "$FROM/$F" "$OUT/"; done
python3 -I - "$OUT" "$WHAT" "$VER" "$MIN" "$NOTES" <<'PY'
import hashlib, json, os, sys
out, what, ver, low, notes = sys.argv[1:]
def f(name):
    p = os.path.join(out, name)
    return {"url": "/download/" + name, "sha256": hashlib.sha256(open(p, "rb").read()).hexdigest(), "size": os.path.getsize(p)}
path = os.path.join(out, "version.json")
d = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
if what == "mac":
    d["mac"] = {"version": ver, **f(f"FreetifulAdmin-mac-{ver}.zip"), "min": low, "dmg": f(f"FreetifulAdmin-mac-{ver}.dmg")}
    # 1.0.0 의 업데이터는 60MB 이상이면 받지 않는다
    if d["mac"]["size"] >= 60_000_000: sys.exit("zip 이 60MB 를 넘었어요")
else:
    d["windows"] = {"version": ver, **f(f"FreetifulAdmin-windows-{ver}.exe")}
d["notes"] = notes
with open(path, "w", encoding="utf-8") as w:
    json.dump({k: d[k] for k in ("mac", "windows", "notes") if k in d}, w, ensure_ascii=False, indent=2)
    w.write("\n")
for k in ("mac", "windows"):
    if k in d: print(f"{k} {d[k]['version']} · {d[k]['size'] / 1e6:.1f}MB")
total = sum(os.path.getsize(os.path.join(out, x)) for x in os.listdir(out))
print(f"폴더 합계 {total / 1e6:.1f}MB")
if total > 130_000_000: sys.exit("130MB 를 넘었어요")
PY
