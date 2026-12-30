#!/usr/bin/env bash
set -euo pipefail
exe=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
match() {
  local expected="$1"
  shift
  "$exe" "$@" >"$work/out" 2>"$work/err"
  test ! -s "$work/err"
  printf '%s\n' "$expected" | diff -u - "$work/out"
}
reject() {
  local reason="$1" result=0
  shift
  "$exe" "$@" >"$work/out" 2>"$work/err" || result=$?
  test "$result" = 2
  test ! -s "$work/out"
  grep -Fq "$reason" "$work/err"
}

input='["Vyper 0.3.9+build.2","0.3.10","0.4.1","01.2.3"]'
match '[["0.3.9",null],["0.3.10","0.3.10"],["0.4.1","0.4.1"],[null,null]]' "$input"
match '[[-1,null],[0,0],[1,1],[null,null]]' "$input" 0.3.10
match '[]' '[]'
reject 'usage'
reject 'usage' '[]' 0.3.10 extra
reject 'threshold' "$input" 'v1.0.0'
reject 'threshold' "$input" '2'
reject 'ExpectedStringArray' '{}'
reject 'ExpectedString' '["1.2.3",null]'
reject 'ExpectedString' '[[49,46,50,46,51]]'
reject 'ExpectedString' '[123]'
reject 'ExpectedString' '[true]'
reject 'UnexpectedEndOfInput' '["1.0"'
printf -v padding '%32764s' ''
match '[[null,null]]' "[\"$padding\"]"
reject 'BatchTooLarge' "[\"$padding \"]"
match '[["1.0.0",null]]' '["1"]'
echo "Verified JSON, diagnostics, the 32768-byte limit and recovery"
