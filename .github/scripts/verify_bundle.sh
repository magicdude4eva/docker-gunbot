#!/usr/bin/env bash
# Sanity-check a downloaded Gunbot bundle without executing anything in it.
# Usage: verify_bundle.sh ZIP BINARY [CONFIG_FILE...]
#
# The zip must be intact and contain exactly BINARY (a large x86-64 Linux ELF
# executable) and the listed JSON config files. A matching sha256 only proves the
# download equals what upstream announced; this also catches a swapped payload.
set -euo pipefail

zip="$1" binary="$2"
shift 2
min_binary_bytes=$((100 * 1024 * 1024))

fail() {
  echo "::error title=Bundle sanity check failed::$(basename "$zip"): $1"
  exit 1
}

unzip -tqq "$zip" >/dev/null 2>&1 || fail "not an intact zip archive"

# Exact file list; macOS resource-fork entries are never extracted, so ignore them
actual=$(unzip -Z1 "$zip" | grep -v '^__MACOSX/' | LC_ALL=C sort || true)
expected=$(printf '%s\n' "$binary" "$@" | LC_ALL=C sort)
[ "$actual" = "$expected" ] || fail "unexpected contents: $(echo "$actual" | head -20 | paste -sd' ') (expected: $(echo "$expected" | paste -sd' '))"

size=$(unzip -p "$zip" "$binary" | wc -c)
[ "$size" -ge "$min_binary_bytes" ] || fail "$binary is only $size bytes"

# ELF magic, 64-bit, little-endian; e_machine 0x3e (x86-64) at offset 18.
# head closes the pipe early, so ignore unzip's SIGPIPE.
header=$({ unzip -p "$zip" "$binary" 2>/dev/null || true; } | head -c 20 | od -An -v -tx1 | tr -d ' \n')
[[ "$header" == 7f454c460201*3e00 ]] || fail "$binary is not an x86-64 Linux executable (header $header)"

for config in "$@"; do
  unzip -p "$zip" "$config" | jq -e 'type == "object"' >/dev/null 2>&1 || fail "$config is not a JSON object"
done

echo "Bundle sanity check passed: $binary ($size bytes, x86-64 ELF)${*:+, configs: $*}"
