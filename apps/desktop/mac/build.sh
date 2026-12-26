#!/bin/zsh
# 프리티풀 어드민(Mac) 만들기 — Xcode 프로젝트 없이 swiftc 로. 화면은 아이폰 앱과 같은 코드(apps/ios/Freetiful App/Native)를
# Mac Catalyst 로 컴파일하고, 창 · 사이드바 · 메뉴 막대 · 알림 · 업데이트는 App/ 과 Kit/(AppKit 묶음)이 맡는다.
#   ./build.sh debug   [나갈 폴더]   지금 맥 칩용 한 벌 · 바뀐 파일만 다시 · 시험 통로(--control) 있음
#   ./build.sh release [나갈 폴더]   애플 실리콘 + 인텔 한 파일 · dmg + zip
# 나갈 폴더를 안 적으면 $FT_DESK_OUT, 그것도 없으면 임시 폴더. 저장소 안에는 산출물을 남기지 않는다.
# 서명 = ad-hoc(인증서 없음). 'Developer ID' 가 생기면 FT_DESK_SIGN="Developer ID Application: …" 로 부르면 그걸로 서명한다(공증은 따로).
set -euo pipefail
cd "${0:A:h}"
MODE=${1:-debug}
OUT=${2:-${FT_DESK_OUT:-${TMPDIR:-/tmp}/freetiful-desk-mac}}
VER=$(tr -d '[:space:]' < version.txt)
IOS=18.0; MIN=15.0   # iOS 18.0 짜리 화면 = macOS 15.0 부터
NAME="프리티풀 어드민"; EXE=FreetifulDesk; ID=com.freetiful.desk
IA="${PWD:h:h}/ios/Freetiful App"
if [[ -z ${DEVELOPER_DIR:-} && -d /Applications/Xcode.app/Contents/Developer ]]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
[[ $VER == <->.<->.<-> ]] || { echo "version.txt 가 이상해요: $VER"; exit 1; }
SDK=$(xcrun --sdk macosx --show-sdk-path)
if [[ $MODE == release ]]; then ARCHS=(${=FT_DESK_ARCHS:-arm64 x86_64}); else ARCHS=($(uname -m)); ID=$ID.debug; NAME="$NAME 개발"; fi
mkdir -p "$OUT/obj"; OUT=${OUT:A}

BINS=(); KITS=()
for A in $ARCHS; do
  O="$OUT/obj/$MODE-$A"; mkdir -p "$O"
  T="$A-apple-ios$IOS-macabi"
  FL=(-sdk "$SDK" -target $T -swift-version 5 -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift")
  if [[ ! -f "$O/OneSignalFramework.o" || Stub/OneSignalFramework.swift -nt "$O/OneSignalFramework.o" ]]; then
    ( S="$PWD/Stub/OneSignalFramework.swift"; cd "$O"; xcrun swiftc $FL -parse-as-library -O -emit-module -emit-object -module-name OneSignalFramework "$S" )
  fi
  python3 -I - "$IA/Native" "$PWD" "$O" <<'PY'
import sys, os, json, hashlib
N, M, O = sys.argv[1:4]
skip = {'FTRoot.swift', 'FTTabsController.swift'}   # 맥에는 App/MacRoot.swift 가 이 자리에 들어간다
files = [os.path.join(d, f) for d, _, fs in os.walk(N) for f in fs if f.endswith('.swift') and not (d.endswith('/Shell') and f in skip)]
files += [os.path.join(M, 'App', f) for f in os.listdir(M + '/App') if f.endswith('.swift')] + [M + '/Kit/DeskBridge.swift']
files.sort()
m = {'': {'swift-dependencies': O + '/master.swiftdeps', 'object': O + '/whole.o'}}
for f in files:
    k = O + '/' + os.path.basename(f)[:-6] + '-' + hashlib.md5(f.encode()).hexdigest()[:6]
    m[f] = {'object': k + '.o', 'swift-dependencies': k + '.swiftdeps', 'diagnostics': k + '.dia'}
open(O + '/ofm.json', 'w').write(json.dumps(m))
open(O + '/files.txt', 'w').write('\n'.join('"' + f + '"' for f in files))
PY
  # 모듈 이름은 아이폰 앱과 같게(에셋 · 저장 이름이 어긋나지 않게)
  if [[ $MODE == release ]]; then OPT=(-O -whole-module-optimization -num-threads 6); else OPT=(-Onone -DDEBUG -incremental -enable-batch-mode -j ${FT_JOBS:-4}); fi
  echo "· 만드는 중 $A ($MODE)"
  t0=$(date +%s)
  nice -n 3 xcrun swiftc $FL $OPT -module-name Freetiful_App -parse-as-library -enable-bare-slash-regex -suppress-warnings -output-file-map "$O/ofm.json" \
    -I "$O" @"$O/files.txt" "$O/OneSignalFramework.o" -o "$O/$EXE" > "$O/build.log" 2>&1 || { grep -E "error:" "$O/build.log" | sed "s#$IA/##" | sort -u | head -${FT_MAX:-50}; echo "실패 $(( $(date +%s) - t0 ))초 · $O/build.log"; exit 1; }
  echo "· 컴파일 $(( $(date +%s) - t0 ))초"
  if [[ ! -f "$O/DeskKit" || -n $(find Kit -name '*.swift' -newer "$O/DeskKit") ]]; then
    KO=(-O); [[ $MODE == release ]] || KO=(-Onone -DDEBUG)
    xcrun swiftc -sdk "$SDK" -target "$A-apple-macos$MIN" -swift-version 5 $KO -suppress-warnings -parse-as-library -module-name DeskKit -emit-library Kit/*.swift -o "$O/DeskKit" -Xlinker -install_name -Xlinker @rpath/DeskKit
  fi
  BINS+=("$O/$EXE"); KITS+=("$O/DeskKit")
done
[[ $MODE == check ]] && exit 0

APP="$OUT/$NAME.app"; C="$APP/Contents"; B="$C/PlugIns/DeskKit.bundle/Contents"
rm -rf "$APP"
mkdir -p "$C/MacOS" "$C/Resources" "$B/MacOS"
if (( $#BINS > 1 )); then lipo -create $BINS -output "$C/MacOS/$EXE"; lipo -create $KITS -output "$B/MacOS/DeskKit"; else cp "$BINS[1]" "$C/MacOS/$EXE"; cp "$KITS[1]" "$B/MacOS/DeskKit"; fi
if [[ $MODE == release ]]; then xcrun strip -x "$C/MacOS/$EXE" "$B/MacOS/DeskKit"; fi
PB=/usr/libexec/PlistBuddy
cp Info.plist "$C/Info.plist"
$PB -c "Set :CFBundleShortVersionString $VER" -c "Set :CFBundleVersion $VER" -c "Set :CFBundleIdentifier $ID" "$C/Info.plist"
if [[ $MODE != release ]]; then
  $PB -c "Set :CFBundleName $NAME" -c "Set :CFBundleDisplayName $NAME" -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$C/Info.plist"
  [[ -n ${FT_FAMILY:-} ]] && $PB -c "Set :UIDeviceFamily:0 $FT_FAMILY" "$C/Info.plist"
fi
$PB -c "Add :CFBundleExecutable string DeskKit" -c "Add :CFBundleIdentifier string $ID.kit" -c "Add :CFBundlePackageType string BNDL" -c "Add :NSPrincipalClass string DeskKit" \
  -c "Add :CFBundleShortVersionString string $VER" -c "Add :CFBundleVersion string $VER" -c "Add :CFBundleInfoDictionaryVersion string 6.0" "$B/Info.plist" >/dev/null
printf 'APPL????' > "$C/PkgInfo"

# 그림(에셋) — 바뀌었을 때만 다시
CAR="$OUT/obj/assets"; R="$IA/Resources"
if [[ ! -f "$CAR/Assets.car" || -n $(find "$R" Mono.xcassets -newer "$CAR/Assets.car" -type f | head -1) ]]; then
  echo "· 그림 묶는 중"; rm -rf "$CAR"; mkdir -p "$CAR"
  xcrun actool "$R"/*.xcassets Mono.xcassets --compile "$CAR" --platform macosx --ui-framework-family uikit --target-device mac --minimum-deployment-target $MIN --output-format human-readable-text > "$OUT/obj/actool.log" 2>&1 || { tail -20 "$OUT/obj/actool.log"; exit 1; }
fi
cp "$CAR/Assets.car" "$C/Resources/"
find "$R/Fonts" -name 'Pretendard-*.otf' -exec cp {} "$C/Resources/" \;
[[ -d "$R/Lottie" ]] && find "$R/Lottie" -type f -name '*.json' -exec cp {} "$C/Resources/" \;
if [[ ! -f "$OUT/obj/AppIcon.icns" ]]; then
  rm -rf "$OUT/obj/AppIcon.iconset"
  xcrun swift icon.swift "$R/Media.xcassets/AppIcon.appiconset/AppIcon.png" "$OUT/obj/AppIcon.iconset" mac
  iconutil -c icns "$OUT/obj/AppIcon.iconset" -o "$OUT/obj/AppIcon.icns"
fi
cp "$OUT/obj/AppIcon.icns" "$C/Resources/AppIcon.icns"
cp "$OUT/obj/AppIcon.iconset/icon_256x256.png" "$C/Resources/mac-icon.png"

SIGN=${FT_DESK_SIGN:--}
# 보조 묶음을 프로그램이 불러오므로 강화 런타임은 인증서로 서명할 때만 켠다(ad-hoc 은 서로 다른 서명으로 여겨 막힌다)
RT=(); [[ $SIGN != "-" ]] && RT=(--options runtime)
codesign --force $RT --timestamp=none --sign "$SIGN" --identifier "$ID.kit" "$C/PlugIns/DeskKit.bundle"
codesign --force $RT --timestamp=none --sign "$SIGN" --identifier "$ID" "$APP"
codesign --verify --deep --strict "$APP"
echo "· 프로그램 $(du -sh "$APP" | cut -f1)  $APP"

if [[ $MODE == release ]]; then
  ZIP="$OUT/FreetifulAdmin-mac-$VER.zip"; DMG="$OUT/FreetifulAdmin-mac-$VER.dmg"
  rm -f "$ZIP" "$DMG"
  ditto -c -k --keepParent "$APP" "$ZIP"
  STAGE="$OUT/obj/dmg"; rm -rf "$STAGE"; mkdir -p "$STAGE"
  ditto "$APP" "$STAGE/$NAME.app"; ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format ULMO "$DMG"
  rm -rf "$STAGE"
  lipo -info "$C/MacOS/$EXE"
  ls -l "$ZIP" "$DMG"
fi
