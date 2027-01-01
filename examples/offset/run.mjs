import { fileURLToPath } from 'node:url';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
process.env.ADDON = here('.');
process.env.PORT ||= '4173';
console.log(`http://127.0.0.1:${process.env.PORT}/?play&nocore&nativeResolution&sharp`);
process.argv = [process.execPath, here('../../web/run.mjs'), 'play', '--serve'];
await import('../../web/run.mjs');
