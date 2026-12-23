#!/usr/bin/env python3
"""Turn a stock dial zip into an editable design: emulate it (emulator.py), then vary
one value at a time to see what each object shows.

usage: import_face.py <dial.zip> <ezip_mac>   (needs unicorn and pillow)
"""
import base64, io, json, os, re, struct, subprocess, sys, tempfile, zipfile
from PIL import Image

from emulator import BASE, NOW, UcError, run

# name -> index in SOURCES of web/js/model.js
SOURCE = dict(hour=0, minute=1, second=2, day=3, month=4, steps=5, kcal=6, heart=7, spo2=8,
              battery=9, temp=10, steps_pct=11, kcal_pct=12)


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
