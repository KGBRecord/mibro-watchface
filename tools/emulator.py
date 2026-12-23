"""Runs a stock face's ARM code against fake firmware calls and records the objects it creates."""
import re
import struct

from unicorn import Uc, UcError, UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, UC_MODE_MCLASS
from unicorn.arm_const import *

BASE, TRAMP, HEAP, STACK, STOP = 0x10000000, 0x20000000, 0x30000000, 0x40000000, 0x20100000
NOW = dict(hour=13, minute=47, second=29, day=25, month=11, wday=3, steps=6543, kcal=321,
           heart=72, spo2=97, battery=83, temp=27, steps_pct=65, kcal_pct=45)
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
