#!/bin/sh
# Builds the library of the package for one platform: the needed parts of OpenCV behind the C interface of native/.
# It makes build/opencv/<platform>.tar.gz, next to a directory with the same files.
# Usage: scripts/build-opencv.sh macos-arm64|macos-x64|linux64|win64
#   macos-*  on a Mac with Xcode's command line tools, cmake
#   linux64  on Linux x86-64 with g++, the static libstdc++, cmake, python3
#   win64    on Linux with mingw-w64 (its variant with POSIX threads), cmake, python3
# It deletes nothing. Delete build/opencv/<platform> before building that platform again.
# OpenCV brings many other libraries. Only what is named here goes in, and its license has to go into the archive.
set -eu
cd "$(dirname "$0")/.."
ROOT=$PWD
OUT=$ROOT/build/opencv
PLATFORM=${1:-}
# The commit is what is checked: git makes sure that the files belong to it.
OPENCV_TAG=5.1.0 OPENCV_COMMIT=e4f78fbcf1a773fbed69e14500e8b734963eb585
JOBS=$(getconf _NPROCESSORS_ONLN)

case $PLATFORM in
  macos-arm64 | macos-x64 | linux64 | win64) ;;
  *) echo "Usage: $0 macos-arm64|macos-x64|linux64|win64" >&2; exit 2 ;;
esac

sum() {
  if command -v sha256sum > /dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d ' ' -f 1
}

mkdir -p "$OUT"
if [ -e "$OUT/$PLATFORM" ]; then
  echo "$OUT/$PLATFORM is there already. Delete it to build again." >&2
  exit 1
fi
if [ ! -d "$OUT/source" ]; then
  git -c advice.detachedHead=false clone -q --depth 1 --branch $OPENCV_TAG https://github.com/opencv/opencv "$OUT/source"
fi
if [ "$(git -C "$OUT/source" rev-parse HEAD)" != $OPENCV_COMMIT ] ||
  [ -n "$(git -C "$OUT/source" status --porcelain)" ]; then
  echo "$OUT/source is not what was expected. Delete it and try again." >&2
  exit 1
fi
WORK=$(mktemp -d "$OUT/work-$PLATFORM.XXXXXX")
mkdir "$WORK/result"

# Everything that OpenCV would look for on this computer is off, so that each platform gets the same.
set -- -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DBUILD_LIST=core,imgproc,objdetect \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_CXX_VISIBILITY_PRESET=hidden \
  -DCMAKE_VISIBILITY_INLINES_HIDDEN=ON \
  -DOPENCV_LICENSES_INSTALL_PATH=licenses -DOPENCV_FORCE_3RDPARTY_BUILD=ON -DOPENCV_ENABLE_NONFREE=OFF \
  -DCV_TRACE=OFF -DENABLE_CCACHE=OFF
for NAME in TESTS PERF_TESTS EXAMPLES DOCS JAVA OBJC PACKAGE ITT TBB CLAPACK IPP_IW HARFBUZZ \
  opencv_apps opencv_dnn opencv_python3 opencv_highgui opencv_imgcodecs opencv_videoio; do
  set -- "$@" -DBUILD_$NAME=OFF
done
for NAME in IPP ITT OPENCL LAPACK EIGEN PROTOBUF FLATBUFFERS HARFBUZZ KLEIDICV CAROTENE VA VA_INTEL DIRECTX DIRECTML \
  VTK QT GTK FFMPEG GSTREAMER V4L DSHOW MSMF AVFOUNDATION OBSENSOR WIN32UI \
  JASPER OPENJPEG JPEG PNG TIFF WEBP OPENEXR; do
  set -- "$@" -DWITH_$NAME=OFF
done
CXX=${CXX:-g++}
case $PLATFORM in
  macos-*)
    ARCH=arm64 SYSTEM=11.0 CXX=clang++
    [ "$PLATFORM" = macos-arm64 ] || ARCH=x86_64
    set -- "$@" -DCMAKE_OSX_ARCHITECTURES=$ARCH -DCMAKE_OSX_DEPLOYMENT_TARGET=$SYSTEM
    [ "$(uname -m)" = $ARCH ] || set -- "$@" -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR=$ARCH
    LIBRARY=libartiopencv.dylib
    ;;
  linux64)
    set -- "$@" "-DCMAKE_CXX_COMPILER=$CXX"
    LIBRARY=libartiopencv.so
    ;;
  win64)
    CXX=x86_64-w64-mingw32-g++-posix
    # GCC does not align the stack for AVX on Windows (its bug 54412), so the moves must not ask for it.
    MOVES=-Wa,-muse-unaligned-vector-move
    set -- "$@" -DCMAKE_C_FLAGS=$MOVES -DCMAKE_CXX_FLAGS=$MOVES
    set -- "$@" -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=AMD64 \
      -DCMAKE_C_COMPILER=x86_64-w64-mingw32-gcc-posix -DCMAKE_CXX_COMPILER=$CXX \
      -DCMAKE_RC_COMPILER=x86_64-w64-mingw32-windres -DCMAKE_FIND_ROOT_PATH=/usr/x86_64-w64-mingw32
    LIBRARY=artiopencv.dll
    ;;
esac
printf '%s\n' "$@" > "$WORK/options"

echo "$PLATFORM: cmake..."
cmake -S "$OUT/source" -B "$WORK/build" "$@" -DCMAKE_INSTALL_PREFIX="$WORK/installed" > "$WORK/configure.log" 2>&1 ||
  { tail -40 "$WORK/configure.log" >&2; exit 1; }
echo "$PLATFORM: make..."
cmake --build "$WORK/build" --parallel "$JOBS" --target install > "$WORK/make.log" 2>&1 ||
  { grep 'rror' "$WORK/make.log" | head -20 >&2; tail -20 "$WORK/make.log" >&2; exit 1; }

MODULES=$(sed -n 's/^-- *To be built: *//p' "$WORK/configure.log")
[ "$MODULES" = "core features flann geometry imgproc objdetect" ] || { echo "Other modules: $MODULES" >&2; exit 1; }
DEPENDENCIES=$(sed -n 's/^-- *3rdparty dependencies: *//p' "$WORK/configure.log")
[ "$DEPENDENCIES" = zlib ] || { echo "Other libraries: $DEPENDENCIES" >&2; exit 1; }

# One library with everything. Only the functions of artiocv.h can be seen from outside.
cd "$WORK"
HEADERS=$(dirname "$(find installed -path '*/opencv2/core.hpp')")
ARCHIVES=$(find installed -name '*.a')
set -- -std=c++17 -O2 -fPIC -fvisibility=hidden -Wall -Wextra "-I$(dirname "$HEADERS")" "-I$ROOT/native" \
  -DARTIOCV_BUILD "$ROOT/native/artiocv.cpp" -o "result/$LIBRARY"
case $PLATFORM in
  macos-*)
    # shellcheck disable=SC2086
    $CXX -arch $ARCH -mmacosx-version-min=$SYSTEM -dynamiclib -install_name "@loader_path/$LIBRARY" "$@" $ARCHIVES \
      -Wl,-dead_strip -Wl,-exported_symbol,'_artiocv_*'
    strip -x "result/$LIBRARY"
    codesign --force -s - "result/$LIBRARY"
    ;;
  linux64)
    printf '{ global: artiocv_*; local: *; };\n' > exports.map
    # shellcheck disable=SC2086
    $CXX -shared "$@" -Wl,--start-group $ARCHIVES -Wl,--end-group -static-libstdc++ -static-libgcc -lpthread -ldl -lm \
      -Wl,--gc-sections -Wl,--version-script=exports.map -Wl,-z,defs -Wl,-soname,$LIBRARY
    strip --strip-unneeded "result/$LIBRARY"
    ;;
  win64)
    # shellcheck disable=SC2086
    $CXX -shared "$@" -Wl,--start-group $ARCHIVES -Wl,--end-group -lole32 -static \
      -Wl,--gc-sections -Wl,--exclude-all-symbols
    x86_64-w64-mingw32-strip --strip-unneeded "result/$LIBRARY"
    ;;
esac

cd "$WORK/result"
cp "$OUT/source/LICENSE" LICENSE-OpenCV.txt
{
  sed "s/@VERSION@/$OPENCV_TAG/g; s/@COMMIT@/$OPENCV_COMMIT/g" "$ROOT/scripts/opencv-notice.txt"
  echo
  cat "$OUT/source/COPYRIGHT"
} > NOTICE.txt
{
  echo "Licenses of the parts of $LIBRARY that others than the OpenCV project have written, and all other notices"
  echo "in the sources that it was built from."
  echo
  find "$WORK/installed" -path '*/licenses/*' -type f | sort | while read -r FILE; do
    printf '%0100d\n' 0 | tr 0 =
    printf '%s\n\n' "${FILE##*/}"
    cat "$FILE"
    echo
  done
  # shellcheck disable=SC2086
  python3 -I "$ROOT/scripts/collect-notices.py" "$OUT/source" $MODULES
  if [ "$PLATFORM" = win64 ]; then
    printf '%0100d\n' 0 | tr 0 =
    printf 'mingw-w64, the C runtime\n\n'
    cat /usr/share/doc/mingw-w64-common/copyright
  fi
} > THIRD-PARTY.txt
chmod 644 ./*
export LC_ALL=C
COPYFILE_DISABLE=1 tar --format ustar -czf "$OUT/$PLATFORM.tar.gz" *
# As "arti library pack" counts it
for NAME in *; do
  echo "$(sum "$NAME")  $NAME"
done > "$WORK/files.txt"
echo "$PLATFORM: \"hash\": \"sha256:$(sum "$WORK/files.txt")\"" | tee "$OUT/$PLATFORM.hash"
mv "$WORK/result" "$OUT/$PLATFORM"
ls -l "$OUT/$PLATFORM"
