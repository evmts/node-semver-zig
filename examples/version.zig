const std = @import("std");
const semver = @import("node_semver");

pub fn main(init: std.process.Init) !void {
    const version = semver.coerce("Vyper 0.3.9+build.2") orelse return error.UnknownVersion;
    const threshold = semver.parseCore("0.3.10") orelse return error.InvalidThreshold;
    const message = if (version.order(threshold) == .lt) "before\n" else "at or after\n";
    try std.Io.File.stdout().writeStreamingAll(init.io, message);
}
