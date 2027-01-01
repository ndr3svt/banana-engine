import { cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import addon from './addon.mjs';
import { place } from './build.mjs';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
const web = (name) => here('../../web/' + name);
const QUERY = '?play&nocore&nativeResolution&sharp';
const ENGINE = [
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
];

export function host({ title, styles, page, files = [] }, folder, text, target, query = QUERY) {
  mkdirSync(target, { recursive: true });
  const write = (name, content) => writeFileSync(resolve(target, name), content);

  function swapped(name, changes) {
    let source = readFileSync(web(name), 'utf8');
    for (const [from, to] of changes) {
      if (!source.includes(from)) throw Error(`${name} no longer contains ${from}`);
      source = source.replaceAll(from, to);
    }
    write(name, source);
  }

  const sheets = styles.map((href) => `<link rel="stylesheet" href="${href}">`).join('');
  swapped('index.html', [
    ['<title>Rook local test</title>', `<title>${title}</title>`],
    ['</style>', `</style>${sheets}`],
    [
      '<meta charset=utf-8>',
      '<meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">',
    ],
    ["fetch('addon')", "fetch('addon.json')"],
    ['location.search', `(location.search||'${query}')`],
  ]);
  swapped('worker.js', [
    ["fetch('addon')", "fetch('addon.json')"],
    ["fetch('packages/index')", "fetch('packages.json')"],
    [": 'world')", ": 'place.xml')"],
  ]);
  swapped('play.js', [["fetch('sync')", "fetch('sync.json')"]]);
  swapped('perf.js', [["fetch('perf', {", 'Promise.resolve({']]);
  for (const name of ENGINE) cpSync(web(name), resolve(target, name));
  for (const name of [...styles, ...page, ...files])
    cpSync(resolve(folder, name), resolve(target, name));
  write('addon.json', JSON.stringify({ title, styles, page, server: [], client: [], events: [] }));
  write('packages.json', '[]');
  write('sync.json', '{}');
  write('place.xml', text);
  console.log(target);
}

if (process.argv[1] === fileURLToPath(import.meta.url))
  host(addon(), here('.'), place(), resolve(process.argv[2] ?? here('../../out/offset')));
