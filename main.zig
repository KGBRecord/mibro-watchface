//! Web thiết kế watch face Mibro Watch Lite 3. Chạy: zig build run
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

/// Chỉ những hàm face.c khai báo. Hàm lạ (memcpy do compiler chèn...) có thể không có trên đồng hồ.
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

/// Sinh layout.h. Chỉ có số đi vào mã C nên input web không chèn được code.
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

/// Loader trên đồng hồ mới chỉ thấy GLOB_DAT và RELATIVE, import phải nằm trong danh sách.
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

/// Biên dịch face.c với layout của design, trả .so đã nối CRC.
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

/// Thay .so trong bản sao zip face gốc 15413.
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
    if (req.head.method != .POST or !std.mem.eql(u8, req.head.target, "/build"))
        return req.respond("not found", .{ .status = .not_found, .keep_alive = false });
    // bắt buộc JSON: trang lạ không gửi được cross-origin nếu không qua preflight
    if (!std.mem.eql(u8, req.head.content_type orelse "", "application/json"))
        return req.respond("cần application/json", .{ .status = .unsupported_media_type, .keep_alive = false });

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
        // thread riêng: trình duyệt hay mở sẵn socket rỗng, không được để nó chặn request khác
        const t = try std.Thread.spawn(.{}, serve, .{ init.gpa, init.io, stream, base });
        t.detach();
    }
}

test "build face từ thiết kế mặc định" {
    try std.testing.expectEqual(@as(u32, 0x0376e6e7), Crc.hash("123456789"));
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // thiết kế mặc định nằm ngay trong trang web
    var parts = std.mem.splitSequence(u8, page, "id=\"default\">");
    _ = parts.first();
    const json = std.mem.sliceTo(parts.next().?, '<');
    const d = try std.json.parseFromSliceLeaky(Design, a, json, .{});
    const so = try compile(a, std.testing.io, ".zig-cache/face-test", d);
    try std.testing.expectEqualSlices(u8, "\x7fELF", so[0..4]);
    try std.testing.expectError(error.BadColor, header(a, .{ .background = "1;x()", .elements = d.elements }));
}
