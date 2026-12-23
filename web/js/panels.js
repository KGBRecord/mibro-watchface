const read = file => new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(r.result); r.onerror = no; r.readAsDataURL(file); });
function pick(accept, multiple, done) {
  const f = $('file');
  Object.assign(f, {accept, multiple, value: '', onchange: async () => {
    try { if (f.files.length) await done([...f.files]); }
    catch (err) { dialog('Could not read the file', [el('p', {textContent: String(err.message).slice(0, 200)})], [['Close', null, true]]); }
  }});
  f.click();
}
async function frames(files) {
  if (files.length === 1 && files[0].type === 'image/gif' && window.ImageDecoder) {
    const dec = new ImageDecoder({data: await files[0].arrayBuffer(), type: 'image/gif'});
    await dec.tracks.ready; await dec.completed;
    const total = dec.tracks.selectedTrack.frameCount, n = Math.min(total, 24), out = [];
    for (let i = 0; i < n; i++) {
      const {image} = await dec.decode({frameIndex: Math.floor(i * total / n)});
      const k = Math.min(1, 360 / Math.max(image.displayWidth, image.displayHeight));
      const c = canvas(image.displayWidth * k, image.displayHeight * k);
      c.getContext('2d').drawImage(image, 0, 0, c.width, c.height); image.close(); out.push(c.toDataURL());
    }
    return out;
  }
  return Promise.all(files.sort((a, b) => a.name.localeCompare(b.name, undefined, {numeric: true})).slice(0, 24).map(read));
}
function choose(e) {
  pick(KINDS[e.kind].file, e.kind === 'anim', async files => {
    if (e.kind === 'anim') e.frames = await frames(files); else e.data = await read(files[0]);
    sync();
  });
}

function control(e, k) {
  const wrap = el('label', {className: 'field', textContent: LABELS[k] + ' '});
  let input;
  if (k === 'source' || k === 'font' || k === 'pad') {
    wrap.classList.add('wide');
    const allowed = e.kind === 'hand' ? [0, 1, 2] : e.kind === 'ring' ? [11, 12, 9, 2] : SOURCES.map((_, i) => i);
    const opts = k === 'pad' ? [[1, 'Leading zeros'], [0, 'No leading zeros']] : k === 'source' ? allowed.map(i => [i, SOURCES[i]])
      : FONTS.filter(f => f !== 'Seven segment' || e.kind === 'number').map(f => [f, f]);
    input = el('select');
    input.append(...opts.map(([value, text]) => el('option', {value, textContent: text})));
  } else if (k === 'color' || k === 'track') input = el('input', {type: 'color'});
  else if (k === 'text') { wrap.classList.add('wide'); input = el('input', {type: 'text', maxLength: 60, placeholder: 'Type text'}); }
  else input = el('input', {type: 'number', min: LIMITS[k][0], max: LIMITS[k][1]});
  input.id = 'p-' + k; input.value = e[k];
  input.oninput = () => {
    if (input.value === '' && k !== 'text') return;
    e[k] = k === 'text' || k === 'font' || input.type === 'color' ? input.value : k === 'source' || k === 'pad' ? +input.value : clamp(input.value, ...LIMITS[k]);
    draw(); size();
  };
  if (k === 'source') input.onchange = sync;
  wrap.append(input);
  return wrap;
}
function fields() {
  const e = design.elements[cur];
  $('sel').textContent = e ? label(cur) : 'Nothing selected';
  if (!e) return $('props').replaceChildren();
  const own = e.glyphs ? ['size', 'font', 'color', 'text'] : [];  // glyph pictures come from the stock face
  const nodes = ['x', 'y', ...Object.keys(KINDS[e.kind].d).filter(k => !own.includes(k))].map(k => control(e, k));
  if (e.glyphs) nodes.push(el('button', {className: 'file', textContent: 'Replace picture digits with a font', onclick: () => { delete e.glyphs; sync(); }}));
  if (KINDS[e.kind].file) nodes.push(el('button', {className: 'file', textContent: e.kind === 'anim' ? 'Choose a GIF or frame images' : e.kind === 'hand' ? 'Use a hand image' : 'Choose an image', onclick: () => choose(e)}));
  $('props').replaceChildren(...nodes);
}
let bytes = 0;
function size() {
  bytes = design.elements.length ? compile().bytes : 0;
  const bad = bytes > 4 << 20;
  $('size').textContent = `Images ${(bytes / 1048576).toFixed(2)} of 4 MB${bad ? ': too large' : ''}`;
  $('build').disabled = bad || !design.elements.length || design.elements.some(e => e.kind !== 'hand' && KINDS[e.kind].file && !e.data && !e.frames);
}
function sync() {
  cur = Math.max(0, Math.min(cur, design.elements.length - 1));
  const n = design.elements.length;
  $('layers').replaceChildren(...design.elements.map((e, i) => {
    const li = el('li', {className: i === cur ? 'on' : ''});
    const sel = el('button', {className: 'pick', onclick: () => { cur = i; sync(); }});
    sel.setAttribute('aria-pressed', i === cur);
    sel.append(el('i', {style: `background:${e.color || '#8d877d'}`}), label(i));
    const act = (text, verb, off, fn) => { const b = el('button', {className: 'act', textContent: text, disabled: off, onclick: fn, title: verb}); b.setAttribute('aria-label', verb + ' ' + label(i)); return b; };
    const swap = d => { const a = design.elements; [a[i], a[i + d]] = [a[i + d], a[i]]; cur = i + d; sync(); };
    li.append(sel, act('↑', 'Send backward', i === 0, () => swap(-1)), act('↓', 'Bring forward', i === n - 1, () => swap(1)),
      act('✕', 'Delete', false, () => { design.elements.splice(i, 1); cur = i; sync(); }));
    return li;
  }));
  $('count').textContent = `${n}/40`;
  $('empty').hidden = !!n;
  [...$('lib').children].forEach(b => b.disabled = n >= 40);
  $('background').value = design.background;
  fields(); size(); draw();
}
const make = (kind, props) => ({kind, x: 180, y: 180, ...KINDS[kind].d, ...props});
for (const [kind, k] of Object.entries(KINDS)) {
  const b = el('button', {onclick: () => {
    const e = make(kind);
    if (kind === 'background') { design.elements.unshift(e); cur = 0; } else cur = design.elements.push(e) - 1;
    sync();
    if (k.file && kind !== 'hand') choose(e);
  }});
  b.append(el('b', {textContent: k.icon}), k.name);
  $('lib').append(b);
}
