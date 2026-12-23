//! Web watch face designer for Mibro Watch Lite 3. Run: zig build run
const std = @import("std");
const Io = std.Io;
const zig_exe = @import("config").zig_exe;

const page = @embedFile("web/index.html");
const face_c = @embedFile("face/face.c");
const face_ld = @embedFile("face/face.ld");
const so_path = "dyn/dynamic_app/watchface/installer/wf_50145.so";
const image_dir = "dyn/dynamic_app/watchface/wf_50145/ezip";
const Crc = std.hash.crc.@"CRC-32/MPEG-2";

const Element = struct { type: u8, source: u8 = 0, x: i16, y: i16, a: i16 = 0, b: i16 = 0, c: i16 = 0, d: i16 = 0, img: u16 = 0, color: []const u8 = "#ffffff", track: []const u8 = "#000000" };
/// `images` are base64 LVGL v7 raw images (4-byte header + pixels), drawn by the web page.
const Design = struct { background: []const u8, images: []const []const u8, elements: []const Element };

/// Only what face.c declares. Anything else (a compiler-inserted memcpy...) may be missing on the watch.
const allowed = [_][]const u8{ "rt_malloc", "rt_free", "dlmodule_set_res_mng", "dlmodule_get_res_mng", "dlmodule_find", "lv_ext_res_mng_builtin_init", "lv_ext_res_mng_builtin_destroy", "lv_ext_get_locale", "lv_ext_set_locale", "app_clock_register", "service_get_current_time", "app_db_get_rt_data", "mbr_gui_cal_steps_goal_perent", "mbr_gui_cal_calories_goal_perent", "mbr_data_share_get_rt_weather_data", "mbr_data_share_get_rt_weather_valid", "lv_obj_create", "lv_obj_set_pos", "lv_obj_set_size", "lv_obj_set_click", "lv_obj_set_drag_parent", "lv_obj_set_parent_event", "lv_page_glue_obj", "lv_img_create", "lv_img_set_src", "lv_img_set_pivot", "lv_img_set_angle", "lv_arc_create", "lv_arc_set_rotation", "lv_arc_set_bg_angles", "lv_arc_set_angles", "_lv_obj_set_style_local_color", "_lv_obj_set_style_local_opa", "_lv_obj_set_style_local_int", "lv_task_create", "lv_task_del", "lv_i18n_lang_pack" };

fn rgb565(s: []const u8) !u16 {
    if (s.len != 7 or s[0] != '#') return error.BadColor;
    for (s[1..]) |c| if (!std.ascii.isHex(c)) return error.BadColor;
    const v = try std.fmt.parseInt(u24, s[1..], 16);
    return @intCast((v >> 8 & 0xf800) | (v >> 5 & 0x07e0) | (v >> 3 & 0x001f));
}

/// Decodes one image and checks that header and pixel count agree.
fn image(a: std.mem.Allocator, b64: []const u8) ![]u8 {
    const dec = std.base64.standard.Decoder;
    const out = try a.alloc(u8, try dec.calcSizeForSlice(b64) + 4);
    const n = out.len - 4;
    try dec.decode(out[0..n], b64);
    if (n < 4) return error.BadImage;
    const h = std.mem.readInt(u32, out[0..4], .little);
    const cf = h & 0x3ff;
    const w: usize = h >> 10 & 0x7ff;
    const ht: usize = h >> 21;
    if ((cf != 4 and cf != 5) or w < 1 or w > 360 or ht < 1 or ht > 360) return error.BadImage;
    if (n != 4 + w * ht * @as(usize, if (cf == 5) 3 else 2)) return error.BadImage;
    std.mem.writeInt(u32, out[n..][0..4], Crc.hash(out[0..n]), .little);
    return out;
}

/// Generates layout.h. Only numbers reach the C source, so web input cannot inject code.
fn header(a: std.mem.Allocator, d: Design) ![]u8 {
    if (d.elements.len < 1 or d.elements.len > 40) return error.NeedOneToFortyElements;
    if (d.images.len > 400) return error.TooManyImages;
    var out: Io.Writer.Allocating = .init(a);
    const w = &out.writer;
    try w.print("#define BG {d}\n#define N {d}\nstatic const el_t EL[N] = {{\n", .{ try rgb565(d.background), d.elements.len });
    for (d.elements) |e| {
        if (e.type > 5 or e.source > 13 or e.x < -360 or e.x > 720 or e.y < -360 or e.y > 720) return error.ElementOutOfRange;
        // images used per type: image 1, anim a, number 12, weekday 7, hand 1, ring 0
        const used: usize = switch (e.type) {
            1 => blk: {
                if (e.a < 1 or e.a > 24 or e.b < 50) return error.BadAnimation;
                break :blk @intCast(e.a);
            },
            2 => blk: {
                if (e.a < 1 or e.a > 6) return error.BadDigitCount;
                break :blk 12;
            },
            3 => 7,
            5 => blk: {
                if (e.a < 5 or e.a > 180 or e.b < 1 or e.b > e.a or e.c < 0 or e.c > 359 or e.d < 1 or e.d > 360) return error.BadRing;
                break :blk 0;
            },
            else => 1,
        };
        if (e.img + used > d.images.len) return error.MissingImage;
        try w.print("  {{{d}, {d}, {d}, {d}, {d}, {d}, {d}, {d}, {d}, {d}, {d}}},\n", .{ e.type, e.source, e.x, e.y, e.a, e.b, e.c, e.d, e.img, try rgb565(e.color), try rgb565(e.track) });
    }
    try w.writeAll("};\nstatic const char *const IMG[] = {\n");
    for (0..d.images.len) |i| try w.print("  DIR \"u{d}.bin\",\n", .{i});
    try w.writeAll("  \"\"};\n");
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
    const r = try std.process.run(a, io, .{ .argv = argv, .cwd = .{ .path = cwd }, .stdout_limit = .limited(16 << 20) });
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
    try dir.createDirPath(io, image_dir);
    var args: std.ArrayList([]const u8) = .empty;
    try args.appendSlice(a, &.{ "zip", "-q", "out.zip", so_path });
    var total: usize = 0;
    for (d.images, 0..) |b64, i| {
        total += b64.len / 4 * 3;
        if (total > 4 << 20) return error.ImagesTooLarge;
        const path = try std.fmt.allocPrint(a, image_dir ++ "/u{d}.bin", .{i});
        try dir.writeFile(io, .{ .sub_path = path, .data = try image(a, b64) });
        try args.append(a, path);
    }
    const zip = try cwd.readFileAlloc(io, base, a, .limited(8 << 20));
    try dir.writeFile(io, .{ .sub_path = "out.zip", .data = zip });
    _ = try run(a, io, tmp, args.items);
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

/// Runs import_face.py on a stock dial and returns the editable design.
fn stockDesign(a: std.mem.Allocator, io: Io, base: []const u8, zip_path: []const u8) ![]u8 {
    const dump = std.fs.path.dirname(std.fs.path.dirname(base) orelse ".") orelse ".";
    const python = try std.fmt.allocPrint(a, "{s}/tools/venv/bin/python", .{dump});
    const ezip = try Io.Dir.cwd().realPathFileAlloc(io, try std.fmt.allocPrint(a, "{s}/tools/ezip_mac", .{dump}), a);
    return run(a, io, ".", &.{ python, "import_face.py", zip_path, ezip });
}

/// GET /stock, /stock/<id>.png, /stock/<id>.zip, /stock/<id>.json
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
    const body = try (try req.readerExpectContinue(&body_buf)).allocRemaining(a, .limited(12 << 20));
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

test "builds a face with every element type" {
    try std.testing.expectEqual(@as(u32, 0x0376e6e7), Crc.hash("123456789"));
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // 1x1 true-colour-alpha image
    const px = "BQQgAP//fw==";
    const d: Design = .{ .background = "#000000", .images = &@as([12][]const u8, @splat(px)), .elements = &.{
        .{ .type = 0, .x = 0, .y = 0 },
        .{ .type = 1, .x = 0, .y = 0, .a = 3, .b = 100 },
        .{ .type = 2, .source = 5, .x = 0, .y = 0, .a = 5, .c = 10 },
        .{ .type = 3, .x = 0, .y = 0 },
        .{ .type = 4, .source = 2, .x = 0, .y = 0 },
        .{ .type = 5, .source = 9, .x = 180, .y = 180, .a = 170, .b = 8, .c = 270, .d = 360 },
    } };
    const so = try compile(a, std.testing.io, ".zig-cache/face-test", d);
    try std.testing.expectEqualSlices(u8, "\x7fELF", so[0..4]);
    try std.testing.expectEqual(@as(usize, 11), (try image(a, px)).len);
    try std.testing.expectError(error.BadImage, image(a, "BQQgAP//"));
    try std.testing.expect(validId("15413_1") and !validId("../etc") and !validId(""));
    try std.testing.expectError(error.BadColor, header(a, .{ .background = "1;x()", .images = d.images, .elements = d.elements }));
    try std.testing.expectError(error.MissingImage, header(a, .{ .background = "#000000", .images = &.{}, .elements = d.elements }));
}
