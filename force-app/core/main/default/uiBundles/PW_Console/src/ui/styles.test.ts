import { readdirSync, readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';

// Tests run from the bundle folder (vite.config.ts test.root).
const src = resolve(process.cwd(), 'src');

function cssFiles(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) return cssFiles(path);
    return entry.name.endsWith('.css') && entry.name !== 'tokens.css'
      ? [path]
      : [];
  });
}

const tokens = readFileSync(join(src, 'styles/tokens.css'), 'utf8');
const defined = new Set(
  [...tokens.matchAll(/(--pw-[\w-]+)\s*:/g)].map(m => m[1])
);

describe('component styles', () => {
  const files = cssFiles(src);

  it('exist', () => {
    expect(files.length).toBeGreaterThanOrEqual(3);
  });

  it.each(files.map(file => [file.slice(src.length + 1), file]))(
    '%s uses token variables, not raw colors or fonts',
    (_name, file) => {
      const css = readFileSync(file, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');
      expect(css).not.toMatch(/#[0-9a-fA-F]{3,8}\b/);
      expect(css).not.toMatch(/\b(rgb|rgba|hsl|hsla|oklch)\(/);
      expect(css).not.toMatch(/font-family:(?!\s*var\()/);
      expect(css).not.toMatch(/@import|url\(/);
      const used = [...css.matchAll(/var\((--pw-[\w-]+)/g)].map(m => m[1]);
      expect(used.filter(name => !defined.has(name))).toEqual([]);
    }
  );
});
