import { chance, tracing } from './common.js';

const code = `
struct Bake { tiles: u32, rays: u32, side: u32, across: u32, start: u32, most: f32 }
@group(0) @binding(0) var<uniform> bake: Bake;
@group(0) @binding(1) var cells: texture_3d<u32>;
@group(0) @binding(2) var<storage, read> tiles: array<vec4i>;
@group(0) @binding(3) var<storage, read_write> sums: array<vec4f>;
@group(0) @binding(4) var sunny: texture_storage_2d<rgba16float, write>;
@group(0) @binding(5) var cloudy: texture_storage_2d<rgba16float, write>;
@group(0) @binding(6) var<storage, read_write> puffs: array<vec4f>;
@group(0) @binding(7) var air: texture_storage_3d<rgba16float, write>;
${tracing}
${chance}
const WIDE = .052;
fn rolled(k: u32, shift: vec2f) -> vec2f {
  return fract(vec2f(.7548776662, .5698402910) * f32(k) + shift);
}
fn sunward(u: vec2f, ink: u32) -> vec3f {
  let r = WIDE * sqrt(u.x);
  let a = 6.2831853 * u.y;
  return normalize(across(SUN[ink]) * vec3f(r * cos(a), r * sin(a), 1.));
}
fn spread(u: vec2f, n: vec3f) -> vec3f {
  let r = sqrt(u.x);
  let a = 6.2831853 * u.y;
  return across(n) * vec3f(r * cos(a), r * sin(a), sqrt(max(0., 1. - u.x)));
}
fn glow(start: vec3f, way: vec3f, u: vec2f, ink: u32) -> f32 {
  let hit = trace(start, way, ink);
  if (hit.far < 0.) {
    return .52 + .48 * dot(way, UP[ink]) + .5 * pow(max(0., dot(way, SUN[ink])), 3.);
  }
  let at = start + way * hit.far + hit.normal * .002;
  let face = dot(hit.normal, SUN[ink]);
  var sum = .06;
  if (face > 0. && trace(at, sunward(u, ink), ink).far < 0.) { sum += face * .95; }
  return .5 * sum;
}
fn merged(old: f32, fresh: f32, count: f32) -> f32 { return mix(old, fresh, f32(bake.rays) / (count + f32(bake.rays))); }

@compute @workgroup_size(8, 8, 1) fn walls(@builtin(global_invocation_id) id: vec3u) {
  if (id.z >= bake.tiles || any(id.xy >= vec2u(bake.side))) { return; }
  let tile = tiles[id.z];
  let slot = u32(tile.w) >> 2u;
  let axis = tile.w & 3;
  let u = (axis + 1) % 3;
  let v = (axis + 2) % 3;
  let at = clamp(vec2f(id.xy) / f32(bake.side - 1u), vec2f(.004), vec2f(.996));
  var n = vec3f(0.);
  n[axis] = 1.;
  var p = vec3f(tile.xyz) + n * 1.002;
  p[u] += at.x;
  p[v] += at.y;
  var knot = vec3f(tile.xyz) * f32(bake.side - 1u);
  knot[u] += f32(id.x);
  knot[v] += f32(id.y);
  let place = 2u * (slot * bake.side * bake.side + id.y * bake.side + id.x);
  var sun = sums[place];
  var sky = sums[place + 1u];
  let count = min(sun.w, bake.most);
  let first = u32(sky.w);
  let shift = hash2(knot + 7.1 * f32(axis));
  let other = hash2(knot.zxy + 3.7 + 5.3 * f32(axis));
  for (var ink = 0u; ink < 3u; ink++) {
    if (hard(tile.xyz + vec3i(n), ink)) { continue; }
    var lit = 0.;
    var dim = 0.;
    for (var k = first; k < first + bake.rays; k++) {
      lit += select(0., 1., trace(p, sunward(rolled(k, shift), ink), ink).far < 0.);
      dim += glow(p, spread(rolled(k, other), n), rolled(k, shift.yx), ink);
    }
    sun[ink] = merged(sun[ink], lit / f32(bake.rays), count);
    sky[ink] = merged(sky[ink], dim / f32(bake.rays), count);
  }
  sun.w = count + f32(bake.rays);
  sky.w = f32((first + bake.rays) & 65535u);
  sums[place] = sun;
  sums[place + 1u] = sky;
  let corner = vec2u(slot % bake.across, slot / bake.across) * bake.side + id.xy;
  textureStore(sunny, corner, sun);
  textureStore(cloudy, corner, sky);
}

@compute @workgroup_size(4, 4, 4) fn puff(@builtin(global_invocation_id) id: vec3u) {
  let size = textureDimensions(cells);
  if (any(id >= vec3u(size.xy, size.z * 6u))) { return; }
  let cell = vec3i(vec3u(id.xy, id.z % size.z));
  let side = id.z / size.z;
  var n = vec3f(0.);
  n[side / 2u] = select(1., -1., side % 2u == 1u);
  let each = vec3i(1, i32(size.x), i32(size.x * size.y));
  let place = i32(dot(id, vec3u(each)));
  var mean = puffs[place];
  let count = min(mean.w, bake.most);
  let shift = hash2(vec3f(id));
  var shown = vec4f(0.);
  for (var ink = 0u; ink < 3u; ink++) {
    if (!hard(cell, ink)) {
      var dim = 0.;
      for (var k = bake.start; k < bake.start + bake.rays; k++) {
        dim += glow(vec3f(cell) + .5, spread(rolled(k, shift), n), rolled(k, shift.yx), ink);
      }
      mean[ink] = merged(mean[ink], dim / f32(bake.rays), count);
      shown[ink] = mean[ink];
      continue;
    }
    mean[ink] = 0.;
    var sum = vec2f(0.);
    for (var k = 0; k < 6; k++) {
      var way = vec3i(0);
      way[k / 2] = 1 - 2 * (k % 2);
      let by = cell + way;
      if (any(by < vec3i(0)) || any(by >= vec3i(size)) || hard(by, ink)) { continue; }
      sum += vec2f(puffs[place + dot(way, each)][ink], 1.);
    }
    shown[ink] = sum.x / max(1., sum.y);
  }
  mean.w = count + f32(bake.rays);
  puffs[place] = mean;
  textureStore(air, id, shown);
}
`;

export const SIDE = 24;
const ACROSS = 42;
const SLOTS = ACROSS * ACROSS;
const FULL = 384;

export function lighting(device, budget = 1) {
  const module = device.createShaderModule({ code, label: 'light' });
  const visibility = GPUShaderStage.COMPUTE;
  const layout = device.createBindGroupLayout({
    entries: [
      { binding: 0, visibility, buffer: {} },
      { binding: 1, visibility, texture: { sampleType: 'uint', viewDimension: '3d' } },
      { binding: 2, visibility, buffer: { type: 'read-only-storage' } },
      { binding: 3, visibility, buffer: { type: 'storage' } },
      { binding: 4, visibility, storageTexture: { format: 'rgba16float' } },
      { binding: 5, visibility, storageTexture: { format: 'rgba16float' } },
      { binding: 6, visibility, buffer: { type: 'storage' } },
      { binding: 7, visibility, storageTexture: { format: 'rgba16float', viewDimension: '3d' } },
    ],
  });
  const pipeline = (entryPoint) =>
    device.createComputePipeline({
      label: entryPoint,
      layout: device.createPipelineLayout({ bindGroupLayouts: [layout] }),
      compute: { module, entryPoint },
    });
  const walls = pipeline('walls'),
    puff = pipeline('puff');
  const sheet = (label) =>
    device.createTexture({
      label,
      size: [ACROSS * SIDE, ACROSS * SIDE],
      format: 'rgba16float',
      usage: GPUTextureUsage.STORAGE_BINDING | GPUTextureUsage.TEXTURE_BINDING,
    });
  const buffer = (size, usage) =>
    device.createBuffer({ size, usage: usage | GPUBufferUsage.COPY_DST });
  const settings = buffer(32, GPUBufferUsage.UNIFORM);
  const tiles = buffer(SLOTS * 16, GPUBufferUsage.STORAGE);
  const sums = buffer(SLOTS * SIDE * SIDE * 32, GPUBufferUsage.STORAGE);
  const sunny = sheet('sunny'),
    cloudy = sheet('cloudy');
  let plate, air, puffs, group, count, done;
  return {
    sunny,
    cloudy,
    get air() {
      return air;
    },
    begin(encoder, arena) {
      if (plate !== arena.number || air?.width !== arena.size) {
        plate = arena.number;
        air?.destroy();
        puffs?.destroy();
        const size = arena.size;
        air = device.createTexture({
          label: 'air',
          size: [size, size, size * 6],
          dimension: '3d',
          format: 'rgba16float',
          usage: GPUTextureUsage.STORAGE_BINDING | GPUTextureUsage.TEXTURE_BINDING,
        });
        puffs = buffer(size ** 3 * 6 * 16, GPUBufferUsage.STORAGE);
        encoder.clearBuffer(sums);
      }
      count = arena.tiles.length / 4;
      device.queue.writeBuffer(tiles, 0, arena.tiles);
      group = device.createBindGroup({
        layout,
        entries: [
          { buffer: settings },
          arena.cells.createView(),
          { buffer: tiles },
          { buffer: sums },
          sunny.createView(),
          cloudy.createView(),
          { buffer: puffs },
          air.createView(),
        ].map((resource, binding) => ({ binding, resource })),
      });
      done = 0;
    },
    step(encoder) {
      if (!group || done >= FULL) return false;
      const rays = Math.max(1, Math.round(done < 16 ? 8 * budget : 4 * budget));
      const values = new Uint32Array([count, rays, SIDE, ACROSS, done, 0]);
      new Float32Array(values.buffer)[5] = done < 24 ? 24 : 4096;
      device.queue.writeBuffer(settings, 0, values);
      done += rays;
      const pass = encoder.beginComputePass();
      pass.setBindGroup(0, group);
      pass.setPipeline(walls);
      pass.dispatchWorkgroups(SIDE / 8, SIDE / 8, count);
      pass.setPipeline(puff);
      const size = Math.ceil(air.width / 4);
      pass.dispatchWorkgroups(size, size, Math.ceil((air.width * 6) / 4));
      pass.end();
      return true;
    },
  };
}
