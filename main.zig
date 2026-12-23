//! Web watch face designer for Mibro Watch Lite 3. Run: zig build run
const std = @import("std");
const Io = std.Io;
const zig_exe = @import("config").zig_exe;

const page = @embedFile("web/index.html");
const face_c = @embedFile("face/face.c");
const face_ld = @embedFile("face/face.ld");
const so_path = "dyn/dynamic_app/watchface/installer/wf_50145.so";
const Crc = std.hash.crc.@"CRC-32/MPEG-2";

const Element = struct { type: u8, x: u16, y: u16, w: u16, h: u16, color: []const u8, radius: u16 };
const Design = struct { background: []const u8, elements: []const Element };

/// Only what face.c declares. Anything else (a compiler-inserted memcpy...) may be missing on the watch.
const allowed = [_][]const u8{
    "rt_malloc",              "rt_free",                       "dlmodule_set_res_mng",        "dlmodule_get_res_mng",
    "dlmodule_find",          "lv_i18n_lang_pack",             "lv_ext_res_mng_builtin_init", "lv_ext_res_mng_builtin_destroy",
    "lv_ext_get_locale",      "lv_ext_set_locale",             "app_clock_register",          "service_get_current_time",
    "lv_obj_create",          "lv_obj_set_pos",                "lv_obj_set_size",             "lv_obj_set_click",
    "lv_obj_set_drag_parent", "lv_obj_set_parent_event",       "lv_page_glue_obj",            "lv_label_create",
    "lv_label_set_text_fmt",  "_lv_obj_set_style_local_color", "_lv_obj_set_style_local_opa", "_lv_obj_set_style_local_int",
    "lv_task_create",         "lv_task_del",
};

fn rgb565(s: []const u8) !u16 {
    if (s.len != 7 or s[0] != '#') return error.BadColor;
    for (s[1..]) |c| if (!std.ascii.isHex(c)) return error.BadColor;
    const v = try std.fmt.parseInt(u24, s[1..], 16);
    return @intCast((v >> 8 & 0xf800) | (v >> 5 & 0x07e0) | (v >> 3 & 0x001f));
}

/// Generates layout.h. Only numbers reach the C source, so web input cannot inject code.
fn header(a: std.mem.Allocator, d: Design) ![]u8 {
    if (d.elements.len < 1 or d.elements.len > 40) return error.NeedOneToFortyElements;
    var out: Io.Writer.Allocating = .init(a);
    const w = &out.writer;
    try w.print("#define BG {d}\n#define N {d}\nstatic const el_t EL[N] = {{\n", .{ try rgb565(d.background), d.elements.len });
    var digits = @as([5]bool, @splat(false));
    for (d.elements) |e| {
        if (e.type > 5 or e.x > 359 or e.y > 359 or e.w < 1 or e.w > 360 or e.h < 1 or e.h > 360 or e.radius > 180)
            return error.ElementOutOfRange;
        if (e.type >= 1 and e.type <= 4) {
            if (digits[e.type] or e.w < 10 or e.h < 20) return error.DigitTwiceOrTooSmall;
            digits[e.type] = true;
        }
        try w.print("  {{{d}, {d}, {d}, {d}, {d}, {d}, {d}}},\n", .{ e.type, e.x, e.y, e.w, e.h, try rgb565(e.color), e.radius });
    }
    try w.writeAll("};\n");
    return out.written();
}

fn int(comptime T: type, b: []const u8, at: usize) !T {
    if (at + @sizeOf(T) > b.len) return error.BadElf;
    return std.mem.readInt(T, b[at..][0..@sizeOf(T)], .little);
}

/// The watch loader has only been seen with GLOB_DAT and RELATIVE; imports must be allow-listed.
fn checkElf(so: []const u8) !void {
    const shoff = try int(u32, so, 0x20);
    const shentsize = try int(u16, so, 0x2e);
    var seen: u2 = 0;
    for (0..try int(u16, so, 0x30)) |i| {
        const sh = shoff + i * shentsize;
        const kind = try int(u32, so, sh + 4);
        const off = try int(u32, so, sh + 16);
        const size = try int(u32, so, sh + 20);
        if (kind == 9) { // SHT_REL
            seen |= 1;
            var p: usize = off;
            while (p < off + size) : (p += 8) {
                const r = try int(u32, so, p + 4) & 0xff;
                if (r != 21 and r != 23) return error.UnknownRelocation;
            }
        } else if (kind == 11) { // SHT_DYNSYM
            seen |= 2;
            const link = shoff + try int(u32, so, sh + 24) * shentsize;
            const str = try int(u32, so, link + 16);
            var p: usize = off + 16;
            while (p < off + size) : (p += 16) {
                if (try int(u16, so, p + 14) != 0) continue;
                const at = str + try int(u32, so, p);
                if (at >= so.len) return error.BadElf;
                const name = std.mem.sliceTo(so[at..], 0);
                for (allowed) |ok| {
                    if (std.mem.eql(u8, ok, name)) break;
                } else return error.UnknownImport;
            }
        }
    }
    if (seen != 3) return error.BadElf;
}

fn run(a: std.mem.Allocator, io: Io, cwd: []const u8, argv: []const []const u8) ![]u8 {
    const r = try std.process.run(a, io, .{ .argv = argv, .cwd = .{ .path = cwd } });
    if (r.term != .exited or r.term.exited != 0) {
        std.log.err("{s}: {s}", .{ argv[0], r.stderr });
        return error.ToolFailed;
    }
    return r.stdout;
}

/// Compiles face.c with the design layout; returns the .so with its CRC appended.
fn compile(a: std.mem.Allocator, io: Io, dir_path: []const u8, d: Design) ![]u8 {
    const h = try header(a, d);
    const cwd = Io.Dir.cwd();
    var dir = try cwd.createDirPathOpen(io, dir_path, .{});
    defer dir.close(io);
    try dir.writeFile(io, .{ .sub_path = "face.c", .data = face_c });
    try dir.writeFile(io, .{ .sub_path = "face.ld", .data = face_ld });
    try dir.writeFile(io, .{ .sub_path = "layout.h", .data = h });
    _ = try run(a, io, dir_path, &.{
        zig_exe,                          "cc",                              "-target",           "thumb-freestanding-eabihf",
        "-mcpu=cortex_m33+fp_armv8d16sp", "-Os",                             "-ffreestanding",    "-fno-builtin",
        "-fPIC",                          "-fvisibility=hidden",             "-fno-sanitize=all", "-fno-stack-protector",
        "-fno-unwind-tables",             "-fno-asynchronous-unwind-tables", "-Wall",             "-Werror",
        "-c",                             "face.c",                          "-o",                "face.o",
    });
    _ = try run(a, io, dir_path, &.{
        zig_exe, "ld.lld",          "-shared", "-s",      "--hash-style=sysv", "-z", "norelro",
        "-z",    "max-page-size=4", "-T",      "face.ld", "face.o",            "-o", "face.so",
    });
    const so = try dir.readFileAlloc(io, "face.so", a, .limited(1 << 20));
    try checkElf(so);
    const signed = try a.alloc(u8, so.len + 4);
    @memcpy(signed[0..so.len], so);
    std.mem.writeInt(u32, signed[so.len..][0..4], Crc.hash(so), .little);
    return signed;
}

/// Replaces the .so in a copy of the stock 15413 zip.
fn build(a: std.mem.Allocator, io: Io, base: []const u8, d: Design) ![]u8 {
    var rnd: u64 = undefined;
    io.random(std.mem.asBytes(&rnd));
    const tmp = try std.fmt.allocPrint(a, ".zig-cache/face-{x}", .{rnd});
    const cwd = Io.Dir.cwd();
    defer cwd.deleteTree(io, tmp) catch {};

    const old = try run(a, io, ".", &.{ "unzip", "-p", base, so_path });
    if (old.len < 4 or Crc.hash(old[0 .. old.len - 4]) != std.mem.readInt(u32, old[old.len - 4 ..][0..4], .little))
        return error.StockCrcMismatch;

    const so = try compile(a, io, tmp, d);
    var dir = try cwd.openDir(io, tmp, .{});
    defer dir.close(io);
    try dir.createDirPath(io, std.fs.path.dirname(so_path).?);
    try dir.writeFile(io, .{ .sub_path = so_path, .data = so });
    const zip = try cwd.readFileAlloc(io, base, a, .limited(8 << 20));
    try dir.writeFile(io, .{ .sub_path = "out.zip", .data = zip });
    _ = try run(a, io, tmp, &.{ "zip", "-q", "out.zip", so_path });
    return dir.readFileAlloc(io, "out.zip", a, .limited(8 << 20));
}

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

/// GET /stock, /stock/<id>.png, /stock/<id>.zip
fn serveStock(a: std.mem.Allocator, io: Io, req: *std.http.Server.Request, base: []const u8) !void {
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
    if (!std.mem.eql(u8, ext, "zip")) return error.BadStockPath;
    const zip = try Io.Dir.cwd().readFileAlloc(io, zip_path, a, .limited(8 << 20));
    try req.respond(zip, .{ .keep_alive = false, .extra_headers = &.{
        .{ .name = "content-type", .value = "application/zip" },
        .{ .name = "content-disposition", .value = try std.fmt.allocPrint(a, "attachment; filename=\"{s}_dial.zip\"", .{id}) },
    } });
}

fn serve(gpa: std.mem.Allocator, io: Io, stream: Io.net.Stream, base: []const u8) void {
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

    if (req.head.method == .GET and std.mem.eql(u8, req.head.target, "/")) {
        return req.respond(page, .{ .keep_alive = false, .extra_headers = &.{.{ .name = "content-type", .value = "text/html; charset=utf-8" }} });
    }
    if (req.head.method == .GET and std.mem.startsWith(u8, req.head.target, "/stock"))
        return serveStock(a, io, &req, base) catch |err|
            req.respond(@errorName(err), .{ .status = .not_found, .keep_alive = false });
    if (req.head.method != .POST or !std.mem.eql(u8, req.head.target, "/build"))
        return req.respond("not found", .{ .status = .not_found, .keep_alive = false });
    // require JSON: a foreign page cannot send it cross-origin without a preflight
    if (!std.mem.eql(u8, req.head.content_type orelse "", "application/json"))
        return req.respond("expected application/json", .{ .status = .unsupported_media_type, .keep_alive = false });

    var body_buf: [4096]u8 = undefined;
    const body = try (try req.readerExpectContinue(&body_buf)).allocRemaining(a, .limited(64 << 10));
    const zip = buildJson(a, io, base, body) catch |err|
        return req.respond(@errorName(err), .{ .status = .bad_request, .keep_alive = false });
    try req.respond(zip, .{ .keep_alive = false, .extra_headers = &.{
        .{ .name = "content-type", .value = "application/zip" },
        .{ .name = "content-disposition", .value = "attachment; filename=\"15413_1_dial.zip\"" },
    } });
}

fn buildJson(a: std.mem.Allocator, io: Io, base: []const u8, body: []const u8) ![]u8 {
    return build(a, io, base, try std.json.parseFromSliceLeaky(Design, a, body, .{}));
}

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const base = if (args.len > 1) args[1] else "../dump/dial/15413_1_dial.zip";
    const address = try Io.net.IpAddress.parseIp4("127.0.0.1", 8360);
    var server = try address.listen(init.io, .{ .reuse_address = true });
    defer server.deinit(init.io);
    std.log.info("http://127.0.0.1:8360", .{});
    while (true) {
        const stream = try server.accept(init.io);
        // one thread each: browsers preopen idle sockets, which must not block other requests
        const t = try std.Thread.spawn(.{}, serve, .{ init.gpa, init.io, stream, base });
        t.detach();
    }
}

test "builds a face from the default design" {
    try std.testing.expectEqual(@as(u32, 0x0376e6e7), Crc.hash("123456789"));
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // the default design lives in the web page
    var parts = std.mem.splitSequence(u8, page, "id=\"default\">");
    _ = parts.first();
    const json = std.mem.sliceTo(parts.next().?, '<');
    const d = try std.json.parseFromSliceLeaky(Design, a, json, .{});
    const so = try compile(a, std.testing.io, ".zig-cache/face-test", d);
    try std.testing.expectEqualSlices(u8, "\x7fELF", so[0..4]);
    try std.testing.expect(validId("15413_1") and !validId("../etc") and !validId(""));
    try std.testing.expectError(error.BadColor, header(a, .{ .background = "1;x()", .elements = d.elements }));
}
