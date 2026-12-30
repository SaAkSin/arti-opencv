#!/bin/sh
# Compiles and runs the tests that need only Free Pascal and the library. Set FPC to the compiler.
# The library comes from scripts/build-opencv.sh, or ARTI_OPENCV names its directory. On Windows this needs Git Bash.
set -e
cd "$(dirname "$0")/.."
case "$(uname -sm)" in
  "Darwin arm64") PLATFORM=macos-arm64 ;;
  Darwin*) PLATFORM=macos-x64 ;;
  MINGW* | MSYS*) PLATFORM=win64 ;;
  *) PLATFORM=linux64 ;;
esac
OUT=build/tests/images
mkdir -p "$OUT"
ARTI_OPENCV=${ARTI_OPENCV:-$PWD/build/opencv/$PLATFORM}
export ARTI_OPENCV
# shellcheck disable=SC2086
"${FPC:-fpc}" $FPCFLAGS -Mdelphi -Sh -vew -gl -gh -Cr -Co -Fusrc "-FU$OUT" "-FE$OUT" tests/ImageTests.dpr
HEAPTRC="log=$OUT/heap-$$.log" "$OUT/ImageTests" tests/images
grep '^0 unfreed memory blocks' "$OUT/heap-$$.log"
