#!/bin/zsh
# 만든 설치 파일을 웹(apps/web/public/download)에 넣고 version.json 을 새로 쓴다 — 크기와 sha256 은 여기서만 계산한다.
#   ./release.sh <Mac 나온 폴더> <Windows 설치 파일이 있는 폴더> ["바뀐 점 한 줄"]
# 버전은 version.txt 하나로 맞춘다. 이 파일들이 배포되면 켜져 있는 프로그램들이 6시간 안에 새 버전을 알린다.
set -euo pipefail
HERE="${0:A:h}"
VER=$(tr -d '[:space:]' < "$HERE/version.txt")
MAC=${1:?Mac 폴더}; WIN=${2:?Windows 폴더}; NOTES=${3:-}
OUT="$HERE/../web/public/download"
mkdir -p "$OUT"
FILES=("$MAC/FreetifulAdmin-mac-$VER.dmg" "$MAC/FreetifulAdmin-mac-$VER.zip" "$WIN/FreetifulAdmin-windows-$VER.exe")
for F in $FILES; do [[ -s $F ]] || { echo "없음: $F"; exit 1; }; done
find "$OUT" -maxdepth 1 -name 'FreetifulAdmin-*' -delete
cp $FILES "$OUT/"
python3 - "$OUT" "$VER" "$NOTES" <<'PY'
import hashlib, json, os, sys
out, ver, notes = sys.argv[1:]
def f(name):
    p = os.path.join(out, name)
    return {"url": "/download/" + name, "sha256": hashlib.sha256(open(p, "rb").read()).hexdigest(), "size": os.path.getsize(p)}
d = {
    "mac": {"version": ver, **f(f"FreetifulAdmin-mac-{ver}.zip"), "min": "14.0", "dmg": f(f"FreetifulAdmin-mac-{ver}.dmg")},
    "windows": {"version": ver, **f(f"FreetifulAdmin-windows-{ver}.exe")},
    "notes": notes,
}
with open(os.path.join(out, "version.json"), "w", encoding="utf-8") as w:
    json.dump(d, w, ensure_ascii=False, indent=2)
    w.write("\n")
total = sum(os.path.getsize(os.path.join(out, x)) for x in os.listdir(out))
print(f"버전 {ver} · 폴더 합계 {total / 1e6:.1f}MB")
if total > 15_000_000: sys.exit("15MB 를 넘었어요")
PY
