import { arena } from './arena.js';
import { BONES, cast } from './cast.js';
import { frame, SUNS } from './common.js';
import { figure, placed } from './figure.js';
import { boxed, portrayed, ringed, seen, sunward } from './lens.js';
import { lighting } from './light.js';
import { strokes } from './pencil.js';
import { photographer } from './photo.js';
import { printing } from './press.js';
import { axis } from './reel.js';
import { printer } from './stock.js';

const MOST = 1600;
const DOT = 3.2;
const SLIPS = [0.4, -0.3, 0.7, -0.5, -0.5, -0.2, -0.8, -0.3, 0.1, 0.5, 0, 0.9];
const NONE = [0, 0, 0, 0];
const FULL = 1.35;
const BUST = 0.46;
const AS_GIVEN = ['eye', 'right', 'up', 'back', 'homes', 'lay'];
const NUMBERS = ['time', 'enter', 'leave', 'open', 'held', 'page'];

export async function studio(device, format, { grain = 1024, budget = 1 } = {}) {
  const stock = printer(device);
  const first = device.createCommandEncoder();
  const concrete = stock.generated(first, 'block', grain),
    paper = stock.generated(first, 'sheetlike', grain);
  device.queue.submit([first.finish()]);
  const people = await cast(device, stock.shrink);
  const light = lighting(device, budget),
    stage = arena(device),
    press = printing(device, format);
  const { values, set, person } = frame();
  const camera = photographer(device, people, values.byteLength);
  const uniform = device.createBuffer({
    label: 'frame',
    size: values.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  const bones = new Float32Array(4 * BONES);
  const ages = [0, 0, 0];
  let plate, number, drawing, lit, sized, clock;

  function describe(state, size, photo, card, unit) {
    const [width, height] = size;
    const sway = [state.yaw, state.pitch];
    set('view', seen(state, width / height));
    for (const key of AS_GIVEN) set(key, state[key]);
    for (const key of NUMBERS) set(key, [state[key]]);
    set('source', stage.source);
    set('canvas', size);
    set('photo', photo);
    set('unit', [unit]);
    set('pitch', [Math.max(DOT * unit, 4)]);
    set(
      'slip',
      SLIPS.map((way) => way * unit),
    );
    set('exit', [...stage.exit, ringed(state, stage.exit, height)]);
    set('paper', [...state.paper, 1]);
    set('edge', [...state.edge, 1]);
    set('dial', [...state.dial.map((part) => part * unit), 0]);
    const { left, top, step } = state.cards;
    set('cards', [left * unit, top * unit, card[0], step * unit]);
    set('tall', [card[1]]);
    const rows = (key, moved = (row) => row) =>
      plate[key].flatMap((row, i) => (row ? moved(row, i) : NONE));
    set(
      'sun',
      rows('sun', ([x, y, ...rest], ink) => {
        const drift = 0.05 + 0.03 * ink;
        return [x + sway[0] * drift, y + sway[1] * drift, ...rest];
      }),
    );
    set('glow', rows('glow'));
    set('hill', rows('hill'));
    set('numeral', placed(plate.number, number, size, sway));
    set('side', [plate.roll]);
  }

  function pose(state, size, unit) {
    const lapse = clock === undefined ? 1 : Math.max(0, state.time - clock);
    clock = state.time;
    const boxes = state.people.map((self, ink) => {
      ages[ink] += ((self.shown ? self.fade : 0) - ages[ink]) * Math.min(1, lapse * 6);
      person(ink, 'shown', [self.shown ? 1 : 0]);
      if (!self.shown) return NONE;
      Object.assign(self, people.posed(ink, self, bones.subarray(ink * BONES, (ink + 1) * BONES)));
      for (const key of ['at', 'up', 'fold', 'balls']) person(ink, key, self[key]);
      person(ink, 'fade', [self.fade]);
      person(ink, 'sun', sunward(SUNS[ink], self.chest, FULL));
      person(ink, 'floors', [axis(self.next), axis(self.floor), 0, 0]);
      return boxed(state, size, self.joints, 0.34, 4 * unit);
    });
    const { rubber } = state;
    if (rubber.size) people.held(rubber, bones.subarray(3 * BONES));
    boxes.push(rubber.size ? boxed(state, size, [rubber.at], 0.7, 4 * unit) : NONE);
    set('boxes', boxes.flat());
    set('ages', [...ages, 0]);
    device.queue.writeBuffer(camera.bones, 0, bones);
    device.queue.writeBuffer(uniform, 0, values);
  }

  function portray(state, card) {
    state.people.forEach((self, ink) => {
      if (!self.shown) return;
      const view = portrayed(self);
      set('view', seen(view, card[0] / card[1]));
      set('eye', view.eye);
      set('key', [...view.key, 1]);
      person(ink, 'sun', sunward(view.key, self.head, BUST));
      device.queue.writeBuffer(camera.poses[ink], 0, values);
    });
  }

  return {
    plate(given) {
      if (given.number !== plate?.number) {
        number?.destroy();
        number = figure(device, given.digits);
        sized = null;
      }
      plate = given;
      stage.load(plate);
      drawing = strokes(plate);
      lit = false;
    },
    draw(state, engine, target, unit, quality = 1) {
      if (!plate) return;
      const size = [target.width, target.height];
      const scale = Math.min(1.5, MOST / target.height) * quality;
      const photo = size.map((part) => Math.round(part * scale));
      const card = [state.cards.wide, state.cards.tall].map((part) =>
        Math.max(1, Math.round(part * unit)),
      );
      const encoder = device.createCommandEncoder();
      if (stage.gates(state.open > 0.5)) lit = false;
      if (!lit) {
        light.begin(encoder, stage);
        camera.scene(uniform, stage, light, concrete);
        lit = true;
      }
      light.step(encoder);
      const now = [...size, ...photo, ...card].join();
      if (sized !== now) {
        camera.resize(photo, card);
        press.resize(uniform, camera.film, paper, number, size);
        sized = now;
      }
      describe(state, size, photo, card, unit);
      pose(state, size, unit);
      portray(state, card);
      camera.expose(
        encoder,
        stage,
        state.people.map(({ shown }) => shown),
        state.rubber.size > 0,
      );
      const settled = state.enter > 1.6 && state.leave <= 0;
      press.print(encoder, engine, target, [
        ...(settled ? drawing.threads : []),
        ...drawing.traces,
      ]);
      device.queue.submit([encoder.finish()]);
    },
  };
}
