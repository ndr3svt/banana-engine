import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { printed } from './newsprint/build.mjs';

const here = (name) => fileURLToPath(new URL(name, import.meta.url));

test('the place holds the current scripts', () => {
  assert.equal(readFileSync(here('newsprint.rbxlx'), 'utf8'), printed());
});

test('people come to rest where the rules put them, over steps, drops, gates and a curl', (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'newsprint-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const check = join(dir, 'rest.luau');
  writeFileSync(
    check,
    `local game_ = game:GetService("StarterPlayer").StarterPlayerScripts.Game
    local Motion, Plates = require(game_.Motion), require(game_.Plates)
    local Rules, Shapes = require(game_.Rules), require(game_.Shapes)
    local ways = {
      [4] = {2, 2, 2, 4, 6, 4, 1, 5, 1, 5},
      [5] = {1, 4, 4, 6, 4, 2, 3, 2, 4, 5, 4},
      [9] = {2, 4, 4, 4, 4, 2, 6},
      [13] = {2, 4, 4, 4, 6, 1, 6, 1},
    }
    for number, way in ways do
      local made = Rules.level(Shapes.plate(Plates[number]))
      local now = Rules.waiting(made)
      local people, home = {}, {}
      for ink = 1, 3 do
        people[ink] = Motion.new(ink)
        people[ink]:place(Motion.center(made, made.start))
      end
      local function play(result, direction)
        for ink, self in people do
          local path = result.paths[ink]
          if now[ink] < 0 then
            continue
          elseif #path == 0 and result.selves[ink] == now[ink] and direction then
            self:refuse(direction)
          else
            self:follow(made, path, result.selves[ink], direction, result.turned[ink])
          end
        end
        now = result.selves
        local busy, steps = true, 0
        while busy do
          busy, steps = false, steps + 1
          assert(steps < 600, "plate " .. number .. " never comes to rest")
          for _, self in people do
            self:step(1 / 60, made, Rules.held(made, now), function(ink)
              home[ink] = true
            end)
            busy = busy or self:busy()
          end
        end
        for ink, self in people do
          if now[ink] >= 0 then
            local off = self.at - Motion.center(made, Rules.cell(made, now[ink]))
            assert(off.Magnitude < 0.01, "plate " .. number .. " leaves ink " .. ink .. " astray")
            assert(self.floor == Rules.floor(made, now[ink]), "ink " .. ink .. " stands wrong")
          end
        end
      end
      play(Rules.begin(made))
      for _, direction in way do
        play(Rules.press(made, now, direction), direction)
      end
      assert(home[1] and home[2] and home[3], "plate " .. number .. " leaves someone behind")
    end
    return true`,
  );
  const result = spawnSync(
    process.execPath,
    [here('../engine/probe.mjs'), 'banana-probe-v1', check],
    { input: readFileSync(here('newsprint.rbxlx')), encoding: 'utf8', timeout: 60000 },
  );
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
