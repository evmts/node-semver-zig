const std = @import("std");
const semver = @import("node_semver");
const Allocator = std.mem.Allocator;
const Value = std.json.Value;
const Version = semver.Version;

fn render(arena: Allocator, parsed: ?Version, limit: ?Version) !Value {
    const version = parsed orelse return .null;
    if (limit) |threshold| {
        return .{ .integer = switch (version.order(threshold)) {
            .lt => -1,
            .eq => 0,
            .gt => 1,
        } };
    }
    return .{ .string = try std.fmt.allocPrint(arena, "{d}.{d}.{d}", .{
        version.major, version.minor, version.patch,
    }) };
}

fn batch(arena: Allocator, input: []const u8, limit: ?Version) ![]const u8 {
    if (input.len > 32768) return error.BatchTooLarge;
    const data = try std.json.parseFromSliceLeaky(Value, arena, input, .{});
    if (data != .array) return error.ExpectedStringArray;
    const rows = try arena.alloc([2]Value, data.array.items.len);
    for (data.array.items, rows) |item, *row| {
        if (item != .string) return error.ExpectedString;
        row.* = .{
            try render(arena, semver.coerce(item.string), limit),
            try render(arena, semver.parseCore(item.string), limit),
        };
    }
    return std.json.Stringify.valueAlloc(arena, rows, .{});
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 2 and args.len != 3) {
        std.debug.print("usage: node-semver JSON_ARRAY [X.Y.Z]\n", .{});
        return 2;
    }
    const threshold: ?Version = if (args.len == 3) semver.parseCore(args[2]) orelse {
        std.debug.print("expected a normalized release threshold\n", .{});
        return 2;
    } else null;
    const output = batch(arena, args[1], threshold) catch |err| {
        std.debug.print("{s}\n", .{@errorName(err)});
        return 2;
    };
    try std.Io.File.stdout().writeStreamingAll(init.io, output);
    try std.Io.File.stdout().writeStreamingAll(init.io, "\n");
    return 0;
}
