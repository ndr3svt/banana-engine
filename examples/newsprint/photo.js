import { blocks, SLATS } from './blocks.js';
import { bodies } from './bodies.js';
import { BONES } from './cast.js';
import { pipelines } from './common.js';
import { SIDE } from './light.js';

const MOST = 4096;
const SHADE = 1024;
const INKS = [0, 1, 2];
const COLOR = 'rgba8unorm';
const DEPTH = 'depth32float';

const layers = (texture) => texture.createView({ dimension: '2d-array' });
const layer = (texture, baseArrayLayer) =>
  texture.createView({ dimension: '2d', baseArrayLayer, arrayLayerCount: 1 });
const depth = (more = {}) => ({
  format: DEPTH,
  depthWriteEnabled: true,
  depthCompare: 'less',
  ...more,
});

function layouts(device) {
  const V = GPUShaderStage.VERTEX,
    F = GPUShaderStage.FRAGMENT;
  const layout = (label, rows) =>
    device.createBindGroupLayout({
      label,
      entries: rows.map(([visibility, entry], binding) => ({ binding, visibility, ...entry })),
    });
  const storage = { buffer: { type: 'read-only-storage' } };
  const shades = { texture: { sampleType: 'depth', viewDimension: '2d-array' } };
  return {
    scene: layout('scene', [
      [V | F, { buffer: {} }],
      [F, { texture: { sampleType: 'uint', viewDimension: '3d' } }],
      [F, { sampler: {} }],
      [F, { sampler: {} }],
      [F, { sampler: { type: 'comparison' } }],
      [V | F, storage],
      [F, { texture: {} }],
      [F, { texture: {} }],
      [F, { texture: { viewDimension: '3d' } }],
      [F, { texture: {} }],
      [F, shades],
    ]),
    curls: layout('curls', [[V, storage]]),
    bodies: layout('bodies', [
      [V, storage],
      [V, storage],
      [F, { texture: { viewDimension: '2d-array' } }],
      [F, { texture: { viewDimension: '2d-array' } }],
      [F, { sampler: {} }],
      [F, shades],
    ]),
  };
}

function programs(device, { scene, curls, bodies: dressed }, buffers) {
  const targets = [{ format: COLOR }];
  const stone = pipelines(device, 'blocks', [scene, curls]);
  const masonry = stone.module(blocks);
  const flesh = pipelines(device, 'bodies', [scene, dressed]);
  const anatomy = flesh.module(bodies);
  const figure = (constants) =>
    flesh.render(anatomy, 'body', 'portrait', targets, { buffers, depth: depth(), constants });
  return {
    brick: stone.render(masonry, 'block', 'brick', targets, {
      depth: depth(),
      given: { MOST },
      constants: { SIDE },
    }),
    curl: stone.render(masonry, 'curl', 'bent', targets, { depth: depth() }),
    seen: figure({ HIDDEN: 0 }),
    hidden: figure({ HIDDEN: 1 }),
    alone: figure({ ALONE: 1 }),
    casting: flesh.render(anatomy, 'caster', 'shaded', [], {
      buffers,
      depth: depth({ depthBias: 2, depthBiasSlopeScale: 2 }),
    }),
  };
}

function samplers(device) {
  const linear = { magFilter: 'linear', minFilter: 'linear' };
  const fine = { ...linear, mipmapFilter: 'linear', maxAnisotropy: 4 };
  return {
    wrap: device.createSampler({ ...fine, addressModeU: 'repeat', addressModeV: 'repeat' }),
    smooth: device.createSampler(linear),
    nearer: device.createSampler({ ...linear, compare: 'less-equal' }),
    fabric: device.createSampler(fine),
  };
}

export function photographer(device, people, room) {
  const layout = layouts(device);
  const program = programs(device, layout, people.buffers);
  const { wrap, smooth, nearer, fabric } = samplers(device);
  const texture = (label, size, format, count = 1) =>
    device.createTexture({
      label,
      size: [...size, count],
      format,
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
    });
  const buffer = (label, size, usage) =>
    device.createBuffer({ label, size, usage: usage | GPUBufferUsage.COPY_DST });
  const group = (label, layout, resources) =>
    device.createBindGroup({
      label,
      layout,
      entries: resources.map((resource, binding) => ({ binding, resource })),
    });
  const shade = texture('shade', [SHADE, SHADE], DEPTH, 6),
    none = texture('none', [1, 1], DEPTH, 6);
  const bones = buffer('bones', 4 * BONES * 4, GPUBufferUsage.STORAGE),
    curls = buffer('curls', 16 * 32, GPUBufferUsage.STORAGE),
    poses = INKS.map(() => buffer('pose', room, GPUBufferUsage.UNIFORM));
  const bends = group('curls', layout.curls, [{ buffer: curls }]);
  const wardrobe = (walls) =>
    group('bodies', layout.bodies, [
      { buffer: bones },
      { buffer: people.bounds },
      layers(people.tone),
      layers(people.relief),
      fabric,
      layers(walls),
    ]);
  const undressed = wardrobe(none);
  let lit, unlit, sitting, posing, dressed;

  function pass(encoder, label, color, depth, store, paint) {
    const drawing = encoder.beginRenderPass({
      label,
      colorAttachments: color
        ? [{ view: color, clearValue: [0, 0, 0, 0], loadOp: 'clear', storeOp: 'store' }]
        : [],
      depthStencilAttachment: {
        view: depth,
        depthClearValue: 1,
        depthLoadOp: 'clear',
        depthStoreOp: store ? 'store' : 'discard',
      },
    });
    paint(drawing);
    drawing.end();
  }

  function draw(drawing, pipeline, scene, clothes, ink) {
    const person = people.people[ink];
    drawing.setPipeline(pipeline);
    drawing.setBindGroup(0, scene);
    drawing.setBindGroup(1, clothes);
    drawing.setVertexBuffer(0, person.vertex);
    drawing.setIndexBuffer(person.index, 'uint16');
    drawing.drawIndexed(person.indices, 1, 0, 0, ink);
  }

  const camera = {
    bones,
    poses,
    film: {},
    resize(photo, card) {
      for (const old of Object.values(camera.film)) old.destroy();
      camera.film = {
        plates: texture('plates', photo, COLOR, 3),
        walls: texture('walls', photo, DEPTH, 3),
        people: texture('people', photo, COLOR),
        ghosts: texture('ghosts', photo, COLOR),
        depth: texture('depth', photo, DEPTH),
        faces: texture('faces', card, COLOR, 3),
        near: texture('near', card, DEPTH),
      };
      dressed = wardrobe(camera.film.walls);
    },
    scene(uniform, arena, light, concrete) {
      const scene = (buffer, shade) =>
        group('scene', layout.scene, [
          { buffer },
          arena.cells.createView(),
          wrap,
          smooth,
          nearer,
          { buffer: arena.faces },
          light.sunny.createView(),
          light.cloudy.createView(),
          light.air.createView(),
          concrete.createView(),
          layers(shade),
        ]);
      lit = scene(uniform, shade);
      unlit = scene(uniform, none);
      sitting = poses.map((pose) => scene(pose, shade));
      posing = poses.map((pose) => scene(pose, none));
      const rows = arena.curls.map(({ cell, pair, ink }) => [...cell, ...pair, ink, 0, 0]);
      if (rows.length) device.queue.writeBuffer(curls, 0, new Float32Array(rows.flat()));
    },
    expose(encoder, arena, shown, held) {
      const { film } = camera;
      const present = INKS.filter((ink) => shown[ink]);
      for (const ink of INKS)
        for (const [at, scene] of [
          [ink, unlit],
          [ink + 3, posing[ink]],
        ])
          pass(encoder, 'shade', null, layer(shade, at), true, (drawing) => {
            if (shown[ink]) draw(drawing, program.casting, scene, undressed, ink);
          });
      for (const ink of INKS)
        pass(encoder, 'plate', layer(film.plates, ink), layer(film.walls, ink), true, (drawing) => {
          drawing.setBindGroup(0, lit);
          drawing.setBindGroup(1, bends);
          drawing.setPipeline(program.brick);
          drawing.draw(6, arena.count, 0, ink * MOST);
          drawing.setPipeline(program.curl);
          arena.curls.forEach((curl, i) => {
            if (curl.ink === ink) drawing.draw(SLATS * 6, 1, 0, i);
          });
        });
      for (const [view, pipeline] of [
        [film.people, program.seen],
        [film.ghosts, program.hidden],
      ])
        pass(encoder, view.label, view.createView(), film.depth.createView(), false, (drawing) => {
          for (const body of held ? [...present, 3] : present)
            draw(drawing, pipeline, lit, dressed, body);
        });
      for (const ink of present)
        pass(encoder, 'face', layer(film.faces, ink), film.near.createView(), false, (drawing) =>
          draw(drawing, program.alone, sitting[ink], dressed, ink),
        );
    },
  };
  return camera;
}
