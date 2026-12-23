//! Web watch face designer for Mibro Watch Lite 3. Run: zig build run
const std = @import("std");
const Io = std.Io;
const server = @import("server.zig");

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const base = if (args.len > 1) args[1] else "../dump/dial/15413_1_dial.zip";
    const address = try Io.net.IpAddress.parseIp4("127.0.0.1", 8360);
    var listener = try address.listen(init.io, .{ .reuse_address = true });
    defer listener.deinit(init.io);
    std.log.info("http://127.0.0.1:8360", .{});
    while (true) {
        const stream = try listener.accept(init.io);
        // one thread each: browsers preopen idle sockets, which must not block other requests
        const t = try std.Thread.spawn(.{}, server.serve, .{ init.gpa, init.io, stream, base });
        t.detach();
    }
}

test {
    _ = @import("face.zig");
    _ = @import("stock.zig");
}
