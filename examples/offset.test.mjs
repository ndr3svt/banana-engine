import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { place } from './offset/build.mjs';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));

test('the place holds the current scripts', () => {
  assert.equal(readFileSync(here('offset.rbxlx'), 'utf8'), place());
});

test('everyone gets home past a bridge, an erased wall and a curl', (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'offset-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const check = join(dir, 'home.luau');
  writeFileSync(
    check,
    `local game_ = game:GetService("StarterPlayer").StarterPlayerScripts.Game
    local Plates, Rules, Shapes = require(game_.Plates), require(game_.Rules), require(game_.Shapes)
    local ways = {
      [1] = {2, 2, 2, 4, 4, 4, 6, 6, 6},
      [5] = {1, 4, 4, 6, 4, 2, 3, 2, 4, 5, 4},
      [9] = {2, 4, 4, 4, 4, 2, 6},
      [13] = {2, 4, 4, 4, 6, 1, 6, 1},
    }
    for number, way in ways do
      local made = Rules.level(Shapes.plate(Plates[number]))
      local selves = Rules.begin(made).selves
      for _, direction in way do
        selves = Rules.press(made, selves, direction).selves
      end
      for ink = 1, 3 do
        assert(selves[ink] == Rules.HOME, "plate " .. number .. " left ink " .. ink .. " behind")
      end
    end
    return true`,
  );
  const result = spawnSync(
    process.execPath,
    [here('../engine/probe.mjs'), 'banana-probe-v1', check],
    { input: readFileSync(here('offset.rbxlx')), encoding: 'utf8', timeout: 60000 },
  );
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
