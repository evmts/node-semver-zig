# Node version cores for Zig

Use this library when a compiler label contains a version and you need
to choose a release threshold. It implements the default string coercion
of [npm semver 7.7.3](https://www.npmjs.com/package/semver/v/7.7.3)
and a stricter parser for already normalized release cores. The library
needs only the Zig standard library. Neither parser allocates.

## Inspect compiler labels

Start in an empty directory on x86-64 Linux with Bash, Git and Zig 0.17.1.

```bash
git clone https://github.com/evmts/node-semver-zig.git
cd node-semver-zig
zig build
tool=./zig-out/bin/node-semver
labels='["Vyper 0.3.9+build.2","0.3.10","0.4.1","01.2.3"]'
"$tool" "$labels"
```

Each row gives the extracted version first, then the strict release core.
A missing or invalid value produces JSON null.

```json
[["0.3.9",null],["0.3.10","0.3.10"],["0.4.1","0.4.1"],[null,null]]
```

Supply a second argument to compare with a release. A value below the
threshold gives -1, an equal value gives 0 and a higher value gives 1.

```bash
"$tool" "$labels" 0.3.10
```

```json
[[-1,null],[0,0],[1,1],[null,null]]
```

Change the second label to `0.3.11`. Its pair becomes `[1,1]`.
This separate invocation keeps the original labels for the next check.

```bash
"$tool" '["0.3.11"]' 0.3.10
```

Expect `[[1,1]]`. Try an invalid threshold in a separate command.

```bash
"$tool" "$labels" v0.3.10
```

This exits 2 with `expected a normalized release threshold` on standard
error and empty standard output. Run the original command with
`0.3.10` to recover. Input must be a JSON array of strings of at most
32,768 bytes in total, including quotes and punctuation. Bad JSON, a
non-string, an invalid threshold or an oversized batch fails the whole
request with exit 2. An empty array returns `[]`.

## Use the library

Try [a Zig caller](examples/version.zig) from the same checkout.

```bash
zig run --dep node_semver -Mroot=examples/version.zig -Mnode_semver=src/root.zig
```

It prints `before`. The [caller test](tests/starter.sh) copies the
example into a temporary directory, changes the label to the exact
threshold, checks for `at or after`, then restores the input.

The public module is `node_semver`. Both parsing functions return
`?Version`. A successful result owns its three unsigned fields
`major`, `minor` and `patch`. Use `value.order(limit)` for a
`std.math.Order` result.

| Operation | When to use it | Example |
| --- | --- | --- |
| `coerce` | Find the first version in a label, as in `valid(coerce(text))` | `tool 3.2-beta` gives `3.2.0` |
| `parseCore` | Require exactly three normalized decimal components | `3.2.0` succeeds and `v3.2.0` fails |
| `order` | Compare numeric components from left to right | `0.3.9` precedes `0.3.10` |

Coercion searches for the first complete run of 1 to 16 ASCII digits.
A missing or longer minor or patch ends the match. Omitted components
default to zero. Captured leading zeroes or integers above
9,007,199,254,740,991 invalidate the match. The search stops even on
validation failure. For example, `01 then 2.3.4` returns null.

Validate your input type before comparing. A label with a prerelease
suffix loses that suffix during coercion. For metadata supplied as three
numbers, check that each is a nonnegative safe integer and use
`parseCore` on the joined string. Decide how to handle null before
ordering. The library does not implement npm ranges, prerelease ordering,
object coercion, loose parsing or right-to-left search.

## Verify and remove

Run these commands from the checkout. Expect eight tests per mode, the
caller and restoration checks, and successful input and output checks.

```bash
zig fmt --check build.zig build.zig.zon src tests examples
zig build test --summary all
zig build test -Doptimize=ReleaseSafe --summary all
bash tests/starter.sh
bash tests/streams.sh ./zig-out/bin/node-semver
```

To compare with npm, use Node 24.22.2, curl, OpenSSL, tar and network
access to the npm registry. The script verifies the SHA-512 digest from
the consuming applications' lockfiles and unpacks the reference in a
temporary directory. It leaves existing packages alone.

```bash
bash tests/compare.sh
```

Expect `7000 cases, 8 batches, 90328 checks, 0 mismatches`.

Keep the existing npm implementation in your application throughout the
trial. Run `rm -rf .zig-cache zig-out zig-pkg` from this fresh checkout to
remove local build outputs. Run `zig build` again to restore the command.

[Release notes](CHANGELOG.md) · [MIT license](LICENSE)
