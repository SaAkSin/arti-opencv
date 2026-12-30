#!/bin/sh
# Makes the release with the libraries, when it is not there yet. .github/workflows/libraries.yml runs this on main.
# It needs gh. Usage: scripts/publish-opencv.sh <artifacts>
# Afterwards the hashes that it shows go into arti.json, together with the addresses.
set -eu
ARTIFACTS=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
# Another build of the same version gets the next number. What is in a release never changes.
RELEASE=opencv-5.1.0-1
TAG=$(sed -n 's/^OPENCV_TAG=\([^ ]*\) .*/\1/p' scripts/build-opencv.sh)
case $RELEASE in
  "opencv-$TAG-"*) ;;
  *) echo "The release $RELEASE is not for OpenCV $TAG." >&2; exit 1 ;;
esac

if gh release view "$RELEASE" --repo "$GITHUB_REPOSITORY" > /dev/null 2>&1; then
  echo "$RELEASE is there already. A new build needs a new name in this script."
  exit 0
fi
mkdir -p build/release
for PLATFORM in macos-arm64 macos-x64 linux64 win64; do
  cp "$ARTIFACTS/$PLATFORM/$PLATFORM.tar.gz" build/release/
done
{
  cat scripts/opencv-release.md
  printf '\n```text\n'
  cat "$ARTIFACTS"/*/*.hash
  printf '```\n'
} > build/release/notes.md
gh release create "$RELEASE" build/release/*.tar.gz --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --latest=false \
  --title "OpenCV $TAG" --notes-file build/release/notes.md
cat build/release/notes.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
