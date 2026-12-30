// Deterministic oracle comparison: native node-semver CLI vs npm semver 7.7.3.
// Usage: bash tests/compare.sh   (build ./zig-out/bin/node-semver first)
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import semver from 'semver';

const BIN = process.argv[2];
assert.ok(BIN);
const MAX_PAYLOAD_BYTES = 32_000; // strictly below 32 KiB
const TARGET_CASES = 7000;
const THRESHOLDS = ['0.3.5', '0.3.10', '0.4.1'];
const CORE = /^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$/;
assert.equal(createRequire(import.meta.url)('semver/package.json').version, '7.7.3');

// mulberry32: fixed seed, so every run produces the same cases.
let state = 0x5e37e773;
const random = () => {
  state = (state + 0x6d2b79f5) | 0;
  let t = Math.imul(state ^ (state >>> 15), 1 | state);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const int = (n) => Math.floor(random() * n);
const pick = (list) => list[int(list.length)];

const cases = new Set();
const numericJoins = new Set();
const add = (...texts) => texts.forEach((text) => cases.add(text));

const NUMBERS = ['0', '1', '3', '4', '5', '9', '10', '11', '00', '01', '007', '999999999999999',
  '9007199254740990', '9007199254740991', '9007199254740992', '9007199254740993',
  '9999999999999999', '0000000000000001', '10000000000000000', '00000000000000001',
  '12345678901234567', '90071992547409910', '18446744073709551616', '7'.repeat(40)];
// U+0130, U+0131, and U+012E have the low bytes of '0', '1', and '.'.
const DELIMITERS = ['..', '-', '+', ' ', '\t', '\n', '\r\n', '\u0000', '_', '/', ',', ':', '"', '\\',
  '\u007f', '\u00a0', '\u00e9', 'e\u0301', '\u200b', '\u2028', '\ufeff', '\u7248', '\u{1f680}',
  '\uff0e', '\uff11', '\u0663', '\u{1d7cf}', '\u0130', '\u0131', '\u012e'];
const WORDS = ['v', 'V', '=', 'x', '*', '^', '~', '>=', 'alpha', '-beta.1', '-rc.0', '+build.5',
  '-0', '-01', 'e+21', 'NaN', 'Infinity', 'node', 'version '];

// Every short string over a small alphabet: covers partial components and dot placement.
let layer = [''];
add('');
for (let length = 1; length <= 5; length++) {
  layer = layer.flatMap((prefix) => ['0', '1', '.', '-'].map((char) => prefix + char));
  add(...layer);
}
// Dense grid around the thresholds, both bare and wrapped.
for (const major of [0, 1]) for (let minor = 0; minor <= 5; minor++) for (let patch = 0; patch <= 12; patch++) {
  const core = `${major}.${minor}.${patch}`;
  add(core, `v${core}`, ` ${core}`, `${core}\n`, `${core}\u0000`, `${core}-beta.1`, `${core}+b.7`, `${core}.9`);
}
// Each boundary number in each component position, plus later-match candidates.
for (const n of NUMBERS) {
  add(n, `${n}.2`, `1.${n}`, `${n}.2.3`, `1.${n}.3`, `1.2.${n}`, `${n}.${n}.${n}`, `a${n}b`,
    `${n} 4.5.6`, `${n}.2.3 4.5.6`, `1.${n}.3 4.5.6`, `1.2.${n}-4.5.6`, `-${n}.0.1`, `x${n}.${n}y0.3.5`);
}
// Each delimiter and word in each structural position.
for (const d of [...DELIMITERS, ...WORDS]) {
  add(d, `${d}0.3.5`, `0.3.10${d}`, `0${d}4.1`, `0.4${d}1`, `0${d}4${d}1`, `0.${d}4.1`,
    `${d}${d}1.2.3${d}`, `0.3.1${d}0`, `10000000000000000${d}0.4.1`, `01.2.3${d}4.5.6`);
}
add('1'.repeat(10_000) + '.2.3', ' '.repeat(5000) + '0.3.5', '\u0000'.repeat(2000) + '0.3.10',
  '\u{1f680}'.repeat(2000) + '0.4.1', '1.'.repeat(4000), '0.4.1' + '0'.repeat(300), '.'.repeat(4000) + '7');

// Joined numeric arrays, passed to gte without coerce by the second verifier.
const NUMERIC = [0, 1, 3, 4, 5, 10, 41, 0.5, 4.1, -0, -1, 1e-7, 1e21, NaN, Infinity,
  Number.MAX_SAFE_INTEGER, Number.MAX_SAFE_INTEGER + 1];
const join = (array) => numericJoins.add(array.join('.'));
for (const list of [[], [0, 4], [0, 4, 0], [0, 4, 1], [0, 4, 2], [0, 4, 1, 0], [0.4, 1], [0, 4.1]]) join(list);
for (const a of NUMERIC) for (const b of NUMERIC) { join([a, b]); join([a, b, 1]); join([0, a, b]); }
for (let i = 0; i < 300; i++) join(Array.from({ length: 1 + int(5) }, () => pick(NUMERIC)));
add(...numericJoins);

// Seeded random token soup and single-edit mutations of valid cores.
while (cases.size < TARGET_CASES) {
  if (random() < 0.7) {
    let text = '';
    for (let left = 1 + int(10); left > 0; left--) {
      const roll = random();
      text += roll < 0.45 ? pick(NUMBERS) : roll < 0.75 ? '.' : roll < 0.9 ? pick(DELIMITERS) : pick(WORDS);
    }
    add(text);
  } else {
    const chars = Array.from(`${int(3)}.${int(12)}.${int(120)}`);
    chars.splice(int(chars.length + 1), int(2), pick([...DELIMITERS, ...NUMBERS, '.', '']));
    add(chars.join(''));
  }
}

function runNative(batch, threshold) {
  const payload = JSON.stringify(batch);
  assert.ok(Buffer.byteLength(payload) <= MAX_PAYLOAD_BYTES, 'payload exceeds the batch limit');
  const child = spawnSync(BIN, threshold ? [payload, threshold] : [payload], { encoding: 'utf8', timeout: 30_000, maxBuffer: 1 << 24 });
  if (child.error) throw child.error;
  assert.equal(child.stderr, '');
  assert.equal(child.status, 0, `native exit ${child.status}, signal ${child.signal}: ${child.stderr}`);
  const rows = JSON.parse(child.stdout);
  assert.ok(Array.isArray(rows) && rows.length === batch.length, 'native result length differs');
  for (const row of rows) {
    assert.ok(Array.isArray(row) && row.length === 2, `malformed row ${JSON.stringify(row)}`);
    assert.ok(row.every((v) => v === null || (threshold ? [-1, 0, 1].includes(v) : typeof v === 'string')), `malformed row ${JSON.stringify(row)}`);
  }
  return rows;
}

const batches = [[]]; // the first batch stays empty: [] must produce []
let bytes = Infinity;
for (const text of cases) {
  const size = Buffer.byteLength(JSON.stringify(text)) + 1;
  if (bytes + size > MAX_PAYLOAD_BYTES) { batches.push([]); bytes = 2; }
  batches.at(-1).push(text);
  bytes += size;
}

const tuple = (version) => version.split('.').map(BigInt);
const compare = (a, b) => {
  for (let i = 0; i < 3; i++) if (a[i] !== b[i]) return a[i] < b[i] ? -1 : 1;
  return 0;
};
const failures = [];
const seen = new Map();
const check = (kind, text, actual, expected) => {
  const outcome = `${kind}:${expected === null ? 'null' : typeof expected === 'string' ? 'value' : expected}`;
  seen.set(outcome, (seen.get(outcome) ?? 0) + 1);
  if (actual !== expected) failures.push({ kind, text: text.slice(0, 200), length: text.length, actual, expected });
  return actual === expected;
};

for (const batch of batches) {
  const orders = new Map(THRESHOLDS.map((target) => [target, runNative(batch, target)]));
  runNative(batch).forEach(([coerced, core], index) => {
    const text = batch[index];
    const wantCoerced = semver.valid(semver.coerce(text));
    const wantCore = CORE.test(text) ? semver.valid(text) : null;
    const coercedOk = check('coerced', text, coerced, wantCoerced);
    const coreOk = check('core', text, core, wantCore);
    for (const limit of THRESHOLDS) {
      for (const [name, ok, native, oracle] of [['coerced', coercedOk, coerced, wantCoerced], ['core', coreOk, core, text]]) {
        const result = orders.get(limit)[index][name === 'core' ? 1 : 0];
        check(`${name} order ${limit}`, text, result, native === null ? null : compare(tuple(native), tuple(limit)));
        if (!ok || native === null) continue;
        const order = result;
        check(`${name}<${limit}`, text, order < 0, semver.lt(oracle, limit));
        check(`${name}>=${limit}`, text, order >= 0, semver.gte(oracle, limit));
      }
    }
    if (coreOk && numericJoins.has(text)) {
      let want = null; // gte throws on invalid input, which must match a null core
      try { want = semver.gte(text, '0.4.1'); } catch (error) { if (!(error instanceof TypeError)) throw error; }
      check('joined>=0.4.1', text, core === null ? null : compare(tuple(core), tuple('0.4.1')) >= 0, want);
    }
  });
}

// Guard against a vacuous pass: every outcome must occur.
const required = ['coerced:null', 'coerced:value', 'core:null', 'core:value', 'joined>=0.4.1:null'];
for (const limit of THRESHOLDS) for (const name of ['coerced', 'core']) for (const op of ['<', '>=']) {
  required.push(`${name}${op}${limit}:true`, `${name}${op}${limit}:false`);
}
required.push('joined>=0.4.1:true', 'joined>=0.4.1:false');
if (failures.length === 0) for (const outcome of required) assert.ok(seen.has(outcome), `no coverage for ${outcome}`);
for (const failure of failures.slice(0, 20)) console.error(JSON.stringify(failure));
const checks = [...seen.values()].reduce((sum, count) => sum + count, 0);
console.log(`${cases.size} cases, ${batches.length} batches, ${checks} checks, ${failures.length} mismatches`);
process.exitCode = failures.length === 0 ? 0 : 1;
