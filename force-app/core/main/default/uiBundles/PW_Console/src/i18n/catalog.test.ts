import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { parse } from 'yaml';
import { describe, expect, it } from 'vitest';
import { en, es } from './generated/catalog';

// The engine's own strings live in score/labels/common.yaml (design track).
// Tests run from the bundle folder (vite.config.ts test.root).
const yamlPath = resolve(
  process.cwd(),
  '../../../../../../score/labels/common.yaml'
);
type Entry = { en: string; es?: string; note?: string };
const labels = parse(readFileSync(yamlPath, 'utf8')) as Record<string, Entry>;
const enCatalog = en as Record<string, string>;
const esCatalog = es as Record<string, string | undefined>;

describe('message catalog', () => {
  it('matches score/labels/common.yaml (regenerate it if this fails)', () => {
    for (const [key, entry] of Object.entries(labels)) {
      expect(enCatalog[key], key).toBe(entry.en);
      expect(esCatalog[key], key).toBe(entry.es);
    }
    const common = Object.keys(enCatalog).filter(key =>
      key.startsWith('common.')
    );
    expect(common.sort()).toEqual(Object.keys(labels).sort());
  });

  it('has Spanish for every engine string', () => {
    const missing = Object.entries(labels)
      .filter(([, entry]) => !entry.es)
      .map(([key]) => key);
    expect(missing).toEqual([]);
  });

  it('uses the same placeholders in every language', () => {
    const names = (text: string) =>
      [...text.matchAll(/\{(\w+)\}/g)].map(m => m[1]).sort();
    for (const [key, entry] of Object.entries(labels)) {
      if (entry.es) expect(names(entry.es), key).toEqual(names(entry.en));
    }
  });

  it('keeps every plural pair complete', () => {
    const keys = Object.keys(labels);
    for (const key of keys.filter(k => k.endsWith('.one'))) {
      expect(keys, key).toContain(key.replace(/\.one$/, '.other'));
    }
  });

  it('keeps engine strings short and plain', () => {
    const long = Object.entries(labels)
      .filter(([, entry]) => entry.en.split(/\s+/).length > 22)
      .map(([key]) => key);
    expect(long).toEqual([]);
  });
});
