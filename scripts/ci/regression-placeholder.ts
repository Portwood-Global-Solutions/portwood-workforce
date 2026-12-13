#!/usr/bin/env node
// Placeholder for `npm run regression` until the regression runner lands.
//
//   npm run regression                  the whole suite
//   npm run regression -- --card <ID>   one card's scripts
//
// The test-writer track builds the runner and replaces this script in package.json. Until then:
//   - with no regression scripts on disk, it says so and passes;
//   - with scripts on disk, it fails, because scripts that cannot run must not count as green.
// Scripts live at tests/regression/{ui,api}/<module>/<CARD-ID>.spec.ts, tagged @card:<ID>.

import { existsSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { REPO_ROOT, readArgs, stringArg } from '../lib/common.ts';

function findScripts(card: string | undefined): string[] {
    const found: string[] = [];
    for (const kind of ['ui', 'api']) {
        const kindDir = join(REPO_ROOT, 'tests', 'regression', kind);
        if (!existsSync(kindDir)) {
            continue;
        }
        for (const module of readdirSync(kindDir, { withFileTypes: true }).filter((entry) => entry.isDirectory())) {
            for (const file of readdirSync(join(kindDir, module.name))) {
                if (file.endsWith('.spec.ts') && (!card || file === `${card}.spec.ts`)) {
                    found.push(`tests/regression/${kind}/${module.name}/${file}`);
                }
            }
        }
    }
    return found.sort();
}

const args = readArgs(process.argv.slice(2));
const card = stringArg(args, 'card');
const scripts = findScripts(card);
const scope = card ? `card ${card}` : 'the whole suite';
if (scripts.length === 0) {
    process.stdout.write(`Regression (${scope}): no regression scripts yet. Nothing to run.\n`);
    process.exitCode = 0;
} else {
    process.stderr.write(
        `Regression (${scope}): ${scripts.length} script(s) found, but the regression runner is not installed yet:\n` +
            scripts.map((script) => `  ${script}`).join('\n') +
            '\nThe runner replaces the "regression" script in package.json. Until then these scripts cannot pass.\n'
    );
    process.exitCode = 1;
}
