const num = (source, x, y, size, props) => make('number', {source, x, y, size, ...props});
const PRESETS = {
  'Digital': () => ({background: '#000000', elements: [
    num(0, 110, 170, 110), num(1, 250, 170, 110, {color: '#ff6ab0'}),
    make('block', {x: 180, y: 150, w: 10, h: 10, color: '#ff6ab0'}), make('block', {x: 180, y: 190, w: 10, h: 10, color: '#ff6ab0'}),
    make('weekday', {x: 135, y: 268}), num(3, 225, 268, 26, {font: 'system-ui', gap: 0})]}),
  'Analog': () => ({background: '#06101f', elements: [
    ...[[180, 24, 6, 22], [180, 336, 6, 22], [24, 180, 22, 6], [336, 180, 22, 6]].map(([x, y, w, h]) => make('block', {x, y, w, h, radius: 3, color: '#e8f1ff'})),
    make('text', {y: 96, text: 'MIBRO', size: 22}), make('weekday', {y: 262, color: '#4cc9f0'}),
    make('hand', {source: 0, length: 90, width: 12}), make('hand', {source: 1, length: 140, width: 8}),
    make('hand', {source: 2, length: 155, width: 3, tail: 30, color: '#ff6a3d'})]}),
  'Sport': () => ({background: '#000000', elements: [
    make('ring', {source: 11, radius: 176}), make('ring', {source: 12, radius: 160, color: '#8ee3a1'}),
    num(0, 122, 150, 96, {font: 'Impact'}), num(1, 238, 150, 96, {font: 'Impact', color: '#ffc857'}),
    make('text', {x: 110, y: 238, text: 'STEPS', size: 16, color: '#8d877d'}), num(5, 110, 264, 26, {digits: 5, pad: 0, font: 'system-ui', gap: 0}),
    make('text', {x: 250, y: 238, text: 'BPM', size: 16, color: '#8d877d'}), num(7, 250, 264, 26, {digits: 3, pad: 0, font: 'system-ui', gap: 0}),
    num(9, 180, 62, 24, {digits: 3, pad: 0, font: 'system-ui', gap: 0}), make('text', {x: 180, y: 88, text: 'BATTERY', size: 13, color: '#8d877d'})]}),
};
for (const [name, build] of Object.entries(PRESETS)) {
  const thumb = el('canvas', {width: 152, height: 152}), b = el('button', {onclick: () => { design = build(); cur = 0; $('name').value = name; sync(); }});
  paint(thumb.getContext('2d'), build(), new Date(2026, 0, 5, 10, 9, 36));
  b.append(thumb, name);
  $('presets').append(b);
}
