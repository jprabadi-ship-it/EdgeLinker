#!/bin/zsh
set -euo pipefail
# EdgeLinker.app を作る。
#   build-app.sh          テストをして /tmp/edgelinker-stage/EdgeLinker.app に作る
#   build-app.sh install  さらに /Applications へ入れて起動する
project_dir="${0:A:h:h}"
stage="/tmp/edgelinker-stage"
app="$stage/EdgeLinker.app"
rm -rf "$stage" && mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# -target を明示しないと既定が実際の OS より新しくなり、open が -10825 で失敗する
swiftc -swift-version 5 -target arm64-apple-macos14.0 "$project_dir"/Sources/{Geometry,Arrange}.swift "$project_dir"/Tests/main.swift -o "$stage/tests" &
tests=$!
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos14.0 "$project_dir"/Sources/*.swift -o "$stage/$arch" &
done
wait $tests; "$stage/tests"
wait
lipo -create "$stage/arm64" "$stage/x86_64" -output "$app/Contents/MacOS/EdgeLinker"
cp "$project_dir/Resources/Info.plist" "$app/Contents/"
cp "$project_dir/Resources/AppIcon.icns" "$app/Contents/Resources/"
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')
codesign --force --options runtime --timestamp --sign "${identity:?Developer ID Application 証明書がありません}" "$app"
codesign --verify --strict "$app"

if [[ "${1:-}" == install ]]; then
  pkill -x EdgeLinker || true
  for _ in {1..50}; do pgrep -x EdgeLinker >/dev/null || break; sleep 0.1; done
  # 上書きコピーは次の起動が Code Signature Invalid で落ちるので、消してから入れる
  rm -rf /Applications/EdgeLinker.app
  ditto "$app" /Applications/EdgeLinker.app
  open -a /Applications/EdgeLinker.app
fi
echo "$app"
