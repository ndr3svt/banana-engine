import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));
const source = (name) => readFileSync(here('src/' + name), 'utf8');
const guarded = (text) => '<![CDATA[' + text.replaceAll(']]>', ']]]]><![CDATA[>') + ']]>';

const color = (name, value) =>
  `<Color3 name="${name}"><R>${value}</R><G>${value}</G><B>${value}</B></Color3>`;
const script = (kind, name, text, inside = '') =>
  `<Item class="${kind}" referent="${name}"><Properties><string name="Name">${name}</string>` +
  `<ProtectedString name="Source">${guarded(text)}</ProtectedString></Properties>${inside}</Item>`;

export function place() {
  const modules = readdirSync(here('src'))
    .filter((name) => !name.startsWith('Game'))
    .sort()
    .map((name) => script('ModuleScript', name.replace('.luau', ''), source(name)));
  return `<roblox version="4">
<Item class="Workspace" referent="Workspace"><Properties><string name="Name">Workspace</string><float name="Gravity">0</float></Properties></Item>
<Item class="Players" referent="Players"><Properties><string name="Name">Players</string><bool name="CharacterAutoLoads">false</bool></Properties></Item>
<Item class="Lighting" referent="Lighting"><Properties><string name="Name">Lighting</string>${color('Ambient', 1)}${color('OutdoorAmbient', 1)}<float name="Brightness">0</float><float name="EnvironmentDiffuseScale">0</float><float name="EnvironmentSpecularScale">0</float><float name="ExposureCompensation">0</float><bool name="GlobalShadows">false</bool></Properties>
<Item class="ColorGradingEffect" referent="Print"><Properties><string name="Name">Print</string><token name="TonemapperPreset">1</token></Properties></Item></Item>
<Item class="StarterPlayer" referent="StarterPlayer"><Properties><string name="Name">StarterPlayer</string></Properties>
<Item class="StarterPlayerScripts" referent="Scripts"><Properties><string name="Name">StarterPlayerScripts</string></Properties>
${script('LocalScript', 'Game', source('Game.client.luau'), '\n' + modules.join('\n') + '\n')}
</Item></Item>
</roblox>
`;
}

const target = here('../offset.rbxlx');
const made = place();
if (process.argv.includes('--check')) {
  if (readFileSync(target, 'utf8') !== made) {
    console.error('examples/offset.rbxlx is stale: run node examples/offset/build.mjs');
    process.exitCode = 1;
  }
} else if (process.argv[1] === fileURLToPath(import.meta.url)) writeFileSync(target, made);
