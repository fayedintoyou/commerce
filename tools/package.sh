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
echo "dist/Commerce-$version.zip"
