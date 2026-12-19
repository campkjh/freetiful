#!/bin/sh
# '프리티풀 카톡 옮기기' 앱 만들기(261219).
# 왜 앱인가: launchd 가 node 를 바로 돌리면 macOS 가 카톡 데이터(다른 앱 데이터) 접근을 매번 묻는다(허용해도 또 물음).
#   앱(번들)이 돌리면 처음 한 번 '프리티풀 카톡 옮기기 … 허용' 뒤로 기억된다. relay.mjs 는 앱 밖에 둬서 고쳐도 다시 허용할 필요가 없다.
# 켜 두기는 LaunchAgent com.freetiful.kakao-relay(2분마다 안 돌면 open -a) 가 한다.
set -e
A="$HOME/Applications/FreetifulKakaoRelay.app"
N="$HOME/.nvm/versions/node/v20.20.2/bin/node"
R="$HOME/freetiful-kakao-relay/relay.mjs"
L="$HOME/Library/Logs/freetiful-kakao-relay.log"
mkdir -p "$HOME/Applications"
osacompile -o "$A" -e "do shell script \"'$N' '$R' >> '$L' 2>&1\""
P="$A/Contents/Info.plist"
plutil -replace CFBundleName -string "프리티풀 카톡 옮기기" "$P"
plutil -replace CFBundleDisplayName -string "프리티풀 카톡 옮기기" "$P"
plutil -replace CFBundleIdentifier -string "com.freetiful.kakao-relay" "$P"
plutil -replace LSUIElement -bool true "$P"
codesign --force --deep -s - "$A"
