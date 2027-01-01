const LINKS = [
  ['Banana Engine', 'https://github.com/Xget7/banana-engine'],
  ['Offset Me 3D', 'https://gamehunt.ch/en/g/offset-me-3d'],
];

export function attach() {
  const credit = document.createElement('nav');
  credit.id = 'credit';
  for (const [text, href] of LINKS)
    credit.append(
      Object.assign(document.createElement('a'), {
        textContent: text,
        href,
        target: '_blank',
        rel: 'noopener',
      }),
    );
  document.body.append(credit);
}
