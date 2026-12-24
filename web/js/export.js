function pixels(c) {  // LVGL v7 raw image: 4-byte header, RGB565 (+ alpha)
  const {width: w, height: h} = c, p = c.getContext('2d').getImageData(0, 0, w, h).data;
  let alpha = false;
  for (let i = 3; i < p.length; i += 4) if (p[i] < 255) { alpha = true; break; }
  const n = alpha ? 3 : 2, out = new Uint8Array(4 + w * h * n);
  new DataView(out.buffer).setUint32(0, ((alpha ? 5 : 4) | w << 10 | h << 21) >>> 0, true);
  for (let i = 0, o = 4; i < p.length; i += 4, o += n) {
    const v = (p[i] >> 3) << 11 | (p[i + 1] >> 2) << 5 | p[i + 2] >> 3;
    out[o] = v & 255; out[o + 1] = v >> 8;
    if (alpha) out[o + 2] = p[i + 3];
  }
  return out;
}
function compile() {
  const list = [], sets = new Map(), elements = [];
  let bytes = 0;
  const add = canvases => {
    const raw = canvases.map(pixels).map(b => btoa(Array.from({length: Math.ceil(b.length / 8192)}, (_, i) => String.fromCharCode(...b.subarray(i * 8192, i * 8192 + 8192))).join('')));
    const key = raw.join();
    if (!sets.has(key)) { sets.set(key, list.length); list.push(...raw); bytes += raw.reduce((s, r) => s + r.length * .75, 0); }
    return sets.get(key);
  };
  const TYPE = {block: 0, image: 0, background: 0, text: 0, anim: 1, number: 2, weekday: 3, hand: 4, ring: 5};
  for (const e of design.elements) {
    const [x, y] = box(e), a = e.kind === 'ring' ? [] : assets(e), out = {type: TYPE[e.kind], x, y};
    if (a.length) out.img = add(a);
    if (e.kind === 'weekday') out.a = a.length;
    if (e.kind === 'image' && e.rise) out.d = e.rise;
    if (e.kind === 'anim') Object.assign(out, {a: a.length, b: e.ms});
    if (e.kind === 'number') Object.assign(out, {source: e.source, a: e.digits, b: e.pad, c: a[0].width + e.gap, d: e.suffix && a[12] ? e.gap + a[12].width : 0});
    if (e.kind === 'hand') Object.assign(out, {source: e.source === 13 ? 0 : e.source, a: Math.floor(a[0].width / 2), b: e.length});
    if (e.kind === 'ring') Object.assign(out, {x: e.x, y: e.y, source: e.source, a: e.radius, b: e.width, c: e.start, d: e.sweep, color: e.color, track: e.track});
    elements.push(out);
  }
  return {design: {background: design.background, images: list, elements}, bytes};
}
