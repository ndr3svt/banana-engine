const people = ['blue', 'rose', 'gold'];

export default function newsprint() {
  return {
    title: 'Offset Me 3D in newsprint',
    world: '../newsprint.rbxlx',
    styles: ['credit.css'],
    page: ['credit.js', 'newsprint.js'],
    files: [
      'arena.js',
      'blocks.js',
      'bodies.js',
      'cast.js',
      'common.js',
      'figure.js',
      'lens.js',
      'light.js',
      'pencil.js',
      'photo.js',
      'press.js',
      'reel.js',
      'rubber.js',
      'skeleton.js',
      'stock.js',
      'studio.js',
      'vectors.js',
      'people.json',
      'people.txt',
      ...people.flatMap((name) => [`tone-${name}.webp`, `relief-${name}.webp`]),
    ],
  };
}
