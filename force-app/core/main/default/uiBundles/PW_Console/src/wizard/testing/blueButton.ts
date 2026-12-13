import userEvent from '@testing-library/user-event';
import { driveWizard, fillWithPointer, type HarnessAnswers } from './harness';

export interface BlueButtonOptions {
  /** Renders the wizard on screen (inside the Console providers). */
  render: () => void;
  /** Only the required answers that no smart default fills, by step id. */
  answers?: HarnessAnswers;
  /** Stops a wizard that never ends; default 60 steps. */
  maxSteps?: number;
}

export interface BlueButtonResult {
  /** Step ids in the order they were shown, ending with "review". */
  visited: string[];
}

/**
 * The blue-button test every wizard gets: give the required answers only,
 * press only the blue button, and reach Publish. It fails if a step has more
 * or fewer than one blue and one red button, if the blue button does not move
 * on, or if the wizard never gets to the done view.
 */
export async function expectBlueButtonReachesPublish(
  options: BlueButtonOptions
): Promise<BlueButtonResult> {
  const user = userEvent.setup();
  const visited = await driveWizard({
    render: options.render,
    answers: options.answers ?? {},
    maxSteps: options.maxSteps ?? 60,
    label: 'The blue button',
    act: async (shown, given) => {
      for (const [name, value] of Object.entries(given)) {
        await fillWithPointer(user, shown.form, name, value);
      }
      await user.click(shown.go);
    },
  });
  return { visited };
}
