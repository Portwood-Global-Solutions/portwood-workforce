// Screenshots for docs/how-to/set-up-a-development-org.md.
// Retake: npm run docs:screenshots -- --org <alias> --article set-up-a-development-org
// Steps 1 to 5 happen at a command line, so they are drawn as terminal windows.
// Steps 6 to 9 are real screens from the scratch org.

import { test } from '../lib/fixtures.ts';
import { captureStep, captureTerminal } from '../lib/capture.ts';

const SLUG = 'set-up-a-development-org';
const GREETING = { pattern: 'Good (?:morning|afternoon|evening)', replacement: 'Good morning' };

test(`set up a development org @article:${SLUG}`, async ({ page, org }) => {
    await captureTerminal(page, SLUG, 1, {
        command:
            'git clone https://github.com/Portwood-Global-Solutions/portwood-workforce.git && cd portwood-workforce',
        output: [
            "Cloning into 'portwood-workforce'...",
            'Receiving objects: 100%, done.',
            'Resolving deltas: 100%, done.'
        ]
    });

    await captureTerminal(page, SLUG, 2, {
        command: 'npm install',
        output: ['added packages, and audited packages', 'found 0 vulnerabilities']
    });

    await captureTerminal(page, SLUG, 3, {
        command: 'sf org login web --set-default-dev-hub --alias devhub',
        output: ['Successfully authorized user@example.com with org ID 00D000000000000']
    });

    await captureTerminal(page, SLUG, 4, {
        command:
            'sf org create scratch --definition-file config/project-scratch-def.json --alias pwv-dev --duration-days 7 --set-default',
        output: ['Creating Scratch Org...', 'Your scratch org is ready.']
    });

    await captureTerminal(page, SLUG, 5, {
        command: 'sf project deploy start --target-org pwv-dev',
        output: ['Deploying Metadata', 'Status: Succeeded']
    });

    // Step 6: the org's home page, as `sf org open` shows it.
    await org.open('{{org}}/lightning/page/home');
    await captureStep(page, SLUG, 6, { extraRedactions: [GREETING] });

    // Step 7: the gear menu, open, with Setup outlined.
    await page.getByRole('button', { name: 'Setup', exact: true }).first().click();
    const setupItem = page.getByRole('menuitem', { name: /^Setup/ }).first();
    await setupItem.waitFor();
    await captureStep(page, SLUG, 7, { highlight: setupItem, extraRedactions: [GREETING] });
    await page.keyboard.press('Escape');

    // Step 8: Setup home with "Deployment Status" typed in Quick Find.
    await org.open('{{org}}/lightning/setup/SetupOneHome/home');
    const quickFind = page.getByPlaceholder('Quick Find').first();
    // Quick Find filters on key presses, so type it rather than fill it.
    await quickFind.click();
    await quickFind.pressSequentially('Deployment Status', { delay: 40 });
    const result = page.locator('a[href*="/lightning/setup/DeployStatus/"]').first();
    await result.waitFor();
    // The org health cards show live numbers that change from run to run, so cover them.
    await captureStep(page, SLUG, 8, { highlight: result, mask: [page.locator('.system-health-cards-container')] });

    // Step 9: the Deployment Status page with the Succeeded list.
    await org.open('{{org}}/lightning/setup/DeployStatus/home');
    const statusFrame = page.frameLocator('iframe[title*="Deployment Status"], iframe').first();
    const succeeded = statusFrame.getByText('Succeeded', { exact: true }).first();
    await succeeded.waitFor();
    await captureStep(page, SLUG, 9);
});
