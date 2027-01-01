import { unit } from './vectors.js';

const AROUND = 24;
const HIGH = 12;
const STRIDE = 24;
const swell = (x) => Math.sign(x) * Math.abs(x) ** 0.35;

function slab(size, kind, vertices, indices) {
  const first = vertices.length;
  for (let j = 0; j <= HIGH; j++)
    for (let i = 0; i <= AROUND; i++) {
      const turn = (i / AROUND) * Math.PI * 2,
        rise = (j / HIGH - 0.5) * Math.PI;
      const way = [
        swell(Math.cos(rise)) * swell(Math.cos(turn)),
        swell(Math.sin(rise)),
        swell(Math.cos(rise)) * swell(Math.sin(turn)),
      ];
      vertices.push({
        spot: way.map((part, k) => part * size[k]),
        normal: unit(way.map((part, k) => part ** 5 / size[k])),
        kind,
      });
      if (i === AROUND || j === HIGH) continue;
      const a = first + j * (AROUND + 1) + i,
        b = a + AROUND + 1;
      indices.push(a, b, a + 1, a + 1, b, b + 1);
    }
}

export function rubber() {
  const vertices = [],
    indices = [];
  slab([0.44, 0.18, 0.23], 7, vertices, indices);
  slab([0.14, 0.205, 0.255], 8, vertices, indices);
  const bytes = new DataView(new ArrayBuffer(vertices.length * STRIDE));
  vertices.forEach(({ spot, normal, kind }, i) => {
    const at = i * STRIDE;
    for (let k = 0; k < 3; k++) {
      bytes.setUint16(at + k * 2, (spot[k] / 2 + 0.5) * 65535, true);
      bytes.setInt8(at + 8 + k, normal[k] * 127);
    }
    bytes.setUint16(at + 6, 65535, true);
    bytes.setInt8(at + 11, kind);
    bytes.setUint8(at + 20, 255);
  });
  return { bytes, indices: new Uint16Array(indices), low: [-1, -1, -1], span: [2, 2, 2] };
}
