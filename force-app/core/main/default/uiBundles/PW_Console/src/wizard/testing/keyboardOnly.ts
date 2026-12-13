import { waitFor } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { expect } from 'vitest';
import {
  driveWizard,
  fieldControl,
  type HarnessAnswer,
  type HarnessAnswers,
} from './harness';

export interface KeyboardOnlyOptions {
  render: () => void;
  /** Only the required answers that no smart default fills, by step id. */
  answers?: HarnessAnswers;
  maxSteps?: number;
  /** Most Tab presses to reach one control; default 40. */
  maxTabs?: number;
}

/**
 * The keyboard-only test: reach every control with Tab, answer with the
 * keyboard, press Enter on the blue button, and get to Publish. On each step
 * focus must start on the question heading.
 */
export async function expectKeyboardOnlyReachesPublish(
  options: KeyboardOnlyOptions
): Promise<{ visited: string[] }> {
  const user = userEvent.setup();
  const maxTabs = options.maxTabs ?? 40;
  const visited = await driveWizard({
    render: options.render,
    answers: options.answers ?? {},
    maxSteps: options.maxSteps ?? 60,
    label: 'Enter on the blue button',
    act: async (shown, given) => {
      await waitFor(() =>
        expect(
          document.activeElement,
          `focus must start on the question for step "${shown.stepId}"`
        ).toBe(shown.heading)
      );
      for (const [name, value] of Object.entries(given)) {
        const control = fieldControl(shown.form, name);
        await tabTo(
          user,
          control,
          maxTabs,
          `field "${name}" on step "${shown.stepId}"`
        );
        await answerWithKeyboard(user, shown.form, name, control, value);
      }
      await tabTo(
        user,
        shown.go,
        maxTabs,
        `the blue button on step "${shown.stepId}"`
      );
      await user.keyboard('{Enter}');
    },
  });
  await waitFor(() =>
    expect(
      document.activeElement?.closest('[data-pw-wizard-done]')
    ).not.toBeNull()
  );
  return { visited };
}

/** Presses Tab until the element has focus (radio groups take one Tab stop). */
async function tabTo(
  user: UserEvent,
  target: HTMLElement,
  maxTabs: number,
  what: string
) {
  for (let presses = 0; presses < maxTabs; presses++) {
    if (sameStop(document.activeElement, target)) return;
    await user.tab();
  }
  if (!sameStop(document.activeElement, target)) {
    throw new Error(`Tab never reached ${what}.`);
  }
}

function sameStop(active: Element | null, target: HTMLElement): boolean {
  if (active === target) return true;
  return (
    active instanceof HTMLInputElement &&
    target instanceof HTMLInputElement &&
    active.type === 'radio' &&
    target.type === 'radio' &&
    active.name === target.name
  );
}

async function answerWithKeyboard(
  user: UserEvent,
  form: HTMLFormElement,
  name: string,
  control: HTMLElement,
  value: HarnessAnswer
) {
  if (control instanceof HTMLInputElement && control.type === 'radio') {
    const radios = Array.from(
      form.querySelectorAll<HTMLInputElement>(
        `input[type="radio"][name="${name}"]`
      )
    );
    for (let presses = 0; presses <= radios.length; presses++) {
      const focused = document.activeElement;
      if (
        focused instanceof HTMLInputElement &&
        focused.value === String(value) &&
        focused.checked
      )
        return;
      await user.keyboard('{ArrowDown}');
    }
    throw new Error(`Arrow keys never chose "${String(value)}" for "${name}".`);
  }
  if (control instanceof HTMLInputElement && control.type === 'checkbox') {
    if (control.checked !== value) await user.keyboard(' ');
    return;
  }
  if (control instanceof HTMLSelectElement) {
    // Browsers open a native select from the keyboard; jsdom cannot show the
    // list, so the harness checks the select is reachable and sets the choice.
    await user.selectOptions(control, String(value));
    return;
  }
  await user.keyboard('{Control>}a{/Control}{Backspace}');
  if (
    control instanceof HTMLInputElement ||
    control instanceof HTMLTextAreaElement
  ) {
    if (control.value !== '') await user.clear(control);
  }
  await user.keyboard(String(value));
}
