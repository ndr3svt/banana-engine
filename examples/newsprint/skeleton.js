import { add, cross, less, level, times, unit } from './vectors.js';

const X = [1, 0, 0];
const STILL = [0, 0, 0, 1];
const ROUND = 32767;
const NOD = { Neck: 0.4, Head: 0.6 };
const CROUCH = {
  LeftUpLeg: -1.5,
  LeftLeg: 2.1,
  LeftFoot: -0.55,
  RightUpLeg: -1.5,
  RightLeg: 2.1,
  RightFoot: -0.55,
  LowerBack: 0.5,
  Spine1: 0.3,
  Neck: -0.5,
};
const BALLS = [
  ['LeftToeBase', 'LeftToeBase', 0.07],
  ['LeftFoot', 'LeftToeBase', 0.085],
  ['LeftFoot', 'LeftFoot', 0.08],
  ['RightToeBase', 'RightToeBase', 0.07],
  ['RightFoot', 'RightToeBase', 0.085],
  ['RightFoot', 'RightFoot', 0.08],
  ['LeftLeg', 'LeftFoot', 0.1],
  ['RightLeg', 'RightFoot', 0.1],
  ['LeftUpLeg', 'LeftLeg', 0.13],
  ['RightUpLeg', 'RightLeg', 0.13],
  ['Hips', 'Hips', 0.19],
  ['Spine1', 'Spine1', 0.21],
  ['LeftHand', 'LeftHand', 0.09],
  ['RightHand', 'RightHand', 0.09],
];

function turned(a, b) {
  return [
    a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
    a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
    a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
    a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
  ];
}

function rotated([x, y, z, w], way) {
  const axis = [x, y, z];
  const side = times(cross(axis, way), 2);
  return add(way, times(side, w), cross(axis, side));
}

const about = (axis, angle) => [...times(axis, Math.sin(angle / 2)), Math.cos(angle / 2)];

function rows([x, y, z, w]) {
  return [
    [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
    [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
    [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
  ];
}

export function skeleton({ bones, parents }, clips) {
  const names = Object.fromEntries(bones.map((name, i) => [name, i]));

  function sampled(tracks, leg) {
    const spins = bones.map(() => [0, 0, 0, 0]);
    let root = [0, 0, 0];
    for (const [name, time, weight] of tracks) {
      if (weight <= 0) continue;
      const { loop, frames, spin, root: path } = clips[name];
      const spot = loop ? (time % 1) * frames : Math.min(time, 0.99999) * (frames - 1);
      const from = Math.floor(spot) % frames,
        to = (from + 1) % frames,
        k = spot % 1;
      for (const [frame, part] of [
        [from, weight * (1 - k)],
        [to, weight * k],
      ]) {
        root = add(root, times(path.subarray(frame * 3, frame * 3 + 3), part * leg));
        spins.forEach((sum, bone) => {
          const at = (frame * bones.length + bone) * 4;
          let same = 0;
          for (let i = 0; i < 4; i++) same += sum[i] * spin[at + i];
          const share = ((same < 0 ? -1 : 1) * part) / ROUND;
          for (let i = 0; i < 4; i++) sum[i] += spin[at + i] * share;
        });
      }
    }
    const local = spins.map((sum) => {
      const size = Math.hypot(...sum);
      return size > 1e-6 ? sum.map((part) => part / size) : STILL;
    });
    return { local, root };
  }

  function posed(person, state, into) {
    const { local, root } = sampled(state.tracks, person.leg);
    const bend = (angles, amount) => {
      for (const [name, angle] of Object.entries(angles))
        local[names[name]] = turned(about(X, angle * amount), local[names[name]]);
    };
    bend(NOD, state.nod);
    if (state.crouch > 0.01) bend(CROUCH, state.crouch);
    const spin = [],
      turn = [],
      spot = [];
    parents.forEach((parent, bone) => {
      spin[bone] = parent < 0 ? local[bone] : turned(spin[parent], local[bone]);
      turn[bone] = turned(spin[bone], person.align[bone]);
      const way = parent < 0 ? null : less(person.joints[bone], person.joints[parent]);
      spot[bone] = way ? add(spot[parent], rotated(turn[parent], way)) : root;
    });
    const low = Math.min(
      ...person.soles.map(
        ({ bone, spot: sole }) =>
          rotated(turn[bone], less(sole, person.joints[bone]))[1] + spot[bone][1],
      ),
    );
    const up = unit(state.up);
    const ahead = level(state.forward, up);
    const left = cross(up, ahead);
    const world = ([x, y, z]) => add(times(left, x), times(up, y), times(ahead, z));
    const joints = spot.map(([x, y, z]) => add(state.at, world([x, y - low, z])));
    const basis = [left, up, ahead];
    joints.forEach((joint, bone) => {
      const [a, b, c] = rows(turn[bone]);
      const rest = person.joints[bone];
      for (let i = 0; i < 3; i++) {
        const row = add(times(a, basis[0][i]), times(b, basis[1][i]), times(c, basis[2][i]));
        const shift = joint[i] - (row[0] * rest[0] + row[1] * rest[1] + row[2] * rest[2]);
        into.set([...row, shift], (bone * 3 + i) * 4);
      }
    });
    const joint = (name) => joints[names[name]];
    return {
      joints,
      balls: BALLS.flatMap(([a, b, r]) => [...times(add(joint(a), joint(b)), 0.5), r]),
      chest: joint('Spine'),
      head: joint('Head'),
      gaze: world(rotated(spin[names.Head], [0, 0, 1])),
    };
  }

  function soles(vertices) {
    const ways = [
      [0, 1],
      [0, -1],
      [1, 0],
      [-1, 0],
    ];
    return ['LeftFoot', 'LeftToeBase', 'RightFoot', 'RightToeBase'].flatMap((name) => {
      const mine = vertices.filter(({ bone, spot }) => bone === names[name] && spot[1] < 0.006);
      const reach = ({ spot }, [x, z]) => spot[0] * x + spot[2] * z;
      return mine.length
        ? ways.map((way) => mine.reduce((a, b) => (reach(b, way) > reach(a, way) ? b : a)))
        : [];
    });
  }

  return { posed, soles };
}

export function held({ at, up, spin, size }, into) {
  const high = unit(up);
  const side = [high[2], high[0], high[1]],
    other = cross(high, side);
  const c = Math.cos(spin) * size,
    s = Math.sin(spin) * size;
  for (let i = 0; i < 3; i++)
    into.set(
      [side[i] * c + other[i] * s, high[i] * size, other[i] * c - side[i] * s, at[i]],
      i * 4,
    );
}
