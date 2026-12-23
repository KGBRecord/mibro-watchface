// index = enum in face/face.c
const SOURCES = ['Hour (24h)', 'Minute', 'Second', 'Day', 'Month', 'Steps', 'Calories', 'Heart rate', 'SpO2', 'Battery', 'Temperature', 'Steps goal %', 'Calorie goal %', 'Hour (12h)'];
const FONTS = ['Seven segment', 'system-ui', 'Georgia', 'ui-monospace', 'Impact', 'Arial Rounded MT Bold', 'Didot', 'Futura'];
const MASK = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f];
const KINDS = {
  block: {name: 'Block', icon: '▬', d: {w: 80, h: 16, radius: 8, color: '#ffffff'}},
  image: {name: 'Image', icon: '▣', d: {w: 120, h: 120}, file: 'image/*'},
  background: {name: 'Backdrop', icon: '◉', d: {w: 360, h: 360}, file: 'image/*'},
  text: {name: 'Text', icon: 'Aa', d: {text: 'MIBRO', size: 28, font: 'system-ui', color: '#ffffff'}},
  number: {name: 'Number', icon: '12', d: {source: 0, digits: 2, pad: 1, size: 80, gap: 4, font: 'Seven segment', color: '#ffffff'}},
  weekday: {name: 'Weekday', icon: 'MO', d: {size: 26, font: 'system-ui', text: 'SUN MON TUE WED THU FRI SAT', color: '#ffffff'}},
  hand: {name: 'Hand', icon: '↑', d: {source: 1, length: 140, width: 8, tail: 24, color: '#ffffff'}, file: 'image/*'},
  ring: {name: 'Ring', icon: '◔', d: {source: 11, radius: 170, width: 10, start: 270, sweep: 360, color: '#ff6a3d', track: '#282522'}},
  anim: {name: 'Animation', icon: '▶', d: {w: 200, h: 200, ms: 100}, file: 'image/gif,image/png,image/jpeg,image/webp'},
};
const LIMITS = {x: [0, 359], y: [0, 359], w: [1, 360], h: [1, 360], radius: [0, 180], size: [8, 240], digits: [1, 6], gap: [-20, 60], length: [10, 180], width: [1, 60], tail: [0, 90], start: [0, 359], sweep: [1, 360], ms: [50, 2000]};
const LABELS = {x: 'X', y: 'Y', w: 'Width', h: 'Height', radius: 'Radius', size: 'Size', digits: 'Digits', gap: 'Gap', length: 'Length', width: 'Thick', tail: 'Tail', start: 'Start°', sweep: 'Sweep°', ms: 'ms/frame', source: 'Shows', font: 'Font', text: 'Text', pad: 'Zeros', color: 'Colour', track: 'Track'};

let design = {background: '#000000', elements: []}, cur = 0, drag, guides = [];
