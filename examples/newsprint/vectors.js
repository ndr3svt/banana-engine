export const AXES = [
  [1, 0, 0],
  [0, 1, 0],
  [0, 0, 1],
];
export const add = (...parts) => parts.reduce((a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]]);
export const less = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const times = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
export const unit = (a) => times(a, 1 / (Math.hypot(...a) || 1));
export const mix = (a, b, k) => add(times(a, 1 - k), times(b, k));
export const level = (a, up) => unit(less(a, times(up, dot(a, up))));
