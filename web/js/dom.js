const $ = id => document.getElementById(id), ctx = $('c').getContext('2d');
const el = (tag, props) => Object.assign(document.createElement(tag), props);
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, Math.round(+v) || 0));
const canvas = (w, h) => el('canvas', {width: Math.max(1, Math.min(360, Math.round(w))), height: Math.max(1, Math.min(360, Math.round(h)))});
