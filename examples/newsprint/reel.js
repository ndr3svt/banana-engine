const CLIPS = [
  'walk-blue',
  'walk-rose',
  'walk-gold',
  'wait-blue',
  'wait-rose',
  'wait-gold',
  'leap',
  'hop',
];
const UPWARD = [1, 0, 2];

export function shot(text) {
  const values = text.split(' ');
  let at = 0;
  const one = () => +values[at++];
  const many = (count) => Array.from({ length: count }, one);
  const [time, enter, leave, open, held, ring, page, yaw, pitch, lens] = many(10);
  const scene = { time, enter, leave, open, held, ring, page, yaw, pitch, lens };
  for (const key of ['eye', 'right', 'up', 'back', 'paper', 'edge', 'homes', 'lay'])
    scene[key] = many(3);
  const [x, y, size, left, top, wide, step, tall] = many(8);
  scene.dial = [x, y, size];
  scene.cards = { left, top, wide, step, tall };
  scene.rubber = { size: one(), at: many(3), up: many(3), spin: one() };
  scene.people = [0, 1, 2].map(() => {
    if (!one()) return { shown: false };
    const self = { shown: true, at: many(3), up: many(3), forward: many(3) };
    [self.fade, self.crouch, self.nod, self.floor, self.next] = many(5);
    self.fold = many(4);
    self.tracks = [0, 1, 2].map(() => {
      const [clip, phase, weight] = many(3);
      return [CLIPS[clip - 1], phase, weight];
    });
    return self;
  });
  return at === values.length && values.every((value) => Number.isFinite(+value)) ? scene : null;
}

export const axis = (floor) => UPWARD[floor];
