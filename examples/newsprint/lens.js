import { FAR, NEAR } from './common.js';
import { add, cross, dot, less, times, unit } from './vectors.js';

const DEEP = 4;
const columns = (rows) => [0, 1, 2, 3].flatMap((i) => rows.map((row) => row[i]));
const spread = (lens) => Math.tan(lens / 2);

export function seen({ eye, right, up, back, lens }, aspect) {
  const row = (way, k) => [...times(way, k), -dot(way, eye) * k];
  const ahead = row(back, -1);
  const scale = FAR / (FAR - NEAR);
  return columns([
    row(right, 1 / (spread(lens) * aspect)),
    row(up, 1 / spread(lens)),
    ahead.map((part, i) => (part - (i === 3 ? NEAR : 0)) * scale),
    ahead,
  ]);
}

export function sunward(way, middle, reach) {
  const right = unit(cross(Math.abs(way[1]) > 0.7 ? [0, 0, 1] : [0, 1, 0], way));
  const row = (axis, k, shift = 0) => [...times(axis, k), shift - dot(axis, middle) * k];
  return columns([
    row(right, 1 / reach),
    row(cross(way, right), 1 / reach),
    row(way, -0.5 / DEEP, 0.5),
    [0, 0, 0, 1],
  ]);
}

export function portrayed({ head, up, forward, gaze }) {
  const high = unit(up);
  const ahead = unit(add(times(unit(forward), 0.35), times(gaze, 0.65)));
  const left = unit(cross(high, ahead));
  const back = unit(add(ahead, times(left, 0.4), times(high, 0.04)));
  const right = unit(cross(high, back));
  const away = 2.1;
  return {
    eye: add(head, times(high, 0.045), times(back, away)),
    right,
    up: cross(back, right),
    back,
    lens: 2 * Math.atan(0.235 / away),
    key: unit(add(times(ahead, 0.75), times(left, 0.85), times(high, 0.8))),
  };
}

export const ringed = ({ eye, back, lens, ring }, at, height) =>
  (ring * height) / (2 * spread(lens) * dot(less(eye, at), back));

export function boxed({ eye, right, up, back, lens }, [width, height], spots, room, edge) {
  const box = [width, height, 0, 0];
  for (const spot of spots) {
    const way = less(spot, eye);
    const scale = height / (2 * spread(lens) * -dot(way, back));
    const x = width / 2 + dot(way, right) * scale,
      y = height / 2 - dot(way, up) * scale,
      r = room * scale + edge;
    box[0] = Math.min(box[0], x - r);
    box[1] = Math.min(box[1], y - r);
    box[2] = Math.max(box[2], x + r);
    box[3] = Math.max(box[3], y + r);
  }
  return box;
}
