import { chance } from './common.js';

const code = `
${chance}
struct Out { @builtin(position) at: vec4f, @location(0) uv: vec2f }
@group(0) @binding(0) var source: texture_2d<f32>;
@group(0) @binding(1) var near: sampler;

@vertex fn sheet(@builtin(vertex_index) i: u32) -> Out {
  let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
  return Out(vec4f(p.x * 2. - 1., 1. - p.y * 2., 0., 1.), p);
}
@fragment fn smaller(o: Out) -> @location(0) vec4f {
  return textureSampleLevel(source, near, o.uv, 0.);
}

fn lattice(c: vec2f, period: f32, seed: f32) -> f32 {
  return hash(vec3f(c - period * floor(c / period), seed));
}
fn noise(p: vec2f, period: f32, seed: f32) -> f32 {
  let c = floor(p);
  let f = fract(p);
  let s = f * f * f * (f * (f * 6. - 15.) + 10.);
  return mix(
    mix(lattice(c, period, seed), lattice(c + vec2f(1., 0.), period, seed), s.x),
    mix(lattice(c + vec2f(0., 1.), period, seed), lattice(c + 1., period, seed), s.x), s.y);
}
fn cloud(uv: vec2f, first: f32, octaves: i32, seed: f32) -> f32 {
  var sum = 0.;
  var part = .5;
  var period = first;
  for (var i = 0; i < octaves; i++) {
    sum += part * noise(uv * period, period, seed + f32(i) * 7.3);
    part *= .55;
    period *= 2.;
  }
  return sum / (1.1 * (1. - pow(.55, f32(octaves))));
}
fn pores(uv: vec2f, period: f32, often: f32, seed: f32) -> f32 {
  let p = uv * period;
  let c = floor(p);
  var deep = 0.;
  for (var j = -1; j < 2; j++) {
    for (var i = -1; i < 2; i++) {
      let at = c + vec2f(f32(i), f32(j));
      let wrapped = at - period * floor(at / period);
      if (hash(vec3f(wrapped, seed)) > often) { continue; }
      let spot = at + .2 + .6 * hash2(vec3f(wrapped, seed + 3.));
      let round = .05 + .25 * pow(hash(vec3f(wrapped, seed + 5.)), 4.);
      let way = p - spot;
      let turn = 6.28 * hash(vec3f(wrapped, seed + 9.));
      let oval = vec2f(way.x * cos(turn) + way.y * sin(turn), (way.y * cos(turn) - way.x * sin(turn)) * 1.3);
      deep = max(deep, 1. - smoothstep(round * .55, round, length(oval)));
    }
  }
  return deep;
}

fn ground(uv: vec2f) -> vec2f {
  let broad = cloud(uv, 3., 5, 1.);
  let fine = cloud(uv, 48., 4, 40.);
  let streak = cloud(uv * vec2f(1., 1.), 11., 3, 77.);
  let holes = max(pores(uv, 9., .3, 3.), max(.8 * pores(uv, 31., .26, 13.), .55 * pores(uv, 79., .34, 23.)));
  let tone = .5 + .42 * (broad - .5) + .3 * (fine - .5) + .16 * (streak - .5) - .3 * holes;
  let high = .7 + .12 * (broad - .5) + .2 * (fine - .5) - .45 * holes;
  return vec2f(tone, high);
}
@fragment fn block(o: Out) -> @location(0) vec4f {
  let e = 1. / 1024.;
  let here = ground(o.uv);
  let slope = vec2f(ground(o.uv + vec2f(e, 0.)).y, ground(o.uv + vec2f(0., e)).y) - here.y;
  return vec4f(here, saturate(.5 - slope * 6.));
}

fn strand(uv: vec2f, period: f32, seed: f32, thin: f32) -> f32 {
  let bend = vec2f(cloud(uv, period * .5, 2, seed + 1.), cloud(uv, period * .5, 2, seed + 2.)) - .5;
  let p = uv + bend * .9 / period;
  let run = noise(p * period, period, seed) - .5;
  let wide = fwidth(run) + 1e-4;
  let piece = smoothstep(.56, .68, noise(uv * period * 2., period * 2., seed + 5.));
  return (1. - smoothstep(thin * .4, thin * 1.5, abs(run) / wide)) * piece;
}
@fragment fn sheetlike(o: Out) -> @location(0) vec4f {
  let mottle = cloud(o.uv, 9., 6, 5.);
  let tooth = cloud(o.uv, 180., 3, 15.);
  var hair = 0.;
  for (var i = 0; i < 6; i++) { hair = max(hair, strand(o.uv, 26. + 9. * f32(i), 31. * f32(i), .55) * (.8 - .1 * f32(i))); }
  let fleck = pores(o.uv, 41., .12, 91.) * hash(vec3f(floor(o.uv * 41.), 2.));
  return vec4f(mottle, tooth, hair, fleck);
}
`;

export function printer(device) {
  const module = device.createShaderModule({ code, label: 'stock' });
  const near = device.createSampler({ magFilter: 'linear', minFilter: 'linear' });
  const made = new Map();
  function pipeline(entryPoint, format) {
    const key = entryPoint + format;
    if (!made.has(key))
      made.set(
        key,
        device.createRenderPipeline({
          label: key,
          layout: 'auto',
          vertex: { module, entryPoint: 'sheet' },
          fragment: { module, entryPoint, targets: [{ format }] },
        }),
      );
    return made.get(key);
  }
  function draw(encoder, view, program, group) {
    const pass = encoder.beginRenderPass({
      colorAttachments: [{ view, loadOp: 'clear', storeOp: 'store' }],
    });
    pass.setPipeline(program);
    if (group) pass.setBindGroup(0, group);
    pass.draw(3);
    pass.end();
  }
  function shrink(encoder, texture) {
    const program = pipeline('smaller', texture.format);
    for (let layer = 0; layer < texture.depthOrArrayLayers; layer++)
      for (let level = 1; level < texture.mipLevelCount; level++) {
        const view = (baseMipLevel) =>
          texture.createView({
            dimension: '2d',
            baseMipLevel,
            mipLevelCount: 1,
            baseArrayLayer: layer,
            arrayLayerCount: 1,
          });
        const group = device.createBindGroup({
          layout: program.getBindGroupLayout(0),
          entries: [
            { binding: 0, resource: view(level - 1) },
            { binding: 1, resource: near },
          ],
        });
        draw(encoder, view(level), program, group);
      }
  }
  function generated(encoder, entryPoint, size) {
    const texture = device.createTexture({
      label: entryPoint,
      size: [size, size],
      format: 'rgba8unorm',
      mipLevelCount: Math.log2(size) + 1,
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
    });
    draw(encoder, texture.createView({ mipLevelCount: 1 }), pipeline(entryPoint, 'rgba8unorm'));
    shrink(encoder, texture);
    return texture;
  }
  return { shrink, generated };
}
