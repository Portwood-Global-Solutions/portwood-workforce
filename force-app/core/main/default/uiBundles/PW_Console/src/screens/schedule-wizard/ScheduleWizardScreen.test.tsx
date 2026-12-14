import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type EventView,
  type ProgramView,
  type ShiftPreview,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  type WizardAdapters,
} from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { ScheduleWizardScreen } from './ScheduleWizardScreen';
import { PREVIEW_PAGE_SIZE } from './SchedulePreview';
import {
  firstPickedDay,
  SCHEDULE_WIZARD_ID,
  toPatternDraft,
  schedulePublishError,
  weeklyRule,
} from './scheduleWizard';

// Monday, January 4, 2027
const today = () => new Date(2027, 0, 4);
const FOOD = 'a0PPW0000000000001';
const SORTER = 'a0QPW0000000000001';
const DRIVER = 'a0QPW0000000000002';
const DRIVE = 'a0EPW0000000000001';

const programs: ProgramView[] = [
  sample('ProgramView', {
    programId: FOOD,
    name: 'Food Rescue',
    status: 'Active',
    roles: [
      {
        roleId: SORTER,
        name: 'Sorter',
        visibility: 'Same as Program',
        kind: 'Shift',
      },
      {
        roleId: DRIVER,
        name: 'Driver',
        visibility: 'Same as Program',
        kind: 'Shift',
      },
    ],
  }) as ProgramView,
  sample('ProgramView', {
    programId: 'a0PPW0000000000002',
    name: 'Garden Days',
    status: 'Active',
    roles: [
      {
        roleId: 'a0QPW0000000000009',
        name: 'Weeder',
        visibility: 'Public',
        kind: 'Shift',
      },
    ],
  }) as ProgramView,
  sample('ProgramView', {
    programId: 'a0PPW0000000000003',
    name: 'Empty',
    roles: [],
  }) as ProgramView,
];

const events: EventView[] = [
  sample('EventView', {
    eventId: DRIVE,
    name: 'Spring Food Drive',
    status: 'Published',
    startsAt: '2027-01-09T15:00:00.000Z',
  }) as EventView,
];

function saturdays(count: number, skipThird = false): ShiftPreview[] {
  return Array.from({ length: count }, (_, i) => ({
    startsAt: new Date(2027, 0, 9 + i * 7, 9).toISOString(),
    endsAt: new Date(2027, 0, 9 + i * 7, 12).toISOString(),
    capacity: 6,
    skipped: skipThird && i === 2,
    skipReason: skipThird && i === 2 ? 'Holiday' : undefined,
  }));
}

function setup(
  options: MockTransportOptions = {},
  route = '/schedules/new',
  wizardAdapters: WizardAdapters = createMockWizardAdapters()
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => programs,
      'EventRegistration.listEvents': () => events,
      'ShiftGeneration.previewPattern': ({ draft }) =>
        saturdays(draft.weeksAhead),
      'ShiftGeneration.publishPattern': ({ draft }) => ({
        patternId: 'a0SPW0000000000001',
        created: draft.weeksAhead,
        skipped: 0,
        firstShiftId: 'a0TPW0000000000001',
      }),
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <ScheduleWizardScreen
      client={createConsoleClient(transport)}
      today={today}
    />,
    { route, wizardAdapters }
  );
  return { transport, view };
}

const inputsOf = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key).map(call => call.input);

const answers = {
  program: { program: FOOD },
  role: { role: SORTER },
  days: { day6: true },
};

async function goToStep(
  user: ReturnType<typeof userEvent.setup>,
  stepId: string
) {
  for (let i = 0; i < 10; i++) {
    const form = await waitFor(() => {
      const found = document.querySelector<HTMLFormElement>(
        'form[data-pw-wizard-step][data-pw-state="ready"]'
      );
      if (!found) throw new Error('no step ready');
      return found;
    });
    if (form.dataset.pwWizardStep === stepId) return form;
    const step = form.dataset.pwWizardStep;
    if (step === 'program')
      await user.selectOptions(within(form).getByRole('combobox'), FOOD);
    if (step === 'role')
      await user.click(within(form).getByRole('radio', { name: /Sorter/ }));
    if (step === 'days')
      await user.click(
        within(form).getByRole('checkbox', { name: 'Saturday' })
      );
    await user.click(within(form).getByRole('button', { name: /Next/ }));
    await waitFor(() =>
      expect(
        form.dataset.pwWizardStep === step &&
          form.isConnected &&
          form.dataset.pwState === 'ready'
      ).toBe(false)
    );
  }
  throw new Error(`never reached ${stepId}`);
}

describe('Recurring schedule wizard (SHF-005)', () => {
  it('passes the blue-button test and publishes a weekly pattern through publishPattern', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup().transport;
      },
      answers,
    });
    expect(visited).toEqual([
      'program',
      'role',
      'event',
      'days',
      'times',
      'people',
      'dates',
      'review',
    ]);
    expect(inputsOf(transport, 'ShiftGeneration.publishPattern')).toEqual([
      {
        draft: {
          roleId: SORTER,
          rule: 'FREQ=WEEKLY;BYDAY=SA',
          startTime: '09:00',
          durationMinutes: 180,
          capacity: 6,
          startsOn: '2027-01-09',
          weeksAhead: 8,
          skipDates: [],
          visibility: 'Same as Role',
        },
      },
    ]);
    expect(
      screen.getByText('8 shifts are ready for sign-ups.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /See the calendar/ })
    ).toHaveAttribute('href', '/calendar');
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers,
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('offers only the roles of the picked program', async () => {
    const user = userEvent.setup();
    setup();
    const programStep = await goToStep(user, 'program');
    expect(
      within(programStep).queryByRole('option', { name: 'Empty' })
    ).toBeNull();
    const form = await goToStep(user, 'role');
    const roles = within(form)
      .getAllByRole('radio')
      .map(r => r.closest('label')?.textContent ?? '');
    expect(roles).toHaveLength(2);
    expect(roles.join(' ')).toMatch(/Sorter/);
    expect(roles.join(' ')).toMatch(/Driver/);
    expect(roles.join(' ')).not.toMatch(/Weeder/);
  });

  it('starts on the program in ?program= and puts the shifts on the picked event', async () => {
    const user = userEvent.setup();
    const { transport } = setup({}, `/schedules/new?program=${FOOD}`);
    const form = await goToStep(user, 'program');
    expect(within(form).getByRole('combobox')).toHaveValue(FOOD);
    const eventStep = await goToStep(user, 'event');
    await user.selectOptions(within(eventStep).getByRole('combobox'), DRIVE);
    await goToStep(user, 'review');
    expect(
      screen.getByText('They are for the event Spring Food Drive.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    await screen.findByText('8 shifts are ready for sign-ups.');
    expect(
      inputsOf(transport, 'ShiftGeneration.publishPattern')[0]
    ).toMatchObject({
      draft: { eventId: DRIVE },
    });
  });

  it('reads the schedule back and previews the dates, with skipped dates in words', async () => {
    const user = userEvent.setup();
    setup({
      handlers: { 'ShiftGeneration.previewPattern': () => saturdays(4, true) },
    });
    await goToStep(user, 'review');
    expect(
      screen.getByText(/Every Saturday, 9:00\sAM to 12:00\sPM, 6 people each\./)
    ).toBeInTheDocument();
    expect(screen.getByText('They are not for an event.')).toBeInTheDocument();
    expect(
      await screen.findByText('3 shifts will be made.')
    ).toBeInTheDocument();
    const list = screen.getByRole('list', {
      name: en['schedules.preview.title'],
    });
    expect(within(list).getAllByRole('listitem')).toHaveLength(4);
    expect(within(list).getAllByRole('listitem')[2]).toHaveTextContent(
      'Skipped: Holiday'
    );
    await expectNoAxeViolations();
  });

  it('shows a preview of 200 shifts ten at a time, in date order, by keyboard', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'ShiftGeneration.previewPattern': () => saturdays(200).reverse(),
      },
    });
    await goToStep(user, 'review');
    const list = await screen.findByRole('list', {
      name: en['schedules.preview.title'],
    });
    expect(within(list).getAllByRole('listitem')).toHaveLength(
      PREVIEW_PAGE_SIZE
    );
    expect(within(list).getAllByRole('listitem')[0]).toHaveTextContent(
      'January 9, 2027'
    );
    screen.getByRole('button', { name: /Later dates/ }).focus();
    for (let i = 1; i < 20; i++) await user.keyboard('{Enter}');
    expect(screen.getByText('Page 20 of 20')).toBeInTheDocument();
  });

  it('asks for a day on the Days step with the bad-rule words, and saves nothing', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    const form = await goToStep(user, 'role');
    await user.click(within(form).getByRole('radio', { name: /Sorter/ }));
    await user.click(within(form).getByRole('button', { name: /Next/ }));
    const eventStep = await goToStep(user, 'event');
    await user.click(within(eventStep).getByRole('button', { name: /Next/ }));
    const days = await waitFor(() => {
      const f = document.querySelector<HTMLFormElement>(
        'form[data-pw-wizard-step="days"][data-pw-state="ready"]'
      );
      if (!f) throw new Error('not on days');
      return f;
    });
    await user.click(within(days).getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['shiftGeneration.error.badRule'])
    ).toBeInTheDocument();
    expect(days.dataset.pwWizardStep).toBe('days');
    expect(inputsOf(transport, 'ShiftGeneration.publishPattern')).toHaveLength(
      0
    );
  });

  it('catches 0 people on the step', async () => {
    const user = userEvent.setup();
    setup();
    const form = await goToStep(user, 'people');
    const box = within(form).getByRole('textbox');
    await user.clear(box);
    await user.type(box, '0');
    await user.click(within(form).getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Shf_Too_Many_Shifts', 'shiftGeneration.error.tooManyShifts'],
    ['PW_Error_Shf_Bad_Rule', 'shiftGeneration.error.badRule'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows %s from previewPattern in plain words on the review step',
    async (label, key) => {
      const user = userEvent.setup();
      setup({ failures: { 'ShiftGeneration.previewPattern': label } });
      await goToStep(user, 'review');
      expect(await screen.findByText(en[key])).toBeInTheDocument();
    }
  );

  it.each([
    [
      'PW_Error_Shf_Too_Many_Shifts',
      'shiftGeneration.error.tooManyShifts',
      'dates',
    ],
    ['PW_Error_Shf_Bad_Rule', 'shiftGeneration.error.badRule', 'days'],
    ['PW_Error_Validation', 'shared.error.validation', 'people'],
  ] as const)(
    'a refused Publish (%s) says why and reopens the step to fix',
    async (label, key, stepId) => {
      const user = userEvent.setup();
      setup({ failures: { 'ShiftGeneration.publishPattern': label } });
      await goToStep(user, 'review');
      await user.click(screen.getByRole('button', { name: /Publish/ }));
      expect(await screen.findByText(en[key])).toBeInTheDocument();
      await waitFor(() =>
        expect(
          document.querySelector('form[data-pw-wizard-step]')
        ).toHaveAttribute('data-pw-wizard-step', stepId)
      );
    }
  );

  it('Stop keeps the answers in a wizard draft and saves no pattern; reopening resumes them', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const first = setup({}, '/schedules/new', adapters);
    const form = await goToStep(user, 'people');
    await user.click(within(form).getByRole('button', { name: /Stop/ }));
    await waitFor(async () =>
      expect(await drafts.listDrafts(SCHEDULE_WIZARD_ID)).toHaveLength(1)
    );
    const [saved] = await drafts.listDrafts(SCHEDULE_WIZARD_ID);
    expect(saved).toMatchObject({
      stepId: 'people',
      title: 'Sorter, Food Rescue',
      answers: {
        program: FOOD,
        role: SORTER,
        day6: true,
        start: '09:00',
        end: '12:00',
      },
    });
    expect(
      inputsOf(first.transport, 'ShiftGeneration.publishPattern')
    ).toHaveLength(0);
    first.view.unmount();

    setup({}, `/schedules/new?draft=${saved?.draftId ?? ''}`, adapters);
    const resumed = await goToStep(user, 'people');
    expect(within(resumed).getByRole('textbox')).toHaveValue('6');
    expect(
      within(resumed).getByRole('button', { name: /Back/ })
    ).toHaveAttribute('data-pw-action', 'back');
  });

  it('sends people to make a program first when none has a role', async () => {
    setup({
      handlers: {
        'ShiftGeneration.listPrograms': () => [programs[2] as ProgramView],
      },
    });
    expect(
      await screen.findByText(en['schedules.wizard.noPrograms'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /Start a new program/ })
    ).toHaveAttribute('href', '/programs/new');
  });
});

describe('schedulePublishError', () => {
  it('names the step and field that fix each publishPattern error, and keeps others on the review', () => {
    const op = 'ShiftGeneration.publishPattern';
    expect(
      schedulePublishError(new PwApiError('PW_Error_Shf_Too_Many_Shifts', op))
    ).toEqual({
      key: 'shiftGeneration.error.tooManyShifts',
      stepId: 'dates',
      field: 'weeks',
    });
    expect(
      schedulePublishError(new PwApiError('PW_Error_Not_Found', op))
    ).toEqual({ key: 'shared.error.notFound' });
    expect(schedulePublishError(new Error('down'))).toBeNull();
  });
});

describe('schedule helpers', () => {
  it('builds the weekly rule, the first day, and the draft', () => {
    expect(weeklyRule({ day1: true, day6: true, day0: true })).toBe(
      'FREQ=WEEKLY;BYDAY=MO,SA,SU'
    );
    expect(weeklyRule({})).toBe('');
    expect(firstPickedDay(today(), [1])).toBe('2027-01-04');
    expect(firstPickedDay(today(), [6])).toBe('2027-01-09');
    expect(
      toPatternDraft({
        role: SORTER,
        start: '18:30',
        end: '20:00',
        people: '3',
        weeks: '2',
        firstDay: '2027-01-04',
        event: '',
      })
    ).toMatchObject({
      durationMinutes: 90,
      capacity: 3,
      weeksAhead: 2,
      eventId: undefined,
    });
  });
});
