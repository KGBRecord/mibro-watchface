const std = @import("std");
const k = @import("facekit");

pub fn main(init: std.process.Init) !void {
    var f = k.Face.init(init, "hello", "#000000");
    for (0..12) |i| {
        const p = k.polar(164, k.num(i) * 30);
        f.bg.disc(p[0], p[1], if (i % 3 == 0) 7 else 4, "#ff6a3d");
    }
    f.bg.disc(180, 146, 6, "#ffffff");
    f.bg.disc(180, 174, 6, "#ffffff");
    const digits = k.dotDigits(11, "#ffffff", .{});
    f.number(k.HOUR, digits, 105, 160, .{ .gap = 11 });
    f.number(k.MINUTE, digits, 255, 160, .{ .gap = 11 });
    f.words(k.texts(&k.weekdays, 30, "#8d877d", .{ .width = 80 }), 158, 240);
    f.number(k.DAY, k.textDigits(30, "#ffffff", .{}), 216, 240, .{});
    try f.save();
}
