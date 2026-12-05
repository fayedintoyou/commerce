#!/bin/sh
# Builds dist/Commerce-<version>.zip, ready to unzip into Interface/AddOns.
# Version: the first argument, else `git describe`, else "dev".
set -eu
cd "$(dirname "$0")/.."
version="${1:-$(git describe --tags --always --dirty 2>/dev/null || echo dev)}"
rm -rf dist/build && mkdir -p dist/build
cp -R Commerce dist/build/Commerce
sed "s/@version@/$version/" Commerce/Commerce.toc > dist/build/Commerce/Commerce.toc
cp LICENSE dist/build/Commerce/LICENSE
(cd dist/build && rm -f "../Commerce-$version.zip" && TZ=UTC find Commerce -exec touch -t 202601010000 {} + && find Commerce -type f | sort | zip -X -q "../Commerce-$version.zip" -@)
rm -rf dist/build
# Every file the .toc loads must be in the zip (and so must exist): a missing one fails silently in the game.
listed="$(unzip -Z1 "dist/Commerce-$version.zip")"
grep -v '^#' Commerce/Commerce.toc | grep '\.lua' | tr -d '\r' | tr '\\' '/' | while read -r path; do
  echo "$listed" | grep -qxF "Commerce/$path" || { echo "package: Commerce.toc lists $path, which isn't in the zip" >&2; exit 1; }
done
echo "dist/Commerce-$version.zip"
