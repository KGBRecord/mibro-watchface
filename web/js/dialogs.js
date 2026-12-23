function dialog(title, body, buttons) {
  $('dt').textContent = title;
  $('db').replaceChildren(...body);
  $('dm').replaceChildren(...buttons.map(([text, fn, primary]) =>
    el('button', {textContent: text, className: primary ? 'primary' : '', onclick: () => { $('dlg').close(); fn?.(); }})));
  $('dlg').classList.remove('wide');
  $('dlg').showModal();
}
async function build() {
  $('build').disabled = true; $('status').textContent = 'Packaging…';
  try {
    const res = await fetch('build', {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(compile().design)});
    if (!res.ok || res.headers.get('content-type') !== 'application/zip') throw new Error(await res.text());
    const a = el('a', {href: URL.createObjectURL(await res.blob()), download: '15413_1_dial.zip'});
    a.click(); URL.revokeObjectURL(a.href);
    $('status').textContent = 'Downloaded';
    dialog('Downloaded', [el('p', {textContent: 'Install on the watch:'}),
      el('pre', {textContent: './scripts/deploy.sh ~/Downloads/15413_1_dial.zip'}),
      el('p', {textContent: 'Then in Mibro Fit open the face "Abstract", delete it and tap Installation.'})], [['Close', null, true]]);
  } catch (err) {
    $('status').textContent = 'Packaging failed';
    dialog('Packaging failed', [el('p', {textContent: 'The server must run with: zig build run'}), el('pre', {textContent: String(err.message).slice(0, 300)})], [['Close', null, true]]);
  } finally { size(); }
}
$('build').onclick = () => dialog('Before downloading',
  [el('p', {textContent: 'This file is native code that runs on the watch. A fault can freeze or bootloop it, and no recovery is known.'})],
  [['Cancel'], ['I understand, download', build, true]]);

$('stockbtn').onclick = async () => {
  try {
    const res = await fetch('stock');
    if (!res.ok) throw new Error(await res.text());
    const ids = await res.json();
    const grid = el('div', {id: 'stock'});
    grid.append(...ids.map(id => {
      const card = el('button', {onclick: () => edit(id)});
      card.setAttribute('aria-label', `Edit stock face ${id}`);
      card.append(el('img', {src: `stock/${id}.png`, alt: '', loading: 'lazy', width: 110, height: 110}), id.split('_')[0]);
      return card;
    }));
    dialog(`Stock faces (${ids.length})`, [el('p', {textContent: 'Pick one to load it into the editor. Fonts and some effects are approximated.'}), grid], [['Close', null, true]]);
    $('dlg').classList.add('wide');
  } catch (err) {
    dialog('Stock faces unavailable', [el('p', {textContent: String(err.message).slice(0, 200)})], [['Close', null, true]]);
  }
};

async function edit(id) {
  $('dlg').close();
  $('status').textContent = 'Reading face ' + id.split('_')[0] + '…';
  try {
    const res = await fetch(`stock/${id}.json`);
    if (!res.ok) throw new Error(await res.text());
    const d = await res.json();
    if (!d.elements.length) throw new Error('Nothing in this face could be read.');
    design = {background: d.background, elements: d.elements.map(e => make(e.kind, e))}; cur = design.elements.length - 1;
    $('name').value = 'Stock ' + id.split('_')[0];
    sync();
    $('status').textContent = d.skipped.length ? 'Loaded without: ' + d.skipped.join(', ') : 'Loaded';
  } catch (err) {
    $('status').textContent = '';
    dialog('Could not load this face', [el('p', {textContent: String(err.message).slice(0, 200)}), el('a', {href: `stock/${id}.zip`, download: `${id}_dial.zip`, textContent: 'Download the original zip instead'})], [['Close', null, true]]);
  }
}
