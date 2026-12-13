import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { createMockHelpAdapter } from '@/ui';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { createTranslator } from '@/i18n';
import {
  createMockWizardAdapters,
  createStaticCustomFieldsAdapter,
  Wizard,
  type WizardAdapters,
} from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import {
  createNewShiftScheduleWizard,
  nextWeekday,
  shiftDates,
  type ShiftScheduleAnswers,
} from './newShiftSchedule';
import {
  mockRequiredShiftFields,
  shiftScheduleMock,
} from './shiftScheduleMock';

// Monday, January 4, 2027
const today = () => new Date(2027, 0, 4);

function adapters(): WizardAdapters {
  return createMockWizardAdapters({
    customFields: createStaticCustomFieldsAdapter({
      PW_Shift__c: mockRequiredShiftFields,
    }),
  });
}

function renderDemo(
  options: {
    save?: (a: ShiftScheduleAnswers, dates: string[]) => Promise<string>;
    wizardAdapters?: WizardAdapters;
  } = {}
) {
  const definition = createNewShiftScheduleWizard({
    data: shiftScheduleMock,
    today,
    save: options.save,
  });
  return renderWithProviders(<Wizard definition={definition} />, {
    wizardAdapters: options.wizardAdapters ?? adapters(),
    helpAdapter: createMockHelpAdapter(),
  });
}

describe('New shift schedule demo wizard', () => {
  it('passes the blue-button test: required answers only, blue button only, reaches Publish', async () => {
    const save = vi.fn(async () => 'mock-1');
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => renderDemo({ save }),
      answers: { 'custom-fields': { Grant_Number__c: 'G-100' } },
    });
    expect(visited).toEqual([
      'program',
      'role',
      'repeat',
      'when-weekly',
      'weeks',
      'people',
      'where',
      'skip',
      'custom-fields',
      'review',
    ]);
    expect(save).toHaveBeenCalledTimes(1);
    const [answers, dates] = save.mock.calls[0] as unknown as [
      ShiftScheduleAnswers,
      string[],
    ];
    expect(answers).toMatchObject({
      program: 'prog-food',
      role: 'role-pack',
      repeat: 'weekly',
      weekday: '6',
      Grant_Number__c: 'G-100',
    });
    // 12 Saturdays from January 9, 2027; none is a holiday in the mock list.
    expect(dates).toHaveLength(12);
    expect(dates[0]).toBe('2027-01-09');
    expect(
      screen.getByRole('heading', { name: 'Done! It is live.' })
    ).toBeInTheDocument();
    expect(
      screen.getByText('12 shifts are ready for sign-ups.')
    ).toBeInTheDocument();
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => renderDemo(),
      answers: {
        repeat: { repeat: 'once' },
        'custom-fields': { Grant_Number__c: 'G-200' },
      },
    });
    expect(visited).toEqual([
      'program',
      'role',
      'repeat',
      'when-once',
      'people',
      'where',
      'custom-fields',
      'review',
    ]);
  });

  it('reads the answers back in plain sentences, with a preview', async () => {
    const user = userEvent.setup();
    renderDemo();
    for (let i = 0; i < 8; i++) {
      await user.click(await screen.findByRole('button', { name: 'Next' }));
    }
    await user.type(
      await screen.findByRole('textbox', { name: 'Grant number' }),
      'G-1'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText(
        /^12 Saturday shifts, 9:00\sAM to 12:00\sPM, starting January 9, 2027\.$/
      )
    ).toBeInTheDocument();
    expect(
      screen.getByText(
        '6 people each shift, at Main Street Pantry, 120 Main St.'
      )
    ).toBeInTheDocument();
    expect(
      screen.getByText('For Food Pantry: Pack food boxes.')
    ).toBeInTheDocument();
    expect(screen.getByText('We skip holidays.')).toBeInTheDocument();
    expect(screen.getByText('Grant number: G-1.')).toBeInTheDocument();
    expect(screen.getAllByRole('button', { name: 'Change' })).toHaveLength(5);
    expect(screen.getByText('and 9 more')).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('shows plain-language errors on the step', async () => {
    const user = userEvent.setup();
    renderDemo();
    await user.click(await screen.findByRole('button', { name: 'Next' }));
    await user.click(await screen.findByRole('button', { name: 'Next' }));
    await user.click(await screen.findByRole('button', { name: 'Next' }));
    const end = await screen.findByLabelText('Ends at');
    await user.clear(end);
    await user.type(end, '08:00');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText('This shift ends before it starts.')
    ).toBeInTheDocument();
    await waitFor(() => expect(end).toHaveFocus());
    expect(end).toHaveAttribute('aria-invalid', 'true');
  });
});

describe('shift dates', () => {
  it('counts weekly shifts and skips holidays when asked', () => {
    const answers: ShiftScheduleAnswers = {
      repeat: 'weekly',
      firstDay: '2026-12-19',
      weeks: '3',
      skipHolidays: true,
    };
    expect(shiftDates(answers, ['2026-12-26'])).toEqual([
      '2026-12-19',
      '2027-01-02',
    ]);
    expect(
      shiftDates({ ...answers, skipHolidays: false }, ['2026-12-26'])
    ).toHaveLength(3);
  });

  it('gives one date for a one-time shift, and none without answers', () => {
    expect(shiftDates({ repeat: 'once', date: '2027-02-01' }, [])).toEqual([
      '2027-02-01',
    ]);
    expect(shiftDates({ repeat: 'once' }, [])).toEqual([]);
    expect(shiftDates({ repeat: 'weekly' }, [])).toEqual([]);
  });

  it('finds the next given weekday after today', () => {
    expect(nextWeekday(new Date(2027, 0, 4), 6)).toBe('2027-01-09');
    expect(nextWeekday(new Date(2027, 0, 4), 1)).toBe('2027-01-11');
  });

  it('checks the first day falls on the chosen weekday', () => {
    const definition = createNewShiftScheduleWizard({
      data: shiftScheduleMock,
      today,
    });
    const weeks = definition.steps.find(step => step.id === 'weeks');
    const i18n = createTranslator('en', { strict: true });
    expect(
      weeks?.validate?.({ weekday: '6', firstDay: '2027-01-11' }, i18n)
    ).toEqual([
      {
        field: 'firstDay',
        key: 'common.demo.shift.weeks.wrongDay',
        params: { day: 'Saturday' },
      },
    ]);
    expect(
      weeks?.validate?.({ weekday: '6', firstDay: '2026-12-01' }, i18n)
    ).toEqual([{ field: 'firstDay', key: 'common.demo.shift.when.pastDate' }]);
    expect(
      weeks?.validate?.({ weekday: '6', firstDay: '2027-01-09' }, i18n)
    ).toEqual([]);
  });
});
