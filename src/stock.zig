//! Read-only access to the dumped stock dials (vendor files, never committed).
const std = @import("std");
const Io = std.Io;
const run = @import("process.zig").run;

/// Only digits and "_" reach the filesystem.
fn validId(id: []const u8) bool {
    if (id.len == 0 or id.len > 20) return false;
    for (id) |c| if (!std.ascii.isDigit(c) and c != '_') return false;
    return true;
}

/// Ids of the dumped stock dials next to the base zip (never committed: vendor files).
fn stockList(a: std.mem.Allocator, io: Io, base: []const u8) ![]u8 {
    var dir = try Io.Dir.cwd().openDir(io, std.fs.path.dirname(base) orelse ".", .{ .iterate = true });
    defer dir.close(io);
    var ids: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!std.mem.endsWith(u8, entry.name, "_dial.zip")) continue;
        const id = entry.name[0 .. entry.name.len - "_dial.zip".len];
        if (validId(id)) try ids.append(a, try a.dupe(u8, id));
    }
    std.mem.sort([]const u8, ids.items, {}, struct {
        fn less(_: void, x: []const u8, y: []const u8) bool {
            return std.mem.lessThan(u8, x, y);
        }
    }.less);
    return std.json.Stringify.valueAlloc(a, ids.items, .{});
}

/// Decodes the dial thumbnail with SiFli's ezip tool (../dump/tools/ezip_mac).
fn stockPreview(a: std.mem.Allocator, io: Io, base: []const u8, id: []const u8, zip_path: []const u8) ![]u8 {
    const cwd = Io.Dir.cwd();
    const dump = std.fs.path.dirname(std.fs.path.dirname(base) orelse ".") orelse ".";
    const tool = try std.fmt.allocPrint(a, "{s}/tools/ezip_mac", .{dump});
    const ezip = try cwd.realPathFileAlloc(io, tool, a);
    var rnd: u64 = undefined;
    io.random(std.mem.asBytes(&rnd));
    const tmp = try std.fmt.allocPrint(a, ".zig-cache/stock-{s}-{x}", .{ id, rnd });
    var dir = try cwd.createDirPathOpen(io, tmp, .{});
    defer cwd.deleteTree(io, tmp) catch {};
    defer dir.close(io);
    const bin = try run(a, io, ".", &.{ "unzip", "-p", zip_path, "*_tn.bin" });
    if (bin.len < 4) return error.NoThumbnail;
    try dir.writeFile(io, .{ .sub_path = "t.bin", .data = bin[0 .. bin.len - 4] });
    _ = try run(a, io, tmp, &.{ ezip, "-convert", "t.bin", "-spt", "1", "-dpt", "0", "-outdir", "." });
    return dir.readFileAlloc(io, "t.png", a, .limited(2 << 20));
}

/// Runs import_face.py on a stock dial and returns the editable design.
fn stockDesign(a: std.mem.Allocator, io: Io, base: []const u8, zip_path: []const u8) ![]u8 {
    const dump = std.fs.path.dirname(std.fs.path.dirname(base) orelse ".") orelse ".";
    const python = try std.fmt.allocPrint(a, "{s}/tools/venv/bin/python", .{dump});
    const ezip = try Io.Dir.cwd().realPathFileAlloc(io, try std.fmt.allocPrint(a, "{s}/tools/ezip_mac", .{dump}), a);
    return run(a, io, ".", &.{ python, "tools/import_face.py", zip_path, ezip });
}

/// GET /stock, /stock/<id>.png, /stock/<id>.zip, /stock/<id>.json
pub fn serve(a: std.mem.Allocator, io: Io, req: *std.http.Server.Request, base: []const u8) !void {
    const target = req.head.target;
    if (std.mem.eql(u8, target, "/stock")) {
        return req.respond(try stockList(a, io, base), .{ .keep_alive = false, .extra_headers = &.{.{ .name = "content-type", .value = "application/json" }} });
    }
    const name = target["/stock/".len..];
    const dot = std.mem.findScalarLast(u8, name, '.') orelse return error.BadStockPath;
    const id = name[0..dot];
    const ext = name[dot + 1 ..];
    if (!validId(id)) return error.BadStockPath;
    const zip_path = try std.fmt.allocPrint(a, "{s}/{s}_dial.zip", .{ std.fs.path.dirname(base) orelse ".", id });
    if (std.mem.eql(u8, ext, "png")) {
        return req.respond(try stockPreview(a, io, base, id, zip_path), .{ .keep_alive = false, .extra_headers = &.{
            .{ .name = "content-type", .value = "image/png" },
            .{ .name = "cache-control", .value = "max-age=86400" },
        } });
    }
    if (std.mem.eql(u8, ext, "json")) {
        return req.respond(try stockDesign(a, io, base, zip_path), .{ .keep_alive = false, .extra_headers = &.{.{ .name = "content-type", .value = "application/json" }} });
    }
    if (!std.mem.eql(u8, ext, "zip")) return error.BadStockPath;
    const zip = try Io.Dir.cwd().readFileAlloc(io, zip_path, a, .limited(8 << 20));
    try req.respond(zip, .{ .keep_alive = false, .extra_headers = &.{
        .{ .name = "content-type", .value = "application/zip" },
        .{ .name = "content-disposition", .value = try std.fmt.allocPrint(a, "attachment; filename=\"{s}_dial.zip\"", .{id}) },
    } });
}

test "only digit ids reach the filesystem" {
    try std.testing.expect(validId("15413_1") and !validId("../etc") and !validId(""));
}
