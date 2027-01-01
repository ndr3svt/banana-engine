import { fileURLToPath } from 'node:url';
import { place, save, scripts } from '../offset/build.mjs';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
const { Game, Stage, ...shared } = scripts(here('../offset/src/'));

export const printed = () => place({ ...shared, ...scripts(here('src/')) });

save(printed(), here('../newsprint.rbxlx'), import.meta.url);
