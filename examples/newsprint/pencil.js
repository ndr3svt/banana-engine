import { AXES, add, mix, times } from './vectors.js';

const HATCHES = 9;
const line = (a, b, wide, strength) => [...a, wide, ...b, strength];

function outline(cell, draw) {
  return AXES.flatMap((axis, i) => {
    const u = AXES[(i + 1) % 3],
      v = AXES[(i + 2) % 3];
    const corner = add(cell, axis);
    const spots = [corner, add(corner, u), add(corner, u, v), add(corner, v)];
    return spots.flatMap((spot, k) => draw(spot, spots[(k + 1) % 4]));
  });
}

const dashed = (a, b) =>
  Array.from({ length: 5 }, (_, i) =>
    line(mix(a, b, (i + 0.12) / 5), mix(a, b, (i + 0.68) / 5), 0.75, 0.85),
  );

function hatched(cell) {
  return AXES.flatMap((axis, i) => {
    const u = AXES[(i + 1) % 3],
      v = AXES[(i + 2) % 3];
    return Array.from({ length: HATCHES * 2 - 1 }, (_, k) => {
      const reach = (k + 1) / HATCHES;
      const at = (part) => add(cell, axis, times(u, part), times(v, reach - part));
      const from = Math.max(0, reach - 1),
        to = Math.min(1, reach);
      return line(at(from), at(to), 0.55, 0.46 + 0.16 * i);
    });
  });
}

function thread(from, to) {
  const at = (k) => {
    const lift = 0.52 * Math.sin(k * Math.PI);
    return add(mix(from, to, k), [lift, lift, lift]);
  };
  return Array.from({ length: 20 }, (_, i) => line(at(i / 20), at((i + 0.55) / 20), 0.9, 1));
}

export function strokes({ size, gates, marks, rub, patches }) {
  const where = (cell) => [
    cell % size,
    Math.floor(cell / size) % size,
    Math.floor(cell / size ** 2),
  ];
  const middle = (cells) => add([0.5, 0.5, 0.5], times(add(...cells.map(where)), 1 / cells.length));
  const bridge = [...gates].flatMap((letter, cell) => (letter > '9' ? [cell] : []));
  return {
    threads: marks.length && bridge.length ? thread(middle(marks), middle(bridge)) : [],
    traces: [
      ...(rub >= 0 ? outline(where(rub), dashed) : []),
      ...patches
        .map(where)
        .flatMap((cell) => [
          ...outline(cell, (a, b) => [line(a, b, 1, 1), line(b, a, 0.7, 0.8)]),
          ...hatched(cell),
        ]),
    ],
  };
}
