import { AXES, add, less, times } from './vectors.js';

const MOST = 4096;
const ALL = 7;
const JOINED = { 1: [0, 1], 2: [1, 2], 3: [0, 2] };
const MARKED = 4;

const masks = (text) =>
  Uint8Array.from(text, (letter) => {
    const code = letter.charCodeAt(0);
    return code > 96 ? code - 96 : code - 48;
  });

export function arena(device) {
  const faces = device.createBuffer({
    label: 'faces',
    size: MOST * 32,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
  });
  const stage = { faces, number: 0, count: 0, curls: [] };
  const slots = new Map();
  let size, solid, gate, bridge, open;

  const at = ([x, y, z]) =>
    Math.min(x, y, z) < 0 || Math.max(x, y, z) >= size ? 0 : solid[x + size * (y + size * z)];
  const where = (cell) => [
    cell % size,
    Math.floor(cell / size) % size,
    Math.floor(cell / size ** 2),
  ];
  const middle = (cell) => add(where(cell), [0.5, 0.5, 0.5]);

  function slot(key) {
    if (!slots.has(key)) slots.set(key, slots.size);
    return slots.get(key);
  }

  function edges(spot, axis) {
    const front = add(spot, AXES[axis]);
    let code = 0;
    for (let edge = 0; edge < 4; edge++) {
      const way = times(AXES[(axis + 1 + (edge >> 1)) % 3], edge % 2 ? 1 : -1);
      const raised = at(add(front, way)),
        level = at(add(spot, way));
      for (let ink = 0; ink < 3; ink++) {
        const kind = (raised >> ink) & 1 ? 2 : (level >> ink) & 1 ? 0 : 1;
        code |= kind << (ink * 8 + edge * 2);
      }
    }
    return code;
  }

  function build(marks) {
    const shown = [],
      covered = [],
      tiles = [];
    for (let cell = 0; cell < solid.length; cell++) {
      const mask = solid[cell] | gate[cell];
      if (!mask) continue;
      const spot = where(cell);
      const kind = gate[cell] && 1 + bridge[cell];
      for (let axis = 0; axis < 3; axis++) {
        const next = add(spot, AXES[axis]);
        const bare = mask & ~at(next) & ALL;
        const tile = bare ? slot(cell * 4 + axis) : -1;
        if (bare) tiles.push(...spot, tile * 4 + axis);
        (bare ? shown : covered).push({
          spot,
          axis,
          tile,
          edges: edges(spot, axis),
          mask: mask | (bare << 3),
          kind: kind | (marks.has(next.join()) ? MARKED : 0),
        });
        const back = mask & ~at(less(spot, AXES[axis])) & ALL;
        if (back)
          shown.push({ spot, axis: axis + 3, tile: -1, edges: 0, mask: mask | (back << 3), kind });
      }
    }
    const list = [...shown, ...covered].slice(0, MOST);
    const floats = new Float32Array(list.length * 8);
    const words = new Uint32Array(floats.buffer);
    list.forEach((face, i) => {
      floats.set([...face.spot, face.axis, face.tile], i * 8);
      words.set([face.edges, face.mask, face.kind], i * 8 + 5);
    });
    device.queue.writeBuffer(faces, 0, floats);
    stage.count = list.length;
    stage.tiles = new Int32Array(tiles);
  }

  function occupy() {
    const whole = [size, size, size];
    if (stage.cells?.width !== size) {
      stage.cells?.destroy();
      stage.cells = device.createTexture({
        label: 'cells',
        size: whole,
        dimension: '3d',
        format: 'r8uint',
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
      });
    }
    const filled = solid.map((mask, cell) => mask | (bridge[cell] === +open ? gate[cell] : 0));
    const rows = { bytesPerRow: size, rowsPerImage: size };
    device.queue.writeTexture({ texture: stage.cells }, filled, rows, whole);
  }

  stage.load = (plate) => {
    if (plate.number !== stage.number) {
      slots.clear();
      open = false;
    }
    size = plate.size;
    solid = masks(plate.cells);
    gate = masks(plate.gates);
    bridge = Uint8Array.from(plate.gates, (letter) => letter > '9');
    stage.number = plate.number;
    stage.size = size;
    stage.source = middle(plate.start);
    stage.exit = middle(plate.exit);
    stage.curls = plate.curls.flatMap(([cell, kind]) =>
      JOINED[kind].map((ink) => ({ cell: where(cell), pair: JOINED[kind], ink })),
    );
    build(new Set(plate.marks.map((cell) => where(cell).join())));
    occupy();
  };
  stage.gates = (now) => {
    if (now === open) return false;
    open = now;
    occupy();
    return gate.some(Boolean);
  };
  return stage;
}
