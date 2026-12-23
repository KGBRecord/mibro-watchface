const std = @import("std");

pub fn build(b: *std.Build) void {
    const config = b.addOptions();
    config.addOption([]const u8, "zig_exe", b.graph.zig_exe); // the face is compiled with this same zig
    const mod = b.createModule(.{
        .root_source_file = b.path("main.zig"),
        .target = b.standardTargetOptions(.{}),
        .optimize = b.standardOptimizeOption(.{}),
    });
    mod.addOptions("config", config);
    const exe = b.addExecutable(.{ .name = "mibro-watchface", .root_module = mod });
    b.installArtifact(exe);
    const run = b.addRunArtifact(exe);
    b.step("run", "Serve the designer on 127.0.0.1:8360").dependOn(&run.step);
    b.step("test", "Test").dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = mod })).step);
}
