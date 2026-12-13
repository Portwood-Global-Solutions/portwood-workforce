import { screen, waitFor, within } from '@testing-library/react';
import type { UserEvent } from '@testing-library/user-event';
import { expect } from 'vitest';
import { REVIEW_STEP_ID } from '../engine';

/** A required answer the harness gives: text for inputs and selects, true or false for a checkbox. */
export type HarnessAnswer = string | boolean;

/** Required answers by step id, then by field name. Give only answers no default fills. */
export type HarnessAnswers = Record<string, Record<string, HarnessAnswer>>;

export interface WizardScreen {
  form: HTMLFormElement;
  stepId: string;
  heading: HTMLElement;
  go: HTMLButtonElement;
  stop: HTMLButtonElement;
}

/** Waits until the wizard shows a step that is ready for input, or its done view. */
export async function waitForWizard(): Promise<WizardScreen | 'done'> {
  return waitFor(() => {
    const done = document.querySelector('[data-pw-wizard-done]');
    if (done) return 'done' as const;
    const form = document.querySelector<HTMLFormElement>(
      'form[data-pw-wizard-step][data-pw-state="ready"]'
    );
    if (!form) throw new Error('The wizard is still loading.');
    return readScreen(form);
  });
}

/** Finds the parts of a step, and checks there is exactly one blue and one red button. */
export function readScreen(form: HTMLFormElement): WizardScreen {
  const goButtons = form.querySelectorAll<HTMLButtonElement>(
    'button[data-pw-action="go"]'
  );
  const stopButtons = form.querySelectorAll<HTMLButtonElement>(
    'button[data-pw-action="stop"]'
  );
  const stepId = form.dataset.pwWizardStep ?? '';
  expect(
    goButtons,
    `step "${stepId}" must have exactly one blue button`
  ).toHaveLength(1);
  expect(
    stopButtons,
    `step "${stepId}" must have exactly one red Stop button`
  ).toHaveLength(1);
  const heading = form.querySelector<HTMLElement>('[data-pw-step-heading]');
  if (!heading) throw new Error(`Step "${stepId}" has no question heading.`);
  return {
    form,
    stepId,
    heading,
    go: goButtons[0] as HTMLButtonElement,
    stop: stopButtons[0] as HTMLButtonElement,
  };
}

/** The problems a step shows, for a failure message. */
export function shownProblems(form: HTMLFormElement): string {
  const alert = within(form).queryAllByRole('alert');
  const text = alert.map(node => node.textContent?.trim()).filter(Boolean);
  return text.length > 0 ? text.join(' / ') : 'no message shown';
}

/** The control for a field name in a step (the chosen or first radio for a group). */
export function fieldControl(form: HTMLFormElement, name: string): HTMLElement {
  const found = form.elements.namedItem(name);
  if (found instanceof RadioNodeList) {
    const radios = Array.from(found).filter(
      (node): node is HTMLInputElement => node instanceof HTMLInputElement
    );
    const control = radios.find(radio => radio.checked) ?? radios[0];
    if (control) return control;
  } else if (found instanceof HTMLElement) {
    return found;
  }
  throw new Error(
    `No field named "${name}" on step "${form.dataset.pwWizardStep ?? ''}".`
  );
}

/** Fills one field with the mouse and keyboard, the way a person would. */
export async function fillWithPointer(
  user: UserEvent,
  form: HTMLFormElement,
  name: string,
  value: HarnessAnswer
) {
  const control = fieldControl(form, name);
  if (control instanceof HTMLSelectElement) {
    await user.selectOptions(control, String(value));
  } else if (control instanceof HTMLInputElement && control.type === 'radio') {
    const radio = form.querySelector<HTMLInputElement>(
      `input[type="radio"][name="${name}"][value="${String(value)}"]`
    );
    if (!radio)
      throw new Error(`Field "${name}" has no choice "${String(value)}".`);
    await user.click(radio);
  } else if (
    control instanceof HTMLInputElement &&
    control.type === 'checkbox'
  ) {
    if (control.checked !== value) await user.click(control);
  } else {
    await user.clear(control);
    await user.type(control, String(value));
  }
}

/** Where a person is on screen, for messages. */
export function describeScreen(): string {
  const heading = document.querySelector('[data-pw-step-heading]');
  return (
    heading?.textContent ??
    screen.queryByRole('heading')?.textContent ??
    'nothing on screen'
  );
}

/** Waits for the wizard to leave a step, or fails with the problems it shows. */
export async function expectToLeaveStep(
  shown: WizardScreen,
  what: string
): Promise<void> {
  const before = shown.stepId;
  try {
    await waitFor(
      () => {
        const done = document.querySelector('[data-pw-wizard-done]');
        const form = document.querySelector<HTMLFormElement>(
          'form[data-pw-wizard-step]'
        );
        if (!done && form?.dataset.pwWizardStep === before)
          throw new Error(`Still on step "${before}".`);
      },
      { timeout: 5000 }
    );
  } catch {
    throw new Error(
      `${what} did not leave step "${before}": ${shownProblems(shown.form)}`
    );
  }
}

export interface DriveOptions {
  render: () => void;
  answers: HarnessAnswers;
  maxSteps: number;
  /** How the person moves on, for failure messages, such as "The blue button". */
  label: string;
  /** Answers one step and moves on. */
  act: (
    shown: WizardScreen,
    given: Record<string, HarnessAnswer>
  ) => Promise<void>;
}

/**
 * Drives a wizard step by step until its done view, and checks the review
 * came last and every given answer was used.
 */
export async function driveWizard(options: DriveOptions): Promise<string[]> {
  options.render();
  const visited: string[] = [];
  const used = new Set<string>();
  for (let count = 0; count <= options.maxSteps; count++) {
    const shown = await waitForWizard();
    if (shown === 'done') {
      expect(
        visited.at(-1),
        'the last step before the done view must be the review'
      ).toBe(REVIEW_STEP_ID);
      const unused = Object.keys(options.answers).filter(
        stepId => !used.has(stepId)
      );
      expect(
        unused,
        'answers were given for steps the wizard never showed'
      ).toEqual([]);
      return visited;
    }
    visited.push(shown.stepId);
    const given = options.answers[shown.stepId];
    if (given) used.add(shown.stepId);
    await options.act(shown, given ?? {});
    await expectToLeaveStep(shown, options.label);
  }
  throw new Error(
    `The wizard did not reach Publish within ${options.maxSteps} steps (visited ${visited.join(' > ')}).`
  );
}
