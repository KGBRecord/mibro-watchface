sync();
document.fonts.ready.then(() => { cache.clear(); sync(); });
setInterval(() => { if (!drag) draw(); }, 100);
