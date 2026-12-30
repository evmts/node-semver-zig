#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
curl --retry 2 -fsSL https://registry.npmjs.org/semver/-/semver-7.7.3.tgz -o "$scratch/semver.tgz"
test "$(openssl dgst -sha512 -binary "$scratch/semver.tgz" | openssl base64 -A)" = SdsKMrI9TdgjdweUSR9MweHA4EJ8YxHn8DFaDisvhVlUOe4BF1tLD7GAj0lIqWVl+dPb/rExr0Btby5loQm20Q==
mkdir -p "$scratch/node_modules/semver"
tar xfz "$scratch/semver.tgz" -C "$scratch/node_modules/semver" --strip-components=1
cp tests/compare.mjs "$scratch/"
node "$scratch/compare.mjs" "$PWD/zig-out/bin/node-semver"
