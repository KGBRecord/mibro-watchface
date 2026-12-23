const std = @import("std");

/// Runs a tool and returns its stdout; a non-zero exit is an error.
pub fn run(a: std.mem.Allocator, io: std.Io, cwd: []const u8, argv: []const []const u8) ![]u8 {
    const r = try std.process.run(a, io, .{ .argv = argv, .cwd = .{ .path = cwd }, .stdout_limit = .limited(16 << 20) });
    if (r.term != .exited or r.term.exited != 0) {
        std.log.err("{s}: {s}", .{ argv[0], r.stderr });
        return error.ToolFailed;
    }
    return r.stdout;
}
