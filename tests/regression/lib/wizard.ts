// Drives a wizard on the shared wizard engine (src/wizard) in a real browser, the way the Vitest
// blue-button and keyboard-only harnesses do on the mocks (src/wizard/testing). Every task screen is
// a wizard (CLAUDE.md standing rule 8), so screen cards reuse these in their regression scripts.
//
// The engine marks its parts: form[data-pw-wizard-step="<id>"][data-pw-state="ready"] for a step,
// [data-pw-step-heading] for its question, button[data-pw-action="go"] for the blue button,
// button[data-pw-action="stop"] for the red Stop button, and [data-pw-wizard-done] for the done view.

import type { Locator, Page } from '@playwright/test';
import { expect } from './fixtures.ts';

/** The review step's id in the engine (REVIEW_STEP_ID). */
export const REVIEW = 'review';
/** What waitForStep returns once the wizard shows its done view. */
export const DONE = 'done';

/** Answers to type, by step id, then by field name. Give only the answers no smart default fills. */
export type WizardAnswers = Record<string, Record<string, string>>;

export interface WizardStep {
    id: string;
    form: Locator;
    heading: Locator;
    go: Locator;
    stop: Locator;
}

function stepAt(page: Page, id: string): WizardStep {
    const form = page.locator(`form[data-pw-wizard-step="${id}"][data-pw-state="ready"]`);
    return {
        id,
        form,
        heading: form.locator('[data-pw-step-heading]'),
        go: form.locator('button[data-pw-action="go"]'),
        stop: form.locator('button[data-pw-action="stop"]')
    };
}

/**
 * Waits for the wizard to show a ready step other than `leaving`, or its done view. When the step
 * does not change, the error says which problems the step shows.
 */
export async function waitForStep(page: Page, leaving?: string, timeout = 30_000): Promise<WizardStep | 'done'> {
    let shown: string;
    try {
        const handle = await page.waitForFunction(
            (previous) => {
                if (document.querySelector('[data-pw-wizard-done]')) {
                    return 'done';
                }
                const form = document.querySelector<HTMLFormElement>(
                    'form[data-pw-wizard-step][data-pw-state="ready"]'
                );
                const id = form?.dataset.pwWizardStep;
                return id && id !== previous ? id : false;
            },
            leaving,
            { timeout }
        );
        shown = (await handle.jsonValue()) as string;
    } catch {
        const problems = await page
            .locator('form[data-pw-wizard-step] [role="alert"]')
            .allInnerTexts()
            .catch(() => []);
        const said = problems.join(' / ').trim() || 'no message shown';
        throw new Error(`The wizard did not move on from step "${leaving ?? '(start)'}". The step says: ${said}`);
    }
    return shown === DONE ? DONE : stepAt(page, shown);
}

/** Every step has exactly one blue button, one red Stop button, and its question as a heading. */
export async function expectStepShape(step: WizardStep): Promise<void> {
    await expect(step.go, `step "${step.id}" has one blue button`).toHaveCount(1);
    await expect(step.stop, `step "${step.id}" has one red Stop button`).toHaveCount(1);
    await expect(step.heading, `step "${step.id}" asks one question`).toHaveCount(1);
    await expect(step.heading).not.toBeEmpty();
}

async function fill(step: WizardStep, name: string, value: string): Promise<void> {
    const control = step.form.locator(`[name="${name}"]`);
    const kind = await control.first().evaluate((node) => (node as HTMLInputElement).type ?? node.tagName);
    if (kind === 'radio') {
        await step.form.locator(`input[type="radio"][name="${name}"][value="${value}"]`).check();
    } else if (kind === 'select-one') {
        await control.selectOption(value);
    } else if (kind === 'checkbox') {
        await control.setChecked(value === 'true');
    } else {
        await control.fill(value);
    }
}

/**
 * The blue-button run: give only the answers no default fills, press only the blue button, and stop
 * on the step named in `until` (the review step by default) or at the done view. Returns the ids of
 * the steps it passed through, in order.
 */
export async function runBlueButton(
    page: Page,
    answers: WizardAnswers = {},
    until: string = DONE,
    maxSteps = 40
): Promise<string[]> {
    const visited: string[] = [];
    let leaving: string | undefined;
    for (let count = 0; count < maxSteps; count += 1) {
        const step = await waitForStep(page, leaving);
        if (step === DONE) {
            return visited;
        }
        visited.push(step.id);
        await expectStepShape(step);
        if (step.id === until) {
            return visited;
        }
        for (const [name, value] of Object.entries(answers[step.id] ?? {})) {
            await fill(step, name, value);
        }
        await step.go.click();
        leaving = step.id;
    }
    throw new Error(`The blue-button run passed ${maxSteps} steps without finishing: ${visited.join(', ')}`);
}

async function focusIsVisible(page: Page): Promise<boolean> {
    return page.evaluate(() => document.activeElement?.matches(':focus-visible') ?? false);
}

/** Presses Tab until `target` has focus (a radio group is one Tab stop), then checks the focus shows. */
async function tabTo(page: Page, target: Locator, what: string, maxTabs = 40): Promise<void> {
    for (let presses = 0; presses <= maxTabs; presses += 1) {
        const reached = await target.evaluate((node) => {
            const active = document.activeElement;
            if (active === node) {
                return true;
            }
            const radio = (element: Element | null): element is HTMLInputElement =>
                element instanceof HTMLInputElement && element.type === 'radio';
            return radio(active) && radio(node) && active.name === node.name;
        });
        if (reached) {
            expect(await focusIsVisible(page), `focus on ${what} is visible`).toBe(true);
            return;
        }
        await page.keyboard.press('Tab');
    }
    throw new Error(`Tab never reached ${what}.`);
}

async function answerWithKeys(page: Page, step: WizardStep, name: string, value: string): Promise<void> {
    const controls = step.form.locator(`[name="${name}"]`);
    const kind = await controls.first().evaluate((node) => (node as HTMLInputElement).type ?? node.tagName);
    await tabTo(page, controls.first(), `field "${name}" on step "${step.id}"`);
    if (kind === 'radio') {
        const count = await controls.count();
        for (let presses = 0; presses <= count; presses += 1) {
            const chosen = await page.evaluate(
                (want) =>
                    document.activeElement instanceof HTMLInputElement &&
                    document.activeElement.value === want &&
                    document.activeElement.checked,
                value
            );
            if (chosen) {
                return;
            }
            await page.keyboard.press('ArrowDown');
        }
        throw new Error(`Arrow keys never chose "${value}" for "${name}".`);
    }
    if (kind === 'checkbox') {
        if ((await controls.first().isChecked()) !== (value === 'true')) {
            await page.keyboard.press('Space');
        }
        return;
    }
    if (kind === 'select-one') {
        // Typing the start of an option's text picks it in a closed native select.
        const text = await controls.first().locator(`option[value="${value}"]`).innerText();
        await page.keyboard.type(text);
        await expect(controls.first()).toHaveValue(value);
        return;
    }
    await page.keyboard.press('ControlOrMeta+A');
    await page.keyboard.press('Backspace');
    await page.keyboard.type(value);
}

/**
 * The keyboard-only run: on every step focus starts on the question; Tab reaches each answer and the
 * blue button with visible focus; Enter on the blue button moves on, through review to Publish.
 * Returns the ids of the steps it passed through. Ends with focus on the done view's heading.
 */
export async function runKeyboardOnly(page: Page, answers: WizardAnswers = {}, maxSteps = 40): Promise<string[]> {
    const visited: string[] = [];
    let leaving: string | undefined;
    for (let count = 0; count < maxSteps; count += 1) {
        const step = await waitForStep(page, leaving);
        if (step === DONE) {
            await expect(page.locator('[data-pw-wizard-done] h2')).toBeFocused();
            return visited;
        }
        visited.push(step.id);
        await expect(step.heading, `focus starts on the question of step "${step.id}"`).toBeFocused();
        for (const [name, value] of Object.entries(answers[step.id] ?? {})) {
            await answerWithKeys(page, step, name, value);
        }
        await tabTo(page, step.go, `the blue button on step "${step.id}"`);
        await page.keyboard.press('Enter');
        leaving = step.id;
    }
    throw new Error(`The keyboard-only run passed ${maxSteps} steps without finishing: ${visited.join(', ')}`);
}
