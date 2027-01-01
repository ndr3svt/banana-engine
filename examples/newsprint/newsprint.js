import { shot } from './reel.js';
import { studio } from './studio.js';

const PLATE = 'client Output Plate ';
const FRAME = 'client Output Frame ';
const LATE = 24;
const PATIENCE = 5000;
const OPENING = { code: 'Home' };
const HANDHELD = { grain: 512, budget: 0.5 };

function measured(sheet) {
  const size = [1, 1];
  const measure = (seen) => {
    const box = seen?.devicePixelContentBoxSize?.[0];
    size[0] = box?.inlineSize || Math.round(sheet.clientWidth * devicePixelRatio) || 1;
    size[1] = box?.blockSize || Math.round(sheet.clientHeight * devicePixelRatio) || 1;
  };
  measure();
  const observer = new ResizeObserver(([seen]) => measure(seen));
  try {
    observer.observe(sheet, { box: 'device-pixel-content-box' });
  } catch {
    observer.observe(sheet);
  }
  return size;
}

function pacing() {
  let quality = 1,
    late = 0,
    calm = 0,
    patience = PATIENCE,
    raised = -PATIENCE,
    last = 0;
  return () => {
    const now = performance.now();
    const gap = now - last;
    last = now;
    if (gap > 250) return quality;
    late += ((gap > LATE ? 1 : 0) - late) * 0.02;
    calm = late < 0.1 ? calm + gap : 0;
    if (late > 0.7 && quality > 0.5) {
      if (now - raised < PATIENCE) patience *= 2;
      quality *= 0.8;
      late = 0;
      calm = 0;
    } else if (calm > patience && quality < 1) {
      quality = Math.min(1, quality / 0.8);
      raised = now;
      calm = 0;
    }
    return quality;
  };
}

export function attach({ canvas, view, viewport, pause }) {
  const engine = canvas.getContext('webgpu');
  const { device, format } = engine.getConfiguration();
  const sheet = document.createElement('canvas');
  sheet.id = 'sheet';
  canvas.after(sheet);
  const size = measured(sheet);
  const paper = sheet.getContext('webgpu');
  paper.configure({ device, format });
  const pace = pacing();
  const cover = document.querySelector('#joining');
  let press, plate, scene, waiting, frames, begun;
  studio(device, format, matchMedia('(pointer: coarse)').matches ? HANDHELD : {})
    .then((made) => {
      press = made;
    })
    .catch((error) => console.error(error))
    .finally(() => {
      if (waiting) pause(false);
    });

  return {
    frame() {
      const small = viewport();
      if (canvas.width !== small[0] || canvas.height !== small[1]) {
        [canvas.width, canvas.height] = small;
        view.resize(...small, ...small);
      }
      const state = engine.getConfiguration();
      const access = GPUTextureUsage.TEXTURE_BINDING;
      if (state && !(state.usage & access))
        engine.configure({ ...state, usage: state.usage | access });
    },
    read(lines) {
      for (const line of lines)
        if (line.startsWith(PLATE)) plate = JSON.parse(line.slice(PLATE.length));
        else if (line.startsWith(FRAME)) scene = shot(line.slice(FRAME.length)) ?? scene;
      if (!scene || window.rookLoad.frames === frames) return;
      frames = window.rookLoad.frames;
      if (!press) {
        if (cover.hidden && !waiting) {
          waiting = true;
          pause(true);
        }
        return;
      }
      if (cover.hidden && !begun) {
        begun = true;
        for (const type of ['keydown', 'keyup'])
          window.dispatchEvent(new KeyboardEvent(type, OPENING));
      }
      if (plate) {
        press.plate(plate);
        plate = null;
      }
      if (sheet.width !== size[0]) sheet.width = size[0];
      if (sheet.height !== size[1]) sheet.height = size[1];
      const drawn = engine.getCurrentTexture(),
        target = paper.getCurrentTexture();
      press.draw(scene, drawn, target, target.width / viewport()[0], pace());
    },
  };
}
