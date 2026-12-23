#!/usr/bin/env python3
"""Turn a stock dial zip into an editable design: run its code in an ARM emulator
with fake firmware calls, then vary one value at a time to see what each object shows.

usage: import_face.py <dial.zip> <ezip_mac>   (needs unicorn and pillow)
"""
import base64, io, json, re, struct, subprocess, sys, tempfile, zipfile, os
from PIL import Image
from unicorn import Uc, UcError, UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, UC_MODE_MCLASS
from unicorn.arm_const import *

BASE, TRAMP, HEAP, STACK, STOP = 0x10000000, 0x20000000, 0x30000000, 0x40000000, 0x20100000
NOW = dict(hour=13, minute=47, second=29, day=25, month=11, wday=3, steps=6543, kcal=321,
           heart=72, spo2=97, battery=83, temp=27, steps_pct=65, kcal_pct=45)
# name -> index in SOURCES of web/index.html
SOURCE = dict(hour=0, minute=1, second=2, day=3, month=4, steps=5, kcal=6, heart=7, spo2=8,
              battery=9, temp=10, steps_pct=11, kcal_pct=12)


class Face:
    def __init__(self, so, data):
        self.data, self.objs, self.by_ptr, self.tasks, self.ops, self.user = data, [], {}, [], None, {}
        self.mu = mu = Uc(UC_ARCH_ARM, UC_MODE_THUMB | UC_MODE_MCLASS)
        mu.ctl_set_cpu_model(UC_CPU_ARM_CORTEX_M33)
        for at, size in ((BASE, 1 << 21), (TRAMP, 1 << 21), (HEAP, 1 << 23), (STACK, 1 << 20), (0xE000E000, 0x1000)):
            mu.mem_map(at, size)
        mu.reg_write(UC_ARM_REG_SP, STACK + (1 << 20) - 256)
        mu.mem_write(0xE000ED88, struct.pack("<I", 0xF << 20))  # enable the FPU
        self.brk = HEAP
        self.names = []
        self.load(so)
        mu.hook_add(UC_HOOK_CODE, self.trap, begin=TRAMP, end=TRAMP + len(self.names) * 4)

    def load(self, so):
        phoff, = struct.unpack_from("<I", so, 0x1C)
        phnum, = struct.unpack_from("<H", so, 0x2C)
        dyn = None
        for i in range(phnum):
            kind, off, va, _, filesz = struct.unpack_from("<5I", so, phoff + 32 * i)
            if kind == 1:
                self.mu.mem_write(BASE + va, so[off:off + filesz])
            if kind == 2:
                dyn = so[off:off + filesz]
        tags = dict(struct.unpack_from("<II", dyn, i) for i in range(0, len(dyn), 8))
        symtab, strtab, rel, relsz = (tags[t] for t in (6, 5, 17, 18))
        self.exports = {}

        def symbol(i):
            name, value, _, _, _, shndx = struct.unpack("<IIIBBH", self.mu.mem_read(BASE + symtab + 16 * i, 16))
            return self.cstr(BASE + strtab + name), value if shndx else None

        i = 1
        while symtab + 16 * i < strtab:  # .dynstr follows .dynsym
            name, value = symbol(i)
            if value is not None:
                self.exports[name] = BASE + value
            i += 1
        table = bytes(self.mu.mem_read(BASE + rel, relsz))
        for i in range(0, relsz, 8):
            where, info = struct.unpack_from("<II", table, i)
            if info & 0xFF == 23:
                value = self.u32(BASE + where) + BASE
            else:
                name, own = symbol(info >> 8)
                if own is not None:
                    value = BASE + own
                else:
                    value = TRAMP + len(self.names) * 4 + 1
                    self.names.append(name)
            self.mu.mem_write(BASE + where, struct.pack("<I", value & 0xFFFFFFFF))

    def u32(self, p):
        return struct.unpack("<I", self.mu.mem_read(p, 4))[0]

    def cstr(self, p):
        if not p:
            return ""
        return bytes(self.mu.mem_read(p, 256)).split(b"\0")[0].decode("utf-8", "replace")

    def alloc(self, data):
        size = data if isinstance(data, int) else len(data)
        p = self.brk
        self.brk += (size + 15) & ~7
        if not isinstance(data, int):
            self.mu.mem_write(p, data)
        return p

    def arg(self, i):
        if i < 4:
            return self.mu.reg_read(UC_ARM_REG_R0 + i)
        return self.u32(self.mu.reg_read(UC_ARM_REG_SP) + 4 * (i - 4))

    def format(self, fmt, first):
        """printf subset; returns (text, [(spec, value) per conversion])."""
        at, used = first, []

        def one(m):
            nonlocal at
            spec, kind = m[0], m[1]
            if kind == "%":
                return "%"
            if kind == "f":
                at += at & 1
                value = struct.unpack("<d", struct.pack("<II", self.arg(at), self.arg(at + 1)))[0]
                at += 2
            else:
                value = self.arg(at)
                at += 1
                if kind == "s":
                    value = self.cstr(value)
                elif kind in "di" and value >= 1 << 31:
                    value -= 1 << 32
            used.append((spec, value))
            return re.sub(r"(?<=[\d%])(?:ll|l|h)(?=[diux])", "", spec) % value

        return re.sub(r"%[-+ #0-9.]*(?:ll|l|h)?([diuxXcsf%])", one, fmt), used

    def obj(self, p):
        return self.by_ptr.get(p)

    def new(self, kind, parent):
        o = dict(kind=kind, parent=parent, x=0, y=0, w=None, h=None, style={}, align=None,
                 src=None, text=None, parts=[], pivot=None, angle=None, hidden=False)
        p = self.alloc(64)
        self.by_ptr[p] = o
        self.objs.append(o)
        return p

    def trap(self, mu, addr, size, _):
        name = self.names[(addr - TRAMP) // 4]
        a = self.arg
        o = self.obj(a(0))
        s = lambda v: v - (1 << 32) if v >= 1 << 31 else v
        d = self.data
        r = 0
        if m := re.match(r"lv_(\w+?)_create$", name):
            if m[1] == "task":
                self.tasks.append(a(0))
                r = self.alloc(64)
            elif m[1] == "gif_dec_task":
                r = self.alloc(64)
            elif m[1] == "gif_dec":
                if o:
                    o["gif"] = self.cstr(a(1))
                r = self.alloc(64)
            else:
                r = self.new(m[1], self.obj(a(0)))
        elif name in ("rt_malloc",):
            r = self.alloc(a(0))
        elif name == "dlmodule_get_user_data":
            key = (a(0), a(1))
            r = self.user.setdefault(key, self.alloc(max(a(1), 512)))
        elif name == "memset":
            mu.mem_write(a(0), bytes([a(1) & 255]) * a(2))
            r = a(0)
        elif name in ("strcpy", "strcat"):
            text = (self.cstr(a(0)) if name == "strcat" else "") + self.cstr(a(1))
            mu.mem_write(a(0), text.encode() + b"\0")
            r = a(0)
        elif name in ("sprintf", "snprintf"):
            first = 2 if name == "sprintf" else 3
            text, used = self.format(self.cstr(a(first - 1)), first)
            mu.mem_write(a(0), text.encode() + b"\0")
            self.last_format = (text, used, self.cstr(a(first - 1)))
            r = len(text)
        elif name == "app_clock_register":
            self.ops = [self.u32(a(2) + 4 * i) for i in range(4)]
        elif name == "lv_ext_str_get":
            r = self.alloc((self.cstr(a(1)) if a(1) > 0xFFFF else "").encode() + b"\0")
        elif name == "lv_ext_get_locale":
            r = self.alloc(b"en_us\0")
        elif name == "service_get_current_time":
            r = self.alloc(struct.pack("<BBBBBBBBHB", 0, 26, d["month"], d["day"], d["hour"], d["minute"], d["second"], 0, 0, d["wday"]) + bytes(8))
        elif name == "app_db_get_rt_data":
            raw = {0: struct.pack("<IH", d["steps"], d["kcal"]), 1: bytes([d["heart"]]), 2: bytes([d["spo2"]]),
                   5: struct.pack("<H", d["battery"])}.get(a(0), b"")
            r = self.alloc(raw + bytes(64))
        elif name == "mbr_data_share_get_rt_weather_data":
            r = self.alloc(struct.pack("<b", d["temp"]) + bytes(64))
        elif name == "mbr_data_share_get_rt_weather_valid":
            r = 1
        elif name == "mbr_gui_cal_steps_goal_perent":
            r = d["steps_pct"]
        elif name == "mbr_gui_cal_calories_goal_perent":
            r = d["kcal_pct"]
        elif name == "mbr_utils_convert_time_hour_format":
            r = d["hour"]
        elif name in ("mbr_config_is_cur_units_metric",):
            r = 1
        elif name in ("mbr_gui_utils_get_week_convert_str", "mbr_gui_utils_get_week_style_convert_str"):
            r = self.alloc(["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][d["wday"]].encode() + b"\0")
        elif name == "mbr_gui_utils_get_month_convert_str":
            r = self.alloc(b"NOV\0")
        elif name == "mbr_utils_convert_meter_to_km_or_mile_for_ui":
            r = 0
        elif name == "__aeabi_f2d":
            r, hi = struct.unpack("<II", struct.pack("<d", struct.unpack("<f", struct.pack("<I", a(0)))[0]))
            mu.reg_write(UC_ARM_REG_R1, hi)
        elif name in ("__aeabi_i2d", "__aeabi_ui2d"):
            r, hi = struct.unpack("<II", struct.pack("<d", float(s(a(0)) if name == "__aeabi_i2d" else a(0))))
            mu.reg_write(UC_ARM_REG_R1, hi)
        elif name in ("__aeabi_dmul", "__aeabi_ddiv"):
            x, y = (struct.unpack("<d", struct.pack("<II", a(i), a(i + 1)))[0] for i in (0, 2))
            r, hi = struct.unpack("<II", struct.pack("<d", x * y if name == "__aeabi_dmul" else x / (y or 1)))
            mu.reg_write(UC_ARM_REG_R1, hi)
        elif name == "__aeabi_d2uiz":
            r = int(max(0, struct.unpack("<d", struct.pack("<II", a(0), a(1)))[0]))
        elif o is None:
            pass
        elif name == "lv_img_set_src":
            o["src"] = self.cstr(a(1))
        elif name == "lv_obj_set_pos":
            o.update(x=s(a(1)), y=s(a(2)), align=None)
        elif name == "lv_obj_set_size":
            o.update(w=s(a(1)), h=s(a(2)))
        elif name == "lv_obj_set_width":
            o["w"] = s(a(1))
        elif name == "lv_obj_align":
            o["align"] = (self.obj(a(1)) or o["parent"], a(2), s(a(3)), s(a(4)))
        elif name == "lv_img_set_pivot":
            o["pivot"] = (s(a(1)), s(a(2)))
        elif name == "lv_img_set_angle":
            o["angle"] = s(a(1))
        elif name == "lv_obj_set_hidden":
            o["hidden"] = bool(a(1))
        elif name.startswith("_lv_obj_set_style_local_"):
            o["style"][(a(1), a(2))] = self.names_at(a(3)) if name.endswith("_ptr") else a(3)
        elif name in ("lv_label_set_text_fmt", "lv_label_set_text"):
            fmt = self.cstr(a(1))
            if name.endswith("fmt"):
                o["text"], used = self.format(fmt, 2)
            else:
                o["text"], used = fmt, []
                last = getattr(self, "last_format", None)
                if last and last[0] == fmt:
                    used, fmt = last[1], last[2]
            o["parts"] = (fmt, used)
        elif name == "lv_arc_set_rotation":
            o["rotation"] = s(a(1))
        elif name == "lv_arc_set_bg_angles":
            o["bg"] = (s(a(1)), s(a(2)))
        elif name == "lv_arc_set_angles":
            o["arc"] = (s(a(1)), s(a(2)))
        elif name in ("lv_obj_get_width", "lv_obj_get_height"):
            r = (o["w"] if name.endswith("width") else o["h"]) or 40
        mu.reg_write(UC_ARM_REG_R0, r & 0xFFFFFFFF)
        mu.reg_write(UC_ARM_REG_PC, mu.reg_read(UC_ARM_REG_LR) | 1)

    def names_at(self, p):
        """Font pointers are imports; remember their symbol (it ends in the size)."""
        if TRAMP <= p < STOP:
            return self.names[(p - TRAMP) // 4]
        return p

    def call(self, fn, *args):
        for i, v in enumerate(args):
            self.mu.reg_write(UC_ARM_REG_R0 + i, v)
        self.mu.reg_write(UC_ARM_REG_LR, STOP | 1)
        self.mu.emu_start(fn | 1, STOP, count=3_000_000)


def run(so, data):
    f = Face(so, data)
    f.call(f.exports["module_init"], f.alloc(256))
    create, _, resume, _ = f.ops
    screen = f.new("screen", None)
    f.by_ptr[screen].update(w=360, h=360)
    f.call(create, f.alloc(struct.pack("<I", screen)))
    f.call(resume)
    for task in f.tasks:
        f.call(task, f.alloc(64))
    for o in f.objs:  # lv_font_t in the face's own data: line_height is the i16 at offset 8
        for (_, prop), v in o["style"].items():
            if prop & 0xFF == 0x8E and isinstance(v, int) and BASE <= v < BASE + (1 << 21):
                height, = struct.unpack("<h", f.mu.mem_read(v + 8, 2))
                if 8 <= height <= 200:
                    o["font_size"] = height * 9 // 10
    return f.objs


def key(o):
    return (o["src"], o["angle"], o["hidden"], o.get("arc"))


def main(path, ezip):
    z = zipfile.ZipFile(path)
    so = z.read(next(n for n in z.namelist() if n.endswith(".so") and not n.endswith("_res.so")))[:-4]
    files = {n.split("/dynamic_app/")[-1]: n for n in z.namelist()}
    member = lambda src: files.get(src.split("/dynamic_app/")[-1]) if src else None
    tmp = tempfile.mkdtemp()

    def decode(src):
        name = member(src)
        if not name:
            return None
        raw = z.read(name)[:-4]
        head, = struct.unpack_from("<I", raw)
        cf, w, h = head & 0x3FF, head >> 10 & 0x7FF, head >> 21
        if cf in (4, 5) and 0 <= len(raw) - 4 - w * h * (3 if cf == 5 else 2) < 4:  # raw, maybe padded
            n = 3 if cf == 5 else 2
            px = bytearray()
            for i in range(4, 4 + w * h * n, n):
                v = raw[i] | raw[i + 1] << 8
                px += bytes(((v >> 11) * 255 // 31, (v >> 5 & 63) * 255 // 63, (v & 31) * 255 // 31, raw[i + 2] if n == 3 else 255))
            return Image.frombytes("RGBA", (w, h), bytes(px))
        open(os.path.join(tmp, "a.bin"), "wb").write(raw)
        out = os.path.join(tmp, "a.png")
        if os.path.exists(out):
            os.remove(out)
        subprocess.run([ezip, "-convert", "a.bin", "-spt", "1", "-dpt", "0", "-outdir", "."], cwd=tmp, capture_output=True)
        try:
            return Image.open(out).convert("RGBA")
        except OSError:
            print(f"cannot decode {src}: cf={cf} {w}x{h} {len(raw)} bytes, {raw[:12].hex()}", file=sys.stderr)
            return None

    def url(im):
        b = io.BytesIO()
        im.save(b, "PNG")
        return "data:image/png;base64," + base64.b64encode(b.getvalue()).decode()

    base = run(so, NOW)

    # which value does each object follow, and which decimal place of it
    samples = dict(hour=range(24), minute=range(60), second=range(60), day=range(1, 32), month=range(1, 13),
                   wday=range(7), battery=[*range(10), *range(10, 101, 10), 100],
                   steps_pct=[0, 30, 90], kcal_pct=[0, 30, 90],
                   **{n: sorted({d * 10 ** k for d in range(10) for k in range(places)})
                      for n, places in (("steps", 5), ("kcal", 4))},
                   heart=[*range(10), *range(10, 201, 10)], spo2=[*range(10), *range(10, 100, 10)],
                   temp=[*range(10), 10, 20, 30, 40])
    follows = {}
    for source, values in samples.items():
        seen = []
        for v in values:
            try:
                seen.append((v, run(so, {**NOW, source: v})))
            except UcError:  # a value the fake firmware cannot satisfy: ignore that sample
                pass
        for i, o in enumerate(base):
            if i in follows:
                continue
            got = [(v, key(r[i])) for v, r in seen if i < len(r)]
            if len({k for _, k in got}) < 2:
                continue
            for place in range(5):
                table = {}
                if all(table.setdefault(v // 10 ** place % 10, k) == k for v, k in got if v >= 10 ** place) and len(set(table.values())) > 1:
                    break
            else:
                place = None
            follows[i] = (source, place, dict(got))

    def position(o):
        if o is None or o["parent"] is None:
            return 0, 0, 360, 360
        im = decode(o["src"]) if o["kind"] == "img" else None
        w = o["w"] or (im.width if im else (size_of(o) * 55 // 100 * len(o["text"] or "") if o["kind"] == "label" else 0))
        h = o["h"] or (im.height if im else (size_of(o) * 12 // 10 if o["kind"] == "label" else 0))
        px, py, pw, ph = position(o["parent"])
        if o["align"] is None:
            return px + o["x"], py + o["y"], w, h
        ref, how, dx, dy = o["align"]
        bx, by, bw, bh = position(ref)
        cx, cy, right, bottom = bx + (bw - w) // 2, by + (bh - h) // 2, bx + bw - w, by + bh - h
        table = {0: (cx, cy), 1: (bx, by), 2: (cx, by), 3: (right, by), 4: (bx, bottom), 5: (cx, bottom),
                 6: (right, bottom), 7: (bx, cy), 8: (right, cy), 9: (bx, by - h), 10: (cx, by - h),
                 11: (right, by - h), 12: (bx, by + bh), 13: (cx, by + bh), 14: (right, by + bh),
                 15: (bx - w, by), 16: (bx - w, cy), 17: (bx - w, bottom), 18: (bx + bw, by),
                 19: (bx + bw, cy), 20: (bx + bw, bottom)}
        x, y = table.get(how, (cx, cy))
        return x + dx, y + dy, w, h

    def size_of(o):
        for v in o["style"].values():
            if isinstance(v, str) and (m := re.search(r"_(\d+)$", v)):
                return int(m[1])
        return o.get("font_size") or 20

    def color_of(o, prop, fallback="#ffffff"):
        v = next((v for (part, p), v in o["style"].items() if p & 0xFF == prop & 0xFF and isinstance(v, int)), None)
        if v is None:
            return fallback
        return "#%02x%02x%02x" % ((v >> 11 & 31) * 255 // 31, (v >> 5 & 63) * 255 // 63, (v & 31) * 255 // 31)

    elements, digits, budget, skipped = [], {}, [3_500_000], []
    centre = lambda x, y, w, h: dict(x=max(0, min(359, x + w // 2)), y=max(0, min(359, y + h // 2)))

    def add(element, pixels=0):
        if budget[0] >= pixels and len(elements) < 40:
            budget[0] -= pixels
            elements.append(element)
        else:
            skipped.append(element["kind"])

    def glyph_set(table):
        """digit -> src, completed from the file naming pattern (..._3.bin)."""
        out = {d: k[0] for d, k in table.items() if k[0]}
        if out:
            d, src = next(iter(out.items()))
            if m := re.match(r"(.*?)(\d+)(\.\w+)$", src):
                offset = int(m[2]) - d
                for n in range(10):
                    other = f"{m[1]}{n + offset:0{len(m[2])}d}{m[3]}"
                    if member(other):
                        out.setdefault(n, other)
        return out

    for i, o in enumerate(base):
        x, y, w, h = position(o)
        source, place, table = follows.get(i, (None, None, None))
        if "gif" in o:
            skipped.append("animation")
        if o["kind"] == "img" and o["src"]:
            im = decode(o["src"])
            if im is None:
                skipped.append("image")
            elif o["angle"] is not None:
                px, py = o["pivot"] or (im.width // 2, im.height // 2)
                if im.height >= 350:  # ponytail: full-face hand sprites turn about their centre whatever pivot is set
                    px, py = im.width // 2, im.height // 2
                half = max(px, im.width - px)
                pad = Image.new("RGBA", (2 * half, im.height))
                pad.paste(im, (half - px, 0))
                hand = {"hour": 0, "minute": 1, "second": 2}.get(source)
                if hand is None:
                    add(dict(kind="image", w=im.width, h=im.height, data=url(im), **centre(x, y, w, h)), im.width * im.height * 3)
                else:
                    add(dict(kind="hand", source=hand, x=x + px, y=y + py, length=py, tail=im.height - py,
                             width=2 * half, data=url(pad)), pad.width * pad.height * 3)
            elif source == "wday":
                names = [table.get(v, (None,))[0] for v in range(7)]
                shots = [decode(n) or im for n in names]
                if all(len(set(s.getdata())) == 1 for s in shots):  # palette image whose alpha the tool drops
                    add(dict(kind="weekday", text="SUN MON TUE WED THU FRI SAT", size=h, font="system-ui",
                             color="#000000", **centre(x, y, w, h)))
                    continue
                add(dict(kind="weekday", glyphs=[url(s) for s in shots], text="SUN MON TUE WED THU FRI SAT", size=h,
                         font="system-ui", color="#ffffff", **centre(x, y, w, h)), sum(s.width * s.height * 3 for s in shots))
            elif source in SOURCE and place is not None and (glyphs := glyph_set({
                    d: k for d, k in ((v // 10 ** place % 10, k) for v, k in table.items() if v >= 10 ** place)})):
                digits.setdefault((source, y, w, h), []).append((place, x, glyphs))
            else:
                kind = "background" if im.size == (360, 360) and not elements else "image"
                if not o["hidden"]:
                    add(dict(kind=kind, w=im.width, h=im.height, data=url(im), **centre(x, y, w, h)), im.width * im.height * 3)
        elif o["kind"] == "label" and o["text"]:
            size, color = size_of(o), color_of(o, 0x89)
            fmt, used = o["parts"] or (o["text"], [])
            pieces = [p for p in re.split(r"(%[-+ #0-9.]*(?:ll|l|h)?[diuxXcsf])", fmt) if p]
            values, shown = list(used), []
            for p in pieces:
                if re.fullmatch(r"%[-+ #0-9.]*(?:ll|l|h)?[diuxXcsf]", p) and values:
                    spec, value = values.pop(0)
                    name = next((n for n in SOURCE if NOW[n] == value), None)
                    text = re.sub(r"(?<=[\d%])(?:ll|l|h)(?=[diux])", "", spec) % value
                    shown.append((text, name, len(text), "0" in spec))
                else:
                    shown.append((p.replace("%%", "%"), None, 0, False))
            width = lambda t: len(t) * size * 64 // 100
            left = x + w // 2 - sum(width(t) for t, *_ in shown) // 2
            for text, name, length, zero in shown:
                at = dict(x=max(0, min(359, left + width(text) // 2)), y=max(0, min(359, y + h // 2)))
                if name:
                    add(dict(kind="number", source=SOURCE[name], digits=max(1, min(6, length)), pad=int(zero), size=size,
                             gap=0, font="system-ui", color=color, **at))
                elif text.strip():
                    add(dict(kind="text", text=text.strip(), size=size, font="system-ui", color=color, **at))
                left += width(text)
        elif o["kind"] == "arc":
            radius = min(w, h) // 2 or 100
            line = next((v for (part, p), v in o["style"].items() if p & 0xFF == 0x90 and isinstance(v, int)), 8)
            start, end = o.get("bg", (0, 360))
            pct = {"steps_pct": 11, "kcal_pct": 12, "battery": 9, "second": 2, "steps": 11, "kcal": 12}.get(source, 11)
            add(dict(kind="ring", source=pct, radius=max(10, min(180, radius)), width=max(1, min(60, line)),
                     start=(o.get("rotation", 0) + start) % 360, sweep=(end - start) % 360 or 360,
                     color=color_of(o, 0x99), track="#282522", x=x + w // 2, y=y + h // 2))

    # image digits that belong to one number
    for (source, y, w, h), group in digits.items():
        group.sort(key=lambda g: g[1])
        glyphs = max((g[2] for g in group), key=len)
        shots = {d: decode(src) for d, src in glyphs.items()}
        blank = Image.new("RGBA", (w, h))
        images = [url(shots.get(d) or blank) for d in range(10)] + [url(blank), url(blank)]
        left, right = group[0][1], group[-1][1] + w
        step = group[1][1] - group[0][1] if len(group) > 1 else w
        add(dict(kind="number", source=SOURCE[source], digits=len(group), pad=1, size=h, gap=step - w, glyphs=images,
                 font="system-ui", color="#ffffff", x=max(0, min(359, (left + right) // 2)), y=max(0, min(359, y + h // 2))),
            12 * w * h * 3)

    json.dump(dict(background="#000000", elements=elements, skipped=sorted(set(skipped))), sys.stdout)


if __name__ == "__main__":
    main(*sys.argv[1:3])
