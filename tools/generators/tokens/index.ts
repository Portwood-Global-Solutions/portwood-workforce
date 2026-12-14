// Design tokens generator.
//
//   node tools/generators/tokens/index.ts          write every output
//   node tools/generators/tokens/index.ts --check  fail if any output is stale
//
// Reads score/design/tokens.json and writes the CSS variables for the React
// UI bundles, the PW_Tokens static resource (SLDS styling hooks for LWC), and
// the portal styles (tokens.css, theme.css, and theme.json in PW_Portal/src/styles). Fails if any contrast pair in the tokens misses WCAG 2.1 AA.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkContrast, formatContrastTable } from './contrast.ts';
import { GENERATED_SOURCE, renderAll, waitingOutputs, type TokenFile } from './lib.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const check = process.argv.includes('--check');

const tokens = JSON.parse(readFileSync(resolve(ROOT, GENERATED_SOURCE), 'utf8')) as TokenFile;

const contrast = checkContrast(tokens);
const failed = contrast.filter((r) => !r.pass);
if (failed.length) {
    process.stderr.write(`tokens: ${failed.length} color pairs miss WCAG 2.1 AA:\n${formatContrastTable(failed)}\n`);
    process.exit(1);
}

const exists = (relPath: string): boolean => existsSync(resolve(ROOT, relPath));
const outputs = renderAll(tokens, exists);
for (const relPath of waitingOutputs(exists)) {
    process.stdout.write(`tokens: skipped ${relPath} (its UI bundle is not in the repository yet)\n`);
}
const stale: string[] = [];
for (const [relPath, content] of Object.entries(outputs)) {
    const abs = resolve(ROOT, relPath);
    const current = existsSync(abs) ? readFileSync(abs, 'utf8') : null;
    if (current === content) continue;
    if (check) {
        stale.push(relPath);
    } else {
        mkdirSync(dirname(abs), { recursive: true });
        writeFileSync(abs, content);
        process.stdout.write(`tokens: wrote ${relPath}\n`);
    }
}

if (check && stale.length) {
    process.stderr.write(
        `tokens: these files do not match ${GENERATED_SOURCE}; run npm run generate:\n${stale.map((p) => `  ${p}`).join('\n')}\n`
    );
    process.exit(1);
}
process.stdout.write(
    `tokens: ${Object.keys(outputs).length} files ${check ? 'up to date' : 'in place'}, ${contrast.length} contrast pairs pass.\n`
);
