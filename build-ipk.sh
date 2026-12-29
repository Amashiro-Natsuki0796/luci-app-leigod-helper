#!/bin/sh

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/src/luci-app-leigod-helper"
OUT="$ROOT/outputs"
PKG="luci-app-leigod-helper"
VERSION="1.0.0"
RELEASE="1"
BASENAME="${PKG}_${VERSION}-${RELEASE}_all"

BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT

mkdir -p "$BUILD/control" "$BUILD/data" "$OUT"
cp -a "$SRC/control/." "$BUILD/control/"
cp -a "$SRC/payload/." "$BUILD/data/"

find "$BUILD/data" -type d -exec chmod 755 {} +
find "$BUILD/data" -type f -exec chmod 644 {} +
chmod 755 \
	"$BUILD/control/postinst" \
	"$BUILD/control/prerm" \
	"$BUILD/control/postrm" \
	"$BUILD/data/etc/init.d/leigod-manual-sync" \
	"$BUILD/data/usr/local/sbin/leigod-manual-sync"

INSTALLED_KB=$(du -sk "$BUILD/data" | awk '{print $1}')
sed -i "s/^Installed-Size:.*/Installed-Size: ${INSTALLED_KB}/" "$BUILD/control/control"

tar --sort=name --owner=0 --group=0 --numeric-owner \
	-C "$BUILD/control" -czf "$BUILD/control.tar.gz" .
tar --sort=name --owner=0 --group=0 --numeric-owner \
	-C "$BUILD/data" -czf "$BUILD/data.tar.gz" .
cp "$ROOT/src/debian-binary" "$BUILD/debian-binary"

tar --sort=name --owner=0 --group=0 --numeric-owner \
	-C "$BUILD" -czf "$OUT/${BASENAME}.ipk" \
	./debian-binary ./control.tar.gz ./data.tar.gz

cat "$SRC/run-header.sh" "$OUT/${BASENAME}.ipk" >"$OUT/${BASENAME}.run"
chmod 755 "$OUT/${BASENAME}.run"

echo "Built:"
echo "  $OUT/${BASENAME}.ipk"
echo "  $OUT/${BASENAME}.run"
