const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const lib = b.addModule("node_semver", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Test version parsing and ordering").dependOn(&b.addRunArtifact(tests).step);

    const bridge = b.addExecutable(.{
        .name = "node-semver",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "node_semver", .module = lib }},
        }),
    });
    b.installArtifact(bridge);
}
