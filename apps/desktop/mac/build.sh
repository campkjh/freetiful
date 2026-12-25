#!/bin/zsh
# 프리티풀 어드민(Mac) 만들기 — Xcode 프로젝트 없이 swiftc 로.
#   ./build.sh debug   [나갈 폴더]   지금 맥 칩용 한 벌 · 개발용 통로(--url · --control) 있음
#   ./build.sh release [나갈 폴더]   애플 실리콘 + 인텔 한 파일 · dmg + zip
# 나갈 폴더를 안 적으면 $FT_DESK_OUT, 그것도 없으면 임시 폴더. 저장소 안에는 산출물을 남기지 않는다.
# 서명 = ad-hoc(인증서 없음). 'Developer ID' 가 생기면 FT_DESK_SIGN="Developer ID Application: …" 로 부르면 그걸로 서명한다(공증은 따로).
set -euo pipefail
cd "${0:A:h}"
MODE=${1:-debug}
OUT=${2:-${FT_DESK_OUT:-${TMPDIR:-/tmp}/freetiful-desk-mac}}
VER=$(tr -d '[:space:]' < ../version.txt)
MIN=14.0
NAME="프리티풀 어드민"
EXE=FreetifulDesk
ICON_SRC="../../ios/Freetiful App/Resources/Media.xcassets/AppIcon.appiconset/AppIcon.png"
# 유리 재질(macOS 26+)은 새 SDK 로 링크해야 나온다 → 정식 Xcode 가 있으면 그 SDK 로
if [[ -z ${DEVELOPER_DIR:-} && -d /Applications/Xcode.app/Contents/Developer ]]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
[[ $VER == <->.<->.<-> ]] || { echo "version.txt 가 이상해요: $VER"; exit 1; }
mkdir -p "$OUT/obj"

if [[ $MODE == release ]]; then ARCHS=(arm64 x86_64); FLAGS=(-O -whole-module-optimization); ID=com.freetiful.desk
else ARCHS=($(uname -m)); FLAGS=(-Onone -D DEBUG); ID=com.freetiful.desk.debug; NAME="$NAME 개발"; fi

BINS=()
for A in $ARCHS; do
  echo "· 만드는 중 $A ($MODE)"
  xcrun swiftc -swift-version 5 -target "$A-apple-macos$MIN" $FLAGS -module-name FreetifulDesk Sources/*.swift -o "$OUT/obj/$EXE-$A"
  BINS+=("$OUT/obj/$EXE-$A")
done

APP="$OUT/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if (( $#BINS > 1 )); then lipo -create $BINS -output "$APP/Contents/MacOS/$EXE"; else cp "$BINS[1]" "$APP/Contents/MacOS/$EXE"; fi
if [[ $MODE == release ]]; then xcrun strip -x "$APP/Contents/MacOS/$EXE"; fi
cp Info.plist "$APP/Contents/Info.plist"
PB=/usr/libexec/PlistBuddy
$PB -c "Set :CFBundleShortVersionString $VER" -c "Set :CFBundleVersion $VER" -c "Set :CFBundleIdentifier $ID" "$APP/Contents/Info.plist"
if [[ $MODE != release ]]; then
  $PB -c "Set :CFBundleName $NAME" -c "Set :CFBundleDisplayName $NAME" -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$APP/Contents/Info.plist"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ ! -f "$OUT/obj/AppIcon.icns" ]]; then
  rm -rf "$OUT/obj/AppIcon.iconset"
  xcrun swift icon.swift "$ICON_SRC" "$OUT/obj/AppIcon.iconset" mac
  iconutil -c icns "$OUT/obj/AppIcon.iconset" -o "$OUT/obj/AppIcon.icns"
fi
cp "$OUT/obj/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

SIGN=${FT_DESK_SIGN:--}
if [[ $MODE == release ]]; then codesign --force --options runtime --timestamp=none --sign "$SIGN" --identifier "$ID" "$APP"
else codesign --force --timestamp=none --sign - --identifier "$ID" "$APP"; fi
codesign --verify --deep --strict "$APP"
echo "· 프로그램 $(du -sh "$APP" | cut -f1)  $APP"

if [[ $MODE == release ]]; then
  ZIP="$OUT/FreetifulAdmin-mac-$VER.zip"; DMG="$OUT/FreetifulAdmin-mac-$VER.dmg"
  rm -f "$ZIP" "$DMG"
  ditto -c -k --keepParent "$APP" "$ZIP"
  STAGE="$OUT/obj/dmg"; rm -rf "$STAGE"; mkdir -p "$STAGE"
  ditto "$APP" "$STAGE/$NAME.app"; ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 "$DMG"
  rm -rf "$STAGE"
  lipo -info "$APP/Contents/MacOS/$EXE"
  ls -l "$ZIP" "$DMG"
fi
