// node tools/face.mjs [--time 2026-01-05T10:09:30] faces/<name> [more...]
// Runs face.zig, renders preview.png with the editor's own renderer and builds the dial zip.
import { chromium } from 'playwright-core';
import { execFileSync, spawn } from 'node:child_process';
import { existsSync, writeFileSync } from 'node:fs';
import { basename, join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const url = 'http://127.0.0.1:8360/';
const args = process.argv.slice(2);
let time = '2026-01-05T10:09:30';
if (args[0] === '--time') [, time] = args.splice(0, 2);
if (!args.length || Number.isNaN(Date.parse(time))) {
  console.error('usage: node tools/face.mjs [--time ISO] faces/<name>...');
  process.exit(2);
}
const zvm = join(process.env.HOME || '', '.zvm/bin/zig');
const zig = process.env.ZIG || (existsSync(zvm) ? zvm : 'zig');
// face.zig imports tools/facekit.zig as "facekit" and writes face.json into its own directory
const draw = dir => execFileSync(zig, ['run', '--dep', 'facekit', `-Mroot=${join(dir, 'face.zig')}`,
  `-Mfacekit=${join(root, 'tools/facekit.zig')}`, '--', dir], { cwd: root, stdio: 'inherit' });

const up = () => fetch(url).then(r => r.ok, () => false);
let server;
if (!await up()) {
  const bin = join(root, 'zig-out/bin/mibro-watchface');
  if (!existsSync(bin)) { console.error('run `zig build` first'); process.exit(1); }
  server = spawn(bin, { cwd: root, stdio: 'ignore' });
  for (let i = 0; i < 50 && !await up(); i++) await new Promise(done => setTimeout(done, 100));
}
const browser = await chromium.launch({ channel: 'chrome' });
let failed = 0;
const sheet = [];
try {
  for (const arg of args) {
    const dir = resolve(arg);
    const page = await browser.newPage();
    try {
      if (existsSync(join(dir, 'face.zig'))) draw(dir);
      await page.goto(url);
      const chooser = page.waitForEvent('filechooser');
      await page.click('#open');
      await (await chooser).setFiles(join(dir, 'face.json'));
      await page.waitForFunction(() => design.elements.length > 0);
      await page.waitForTimeout(1500);  // pictures decode after the file is read
      const png = await page.evaluate(t => {
        const c = document.createElement('canvas'); c.width = c.height = 360;
        const g = c.getContext('2d'); g.beginPath(); g.arc(180, 180, 180, 0, 7); g.clip();
        paint(g, design, new Date(t));
        return c.toDataURL();
      }, time);
      writeFileSync(join(dir, 'preview.png'), Buffer.from(png.split(',')[1], 'base64'));
      sheet.push([basename(dir), png]);
      await page.click('#build');
      const download = page.waitForEvent('download', { timeout: 60000 });
      await page.getByRole('button', { name: 'I understand, download' }).click();
      await (await download).saveAs(join(dir, '15413_1_dial.zip'));
      execFileSync('unzip', ['-tq', join(dir, '15413_1_dial.zip')], { stdio: 'inherit' });
    } catch (err) {
      failed++;
      console.error(`${arg}: ${err.message.split('\n')[0]}`);
    }
    await page.close();
  }
  if (sheet.length > 1) {
    const page = await browser.newPage();
    const png = await page.evaluate(async cells => {
      const c = document.createElement('canvas'); c.width = 1600; c.height = Math.ceil(cells.length / 4) * 430;
      const g = c.getContext('2d'); g.fillStyle = '#777'; g.fillRect(0, 0, c.width, c.height);
      g.font = '28px system-ui'; g.textAlign = 'center';
      for (const [i, [name, src]] of cells.entries()) {
        const m = new Image(); m.src = src; await m.decode();
        const x = i % 4 * 400 + 20, y = Math.floor(i / 4) * 430 + 10;
        g.drawImage(m, x, y); g.fillStyle = '#fff'; g.fillText(`${i + 1}. ${name}`, x + 180, y + 398);
      }
      return c.toDataURL();
    }, sheet);
    writeFileSync(join(resolve(args[0]), '../preview-all.png'), Buffer.from(png.split(',')[1], 'base64'));
  }
} finally {
  await browser.close();
  server?.kill();
}
process.exit(failed ? 1 : 0);
