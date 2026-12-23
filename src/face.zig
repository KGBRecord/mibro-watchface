//! Design -> native face: layout header, compile face.c, package the dial zip.
const std = @import("std");
const Io = std.Io;
const run = @import("process.zig").run;
const zig_exe = @import("config").zig_exe;

const face_c = @embedFile("face.c");
const face_ld = @embedFile("face.ld");
const so_path = "dyn/dynamic_app/watchface/installer/wf_50145.so";
const image_dir = "dyn/dynamic_app/watchface/wf_50145/ezip";
const Crc = std.hash.crc.@"CRC-32/MPEG-2";

const Element = struct { type: u8, source: u8 = 0, x: i16, y: i16, a: i16 = 0, b: i16 = 0, c: i16 = 0, d: i16 = 0, img: u16 = 0, color: []const u8 = "#ffffff", track: []const u8 = "#000000" };
/// `images` are base64 LVGL v7 raw images (4-byte header + pixels), drawn by the web page.
pub const Design = struct { background: []const u8, images: []const []const u8, elements: []const Element };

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
    const n = try dec.calcSizeForSlice(b64);
    // the watch rejects files whose size is not a multiple of 4 (error 21), so pad before the CRC
    const padded = std.mem.alignForward(usize, n, 4);
    const out = try a.alloc(u8, padded + 4);
    @memset(out, 0);
    try dec.decode(out[0..n], b64);
    if (n < 4) return error.BadImage;
    const h = std.mem.readInt(u32, out[0..4], .little);
    const cf = h & 0x3ff;
    const w: usize = h >> 10 & 0x7ff;
    const ht: usize = h >> 21;
    if ((cf != 4 and cf != 5) or w < 1 or w > 360 or ht < 1 or ht > 360) return error.BadImage;
    if (n != 4 + w * ht * @as(usize, if (cf == 5) 3 else 2)) return error.BadImage;
    std.mem.writeInt(u32, out[padded..][0..4], Crc.hash(out[0..padded]), .little);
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
                // six objects per element: digits plus the optional suffix (d > 0, 13th image)
                if (e.a < 1 or e.a > 6 or (e.d > 0 and e.a > 5)) return error.BadDigitCount;
                break :blk if (e.d > 0) 13 else 12;
            },
            3 => if (e.a == 12 or e.a == 2) @intCast(e.a) else 7,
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
    for (0..d.images.len) |i| try w.print("  DIR \"wf_50145_u{d}.bin\",\n", .{i});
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
    const padded = std.mem.alignForward(usize, so.len, 4);
    const signed = try a.alloc(u8, padded + 4);
    @memset(signed, 0);
    @memcpy(signed[0..so.len], so);
    std.mem.writeInt(u32, signed[padded..][0..4], Crc.hash(signed[0..padded]), .little);
    return signed;
}

/// Replaces the .so in a copy of the stock 15413 zip.
pub fn build(a: std.mem.Allocator, io: Io, base: []const u8, d: Design) ![]u8 {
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
        const path = try std.fmt.allocPrint(a, image_dir ++ "/wf_50145_u{d}.bin", .{i});
        try dir.writeFile(io, .{ .sub_path = path, .data = try image(a, b64) });
        try args.append(a, path);
    }
    const zip = try cwd.readFileAlloc(io, base, a, .limited(8 << 20));
    try dir.writeFile(io, .{ .sub_path = "out.zip", .data = zip });
    _ = try run(a, io, tmp, args.items);
    return dir.readFileAlloc(io, "out.zip", a, .limited(8 << 20));
}

test "builds a face with every element type" {
    try std.testing.expectEqual(@as(u32, 0x0376e6e7), Crc.hash("123456789"));
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // 1x1 true-colour-alpha image
    const px = "BQQgAP//fw==";
    const d: Design = .{ .background = "#000000", .images = &@as([13][]const u8, @splat(px)), .elements = &.{
        .{ .type = 0, .x = 0, .y = 0 },
        .{ .type = 1, .x = 0, .y = 0, .a = 3, .b = 100 },
        .{ .type = 2, .source = 5, .x = 0, .y = 0, .a = 5, .c = 10, .d = 3 },
        .{ .type = 3, .x = 0, .y = 0 },
        .{ .type = 4, .source = 2, .x = 0, .y = 0 },
        .{ .type = 5, .source = 9, .x = 180, .y = 180, .a = 170, .b = 8, .c = 270, .d = 360 },
    } };
    const so = try compile(a, std.testing.io, ".zig-cache/face-test", d);
    try std.testing.expectEqualSlices(u8, "\x7fELF", so[0..4]);
    try std.testing.expectEqual(@as(usize, 12), (try image(a, px)).len);
    try std.testing.expectError(error.BadImage, image(a, "BQQgAP//"));
    try std.testing.expectError(error.BadColor, header(a, .{ .background = "1;x()", .images = d.images, .elements = d.elements }));
    try std.testing.expectError(error.MissingImage, header(a, .{ .background = "#000000", .images = &.{}, .elements = d.elements }));
}
