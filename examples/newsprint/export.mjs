import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { host } from '../offset/export.mjs';
import addon from './addon.mjs';
import { printed } from './build.mjs';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
const target = resolve(process.argv[2] ?? here('../../out/newsprint'));
host(addon(), here('.'), printed(), target, '?play&nocore');
