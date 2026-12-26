//! Build face.json from Zig. Pictures are SVG, drawn by the browser. See AGENT_GUIDE.md.
//! Coordinates are watch pixels (360 x 360). Out of memory just panics: these are one-shot scripts.
const std = @import("std");

pub const HOUR = 0;
pub const MINUTE = 1;
pub const SECOND = 2;
pub const DAY = 3;
pub const MONTH = 4;
pub const STEPS = 5;
pub const KCAL = 6;
pub const HEART = 7;
pub const SPO2 = 8;
pub const BATTERY = 9;
pub const TEMP = 10;
pub const STEPS_PCT = 11;
pub const KCAL_PCT = 12;
pub const HOUR12 = 13;
pub const weekdays = [_][]const u8{ "SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT" };
pub const months = [_][]const u8{ "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" };
pub const sans = "Helvetica Neue";
pub const mono = "Menlo";

var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
const gpa = arena.allocator();

pub fn fmt(comptime f: []const u8, args: anytype) []const u8 {
    return std.fmt.allocPrint(gpa, f, args) catch @panic("oom");
}

pub fn num(i: usize) f64 {
    return @floatFromInt(i);
}

/// Point on a circle round (180,180); degrees clockwise from 12.
pub fn polar(r: f64, deg: f64) [2]f64 {
    const a = deg * std.math.pi / 180.0;
    return .{ 180 + r * @sin(a), 180 - r * @cos(a) };
}

pub const Pic = struct {
    w: f64,
    h: f64,
    body: std.ArrayList(u8) = .empty,

    pub fn add(p: *Pic, comptime f: []const u8, args: anytype) void {
        p.body.appendSlice(gpa, fmt(f, args)) catch @panic("oom");
    }
    pub fn disc(p: *Pic, x: f64, y: f64, r: f64, c: []const u8) void {
        p.add("<circle cx='{d}' cy='{d}' r='{d}' fill='{s}'/>", .{ x, y, r, c });
    }
    pub fn circle(p: *Pic, x: f64, y: f64, r: f64, c: []const u8, width: f64) void {
        p.add("<circle cx='{d}' cy='{d}' r='{d}' fill='none' stroke='{s}' stroke-width='{d}'/>", .{ x, y, r, c, width });
    }
    pub fn rect(p: *Pic, x: f64, y: f64, w: f64, h: f64, c: []const u8, radius: f64) void {
        p.add("<rect x='{d}' y='{d}' width='{d}' height='{d}' rx='{d}' fill='{s}'/>", .{ x, y, w, h, radius, c });
    }
    pub fn line(p: *Pic, a: [2]f64, b: [2]f64, c: []const u8, width: f64) void {
        p.add("<line x1='{d}' y1='{d}' x2='{d}' y2='{d}' stroke='{s}' stroke-width='{d}' stroke-linecap='round'/>", .{ a[0], a[1], b[0], b[1], c, width });
    }
    pub fn path(p: *Pic, d: []const u8, c: []const u8, width: f64) void {
        p.add("<path d='{s}' fill='none' stroke='{s}' stroke-width='{d}' stroke-linecap='round' stroke-linejoin='round'/>", .{ d, c, width });
    }
    pub fn shape(p: *Pic, d: []const u8, c: []const u8) void {
        p.add("<path d='{s}' fill='{s}'/>", .{ d, c });
    }
    /// Clockwise arc round (180,180).
    pub fn arc(p: *Pic, r: f64, from: f64, to: f64, c: []const u8, width: f64) void {
        const a = polar(r, from);
        const b = polar(r, to);
        const large: u1 = if (@mod(to - from, 360) > 180) 1 else 0;
        p.path(fmt("M{d} {d}A{d} {d} 0 {d} 1 {d} {d}", .{ a[0], a[1], r, r, large, b[0], b[1] }), c, width);
    }
    pub fn label(p: *Pic, s: []const u8, x: f64, y: f64, size: f64, c: []const u8, o: Type) void {
        p.add("<text x='{d}' y='{d}' font-family='{s}' font-size='{d}' font-weight='{d}' fill='{s}' text-anchor='{s}' dominant-baseline='central' xml:space='preserve'>{s}</text>", .{ x, y, o.font, size, o.weight, c, o.anchor, s });
    }
    /// Another picture, centred at x, y.
    pub fn put(p: *Pic, other: Pic, x: f64, y: f64) void {
        p.add("<g transform='translate({d} {d})'>{s}</g>", .{ x - other.w / 2, y - other.h / 2, other.body.items });
    }
    pub fn url(p: Pic) []const u8 {
        const svg = fmt("<svg xmlns='http://www.w3.org/2000/svg' width='{d}' height='{d}' viewBox='0 0 {d} {d}'>{s}</svg>", .{ p.w, p.h, p.w, p.h, p.body.items });
        const enc = std.base64.standard.Encoder;
        const out = gpa.alloc(u8, enc.calcSize(svg.len)) catch @panic("oom");
        return fmt("data:image/svg+xml;base64,{s}", .{enc.encode(out, svg)});
    }
};

pub const Type = struct { font: []const u8 = sans, weight: u16 = 400, anchor: []const u8 = "middle", width: f64 = 0 };

pub fn pic(w: f64, h: f64) Pic {
    return .{ .w = @ceil(w), .h = @ceil(h) };
}

pub fn text(s: []const u8, size: f64, c: []const u8, o: Type) Pic {
    const chars: f64 = num(std.unicode.utf8CountCodepoints(s) catch s.len);
    var p = pic(if (o.width > 0) o.width else chars * size * 0.64 + 4, size * 1.3);
    const x: f64 = if (std.mem.eql(u8, o.anchor, "start")) 0 else p.w / 2;
    p.label(s, x, p.h / 2, size, c, o);
    return p;
}

pub fn texts(list: []const []const u8, size: f64, c: []const u8, o: Type) []const Pic {
    const out = gpa.alloc(Pic, list.len) catch @panic("oom");
    for (list, out) |s, *p| p.* = text(s, size, c, o);
    return out;
}

pub fn textDigits(size: f64, c: []const u8, o: Type) []const Pic {
    var cell = o;
    if (cell.width == 0) cell.width = @ceil(size * 0.6);
    return texts(&.{ "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" }, size, c, cell);
}

// 5 x 7 dot letters: one byte per row, bit 4 is the left column
const font_rows =
    \\0:0E11131519110E 1:040C040404040E 2:0E11010204081F 3:1E01010E01011E 4:02060A121F0202 5:1F101E0101110E
    \\6:0608101E11110E 7:1F010204080808 8:0E11110E11110E 9:0E11110F01020C A:0E11111F111111 B:1E11111E11111E
    \\C:0E11101010110E D:1E11111111111E E:1F10101E10101F F:1F10101E101010 G:0E11101711110F H:1111111F111111
    \\I:0E04040404040E J:0702020202120C L:1010101010101F M:111B1515111111 N:11111915131111 O:0E11111111110E
    \\P:1E11111E101010 R:1E11111E141211 S:0F10100E01011E T:1F040404040404 U:1111111111110E V:11111111110A04
    \\W:1111111515150A Y:1111110A040404 ::00040400040400 .:00000000000C0C %:191A0204080B13
;

fn rows(ch: u8) [7]u8 {
    var out: [7]u8 = @splat(0);
    var it = std.mem.tokenizeAny(u8, font_rows, " \n");
    while (it.next()) |item| {
        if (item[0] != ch) continue;
        _ = std.fmt.hexToBytes(&out, item[2..]) catch @panic("bad font");
        break;
    }
    return out;
}

pub const Dots = struct { radius: f64 = 0, width: f64 = 0, square: bool = false, align_right: bool = false };

/// Dot-matrix lettering.
pub fn dots(s: []const u8, pitch: f64, c: []const u8, o: Dots) Pic {
    const tw = if (s.len > 0) (num(s.len) * 6 - 1) * pitch else 0;
    var p = pic(if (o.width > 0) o.width else tw, 7 * pitch);
    const x0 = if (o.align_right) p.w - tw else (p.w - tw) / 2;
    for (s, 0..) |ch, i| {
        for (rows(ch), 0..) |bits, row| {
            for (0..5) |col| {
                if (bits >> @intCast(4 - col) & 1 == 0) continue;
                const x = x0 + num(i * 6 + col) * pitch;
                const y = num(row) * pitch;
                if (o.square) p.rect(x, y, pitch - 0.6, pitch - 0.6, c, 0) else p.disc(x + pitch / 2, y + pitch / 2, if (o.radius > 0) o.radius else pitch * 0.45, c);
            }
        }
    }
    return p;
}

pub fn dotWords(list: []const []const u8, pitch: f64, c: []const u8, o: Dots) []const Pic {
    const out = gpa.alloc(Pic, list.len) catch @panic("oom");
    for (list, out) |s, *p| p.* = dots(s, pitch, c, o);
    return out;
}

pub fn dotDigits(pitch: f64, c: []const u8, o: Dots) []const Pic {
    var cell = o;
    if (cell.width == 0) cell.width = 5 * pitch;
    return dotWords(&.{ "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" }, pitch, c, cell);
}

/// Square seven-segment digits of stroke t; 1 is a single bar.
pub fn blockDigits(w: f64, h: f64, t: f64, c: []const u8) []const Pic {
    const seg = [_][]const u8{ "abcdef", "", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg" };
    const m = (h - t) / 2;
    const boxes = [_][4]f64{ .{ 0, 0, w, t }, .{ w - t, 0, t, m + t }, .{ w - t, m, t, h - m }, .{ 0, h - t, w, t }, .{ 0, m, t, h - m }, .{ 0, 0, t, m + t }, .{ 0, m, w, t } };
    const out = gpa.alloc(Pic, 10) catch @panic("oom");
    for (seg, out, 0..) |on, *p, digit| {
        p.* = pic(w, h);
        if (digit == 1) p.rect((w - t) / 2, 0, t, h, c, 0);
        for (on) |s| {
            const b = boxes[s - 'a'];
            p.rect(b[0], b[1], b[2], b[3], c, 0);
        }
    }
    return out;
}

pub fn rotated(list: []const Pic, deg: f64) []const Pic {
    const a = deg * std.math.pi / 180.0;
    const out = gpa.alloc(Pic, list.len) catch @panic("oom");
    for (list, out) |src, *p| {
        p.* = pic(@abs(src.w * @cos(a)) + @abs(src.h * @sin(a)), @abs(src.w * @sin(a)) + @abs(src.h * @cos(a)));
        p.add("<g transform='translate({d} {d}) rotate({d}) translate({d} {d})'>{s}</g>", .{ p.w / 2, p.h / 2, deg, -src.w / 2, -src.h / 2, src.body.items });
    }
    return out;
}

/// A straight hand with round ends, pointing up.
pub fn bar(width: f64, length: f64, c: []const u8) Pic {
    var p = pic(width, length);
    p.rect(0, 0, width, length, c, width / 2);
    return p;
}

pub const Number = struct { digits: u8 = 2, pad: bool = true, gap: f64 = 0, suffix: ?Pic = null };

pub const Face = struct {
    name: []const u8,
    background: []const u8,
    bg: Pic,
    elements: std.ArrayList([]const u8) = .empty,
    io: std.Io,
    dir: []const u8,

    /// The face directory is the first argument (default: the current one).
    pub fn init(start: std.process.Init, name: []const u8, background: []const u8) Face {
        const args = start.minimal.args.toSlice(gpa) catch @panic("args");
        var f: Face = .{ .name = name, .background = background, .bg = pic(360, 360), .io = start.io, .dir = if (args.len > 1) args[1] else "." };
        f.bg.rect(0, 0, 360, 360, background, 0);
        return f;
    }
    fn push(f: *Face, value: anytype) void {
        const s = std.json.Stringify.valueAlloc(gpa, value, .{}) catch @panic("oom");
        f.elements.append(gpa, s) catch @panic("oom");
    }
    fn urls(list: []const Pic) []const []const u8 {
        const out = gpa.alloc([]const u8, list.len) catch @panic("oom");
        for (list, out) |p, *u| u.* = p.url();
        return out;
    }
    /// glyphs: ten equal-size pictures of 0-9.
    pub fn number(f: *Face, source: u8, glyphs: []const Pic, x: f64, y: f64, o: Number) void {
        var all: std.ArrayList(Pic) = .empty;
        all.appendSlice(gpa, glyphs) catch @panic("oom");
        all.appendNTimes(gpa, pic(glyphs[0].w, glyphs[0].h), 2) catch @panic("oom"); // blank and minus
        if (o.suffix) |s| all.append(gpa, s) catch @panic("oom");
        f.push(.{ .kind = "number", .source = source, .digits = o.digits, .pad = @intFromBool(o.pad), .gap = @round(o.gap), .size = 20, .glyphs = urls(all.items), .suffix = o.suffix != null, .x = @round(x), .y = @round(y) });
    }
    /// 7 pictures: weekday (Sunday first), 12: month, 2: AM and PM.
    pub fn words(f: *Face, list: []const Pic, x: f64, y: f64) void {
        const names: []const u8 = switch (list.len) {
            2 => "a b",
            12 => "a b c d e f g h i j k l",
            else => "a b c d e f g",
        };
        f.push(.{ .kind = "weekday", .text = names, .glyphs = urls(list), .size = 20, .x = @round(x), .y = @round(y) });
    }
    /// The picture points up; it turns round a point `length` pixels below its top.
    pub fn hand(f: *Face, source: u8, p: Pic, length: f64, x: f64, y: f64) void {
        f.push(.{ .kind = "hand", .source = source, .x = x, .y = y, .length = length, .tail = p.h - length, .width = p.w, .data = p.url() });
    }
    pub fn ring(f: *Face, source: u8, x: f64, y: f64, radius: f64, width: f64, c: []const u8, track: []const u8) void {
        f.push(.{ .kind = "ring", .source = source, .x = x, .y = y, .radius = radius, .width = width, .start = 0, .sweep = 360, .color = c, .track = track });
    }
    /// A separate layer; rise: pixels it climbs over an hour.
    pub fn image(f: *Face, p: Pic, x: f64, y: f64, rise: f64) void {
        f.push(.{ .kind = "image", .w = p.w, .h = p.h, .x = x, .y = y, .rise = rise, .data = p.url() });
    }
    pub fn save(f: *Face) !void {
        const back = std.json.Stringify.valueAlloc(gpa, .{ .kind = "background", .w = 360, .h = 360, .x = 180, .y = 180, .data = f.bg.url() }, .{}) catch @panic("oom");
        f.elements.insert(gpa, 0, back) catch @panic("oom");
        std.debug.assert(f.elements.items.len <= 40);
        const list = std.mem.join(gpa, ",", f.elements.items) catch @panic("oom");
        const data = fmt("{{\"name\":\"{s}\",\"background\":\"{s}\",\"elements\":[{s}]}}", .{ f.name, f.background, list });
        try std.Io.Dir.cwd().writeFile(f.io, .{ .sub_path = fmt("{s}/face.json", .{f.dir}), .data = data });
        std.debug.print("{s}: {d} elements\n", .{ f.name, f.elements.items.len });
    }
};
