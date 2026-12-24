#!/bin/zsh
# 中身は scripts/build-app.sh
#   ./build.sh          テストして作る（/tmp/edgelinker-stage/EdgeLinker.app）
#   ./build.sh install  /Applications に入れて起動する
exec "${0:A:h}/scripts/build-app.sh" "$@"
