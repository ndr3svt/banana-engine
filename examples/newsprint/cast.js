import { rubber } from './rubber.js';
import { held, skeleton } from './skeleton.js';

export const BONES = 32 * 12;
const STRIDE = 24;
const LAYOUT = [
  {
    arrayStride: STRIDE,
    attributes: [
      { shaderLocation: 0, offset: 0, format: 'unorm16x4' },
      { shaderLocation: 1, offset: 8, format: 'sint8x4' },
      { shaderLocation: 2, offset: 12, format: 'unorm16x2' },
      { shaderLocation: 3, offset: 16, format: 'uint8x4' },
      { shaderLocation: 4, offset: 20, format: 'unorm8x4' },
    ],
  },
];

async function asked(name) {
  const reply = await fetch(name);
  if (!reply.ok) throw Error(`${name}: ${reply.status}`);
  return reply;
}

async function picture(name) {
  const blob = await (await asked(name)).blob();
  return createImageBitmap(blob, { colorSpaceConversion: 'none' });
}

export async function cast(device, shrink) {
  const [given, letters] = await Promise.all([
    asked('people.json').then((reply) => reply.json()),
    asked('people.txt').then((reply) => reply.text()),
  ]);
  const file = Uint8Array.from(atob(letters.trim()), (letter) => letter.charCodeAt(0)).buffer;
  const clips = Object.fromEntries(
    given.clips.map((clip) => [
      clip.name,
      {
        ...clip,
        spin: new Int16Array(file, clip.spin, clip.frames * given.bones.length * 4),
        root: new Float32Array(file, clip.root, clip.frames * 3),
      },
    ]),
  );
  const frame = skeleton(given, clips);

  function upload(data, usage) {
    const bytes = new Uint8Array(Math.ceil(data.byteLength / 4) * 4);
    bytes.set(new Uint8Array(data.buffer, data.byteOffset, data.byteLength));
    const buffer = device.createBuffer({
      size: bytes.length,
      usage: usage | GPUBufferUsage.COPY_DST,
    });
    device.queue.writeBuffer(buffer, 0, bytes);
    return buffer;
  }
  const body = ({ bytes, indices, low, span }) => ({
    low,
    span,
    indices: indices.length,
    vertex: upload(bytes, GPUBufferUsage.VERTEX),
    index: upload(indices, GPUBufferUsage.INDEX),
  });
  const people = given.people.map((person) => {
    const bytes = new DataView(file, person.vertex, person.vertices * STRIDE);
    const vertices = Array.from({ length: person.vertices }, (_, i) => ({
      bone: bytes.getUint8(i * STRIDE + 16),
      spot: [0, 1, 2].map(
        (k) => (bytes.getUint16(i * STRIDE + k * 2, true) / 65535) * person.span[k] + person.low[k],
      ),
    }));
    const indices = new Uint16Array(file, person.index, person.indices);
    return { ...person, ...body({ ...person, bytes, indices }), soles: frame.soles(vertices) };
  });
  people.push(body(rubber()));

  async function pictures(kind, width, height) {
    const images = await Promise.all(
      given.people.map(({ name }) => picture(`${kind}-${name}.webp`)),
    );
    const texture = device.createTexture({
      label: kind,
      size: [width, height, images.length],
      format: 'r8unorm',
      mipLevelCount: 8,
      usage:
        GPUTextureUsage.TEXTURE_BINDING |
        GPUTextureUsage.COPY_DST |
        GPUTextureUsage.RENDER_ATTACHMENT,
    });
    images.forEach((source, layer) => {
      const to = { texture, origin: [0, 0, layer] };
      device.queue.copyExternalImageToTexture({ source }, to, [width, height]);
    });
    const encoder = device.createCommandEncoder();
    shrink(encoder, texture);
    device.queue.submit([encoder.finish()]);
    return texture;
  }
  const [tone, relief] = await Promise.all([
    pictures('tone', 2048, 1536),
    pictures('relief', 1024, 768),
  ]);
  const bounds = new Float32Array(people.flatMap(({ low, span }) => [...low, 0, ...span, 0]));
  return {
    people,
    tone,
    relief,
    bounds: upload(bounds, GPUBufferUsage.STORAGE),
    buffers: LAYOUT,
    posed: (ink, state, into) => frame.posed(people[ink], state, into),
    held,
  };
}
