import { pipelines, scene } from './common.js';

const code = `
${scene}
@group(1) @binding(0) var plates: texture_2d_array<f32>;
@group(1) @binding(1) var film: texture_2d<f32>;
@group(1) @binding(2) var haze: texture_2d<f32>;
@group(1) @binding(3) var pen: texture_2d<f32>;
@group(1) @binding(4) var sheet: texture_2d<f32>;
@group(1) @binding(5) var figure: texture_2d<f32>;
@group(1) @binding(6) var faces_: texture_2d_array<f32>;
@group(2) @binding(0) var screen: texture_2d<f32>;

const INK = array<vec3f,3>(vec3f(.078,.51,.839), vec3f(1.,.282,.549), vec3f(1.,.745,.078));
const DEEP = array<vec3f,3>(vec3f(.06,.15,.37), vec3f(.42,.07,.2), vec3f(.4,.21,.03));
const TURN = array<vec2f,3>(vec2f(.9659,.2588), vec2f(.2588,.9659), vec2f(1.,0.));
const PENCIL = vec3f(.416,.239,.941);
const SLANT = vec2f(.70711,.70711);

@vertex fn sheetwide(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  return vec4f(f32((i << 1u) & 2u) * 2. - 1., 1. - f32(i & 2u) * 2., 0., 1.);
}
fn spun(px: vec2f, turn: vec2f) -> vec2f {
  return vec2f(px.x * turn.x - px.y * turn.y, px.x * turn.y + px.y * turn.x);
}
fn lattice(px: vec2f, turn: vec2f, pitch: f32) -> f32 {
  let q = 6.2831853 * spun(px, turn) / pitch;
  return .5 + .25 * (cos(q.x) + cos(q.y));
}
fn nearest(px: vec2f, turn: vec2f, pitch: f32) -> vec2f {
  let q = floor(spun(px, turn) / pitch + .5) * pitch;
  return vec2f(q.x * turn.x + q.y * turn.y, q.y * turn.x - q.x * turn.y);
}
fn struck(tone: f32, wave: f32, soft: f32) -> f32 {
  let bar = mix(1. + soft, -soft, tone);
  return smoothstep(bar - soft, bar + soft, wave);
}
fn scenery(ink: u32, px: vec2f) -> f32 {
  let p = vec2f(px.x - .5 * frame.canvas.x, .5 * frame.canvas.y - px.y) / frame.canvas.y;
  var tone = 0.;
  let sun = frame.sun[ink];
  let way = p - sun.xy;
  if (sun.z > 0. && length(way) < sun.z) { tone = sun.w * (1. - .5 * (way.y + sun.z) / (2. * sun.z)); }
  let glow = frame.glow[ink];
  if (glow.w > 0.) { tone = max(tone, glow.w * pow(saturate((p.y - glow.x) / (glow.y - glow.x)), 1.5)); }
  let hill = frame.hill[ink];
  if (hill.w > 0.) {
    let top = hill.x + hill.y * (.6 * sin(p.x * hill.z) + .4 * sin(p.x * hill.z * 2.3 + 1.7));
    if (p.y < top) { tone = max(tone, hill.w * (.7 + .3 * min(1., (top - p.y) * 4.))); }
  }
  return tone;
}
fn typed(ink: u32, px: vec2f) -> f32 {
  let box = frame.numeral;
  if (f32(ink) != frame.side || any(px < box.xy) || any(px > box.zw)) { return 0.; }
  return textureSampleLevel(figure, smooth_, (px - box.xy) / (box.zw - box.xy), 0.).r;
}
fn stroked(far: f32, wide: f32, soft: f32) -> f32 { return 1. - smoothstep(wide - soft, wide + soft, far); }
fn signed(q: vec2f, soft: f32, home: f32) -> vec2f {
  let r = length(q);
  let bars = max(stroked(abs(q.x), .045, soft) * step(abs(q.y), .96), stroked(abs(q.y), .045, soft) * step(abs(q.x), .96));
  var mark = max(stroked(abs(r - .56), .06, soft), bars);
  mark = max(mark, stroked(r, .38 * home, soft) * step(.01, home));
  let wave = fract(frame.time * .45);
  mark = max(mark, stroked(abs(r - .56 - wave * .42), .02, soft) * (1. - wave) * (1. - min(1., dot(frame.homes, vec3f(1.)))));
  let bare = max(stroked(abs(r - .56), .13, soft), max(stroked(abs(q.x), .11, soft) * step(abs(q.y), 1.02), stroked(abs(q.y), .11, soft) * step(abs(q.x), 1.02)));
  return vec2f(mark, max(bare, mark));
}
fn buttons(px: vec2f) -> vec2f {
  let dial = frame.dial;
  var cover = vec2f(0.);
  if (dial.z > 0.) {
    let q = (px - dial.xy) / dial.z * 184.;
    let r = length(q);
    if (r < 96.) {
      let sixth = 1.0471976;
      let a = atan2(-q.y, q.x) - sixth * .5;
      let turn = a - sixth * round(a / sixth);
      let p = r * vec2f(cos(turn), abs(sin(turn)));
      let low = vec2f(24. * cos(.3936), 24. * sin(.3936));
      let high = vec2f(80. * cos(.4786), 80. * sin(.4786));
      let way = normalize(high - low);
      let far = min(min(p.x - low.x, high.x - p.x), (p.x - low.x) * way.y - (p.y - low.y) * way.x);
      let fine = 92. / dial.z;
      cover = vec2f(smoothstep(-1. - fine, -1. + fine, far), stroked(abs(far), 1., fine));
    }
  }
  return cover;
}
fn inked(ink: u32, paper: vec3f, value: f32, px: vec2f, pitch: f32, worn: f32, rough: f32) -> vec3f {
  let wave = lattice(px, SLANT, pitch);
  let light = max(.055, saturate((1. - value) / .6 + worn * step(.02, 1. - value)));
  let heavy = saturate((.7 - value) / .62 + worn);
  let first = mix(struck(light, wave, .2), light, .2) * rough;
  let second = mix(struck(heavy, wave, .22), heavy, .28) * rough;
  if (ink > 2u) { return paper * mix(vec3f(1.), PENCIL, first) * mix(vec3f(1.), vec3f(.2, .1, .5), second); }
  return paper * mix(vec3f(1.), INK[ink], first) * mix(vec3f(1.), DEEP[ink], second);
}
fn cards(px: vec2f, under: vec3f, paper: vec3f, worn: f32, rough: f32) -> vec3f {
  let s = frame.cards;
  let t = px - s.xy;
  let edge = 2.5 * frame.unit;
  if (s.z < 1. || t.y < -edge || t.y > frame.tall + edge || t.x < -edge || t.x > s.w * 2. + s.z + edge) { return under; }
  let ink = u32(clamp(floor((t.x + edge) / s.w), 0., 2.));
  let q = vec2f(t.x - f32(ink) * s.w, t.y);
  if (q.x > s.z + edge) { return under; }
  if (any(q < vec2f(0.)) || q.x > s.z || q.y > frame.tall) { return paper * 1.02; }
  let uv = q / vec2f(s.z, frame.tall);
  let got = textureSampleLevel(faces_, smooth_, uv, ink, 0.);
  let back = .8 - .26 * uv.y - .2 * length(uv - vec2f(.35, .3));
  let here = frame.ages[ink];
  let value = mix(back, got.r / max(.05, got.a), smoothstep(.3, .7, got.a) * here);
  return inked(ink, paper, mix(.94, value, .25 + .75 * here), px, frame.pitch * .94, worn, rough);
}

@fragment fn pressed(@builtin(position) at: vec4f) -> @location(0) vec4f {
  let px = at.xy;
  let unit = frame.unit;
  let uv = px / frame.canvas;
  let broad = textureSample(sheet, wrap, px / unit / 610.);
  let close = textureSample(sheet, wrap, px.yx / unit / 262. + .37);
  let tooth = mix(close.y, close.x, .35);
  let far = length((uv - .5) * vec2f(1., .9));
  var paper = mix(frame.paper.rgb, frame.edge.rgb, smoothstep(.25, .8, far));
  paper *= 1.01 - .12 * (broad.x - .5) - .11 * (tooth - .5) - .05 * broad.z - .035 * close.z - .22 * broad.w;

  let pitch = frame.pitch;
  let cell = vec2i(uv * frame.photo);
  var near = false;
  for (var k = 0; k < 4; k++) { near = near || (all(px > frame.boxes[k].xy) && all(px < frame.boxes[k].zw)); }
  var core = vec4f(0.);
  var seen = vec4f(0.);
  var halo = 0.;
  if (near) {
    core = textureSampleLevel(film, smooth_, uv, 0.);
    seen = textureLoad(film, cell, 0);
    halo = core.a;
    for (var k = 0; k < 12; k++) {
      let a = .5236 * f32(k);
      let r = unit * select(1.15, 2.2, k % 2 == 0);
      halo = max(halo, textureSampleLevel(film, smooth_, (px + r * vec2f(cos(a), sin(a))) / frame.canvas, 0.).a);
    }
  }
  let coarse = lattice(px, SLANT, pitch * 1.6);
  let gone = struck(saturate(seen.b * 1.1), coarse, .12);
  let mask = smoothstep(.35, .65, core.a) * step(.01, seen.a) * gone;
  let clear = smoothstep(.15, .6, halo) * select(1., gone, seen.a > .5);

  let spot = frame.view * vec4f(frame.exit.xyz, 1.);
  let middle = (spot.xy / spot.w * vec2f(.5, -.5) + .5) * frame.canvas;
  let size = frame.exit.w;
  var bare = 0.;
  var marks = vec3f(0.);
  if (size > .5 && distance(px, middle) < size * 1.5) {
    for (var ink = 0u; ink < 3u; ink++) {
      let got = signed((px - middle - frame.slip[ink].zw) / size, .9 / size, frame.homes[ink]);
      marks[ink] = got.x;
      bare = max(bare, got.y);
    }
  }

  var color = paper;
  for (var ink = 0u; ink < 3u; ink++) {
    let lay = frame.lay[ink];
    if (lay < .004) { continue; }
    let q = px + frame.slip[ink].xy;
    let c = textureSampleLevel(plates, smooth_, q / frame.canvas, ink, 0.);
    let turn = TURN[ink];
    let big = pitch * 1.45;
    let back = scenery(ink, nearest(q, turn, big));
    let type_ = typed(ink, q);
    let flat_ = max(back, type_ * .74) * frame.page;
    let sky = struck(flat_, lattice(q, turn, big), .13) * step(.012, flat_);
    let tone = c.rg / max(.01, c.a);
    let grid = lattice(q, turn, pitch);
    let hit = mix(struck(tone.x, grid, .17), tone.x, .16);
    let dusk = mix(struck(tone.y, grid, .2), tone.y, .22);
    let free = (1. - clear) * (1. - bare * (1. - clear));
    let cover = smoothstep(.3, .7, c.a);
    let rough = 1. - .2 * tooth * tooth - .1 * broad.z;
    let first = max(mix(sky * .94, hit, cover) * free, marks[ink] * (1. - clear)) * rough * lay;
    let second = max(dusk * cover * free, marks[ink] * .5 * (1. - clear)) * rough * lay;
    color *= mix(vec3f(1.), INK[ink], first);
    color *= mix(vec3f(1.), mix(INK[ink], DEEP[ink], .45), second);
  }

  var cut = vec4f(0.);
  if (near) { cut = textureLoad(haze, cell, 0); }
  if (cut.a > .5 && clear < .5) {
    let ink = u32(cut.g * 4.);
    let world = min(ink, 2u);
    let veil = struck((.2 + .5 * (1. - cut.r)) * cut.b, lattice(px, SLANT, pitch), .2) * frame.lay[world];
    color *= mix(vec3f(1.), select(PENCIL, mix(INK[world], DEEP[world], .35), ink < 3u), veil * .8);
  }

  let worn = (tooth - .5) * .1 + (close.x - .5) * .06;
  let rough = 1. - .16 * tooth * tooth - .12 * broad.z - .06 * close.z;
  if (mask > .004) {
    let ink = min(3u, u32(seen.g * 4.));
    let print = inked(ink, paper, saturate(core.r / max(.05, core.a)), px, pitch, worn, rough);
    color = mix(color, mix(paper, print, select(1., frame.lay[min(ink, 2u)], ink < 3u)), mask);
  }

  let drawn = textureLoad(pen, vec2i(px), 0).r;
  color = mix(color, PENCIL, drawn * (1. - clear) * (.7 + .3 * tooth));

  let shot = textureSampleLevel(screen, smooth_, uv, 0.).rgb;
  let blank = textureLoad(screen, vec2i(2), 0).rgb;
  let cover = buttons(px);
  if (cover.x < 1.) {
    let wet = saturate(shot / max(blank, vec3f(.01)));
    color *= mix(mix(vec3f(1.), wet, .95), vec3f(1.), cover.x);
  }
  if (cover.x > 0.) {
    let step_ = 1. / vec2f(textureDimensions(screen));
    var around = vec3f(0.);
    for (var k = 0; k < 4; k++) {
      let a = 1.5708 * f32(k);
      around += .25 * textureSampleLevel(screen, smooth_, uv + step_ * vec2f(cos(a), sin(a)), 0.).rgb;
    }
    let crisp = mix(saturate(shot + (shot - around) * 1.5), vec3f(.106, .078, .063), cover.y);
    color = mix(color, crisp * (1. - .09 * (tooth - .5) - .1 * broad.z), cover.x);
  }
  color = cards(px, color, paper, worn, rough);
  return vec4f(color + (hash(vec3f(px, 1.)) - .5) * .012, 1.);
}

struct Line { a: vec3f, wide: f32, b: vec3f, strength: f32 }
struct Drawn { @builtin(position) at: vec4f, @location(0) side: f32, @location(1) strength: f32 }
@group(1) @binding(7) var<storage, read> lines: array<Line>;
@vertex fn lead(@builtin(vertex_index) i: u32, @builtin(instance_index) id: u32) -> Drawn {
  let line = lines[id];
  let a = frame.view * vec4f(line.a, 1.);
  let b = frame.view * vec4f(line.b, 1.);
  let half_ = frame.canvas * .5;
  let p = a.xy / a.w * half_;
  let q = b.xy / b.w * half_;
  let way = normalize(q - p + vec2f(1e-4));
  let end = f32((0x1Au >> i) & 1u);
  let side = f32((0x34u >> i) & 1u) * 2. - 1.;
  let wide = line.wide * frame.unit;
  let shake = (hash2(vec3f(f32(id), end, 1.)) - .5) * frame.unit * 1.3;
  let at = mix(p, q, end) + shake + vec2f(-way.y, way.x) * side * wide + way * (end * 2. - 1.) * wide * .5;
  return Drawn(vec4f(at / half_, 0., 1.), side, line.strength);
}
@fragment fn leaded(o: Drawn) -> @location(0) vec4f {
  let grain = hash(vec3f(floor(o.at.xy / 1.5), 4.));
  return vec4f(o.strength * (.65 + .35 * grain) * (1. - .3 * abs(o.side)));
}
`;

const MOST = 512;

export function printing(device, format) {
  const F = GPUShaderStage.FRAGMENT,
    V = GPUShaderStage.VERTEX;
  const shared = device.createBindGroupLayout({
    label: 'frame',
    entries: [
      { binding: 0, visibility: V | F, buffer: {} },
      { binding: 2, visibility: F, sampler: {} },
      { binding: 3, visibility: F, sampler: {} },
    ],
  });
  const layered = device.createBindGroupLayout({
    label: 'press',
    entries: [
      { binding: 0, visibility: F, texture: { viewDimension: '2d-array' } },
      ...[1, 2, 3, 4, 5].map((binding) => ({ binding, visibility: F, texture: {} })),
      { binding: 6, visibility: F, texture: { viewDimension: '2d-array' } },
    ],
  });
  const glass = device.createBindGroupLayout({
    label: 'screen',
    entries: [{ binding: 0, visibility: F, texture: {} }],
  });
  const ruled = device.createBindGroupLayout({
    label: 'pen',
    entries: [{ binding: 7, visibility: V, buffer: { type: 'read-only-storage' } }],
  });
  const body = pipelines(device, 'press', [shared, layered, glass]);
  const module = body.module(code);
  const final = body.render(module, 'sheetwide', 'pressed', [{ format }]);
  const most = { srcFactor: 'one', dstFactor: 'one', operation: 'max' };
  const pencil = pipelines(device, 'pen', [shared, ruled]).render(module, 'lead', 'leaded', [
    { format: 'r8unorm', blend: { color: most, alpha: most } },
  ]);
  const wrap = device.createSampler({
    addressModeU: 'repeat',
    addressModeV: 'repeat',
    magFilter: 'linear',
    minFilter: 'linear',
    mipmapFilter: 'linear',
  });
  const smooth = device.createSampler({ magFilter: 'linear', minFilter: 'linear' });
  const lines = device.createBuffer({
    label: 'lines',
    size: MOST * 32,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
  });
  const rule = device.createBindGroup({
    layout: ruled,
    entries: [{ binding: 7, resource: { buffer: lines } }],
  });
  let pen, sheets, top;
  return {
    resize(uniform, film, paper, figure, size) {
      top ??= device.createBindGroup({
        layout: shared,
        entries: [
          { binding: 0, resource: { buffer: uniform } },
          { binding: 2, resource: wrap },
          { binding: 3, resource: smooth },
        ],
      });
      pen?.destroy();
      pen = device.createTexture({
        label: 'pen',
        size,
        format: 'r8unorm',
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
      });
      sheets = device.createBindGroup({
        layout: layered,
        entries: [
          film.plates.createView({ dimension: '2d-array' }),
          ...[film.people, film.ghosts, pen, paper, figure].map((texture) => texture.createView()),
          film.faces.createView({ dimension: '2d-array' }),
        ].map((resource, binding) => ({ binding, resource })),
      });
    },
    print(encoder, drawn, target, strokes) {
      const count = Math.min(MOST, strokes.length);
      if (count)
        device.queue.writeBuffer(lines, 0, new Float32Array(strokes.slice(0, count).flat()));
      const draw = (view, program, groups, vertices, instances) => {
        const pass = encoder.beginRenderPass({
          colorAttachments: [{ view, clearValue: [0, 0, 0, 0], loadOp: 'clear', storeOp: 'store' }],
        });
        if (instances) {
          pass.setPipeline(program);
          groups.forEach((group, i) => {
            pass.setBindGroup(i, group);
          });
          pass.draw(vertices, instances);
        }
        pass.end();
      };
      const screen = device.createBindGroup({
        layout: glass,
        entries: [{ binding: 0, resource: drawn.createView() }],
      });
      draw(pen.createView(), pencil, [top, rule], 6, count);
      draw(target.createView(), final, [top, sheets, screen], 3, 1);
    },
  };
}
