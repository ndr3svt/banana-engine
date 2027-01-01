import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
const guarded = (text) => '<![CDATA[' + text.replaceAll(']]>', ']]]]><![CDATA[>') + ']]>';

const color = (name, value) =>
  `<Color3 name="${name}"><R>${value}</R><G>${value}</G><B>${value}</B></Color3>`;
const script = (kind, name, text, inside = '') =>
  `<Item class="${kind}" referent="${name}"><Properties><string name="Name">${name}</string>` +
  `<ProtectedString name="Source">${guarded(text)}</ProtectedString></Properties>${inside}</Item>`;

export const scripts = (folder) =>
  Object.fromEntries(
    readdirSync(folder).map((name) => [name.split('.')[0], readFileSync(folder + name, 'utf8')]),
  );

export function place({ Game, ...others } = scripts(here('src/'))) {
  const modules = Object.keys(others)
    .sort()
    .map((name) => script('ModuleScript', name, others[name]));
  return `<roblox version="4">
<Item class="Workspace" referent="Workspace"><Properties><string name="Name">Workspace</string><float name="Gravity">0</float></Properties></Item>
<Item class="Players" referent="Players"><Properties><string name="Name">Players</string><bool name="CharacterAutoLoads">false</bool></Properties></Item>
<Item class="Lighting" referent="Lighting"><Properties><string name="Name">Lighting</string>${color('Ambient', 1)}${color('OutdoorAmbient', 1)}<float name="Brightness">0</float><float name="EnvironmentDiffuseScale">0</float><float name="EnvironmentSpecularScale">0</float><float name="ExposureCompensation">0</float><bool name="GlobalShadows">false</bool></Properties>
<Item class="ColorGradingEffect" referent="Print"><Properties><string name="Name">Print</string><token name="TonemapperPreset">1</token></Properties></Item></Item>
<Item class="StarterPlayer" referent="StarterPlayer"><Properties><string name="Name">StarterPlayer</string></Properties>
<Item class="StarterPlayerScripts" referent="Scripts"><Properties><string name="Name">StarterPlayerScripts</string></Properties>
${script('LocalScript', 'Game', Game, '\n' + modules.join('\n') + '\n')}
</Item></Item>
</roblox>
`;
}

export function save(made, target, script) {
  if (process.argv[1] !== fileURLToPath(script)) return;
  if (!process.argv.includes('--check')) writeFileSync(target, made);
  else if (readFileSync(target, 'utf8') !== made) {
    console.error(`${target} is stale: run its build.mjs`);
    process.exitCode = 1;
  }
}

save(place(), here('../offset.rbxlx'), import.meta.url);
