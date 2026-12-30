#!/bin/sh
set -e

TMP_IPK="/tmp/luci-app-leigod-helper_1.0.0-4_all.ipk"
trap 'rm -f "$TMP_IPK"' EXIT

START_LINE=$(awk '/^__LEIGOD_IPK_ARCHIVE__$/{print NR + 1; exit}' "$0")
tail -n +"$START_LINE" "$0" >"$TMP_IPK"

opkg install "$TMP_IPK"
exit 0

__LEIGOD_IPK_ARCHIVE__
