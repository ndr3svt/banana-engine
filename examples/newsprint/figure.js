const EM = 420;
const TOP = 0.8706;
const TALL = 0.8831;

function spans({ rows }) {
  return [...rows.matchAll(/(\d+):([\d ]*)/g)].flatMap(([, count, runs]) => {
    const edges = runs.split(' ').filter(Boolean);
    return Array(+count).fill(edges.map((edge) => edge / 1000));
  });
}

export function figure(device, digits) {
  const drawn = digits.map(spans);
  const width = Math.ceil(digits.reduce((sum, digit) => sum + digit.width * EM, 0)),
    height = Math.max(...drawn.map((rows) => rows.length));
  const pixels = new Uint8Array(width * height);
  let left = 0;
  digits.forEach((digit, i) => {
    drawn[i].forEach((edges, y) => {
      for (let run = 0; run < edges.length; run += 2) {
        const from = left + edges[run] * EM,
          to = left + edges[run + 1] * EM;
        for (let x = Math.floor(from); x < Math.min(width, Math.ceil(to)); x++)
          pixels[y * width + x] = 255 * (Math.min(to, x + 1) - Math.max(from, x));
      }
    });
    left += digit.width * EM;
  });
  const texture = device.createTexture({
    label: 'figure',
    size: [width, height],
    format: 'r8unorm',
    usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
  });
  device.queue.writeTexture({ texture }, pixels, { bytesPerRow: width }, [width, height]);
  return texture;
}

export function placed(number, texture, [width, height], [yaw, pitch]) {
  const narrow = width < height;
  const em = height * (narrow ? 0.26 : 0.74) * (number > 9 ? 0.8 : 1);
  const across = narrow ? -0.27 : number % 2 === 0 ? 0.29 : -0.295;
  const base = narrow ? 0.955 * height : 0.065 * height + em * 0.88;
  const tall = em * TALL,
    wide = (tall * texture.width) / texture.height;
  const left = width * (0.5 + across) - wide / 2 + yaw * height * 0.06,
    top = base - TOP * em - pitch * height * 0.06;
  return [left, top, left + wide, top + tall];
}
