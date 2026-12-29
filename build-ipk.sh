#!/bin/sh

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
CONTROL="$ROOT/control"
PAYLOAD="$ROOT/payload"
RUN_HEADER="$ROOT/run-header.sh"
OUT="$ROOT/outputs"
PKG="luci-app-leigod-helper"
VERSION="1.0.0"
RELEASE="1"
BASENAME="${PKG}_${VERSION}-${RELEASE}_all"

for required in "$CONTROL/control" "$PAYLOAD" "$RUN_HEADER"; do
	if [ ! -e "$required" ]; then
		echo "Missing required build input: $required" >&2
		exit 1
	fi
done

BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT

mkdir -p "$BUILD/control" "$BUILD/data" "$OUT"
cp -a "$CONTROL/." "$BUILD/control/"
cp -a "$PAYLOAD/." "$BUILD/data/"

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
printf '%s\n' '2.0' > "$BUILD/debian-binary"

tar --sort=name --owner=0 --group=0 --numeric-owner \
	-C "$BUILD" -czf "$OUT/${BASENAME}.ipk" \
	./debian-binary ./control.tar.gz ./data.tar.gz

cat "$RUN_HEADER" "$OUT/${BASENAME}.ipk" >"$OUT/${BASENAME}.run"
chmod 755 "$OUT/${BASENAME}.run"

echo "Built ${PKG} ${VERSION}-${RELEASE} (all)"
echo "  debian-binary: 2.0 (generated)"
echo "  $OUT/${BASENAME}.ipk"
echo "  $OUT/${BASENAME}.run"
