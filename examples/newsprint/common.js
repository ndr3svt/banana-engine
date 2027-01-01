const TYPES = { 1: 'f32', 2: 'vec2f', 3: 'vec3f', 4: 'vec4f', 16: 'mat4x4f' };
export const BALLS = 14;
export const NEAR = 0.5;
export const FAR = 160;

const rows = (count) => ({ count });
const FRAME = {
  view: 16,
  eye: 3,
  time: 1,
  right: 3,
  enter: 1,
  up: 3,
  leave: 1,
  back: 3,
  open: 1,
  source: 3,
  held: 1,
  canvas: 2,
  photo: 2,
  exit: 4,
  homes: 3,
  page: 1,
  lay: 3,
  pitch: 1,
  slip: rows(3),
  dial: 4,
  cards: 4,
  paper: 4,
  edge: 4,
  sun: rows(3),
  glow: rows(3),
  hill: rows(3),
  numeral: 4,
  unit: 1,
  side: 1,
  tall: 1,
  ages: 4,
  boxes: rows(4),
  key: 4,
};
const PERSON = {
  at: 3,
  fade: 1,
  up: 3,
  shown: 1,
  sun: 16,
  fold: 4,
  floors: 4,
  balls: rows(BALLS),
};

const typed = (size) => TYPES[size] ?? `array<vec4f,${size.count}>`;
const shape = (name, fields) =>
  `struct ${name} {${Object.entries(fields)
    .map(([key, size]) => `${key}: ${typed(size)},`)
    .join(' ')}}`;

function places(fields, base) {
  const into = {};
  let at = base;
  for (const [key, given] of Object.entries(fields)) {
    const size = given.count ? given.count * 4 : given;
    const step = size > 2 ? 4 : size;
    at = Math.ceil(at / step) * step;
    into[key] = at;
    at += size;
  }
  return { into, end: Math.ceil(at / 4) * 4 };
}

export function frame() {
  const head = places(FRAME, 0);
  const people = [];
  let end = head.end;
  for (let ink = 0; ink < 3; ink++) {
    const person = places(PERSON, end);
    people.push(person.into);
    end = person.end;
  }
  const values = new Float32Array(end);
  return {
    values,
    set: (key, value) => values.set(value, head.into[key]),
    person: (ink, key, value) => values.set(value, people[ink][key]),
  };
}

export const SUNS = [
  [0.62, 1, 0.36],
  [1, 0.36, 0.62],
  [0.36, 0.62, 1],
].map((way) => way.map((part) => part / Math.hypot(...way)));
const suns = SUNS.map((way) => `vec3f(${way.map((part) => part.toFixed(6))})`);

export const chance = `
fn hash(p: vec3f) -> f32 {
  var q = fract(p * vec3f(.1031, .1030, .0973));
  q += dot(q, q.yxz + 33.33);
  return fract((q.x + q.y) * q.z);
}
fn hash2(p: vec3f) -> vec2f {
  var q = fract(p * vec3f(.1031, .1030, .0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.xx + q.yz) * q.zy);
}
`;

export const tracing = `
const SUN = array<vec3f,3>(${suns});
const UP = array<vec3f,3>(vec3f(0.,1.,0.), vec3f(1.,0.,0.), vec3f(0.,0.,1.));
struct Hit { far: f32, normal: vec3f }
fn hard(c: vec3i, ink: u32) -> bool {
  if (any(c < vec3i(0)) || any(c >= vec3i(textureDimensions(cells)))) { return false; }
  return ((textureLoad(cells, c, 0).r >> ink) & 1u) == 1u;
}
fn trace(start: vec3f, toward: vec3f, ink: u32) -> Hit {
  let way = select(toward, vec3f(1e-5), abs(toward) < vec3f(1e-5));
  let size = vec3i(textureDimensions(cells));
  let step = vec3i(sign(way));
  let each = abs(1. / way);
  var cell = vec3i(floor(start));
  var next = (floor(start) + max(sign(way), vec3f(0.)) - start) / way;
  var hit = Hit(0., vec3f(0.));
  for (var i = 0; i < 36; i++) {
    if (hard(cell, ink)) { return hit; }
    if (next.x < next.y && next.x < next.z) {
      hit = Hit(next.x, vec3f(-sign(way.x), 0., 0.));
      next.x += each.x;
      cell.x += step.x;
    } else if (next.y < next.z) {
      hit = Hit(next.y, vec3f(0., -sign(way.y), 0.));
      next.y += each.y;
      cell.y += step.y;
    } else {
      hit = Hit(next.z, vec3f(0., 0., -sign(way.z)));
      next.z += each.z;
      cell.z += step.z;
    }
    if (any((cell < vec3i(0)) & (step < vec3i(0))) || any((cell >= size) & (step > vec3i(0)))) { break; }
  }
  return Hit(-1., vec3f(0.));
}
fn across(n: vec3f) -> mat3x3f {
  let s = select(-1., 1., n.z >= 0.);
  let a = -1. / (s + n.z);
  let b = n.x * n.y * a;
  return mat3x3f(vec3f(1. + s * n.x * n.x * a, s * b, -s * n.x), vec3f(b, s + n.y * n.y * a, -n.y), n);
}
`;

export const scene = `diagnostic(off, derivative_uniformity);
${shape('Person', PERSON)}
${shape('Frame', FRAME).slice(0, -1)} people: array<Person,3>}
struct Face { cell: vec3f, axis: f32, tile: f32, edges: u32, mask: u32, kind: u32 }
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var cells: texture_3d<u32>;
@group(0) @binding(2) var wrap: sampler;
@group(0) @binding(3) var smooth_: sampler;
@group(0) @binding(4) var nearer: sampler_comparison;
@group(0) @binding(5) var<storage, read> faces: array<Face>;
@group(0) @binding(6) var sunny: texture_2d<f32>;
@group(0) @binding(7) var cloudy: texture_2d<f32>;
@group(0) @binding(8) var air: texture_3d<f32>;
@group(0) @binding(9) var concrete: texture_2d<f32>;
@group(0) @binding(10) var shade: texture_depth_2d_array;
${tracing}
${chance}
fn away(z: f32) -> f32 { return ${NEAR * FAR} / (${FAR}. - z * ${FAR - NEAR}); }
fn eased(k: f32) -> f32 { return 1. - pow(1. - saturate(k), 3.); }
fn ambient(p: vec3f, n: vec3f, ink: u32) -> f32 {
  let size = vec3f(textureDimensions(cells));
  let q = clamp(p, vec3f(.5), size - .5);
  let way = vec3f(select(vec3i(0), vec3i(1), n < vec3f(0.)));
  let part = n * n;
  var sum = 0.;
  for (var i = 0; i < 3; i++) {
    let layer = f32(i * 2) + way[i];
    let at = vec3f(q.xy, q.z + layer * size.z) / vec3f(size.xy, size.z * 6.);
    sum += part[i] * textureSampleLevel(air, smooth_, at, 0.)[ink];
  }
  return sum;
}
`;

export function pipelines(device, label, layouts) {
  const layout = device.createPipelineLayout({ bindGroupLayouts: layouts });
  return {
    module: (code) => device.createShaderModule({ code, label }),
    render: (module, vertex, fragment, targets, more = {}) =>
      device.createRenderPipeline({
        label: `${label} ${vertex} ${fragment}`,
        layout,
        vertex: {
          module,
          entryPoint: vertex,
          buffers: more.buffers ?? [],
          constants: more.given,
        },
        fragment: { module, entryPoint: fragment, constants: more.constants, targets },
        primitive: { topology: 'triangle-list' },
        depthStencil: more.depth,
      }),
  };
}
