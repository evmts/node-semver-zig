#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
lib=$PWD/src/root.zig
cp examples/version.zig "$work"
cd "$work"
check() {
  zig build-exe --dep node_semver -Mroot=version.zig -Mnode_semver="$lib" -femit-bin=check
  ./check >result
  printf '%s\n' "$1" | diff -u - result
}
check before
sed -i 's/0\.3\.9/0.3.10/' version.zig
check 'at or after'
sed -i 's/0\.3\.10+build/0.3.9+build/' version.zig
check before
echo "Verified a separate Zig caller, threshold change and restoration"
