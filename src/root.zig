//! Clean-room parsing of `major.minor.patch` version cores.
//!
//! `coerce` reproduces npm semver 7.7.3 `valid(coerce(string))` with default
//! options. `parseCore` accepts only an already normalized release core.
//! Nothing here allocates, and no result refers to the input text.

const std = @import("std");

/// JavaScript `Number.MAX_SAFE_INTEGER`, the largest component npm accepts.
const max_component: u64 = (1 << 53) - 1;

/// The longest digit run npm coercion captures has the same width as
/// `max_component`. Sixteen digits always fit in a `u64`.
const max_digits = 16;

/// A release version without prerelease or build metadata.
pub const Version = struct {
    major: u64,
    minor: u64,
    patch: u64,

    /// Orders by major, then minor, then patch.
    pub fn order(a: Version, b: Version) std.math.Order {
        if (a.major != b.major) return std.math.order(a.major, b.major);
        if (a.minor != b.minor) return std.math.order(a.minor, b.minor);
        return std.math.order(a.patch, b.patch);
    }
};

/// Extracts the first version-like core from arbitrary text.
///
/// The first complete digit run of 1 to 16 digits becomes the major. Longer
/// runs are skipped whole, so the search never starts inside one. Minor and
/// patch are optional. A missing or overlong component is dropped along with
/// everything after it, and dropped components become zero.
///
/// The match is chosen before its values are validated. A captured component
/// with a leading zero or a value above the safe-integer limit yields null.
/// The search does not resume later in the text.
///
///   "v1.2.3-beta"           => 1.2.3
///   "1.2.12345678901234567" => 1.2.0
///   "12345678901234567.1.2" => 1.2.0
///   "9007199254740992"      => null
///   "01.2.3"                => null
pub fn coerce(text: []const u8) ?Version {
    var start: usize = 0;
    while (start < text.len) {
        const major = digitRun(text, start);
        const end = start + major.len;
        if (isCapturable(major)) {
            const minor = captureAfterDot(text, end) orelse
                return fromDigits(major, "0", "0");
            const patch = captureAfterDot(text, end + 1 + minor.len) orelse "0";
            return fromDigits(major, minor, patch);
        }
        if (end == text.len) return null;
        start = end + 1;
    }
    return null;
}

/// Parses text that is exactly a normalized `x.y.z` release core.
///
/// Rejects whitespace, prefixes, suffixes, missing components, leading zeros,
/// and components above the JavaScript safe-integer limit.
pub fn parseCore(text: []const u8) ?Version {
    const major = digitRun(text, 0);
    const minor = captureAfterDot(text, major.len) orelse return null;
    const patch_dot = major.len + 1 + minor.len;
    const patch = captureAfterDot(text, patch_dot) orelse return null;
    if (patch_dot + 1 + patch.len != text.len) return null;
    return fromDigits(major, minor, patch);
}

/// Returns the longest run of ASCII digits at `start`, possibly empty.
/// Requires `start <= text.len`.
fn digitRun(text: []const u8, start: usize) []const u8 {
    var end = start;
    while (end < text.len and std.ascii.isDigit(text[end])) end += 1;
    return text[start..end];
}

/// Reports whether npm coercion can capture this complete digit run.
fn isCapturable(run: []const u8) bool {
    return run.len >= 1 and run.len <= max_digits;
}

/// Captures the digit run after a dot at index `dot`.
///
/// Returns null when there is no dot or the run is empty or overlong. An
/// overlong run is never truncated. The pattern requires a non-digit after the
/// match, so it gives up the whole component and ends at the dot instead.
fn captureAfterDot(text: []const u8, dot: usize) ?[]const u8 {
    if (dot >= text.len or text[dot] != '.') return null;
    const run = digitRun(text, dot + 1);
    return if (isCapturable(run)) run else null;
}

/// Builds a version, or returns null if any component is invalid.
fn fromDigits(major: []const u8, minor: []const u8, patch: []const u8) ?Version {
    return .{
        .major = parseComponent(major) orelse return null,
        .minor = parseComponent(minor) orelse return null,
        .patch = parseComponent(patch) orelse return null,
    };
}

/// Converts a digit run under strict semver rules: 1 to 16 digits, no leading
/// zero except "0" itself, and no value above `max_component`.
fn parseComponent(run: []const u8) ?u64 {
    if (!isCapturable(run)) return null;
    if (run.len > 1 and run[0] == '0') return null;
    var value: u64 = 0;
    for (run) |digit| value = value * 10 + (digit - '0');
    return if (value <= max_component) value else null;
}

const expect = std.testing.expect;
const equal = std.testing.expectEqual;

fn v(a: u64, b: u64, c: u64) Version {
    return .{ .major = a, .minor = b, .patch = c };
}

test "strict parsing accepts exactly three normalized components" {
    try equal(v(0, 0, 0), parseCore("0.0.0").?);
    try equal(v(18, 42, 109), parseCore("18.42.109").?);
    for ([_][]const u8{
        "",           ".",       "1",       "1.2",       "1.2.3.4", "1..3",
        ".2.3",       "1.2.",    "1.2.3\n", " 1.2.3",    "v1.2.3",  "=1.2.3",
        "1.2.3-rc.1", "1.2.3+a", "1.-2.3",  "1.2.3\x00",
        "１.2.3",
    }) |text| try expect(parseCore(text) == null);
}

test "unparseable text has no implicit zero version" {
    for ([_][]const u8{ "", "Vyper", "０.３.５", "∞", "99999999999999999" }) |text| {
        try expect(coerce(text) == null);
    }
}

test "the leftmost match wins even inside another label" {
    try equal(v(18, 0, 0), coerce("node 18, cli 0.3.4").?);
    try equal(v(32, 0, 0), coerce("\x1b[32m0.3.4").?);
    try equal(v(0, 3, 5), coerce("Compiler v0.3.5-rc.1+abcdef").?);
    try equal(v(0, 3, 4), coerce("🧪\x000.3.4.11").?);
}

test "missing components default to zero and stop the match" {
    try equal(v(8, 0, 0), coerce("-8").?);
    try equal(v(8, 2, 0), coerce("8.2x4").?);
    try equal(v(8, 0, 0), coerce("8..2.4").?);
    try equal(v(8, 0, 0), coerce("8．2.4").?);
}

test "leading zeros in a captured number prevent a later match" {
    for ([_][]const u8{ "00.2.3", "1.00.3", "1.2.03", "01.2.3 new 4.5.6" }) |text| {
        try expect(parseCore(text) == null);
        try expect(coerce(text) == null);
    }
}

test "each component has the safe integer limit" {
    const highest = "9007199254740991.9007199254740991.9007199254740991";
    const expected = v(max_component, max_component, max_component);
    try equal(expected, coerce(highest).?);
    try equal(expected, parseCore(highest).?);
    for ([_][]const u8{
        "9007199254740992.2.3",
        "1.9007199254740992.3",
        "1.2.9007199254740992",
    }) |text| {
        try expect(coerce(text) == null);
        try expect(parseCore(text) == null);
    }
}

test "overlong runs are ignored whole before validation" {
    const long = "12345678901234567";
    try equal(v(2, 3, 0), coerce(long ++ ".2.3").?);
    try equal(v(1, 0, 0), coerce("1." ++ long ++ ".3").?);
    try equal(v(1, 2, 0), coerce("1.2." ++ long).?);
    try expect(parseCore(long ++ ".2.3") == null);
    try expect(parseCore("1." ++ long ++ ".3") == null);
    try expect(parseCore("1.2." ++ long) == null);
    var digits: [8192 + 6]u8 = @splat('8');
    @memcpy(digits[8192..], "-0.3.5");
    try equal(v(0, 3, 5), coerce(&digits).?);
}

test "version order is numeric at each component" {
    const sorted = [_]Version{ v(0, 3, 4), v(0, 3, 5), v(0, 3, 9), v(0, 3, 10), v(0, 4, 0), v(0, 4, 1), v(1, 0, 0) };
    for (sorted, 0..) |a, i| {
        for (sorted, 0..) |b, j| try equal(std.math.order(i, j), a.order(b));
    }
}
