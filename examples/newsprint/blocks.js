import { BALLS, scene } from './common.js';

export const SLATS = 14;

export const blocks = `
${scene}
override MOST: u32;
override SIDE: f32;
struct Brick {
  @builtin(position) at: vec4f,
  @location(0) p: vec3f,
  @location(1) uv: vec2f,
  @location(2) @interpolate(flat) face: u32,
  @location(3) @interpolate(flat) ink: u32,
  @location(4) @interpolate(flat) whole: f32,
}
fn flown(c: vec3f, ink: u32, chance: f32) -> vec4f {
  let far = distance(c, frame.source);
  let a = eased((frame.enter - far * .075 - chance * .12) / .55);
  let b = pow(saturate((frame.leave - far * .04 - chance * .15) / .5), 2.);
  let shift = UP[ink] * ((1. - a) * (5. + chance * 5.) - b * (7. + chance * 6.));
  return vec4f(shift, select(a * (1. - b), 0., a <= 0. || b >= 1.));
}
@vertex fn block(@builtin(vertex_index) i: u32, @builtin(instance_index) id: u32) -> Brick {
  let ink = id / MOST;
  let face = faces[id % MOST];
  let axis = u32(face.axis) % 3u;
  let away = face.axis > 2.5;
  let uv = vec2f(f32((0x1Au >> i) & 1u), f32((0x34u >> i) & 1u));
  var p = face.cell;
  p[axis] += select(1., 0., away);
  p[(axis + 1u) % 3u] += uv.x;
  p[(axis + 2u) % 3u] += uv.y;
  let c = face.cell + .5;
  let fly = flown(c, ink, hash(face.cell + 3.1));
  let bare = ((face.mask >> (3u + ink)) & 1u) == 1u;
  let has = ((face.mask >> ink) & 1u) == 1u;
  var o = Brick(frame.view * vec4f(mix(c, p, fly.w) + fly.xyz, 1.), p, uv, id % MOST, ink, fly.w);
  if (!has || fly.w <= 0. || (!bare && fly.w >= 1.)) { o.at = vec4f(2., 2., 2., 1.); }
  return o;
}

fn stroke(far: f32, wide: f32) -> f32 {
  let soft = fwidth(far);
  return 1. - smoothstep(wide - soft * .5, wide + soft * .9, far);
}
fn disc(k: i32) -> vec2f {
  let a = 2.39996 * f32(k);
  return sqrt((f32(k) + .5) / 12.) * vec2f(cos(a), sin(a));
}
fn stood(p: vec3f, n: vec3f, ink: u32, at: vec2f) -> f32 {
  let person = frame.people[ink];
  if (person.shown < .5) { return 1.; }
  let clip = person.sun * vec4f(p + n * .02, 1.);
  let uv = clip.xy * vec2f(.5, -.5) + .5;
  if (any(uv < vec2f(.01)) || any(uv > vec2f(.99)) || clip.z < 0. || clip.z > 1.) { return 1.; }
  let turn = 6.2831853 * hash(vec3f(at, 3.));
  let spin = mat2x2f(cos(turn), sin(turn), -sin(turn), cos(turn));
  let size = vec2f(textureDimensions(shade));
  var near = 0.;
  var many = 0.;
  for (var k = 0; k < 12; k += 2) {
    let spot = uv + spin * disc(k) * .035;
    let d = textureLoad(shade, vec2i(spot * size), ink, 0);
    if (d < clip.z) { near += d; many += 1.; }
  }
  if (many < .5) { return 1.; }
  let gap = (clip.z - near / many) * 8.;
  let wide = clamp(.004 + gap * .016, .004, .035);
  var lit = 0.;
  for (var k = 0; k < 12; k++) {
    lit += textureSampleCompareLevel(shade, nearer, uv + spin * disc(k) * wide, ink, clip.z - .0012);
  }
  return mix(1., lit / 12., person.fade);
}
fn touched(p: vec3f, n: vec3f, ink: u32) -> f32 {
  let person = frame.people[ink];
  let middle = person.balls[10].xyz;
  if (person.shown < .5 || distance(p, middle) > 2.2) { return 1.; }
  var open = 1.;
  for (var k = 0; k < ${BALLS}; k++) {
    let way = person.balls[k].xyz - p;
    let r = person.balls[k].w;
    let far = max(length(way), r * .8);
    let face = saturate(dot(n, way) / far * .5 + .5);
    open *= 1. - .8 * person.fade * face * face * min(1., r * r / (far * far));
  }
  return open;
}

struct Ink { @location(0) tone: vec4f }
fn printed(light: f32, dusk: f32) -> vec2f {
  let v = pow(saturate(light), .5);
  return vec2f(saturate(1.04 - 1.06 * v), dusk * pow(saturate(1. - 2.1 * v), 1.2));
}
@fragment fn brick(o: Brick) -> Ink {
  let face = faces[o.face];
  let axis = u32(face.axis) % 3u;
  let away = face.axis > 2.5;
  let person = frame.people[o.ink];
  let fold = distance(o.p, person.fold.xyz) - person.fold.w;
  let own = u32(select(person.floors.y, person.floors.x, fold < 0.));
  let ground = axis == own && !away;
  var n = vec3f(0.);
  n[axis] = select(1., -1., away);
  let u = (axis + 1u) % 3u;
  let v = (axis + 2u) % 3u;
  let e = vec4f(o.uv.x, 1. - o.uv.x, o.uv.y, 1. - o.uv.y);
  let rim = min(min(e.x, e.y), min(e.z, e.w));
  let gate = face.kind & 3u;
  if (gate > 0u) {
    let here = select(1. - frame.open, frame.open, gate == 2u);
    if (here < .995) {
      let band = dot(o.p - face.cell, vec3f(1.)) / 3.;
      if (band > here * 1.15 - .05) {
        let run = select(o.uv.x, o.uv.y, min(e.x, e.y) < min(e.z, e.w));
        if (rim > .05) { discard; }
        return Ink(vec4f(select(0., 1., fract(run * 4. + .25) > .5), 0., 0., 1.));
      }
    }
  }
  let seed = hash2(face.cell + f32(axis) * 5.3);
  let flip = select(vec2f(-1.), vec2f(1.), fract(seed * 7.) > vec2f(.5));
  let skin = textureSample(concrete, wrap, (o.uv * flip) * .52 + seed * 3.);
  let fine = textureSample(concrete, wrap, (o.uv.yx * flip) * 1.9 + seed);
  var bend = (skin.zw - .5) * flip * .9 + (fine.wz - .5) * flip.yx * .35;
  let code = face.edges >> (o.ink * 8u);
  var gap = 0.;
  var lip = vec2f(0.);
  let chip = .003 + .014 * fine.y * fine.y;
  for (var k = 0u; k < 4u; k++) {
    let kind = (code >> (k * 2u)) & 3u;
    let out = select(1., -1., k % 2u == 0u);
    let reach = select(.018, .03, kind == 1u) * (.7 + .6 * skin.y);
    let round = pow(saturate(1. - e[k] / reach), 1.4);
    if (kind != 2u) { lip[k / 2u] += out * round * select(.75, 1.1, kind == 1u); }
    gap = max(gap, select(select(.75, .5, kind == 2u), .12, kind == 1u) * stroke(e[k], chip * select(.7, .45, kind == 1u)));
  }
  let ties = length(abs(o.uv - .5) - .29);
  let tie = 1. - smoothstep(.022, .03, ties);
  bend += lip;
  n[u] += bend.x;
  n[v] += bend.y;
  n = normalize(n);
  let bias = (seed.x - .5) * .05;
  let facing = saturate(dot(n, SUN[o.ink]) + bias);
  var sun = .5;
  var sky = .42;
  if (face.tile >= 0.) {
    let across = f32(textureDimensions(sunny).x) / SIDE;
    let corner = vec2f(face.tile % across, floor(face.tile / across)) * SIDE;
    let at = (corner + .5 + o.uv * (SIDE - 1.)) / (across * SIDE);
    sun = textureSampleLevel(sunny, smooth_, at, 0.)[o.ink];
    sky = textureSampleLevel(cloudy, smooth_, at, 0.)[o.ink];
  }
  let settle = smoothstep(.9, 1., o.whole);
  var flat_ = vec3f(0.);
  flat_[axis] = select(1., -1., away);
  sun = mix(1., sun, settle);
  sky = mix(.6, sky, settle);
  if (!away) {
    sun *= stood(o.p, flat_, o.ink, floor(o.at.xy));
    sky *= touched(o.p, flat_, o.ink);
  }
  let worn = (skin.x - .5) * 1.5 + (fine.x - .5) * .7 + (seed.y - .5) * .13;
  let light = (sun * facing * 1.02 + sky * .62) * (1. + worn) * (1. - gap) * (1. - .55 * tie);
  var tone = printed(light * .84, .5);
  if (ground) { tone = vec2f(saturate(.985 - .36 * light), .85 * saturate(1. - 1.55 * light)); }
  if (gate > 0u) {
    let ring = stroke(abs(length(o.uv - .5) - .2), .03);
    let bar = max(ring, stroke(rim, .05));
    tone = max(tone, vec2f(bar, bar * .8));
  }
  if (ground && face.kind > 3u) {
    let far = length(o.uv - .5);
    let held = frame.held;
    let plate = 1. - smoothstep(.43, .445, far);
    let pulse = .02 * (.5 + .5 * sin(frame.time * 3.)) * (1. - held);
    let rings = max(stroke(abs(far - .39), .035), stroke(abs(far - .23 - pulse), .03));
    let eye = mix(.09, .33, held);
    let mark = max(rings, 1. - smoothstep(eye, eye + .02, far));
    let clear = printed(light * .9, .5);
    tone = mix(tone, max(clear, vec2f(mark, mark * .55)), plate);
  }
  let seam = select(0., smoothstep(.22, 0., abs(fold)), person.fold.w > 0. && person.fold.w < 30.);
  tone = max(tone, vec2f(seam, seam * .6));
  return Ink(vec4f(tone, 0., 1.));
}

struct Bend {
  @builtin(position) at: vec4f,
  @location(0) p: vec3f,
  @location(1) n: vec3f,
  @location(2) q: vec2f,
  @location(3) @interpolate(flat) ink: u32,
}
struct Curl { cell: vec3f, first: f32, second: f32, ink: f32, a: f32, b: f32 }
@group(1) @binding(0) var<storage, read> curls: array<Curl>;
@vertex fn curl(@builtin(vertex_index) i: u32, @builtin(instance_index) id: u32) -> Bend {
  let c = curls[id];
  let p = UP[u32(c.first)];
  let q = UP[u32(c.second)];
  let along = vec3f(1.) - p - q;
  let t = (f32(i / 6u) + f32((0x1Au >> (i % 6u)) & 1u)) / ${SLATS}.;
  let s = f32((0x34u >> (i % 6u)) & 1u);
  let turn = t * 1.5707963;
  let x = .62 * (1. - sin(turn)) + .012;
  let y = .62 * (1. - cos(turn)) + .012;
  let at = c.cell + p * x + q * y + along * (s * .92 + .04);
  let middle = c.cell + .5;
  let ink = u32(c.ink);
  let fly = flown(middle, ink, .9);
  var o = Bend(frame.view * vec4f(mix(middle, at, fly.w) + fly.xyz, 1.), at, p * sin(turn) + q * cos(turn), vec2f(t, s), ink);
  if (fly.w <= 0.) { o.at = vec4f(2., 2., 2., 1.); }
  return o;
}
@fragment fn bent(o: Bend) -> Ink {
  let n = normalize(o.n);
  let skin = textureSample(concrete, wrap, o.q * .5 + .3);
  let sun = select(0., 1., trace(o.p + n * .02, SUN[o.ink], o.ink).far < 0.) * stood(o.p, n, o.ink, floor(o.at.xy));
  let light = (sun * saturate(dot(n, SUN[o.ink])) + ambient(o.p + n * .3, n, o.ink) * .62 * touched(o.p, n, o.ink)) * (.25 + 1.5 * skin.x);
  let share = pow(saturate(dot(n, UP[u32(frame.people[o.ink].floors.y)])), 1.5);
  var tone = mix(printed(light * .84, .5), vec2f(saturate(.985 - .36 * light), .85 * saturate(1. - 1.55 * light)), share * .8);
  let edge = stroke(min(min(o.q.x, 1. - o.q.x), min(o.q.y, 1. - o.q.y)), .03);
  let way = vec2f(abs(o.q.y - .5), abs(o.q.x - .5));
  let stem = step(way.x, .07) * step(way.y, .2);
  let tip = step(way.y, .4) * step(.18, way.y) * step(way.x, (.4 - way.y) * 1.15);
  let arrow = max(stem, tip);
  tone = max(tone, vec2f(edge * .9, edge * .5));
  tone = mix(tone, printed(light * .1, .9), arrow);
  return Ink(vec4f(tone, 0., 1.));
}
`;
