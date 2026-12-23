const std = @import("std");

pub fn build(b: *std.Build) void {
    const config = b.addOptions();
    config.addOption([]const u8, "zig_exe", b.graph.zig_exe); // the face is compiled with this same zig
    const mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = b.standardTargetOptions(.{}),
        .optimize = b.standardOptimizeOption(.{}),
    });
    mod.addOptions("config", config);
    // files embedded in the binary from outside src/
    for ([_][2][]const u8{
        .{ "face.c", "face/face.c" },
        .{ "face.ld", "face/face.ld" },
        .{ "index.html", "web/index.html" },
        .{ "styles.css", "web/styles.css" },
        .{ "js/dom.js", "web/js/dom.js" },
        .{ "js/model.js", "web/js/model.js" },
        .{ "js/render.js", "web/js/render.js" },
        .{ "js/export.js", "web/js/export.js" },
        .{ "js/panels.js", "web/js/panels.js" },
        .{ "js/presets.js", "web/js/presets.js" },
        .{ "js/editor.js", "web/js/editor.js" },
        .{ "js/dialogs.js", "web/js/dialogs.js" },
        .{ "js/app.js", "web/js/app.js" },
    }) |f| mod.addAnonymousImport(f[0], .{ .root_source_file = b.path(f[1]) });
    const exe = b.addExecutable(.{ .name = "mibro-watchface", .root_module = mod });
    b.installArtifact(exe);
    const run = b.addRunArtifact(exe);
    b.step("run", "Serve the designer on 127.0.0.1:8360").dependOn(&run.step);
    b.step("test", "Test").dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = mod })).step);
}
