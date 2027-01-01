import { cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import addon from './addon.mjs';
import { place } from './build.mjs';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
const web = (name) => here('../../web/' + name);
const target = resolve(process.argv[2] ?? here('../../out/offset'));
mkdirSync(target, { recursive: true });
const write = (name, text) => writeFileSync(resolve(target, name), text);

function swapped(name, changes) {
  let text = readFileSync(web(name), 'utf8');
  for (const [from, to] of changes) {
    if (!text.includes(from)) throw Error(`${name} no longer contains ${from}`);
    text = text.replaceAll(from, to);
  }
  write(name, text);
}

swapped('index.html', [
  ['<title>Rook local test</title>', '<title>Offset Me 3D</title>'],
  [
    '<meta charset=utf-8>',
    '<meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">',
  ],
  ["fetch('addon')", "fetch('addon.json')"],
  ['location.search', "(location.search||'?play&nocore&nativeResolution&sharp')"],
]);
swapped('worker.js', [
  ["fetch('addon')", "fetch('addon.json')"],
  ["fetch('packages/index')", "fetch('packages.json')"],
  [": 'world')", ": 'place.xml')"],
]);
swapped('play.js', [["fetch('sync')", "fetch('sync.json')"]]);
swapped('perf.js', [["fetch('perf', {", 'Promise.resolve({']]);
for (const name of [
  'browser.js',
  'browser.wasm',
  'decode-pool.js',
  'decode-worker.js',
  'draw.js',
  'draw_bg.wasm',
  'loading.js',
  'pack-client.js',
  'pads.js',
  'sound.js',
])
  cpSync(web(name), resolve(target, name));

const { title, styles, page } = addon();
for (const name of [...styles, ...page]) cpSync(here(name), resolve(target, name));
write('addon.json', JSON.stringify({ title, styles, page, server: [], client: [], events: [] }));
write('packages.json', '[]');
write('sync.json', '{}');
write('place.xml', place());
console.log(target);
