$('background').oninput = () => { design.background = $('background').value; draw(); };

$('save').onclick = () => {
  const a = el('a', {href: URL.createObjectURL(new Blob([JSON.stringify({name: $('name').value, ...design})], {type: 'application/json'})), download: 'face.json'});
  a.click(); URL.revokeObjectURL(a.href);
};
$('open').onclick = () => pick('application/json', false, async ([file]) => {
  const d = JSON.parse(await file.text());
  if (!Array.isArray(d.elements) || d.elements.length > 40 || !d.elements.every(e => e && Object.hasOwn(KINDS, e.kind))
      || !d.elements.every(e => [e.data, ...(e.frames || []), ...(e.glyphs || [])].every(u => u == null || String(u).startsWith('data:image/')))) throw new Error('Not a face project file');
  $('name').value = String(d.name || '');
  design = {background: String(d.background), elements: d.elements.map(e => make(e.kind, e))}; cur = 0; sync();
});

function move(x, y, snap) {
  const e = design.elements[cur];
  guides = [];
  if (snap && Math.abs(x - 180) < 6) { x = 180; guides.push(1); }
  if (snap && Math.abs(y - 180) < 6) { y = 180; guides.push(0); }
  e.x = clamp(x, 0, 359); e.y = clamp(y, 0, 359);
  if ($('p-x')) { $('p-x').value = e.x; $('p-y').value = e.y; }
  draw();
}
const point = ev => [ev.offsetX * 360 / $('c').clientWidth, ev.offsetY * 360 / $('c').clientHeight];
function hits(e, x, y) {
  if (e.kind === 'ring') return Math.abs(Math.hypot(x - e.x, y - e.y) - e.radius + e.width / 2) <= e.width / 2 + 6;
  const [l, t, w, h] = box(e);
  return x >= l && x <= l + w && y >= t && y <= t + h;
}
$('c').onpointerdown = ev => {
  const [x, y] = point(ev);
  const i = design.elements.findLastIndex(e => hits(e, x, y));
  if (i < 0) return;
  cur = i; drag = [x - design.elements[i].x, y - design.elements[i].y];
  $('c').setPointerCapture(ev.pointerId); sync();
};
$('c').onpointermove = ev => { if (drag) { const [x, y] = point(ev); move(x - drag[0], y - drag[1], true); } };
$('c').onpointerup = $('c').onpointercancel = () => { drag = null; guides = []; draw(); };
$('c').onkeydown = ev => {
  const e = design.elements[cur];
  if (!e) return;
  if (ev.key === 'Delete' || ev.key === 'Backspace') { ev.preventDefault(); design.elements.splice(cur, 1); return sync(); }
  const d = {ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1]}[ev.key];
  if (d) { ev.preventDefault(); const s = ev.shiftKey ? 10 : 1; move(e.x + d[0] * s, e.y + d[1] * s, false); }
};
