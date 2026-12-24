const images = new Map();  // data URL -> loaded <img>
function img(url) {
  let i = images.get(url);
  if (!i) { i = new Image(); i.onload = () => { cache.clear(); sync(); }; i.src = url; images.set(url, i); }
  return i.complete && i.naturalWidth ? i : null;
}

function cover(url, w, h) {
  const c = canvas(w, h), i = url && img(url), g = c.getContext('2d');
  if (i) {
    const k = Math.max(c.width / i.naturalWidth, c.height / i.naturalHeight);
    g.drawImage(i, (c.width - i.naturalWidth * k) / 2, (c.height - i.naturalHeight * k) / 2, i.naturalWidth * k, i.naturalHeight * k);
  } else {
    g.strokeStyle = '#8d877d'; g.setLineDash([6, 4]); g.strokeRect(1, 1, c.width - 2, c.height - 2);
  }
  return c;
}
function segments(g, w, h, value) {
  const t = Math.trunc(w / 5), half = Math.trunc(h / 2), a = Math.trunc(t / 2);
  const box = [[a,0,w-t,t], [w-t,a,t,half-t], [w-t,half+a,t,half-t], [a,h-t,w-t,t], [0,half+a,t,half-t], [0,a,t,half-t], [a,half-a,w-t,t]];
  const bits = value === '-' ? 0x40 : MASK[value];
  box.forEach((b, s) => { if (bits >> s & 1) { g.beginPath(); g.roundRect(...b, t / 2); g.fill(); } });
}
function glyphs(e, list) {
  const font = `600 ${e.size}px "${e.font}", system-ui`, probe = canvas(1, 1).getContext('2d');
  probe.font = font;
  const seg = e.font === 'Seven segment' && e.kind === 'number';
  const w = seg ? e.size * .55 : Math.ceil(Math.max(...list.map(s => probe.measureText(s).width))) + 2;
  return list.map(s => {
    const c = canvas(w, seg ? e.size : e.size * 1.2), g = c.getContext('2d');
    g.fillStyle = e.color;
    if (s === ' ') return c;
    if (seg) segments(g, c.width, c.height, s === '-' ? s : +s);
    else { g.font = font; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(s, c.width / 2, c.height / 2); }
    return c;
  });
}

const cache = new Map();  // element -> {key, list}
function assets(e) {
  const key = JSON.stringify({...e, x: 0, y: 0});
  const hit = cache.get(e);
  if (hit?.key === key) return hit.list;
  let list = [];
  if (e.kind === 'block') {
    const c = canvas(e.w, e.h), g = c.getContext('2d');
    g.fillStyle = e.color; g.beginPath(); g.roundRect(0, 0, c.width, c.height, Math.min(e.radius, c.width / 2, c.height / 2)); g.fill();
    list = [c];
  } else if (e.kind === 'image' || e.kind === 'background') list = [cover(e.data, e.w, e.h)];
  else if (e.kind === 'anim') list = (e.frames || [null]).map(f => cover(f, e.w, e.h));
  else if (e.kind === 'text') list = glyphs(e, [e.text || ' ']);
  else if (e.glyphs) list = e.glyphs.map(u => { const i = img(u), c = canvas(i?.naturalWidth || 1, i?.naturalHeight || 1); if (i) c.getContext('2d').drawImage(i, 0, 0); return c; });
  else if (e.kind === 'weekday') { const d = e.text.trim().split(/\s+/); list = glyphs(e, Array.from({length: d.length === 12 || d.length === 2 ? d.length : 7}, (_, i) => d[i] || '?')); }
  else if (e.kind === 'number') list = glyphs(e, [...'0123456789', ' ', '-']);
  else if (e.kind === 'hand') {
    const h = e.length + e.tail, i = e.data && img(e.data);
    const c = canvas(i ? i.naturalWidth * h / i.naturalHeight : e.width, h), g = c.getContext('2d');
    if (i) g.drawImage(i, 0, 0, c.width, c.height);
    else { g.fillStyle = e.color; g.beginPath(); g.roundRect(0, 0, c.width, c.height, c.width / 2); g.fill(); }
    list = [c];
  }
  cache.set(e, {key, list});
  return list;
}

// top-left corner and size on the watch; e.x/e.y is always the centre (pivot for hands)
function box(e) {
  if (e.kind === 'ring') return [e.x - e.radius, e.y - e.radius, 2 * e.radius, 2 * e.radius];
  const a = assets(e)[0];
  if (e.kind === 'hand') return [e.x - Math.floor(a.width / 2), e.y - e.length, a.width, a.height];
  const w = e.kind === 'number' ? e.digits * a.width + (e.digits - 1) * e.gap : a.width;
  return [Math.round(e.x - w / 2), Math.round(e.y - a.height / 2), w, a.height];
}

function values(now) {
  const h = now.getHours();
  return [h, now.getMinutes(), now.getSeconds(), now.getDate(), now.getMonth() + 1, 6543, 321, 72, 98, 80, 27, 65, 45, h % 12 || 12];
}
function paint(g, d, now = new Date()) {
  g.setTransform(g.canvas.width / 360, 0, 0, g.canvas.width / 360, 0, 0);
  g.fillStyle = d.background; g.fillRect(0, 0, 360, 360);
  const v = values(now);
  for (const e of d.elements) {
    const [x, y, w] = box(e), a = assets(e);
    if (e.kind === 'number') {
      const max = 10 ** e.digits - 1, s = String(Math.min(v[e.source], max)).padStart(e.digits, e.pad ? '0' : ' ');
      // same centring as number() in face/face.c; a[12] is an optional suffix picture
      const step = a[0].width + e.gap, digits = s.trimStart(), blanks = s.length - digits.length;
      const tail = e.suffix && a[12] ? e.gap + a[12].width : 0, x0 = x + Math.trunc((blanks * step - tail) / 2);
      [...digits].forEach((ch, i) => g.drawImage(a[+ch], x0 + i * step, y));
      if (tail) g.drawImage(a[12], x0 + digits.length * step, y);
    } else if (e.kind === 'weekday') g.drawImage(a[a.length === 12 ? now.getMonth() : a.length === 2 ? +(now.getHours() >= 12) : now.getDay()], x, y);
    else if (e.kind === 'anim') g.drawImage(a[Math.floor(now.getTime() / e.ms) % a.length], x, y);
    else if (e.kind === 'hand') {
      const turn = e.source === 0 || e.source === 13 ? (v[0] % 12 * 60 + v[1]) / 720 : e.source === 2 ? v[2] / 60 : (v[1] * 60 + v[2]) / 3600;
      g.save(); g.translate(e.x, e.y); g.rotate(turn * 2 * Math.PI); g.drawImage(a[0], x - e.x, y - e.y); g.restore();
    } else if (e.kind === 'ring') {
      const from = (e.start) * Math.PI / 180, pct = Math.min(v[e.source], 100) / 100;
      for (const [color, part] of [[e.track, 1], [e.color, pct]]) {
        g.strokeStyle = color; g.lineWidth = e.width; g.lineCap = 'round'; g.beginPath();
        g.arc(e.x, e.y, Math.max(0, e.radius - e.width / 2), from, from + e.sweep * part * Math.PI / 180); g.stroke();
      }
    } else g.drawImage(a[0], x, y - Math.trunc((e.rise || 0) * now.getMinutes() / 59));
  }
}
function draw() {
  paint(ctx, design);
  ctx.strokeStyle = '#ff6a3d'; ctx.lineWidth = 1.5; ctx.setLineDash([4, 3]);
  const s = design.elements[cur];
  if (s) { const [x, y, w, h] = box(s); ctx.strokeRect(x - 3, y - 3, w + 6, h + 6); }
  for (const v of guides) { ctx.beginPath(); ctx.moveTo(...(v ? [180, 0] : [0, 180])); ctx.lineTo(...(v ? [180, 360] : [360, 180])); ctx.stroke(); }
  ctx.setLineDash([]);
}
const label = i => {
  const e = design.elements[i];
  return (e.kind === 'number' || e.kind === 'hand' || e.kind === 'ring') ? `${KINDS[e.kind].name}: ${SOURCES[e.source]}` : `${KINDS[e.kind].name} ${i + 1}`;
};
