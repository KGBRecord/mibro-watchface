//! HTTP routes: the designer's static files, POST /build and /stock.
const std = @import("std");
const Io = std.Io;
const face = @import("face.zig");
const stock = @import("stock.zig");

const Asset = struct { path: []const u8, type: []const u8, body: []const u8 };
const assets = [_]Asset{
    .{ .path = "/", .type = "text/html; charset=utf-8", .body = @embedFile("index.html") },
    .{ .path = "/styles.css", .type = "text/css", .body = @embedFile("styles.css") },
    .{ .path = "/js/dom.js", .type = "text/javascript", .body = @embedFile("js/dom.js") },
    .{ .path = "/js/model.js", .type = "text/javascript", .body = @embedFile("js/model.js") },
    .{ .path = "/js/render.js", .type = "text/javascript", .body = @embedFile("js/render.js") },
    .{ .path = "/js/export.js", .type = "text/javascript", .body = @embedFile("js/export.js") },
    .{ .path = "/js/panels.js", .type = "text/javascript", .body = @embedFile("js/panels.js") },
    .{ .path = "/js/presets.js", .type = "text/javascript", .body = @embedFile("js/presets.js") },
    .{ .path = "/js/editor.js", .type = "text/javascript", .body = @embedFile("js/editor.js") },
    .{ .path = "/js/dialogs.js", .type = "text/javascript", .body = @embedFile("js/dialogs.js") },
    .{ .path = "/js/app.js", .type = "text/javascript", .body = @embedFile("js/app.js") },
};

pub fn serve(gpa: std.mem.Allocator, io: Io, stream: Io.net.Stream, base: []const u8) void {
    defer stream.close(io);
    handle(gpa, io, stream, base) catch |err| std.log.warn("request: {t}", .{err});
}

fn handle(gpa: std.mem.Allocator, io: Io, stream: Io.net.Stream, base: []const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    var in: [8192]u8 = undefined;
    var out: [8192]u8 = undefined;
    var reader = stream.reader(io, &in);
    var writer = stream.writer(io, &out);
    var server: std.http.Server = .init(&reader.interface, &writer.interface);
    var req = try server.receiveHead();

    if (req.head.method == .GET) for (assets) |asset| {
        if (std.mem.eql(u8, req.head.target, asset.path))
            return req.respond(asset.body, .{ .keep_alive = false, .extra_headers = &.{.{ .name = "content-type", .value = asset.type }} });
    };
    if (req.head.method == .GET and std.mem.startsWith(u8, req.head.target, "/stock"))
        return stock.serve(a, io, &req, base) catch |err|
            req.respond(@errorName(err), .{ .status = .not_found, .keep_alive = false });
    if (req.head.method != .POST or !std.mem.eql(u8, req.head.target, "/build"))
        return req.respond("not found", .{ .status = .not_found, .keep_alive = false });
    // require JSON: a foreign page cannot send it cross-origin without a preflight
    if (!std.mem.eql(u8, req.head.content_type orelse "", "application/json"))
        return req.respond("expected application/json", .{ .status = .unsupported_media_type, .keep_alive = false });

    var body_buf: [4096]u8 = undefined;
    const body = try (try req.readerExpectContinue(&body_buf)).allocRemaining(a, .limited(12 << 20));
    const zip = buildJson(a, io, base, body) catch |err|
        return req.respond(@errorName(err), .{ .status = .bad_request, .keep_alive = false });
    try req.respond(zip, .{ .keep_alive = false, .extra_headers = &.{
        .{ .name = "content-type", .value = "application/zip" },
        .{ .name = "content-disposition", .value = "attachment; filename=\"15413_1_dial.zip\"" },
    } });
}

fn buildJson(a: std.mem.Allocator, io: Io, base: []const u8, body: []const u8) ![]u8 {
    return face.build(a, io, base, try std.json.parseFromSliceLeaky(face.Design, a, body, .{}));
}
