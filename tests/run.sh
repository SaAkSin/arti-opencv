#!/bin/sh
# Runs all tests: those of the images, and those of the components with Arti Studio but without a screen.
# ARTI_STUDIO is the folder of the sources of Arti Studio, when it is not next to this one.
set -e
cd "$(dirname "$0")/.."
ROOT=$PWD
STUDIO=${ARTI_STUDIO:-$ROOT/../arti-studio}
if [ ! -f "$STUDIO/scripts/fpc.sh" ]; then
  echo "Set ARTI_STUDIO to the sources of Arti Studio. tests/run-images.sh needs only Free Pascal." >&2
  exit 2
fi
tests/run-images.sh
OUT=$ROOT/build/tests
mkdir -p "$OUT/unit" "$OUT/design"
# The .dpk has to name every unit.
sed -n "s|.* in '\.\./\(.*\)'.*|\1|p" packages/*.dpk | sort > "$OUT/listed"
find src design -name '*.pas' | sort > "$OUT/found"
diff "$OUT/listed" "$OUT/found"
case "$(uname -sm)" in
  "Darwin arm64") PLATFORM=macos-arm64 ;;
  Darwin*) PLATFORM=macos-x64 ;;
  *) PLATFORM=linux64 ;;
esac
ARTI_OPENCV=${ARTI_OPENCV:-$ROOT/build/opencv/$PLATFORM}
ARTI_OPENCV_IMAGES=$ROOT/tests/images
export ARTI_OPENCV ARTI_OPENCV_IMAGES
cd "$STUDIO"
STUDIO=$PWD
[ -x build/arti ] || scripts/build-arti.sh
(cd "$ROOT" && "$STUDIO/build/arti" install)
. scripts/fpc.sh
compile "@$ROOT/arti.cfg" -dVCL_HEADLESS -gl -Fusrc/testing "-Fu$ROOT/tests/Unit" \
  "-FU$OUT/unit" "-FE$OUT" "$ROOT/tests/PackageTests.dpr"
"$OUT/PackageTests"
compile "@$ROOT/arti.cfg" -dVCL_HEADLESS -gl -Fusrc/ide "-FU$OUT/design" "-FE$OUT" "$ROOT/tests/DesignTests.dpr"
"$OUT/DesignTests" "$(ls "$ROOT"/packages/*.dpk)"
