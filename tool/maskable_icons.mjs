// Package the existing launcher artwork at 80% of its original width.
// Extend its opaque outer edge so the mark stays in the safe circle.
import { readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';

for (const size of [192, 512]) {
  const icon = PNG.sync.read(readFileSync(`web/icons/Icon-${size}.png`));
  const mask = new PNG({ width: size, height: size });
  function source(index) {
    return Math.max(0, Math.min(size - 1, (index + 0.5 - size / 2) / 0.8 + size / 2 - 0.5));
  }
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const sx = source(x), sy = source(y);
      const left = Math.floor(sx), top = Math.floor(sy);
      const right = Math.ceil(sx), bottom = Math.ceil(sy);
      const dx = sx - left, dy = sy - top;
      for (let c = 0; c < 4; c++) {
        const channel = (row, col) => icon.data[4 * (row * size + col) + c];
        mask.data[4 * (y * size + x) + c] = Math.round(
          (channel(top, left) * (1 - dx) + channel(top, right) * dx) * (1 - dy) +
          (channel(bottom, left) * (1 - dx) + channel(bottom, right) * dx) * dy,
        );
      }
    }
  }
  writeFileSync(`web/icons/Icon-maskable-${size}.png`, PNG.sync.write(mask));
}
