// Regression script for CON-000 (UI): the Console's demo "New shift schedule" wizard in a scratch org.
// Scenarios: score/acceptance/con.feature. Movement 0 example for the regression harness: every screen
// card's UI flow follows this pattern (tests/regression/README.md).
//
// The demo wizard runs on mock data (src/demo/shiftScheduleMock.ts), so the names below are that
// mock's record data. Every other word comes from score/labels through label().

import { expect, test } from '../../lib/fixtures.ts';
import { openConsole } from '../../lib/console.ts';
import { label, labelPattern } from '../../lib/labels.ts';
import { DONE, REVIEW, runBlueButton, runKeyboardOnly, waitForStep } from '../../lib/wizard.ts';

const ROUTE = 'demo/new-shift-schedule';
const GRANT = 'G-1042';
/** The one answer no smart default fills: the sample required custom field on shifts. */
const ANSWERS = { 'custom-fields': { Grant_Number__c: GRANT } };
const WEEKLY_PATH = ['program', 'role', 'repeat', 'when-weekly', 'weeks', 'people', 'where', 'skip', 'custom-fields'];
const ONCE_PATH = ['program', 'role', 'repeat', 'when-once', 'people', 'where', 'custom-fields'];

test.describe('CON-000 Schedule shifts in the demo wizard', () => {
    test.beforeEach(async ({ page, org }) => {
        // Given a scratch org with the Console deployed and an admin with the PW_Admin permission set group, logged in through frontdoor
        await openConsole(page, org, ROUTE);
        await expect(page.getByRole('heading', { level: 1, name: label('common.demo.shift.title') })).toBeVisible();
    });

    test('A coordinator sets up a shift schedule with the blue button alone @card:CON-000', async ({ page }) => {
        // When the admin presses only the blue button, typing only the Grant number no default fills
        const visited = await runBlueButton(page, ANSWERS, REVIEW);
        // Then every step showed one question, one blue button, and one red Stop button (runBlueButton checks),
        // and the wizard reached the review step by the weekly path
        expect(visited).toEqual([...WEEKLY_PATH, REVIEW]);
        const review = await waitForStep(page, 'custom-fields');
        if (review === DONE) {
            throw new Error('The wizard skipped the review step.');
        }
        await expect(review.go).toHaveText(label('common.action.publish'));
        const sentence = (await review.form.locator('.pw-review__text').first().innerText()).trim();
        const shifts = Number(labelPattern('common.demo.shift.review.weekly.other').exec(sentence)?.[1]);
        // And Publish takes it live
        await review.go.click();
        expect(await waitForStep(page, REVIEW)).toBe(DONE);
        const done = page.locator('[data-pw-wizard-done]');
        await expect(done.getByRole('heading', { level: 2 })).toHaveText(label('common.wizard.published'));
        await expect(done).toContainText(label('common.demo.shift.done.other', { count: shifts }));
    });

    test('The review step reads every answer back before Publish @card:CON-000', async ({ page }) => {
        // Given the admin has answered every step with its smart defaults and Grant number G-1042
        await runBlueButton(page, ANSWERS, REVIEW);
        // When the review step shows
        const form = page.locator(`form[data-pw-wizard-step="${REVIEW}"][data-pw-state="ready"]`);
        await expect(form.locator('[data-pw-step-heading]')).toHaveText(label('common.wizard.review.question'));
        // Then it reads the answers back as plain sentences
        const sentences = (await form.locator('.pw-review__text').allInnerTexts()).map((text) => text.trim());
        expect(sentences).toHaveLength(5);
        const weekly = labelPattern('common.demo.shift.review.weekly.other', { day: 'Saturday' }).exec(sentences[0]);
        expect(weekly, `"${sentences[0]}" reads back the weekly shifts`).not.toBeNull();
        const shifts = Number(weekly?.[1]);
        expect(shifts).toBeGreaterThanOrEqual(1);
        expect(shifts).toBeLessThanOrEqual(12);
        expect(sentences[0]).toMatch(/9:00\sAM to 12:00\sPM/);
        expect(sentences.slice(1)).toEqual([
            label('common.demo.shift.review.people.other', { count: 6, place: 'Main Street Pantry, 120 Main St' }),
            label('common.demo.shift.review.program', { program: 'Food Pantry', role: 'Pack food boxes' }),
            label('common.demo.shift.review.skipHolidays'),
            label('common.wizard.review.extra', { label: 'Grant number', value: GRANT })
        ]);
        // And each sentence has a Change link back to its step
        const change = form.getByRole('button', { name: label('common.action.change') });
        await expect(change).toHaveCount(5);
        // And the preview shows what volunteers will see
        await expect(form.getByRole('heading', { name: label('common.wizard.review.preview') })).toBeVisible();
        await expect(form.locator('.pw-preview')).toContainText('Pack food boxes');
        // And nothing is published until the admin presses Publish
        await expect(page.locator('[data-pw-wizard-done]')).toHaveCount(0);
        await change.nth(1).click();
        const people = await waitForStep(page, REVIEW);
        expect(people === DONE ? DONE : people.id).toBe('people');
    });

    test('A coordinator sets up a shift schedule with the keyboard alone @card:CON-000', async ({ page }) => {
        // Given the admin has the demo wizard open, with focus on its first question
        // When the admin uses only Tab, the arrow keys, typing, and Enter, and picks "Just once"
        const visited = await runKeyboardOnly(page, { repeat: { repeat: 'once' }, ...ANSWERS });
        // Then focus started on the question at every step, stayed visible, and Enter reached Publish
        expect(visited).toEqual([...ONCE_PATH, REVIEW]);
        await expect(page.locator('[data-pw-wizard-done]')).toContainText(label('common.demo.shift.done.one'));
    });
});
