import { scene } from './common.js';

export const bodies = `
${scene}
const EXPOSURE = array<f32,4>(.95, .64, 1.05, 1.);
override HIDDEN: bool = false;
override ALONE: bool = false;
struct Bound { low: vec4f, span: vec4f }
@group(1) @binding(0) var<storage, read> bones: array<mat3x4f>;
@group(1) @binding(1) var<storage, read> bounds: array<Bound>;
@group(1) @binding(2) var tones: texture_2d_array<f32>;
@group(1) @binding(3) var reliefs: texture_2d_array<f32>;
@group(1) @binding(4) var fabric: sampler;
@group(1) @binding(5) var walls: texture_depth_2d_array;
struct Given {
  @location(0) p: vec4f,
  @location(1) n: vec4i,
  @location(2) uv: vec2f,
  @location(3) bone: vec4u,
  @location(4) weight: vec4f,
}
struct Body {
  @builtin(position) at: vec4f,
  @location(0) p: vec3f,
  @location(1) n: vec3f,
  @location(2) uv: vec2f,
  @location(3) open: f32,
  @location(4) @interpolate(flat) kind: u32,
  @location(5) @interpolate(flat) ink: u32,
}
fn bodied(v: Given, ink: u32) -> Body {
  let rest = vec4f(bounds[ink].low.xyz + v.p.xyz * bounds[ink].span.xyz, 1.);
  let way = vec4f(vec3f(v.n.xyz) / 127., 0.);
  var p = vec3f(0.);
  var n = vec3f(0.);
  for (var k = 0; k < 4; k++) {
    let bone = bones[ink * 32u + v.bone[k]];
    p += v.weight[k] * (rest * bone);
    n += v.weight[k] * (way * bone);
  }
  return Body(vec4f(0.), p, n, v.uv, v.p.w, u32(v.n.w), ink);
}
@vertex fn body(v: Given, @builtin(instance_index) ink: u32) -> Body {
  var o = bodied(v, ink);
  o.at = frame.view * vec4f(o.p, 1.);
  return o;
}
@vertex fn caster(v: Given, @builtin(instance_index) ink: u32) -> Body {
  var o = bodied(v, ink);
  o.at = frame.people[ink].sun * vec4f(o.p, 1.);
  return o;
}
fn thin(kind: u32) -> bool { return kind == 2u || kind == 6u; }
@fragment fn shaded(o: Body) {
  if (o.kind == 6u) { discard; }
  if (o.kind == 2u && textureSampleLevel(reliefs, fabric, o.uv, o.ink, 1.).r < .4) { discard; }
}
fn sunlit(p: vec3f, n: vec3f, ink: u32, at: vec2f) -> f32 {
  let facing = dot(n, select(SUN[ink], frame.key.xyz, ALONE));
  let plate = select(ink, ink + 3u, ALONE);
  let wide = select(.0042, .009, ALONE);
  if (facing < -.35) { return 0.; }
  let clip = frame.people[ink].sun * vec4f(p + n * (.012 + .02 * (1. - saturate(facing))), 1.);
  let uv = clip.xy * vec2f(.5, -.5) + .5;
  let turn = 6.2831853 * hash(vec3f(at, 7.));
  let spin = mat2x2f(cos(turn), sin(turn), -sin(turn), cos(turn));
  var lit = 0.;
  for (var k = 0; k < 8; k++) {
    let a = 2.39996 * f32(k);
    let spot = spin * (sqrt((f32(k) + .5) / 8.) * vec2f(cos(a), sin(a))) * wide;
    lit += textureSampleCompareLevel(shade, nearer, uv + spot, plate, clip.z - .0011);
  }
  if (ALONE) { return lit / 8.; }
  var clear = 0.;
  let frameup = across(SUN[ink]);
  for (var k = 0; k < 4; k++) {
    let a = turn + 1.5708 * f32(k);
    let r = .05 * sqrt((f32(k) + .5) / 4.);
    clear += select(0., .25, trace(p + n * .01, normalize(frameup * vec3f(r * cos(a), r * sin(a), 1.)), ink).far < 0.);
  }
  return lit / 8. * clear;
}
fn film(x: f32) -> f32 {
  let y = max(0., x - .004);
  return y * (1. + y * .12) / (1. + y * .62);
}
@fragment fn portrait(o: Body) -> @location(0) vec4f {
  let pixel = vec2i(o.at.xy);
  let free = o.ink > 2u;
  var wall = textureLoad(walls, pixel, min(o.ink, 2u), 0);
  if (free) { wall = max(wall, max(textureLoad(walls, pixel, 0, 0), textureLoad(walls, pixel, 1, 0))); }
  let behind = away(o.at.z) > away(wall) + .015;
  let high = textureSample(reliefs, fabric, o.uv, o.ink).r;
  let dx = dpdx(o.p);
  let dy = dpdy(o.p);
  let slope = vec2f(dpdx(high), dpdy(high));
  var tone = textureSample(tones, fabric, o.uv, o.ink).r;
  if (!ALONE && behind != HIDDEN) { discard; }
  if (thin(o.kind) && high < select(.42, .3, o.kind == 6u)) { discard; }
  tone *= select(tone, pow(tone, .72) * .96, o.kind == 1u || o.kind == 5u);
  tone = select(select(tone, .3, o.kind == 7u), .9, o.kind == 8u);
  var n = normalize(o.n);
  let view = normalize(frame.eye - o.p);
  if (o.kind < 6u && o.kind != 2u && o.kind != 3u) {
    let r1 = cross(dy, n);
    let r2 = cross(n, dx);
    let det = dot(dx, r1);
    let deep = select(.011, .006, o.kind == 0u);
    let push = (slope.x * r1 + slope.y * r2) * sign(det) * deep;
    n = normalize(abs(det) * n - push + n * 1e-9);
  }
  let world = o.ink % 3u;
  let sun = select(SUN[world], frame.key.xyz, ALONE);
  let facing = dot(n, sun);
  let open = o.open;
  var lit = 1.;
  if (!free) { lit = sunlit(o.p, normalize(o.n), o.ink, vec2f(pixel)) * smoothstep(.0, .35, open + .1); }
  let half_ = normalize(sun + view);
  let glance = saturate(dot(n, half_));
  let edge = pow(1. - saturate(dot(n, view)), 4.);
  var soft = saturate(facing);
  var shine = 0.;
  switch (o.kind) {
    case 0u: {
      soft = saturate((facing + .22) / 1.22);
      shine = .16 * pow(glance, 26.) + .05 * pow(glance, 6.) + edge * .16;
    }
    case 1u: { shine = edge * .1; }
    case 2u: {
      let strand = normalize(cross(n, cross(vec3f(frame.people[world].up), n)) + 1e-4);
      let t = dot(strand, half_);
      soft = .35 + .65 * saturate(facing * .7 + .3);
      shine = tone * 1.3 * pow(sqrt(max(0., 1. - t * t)), 50.) * (.3 + high);
    }
    case 3u: { shine = 1.4 * pow(glance, 140.); }
    case 4u: { shine = .28 * pow(glance, 22.) + edge * .2; }
    case 5u: { shine = edge * .09; }
    case 7u: { shine = .12 * pow(glance, 18.) + edge * .12; }
    default: {}
  }
  let sky = select(ambient(o.p + n * .25, n, world), .42 + .2 * dot(n, frame.people[world].up), ALONE) * mix(.25, 1., open);
  let fill = .16 * saturate(dot(n, view)) * open;
  let light = tone * (lit * soft * 1.5 + sky * .72 + fill) + shine * (lit * .9 + sky * .25);
  let value = pow(saturate(film(light * EXPOSURE[o.ink])), .47);
  return vec4f(value, (f32(o.ink) + .5) / 4., select(frame.people[world].fade, 1., free), 1.);
}
`;
