import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type ChapterView,
  type PersonSummary,
  type ProgramView,
  type StaffUserView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en, keyByCustomLabel } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { createMockWizardAdapters } from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { ChaptersScreen, CHAPTERS_PAGE_SIZE } from './ChaptersScreen';
import { ChapterWizardScreen } from './ChapterWizardScreen';
import {
  ChapterSavedError,
  chapterPublishError,
  toChapterDraft,
} from './chapterWizard';

const CHAPTER_ID = 'a0PPW0000000000001';
const CASEY = '005PW0000000000001';
const TUTORING = 'a0QPW0000000000001';
const FOOD_BANK = 'a0QPW0000000000002';
const PERSON = '003PW0000000000001';
const STEPS = ['name', 'region', 'lead', 'programs', 'review'];

type Transport = ReturnType<typeof createMockTransport>;

const errorText = (label: string) => {
  const key = keyByCustomLabel[label];
  if (!key) throw new Error(`No message for ${label}`);
  return en[key];
};

function chapter(overrides: Partial<ChapterView> = {}): ChapterView {
  return sample('ChapterView', {
    chapterId: CHAPTER_ID,
    name: 'River City Chapter',
    region: 'Downtown',
    coordinatorName: 'Casey Nguyen',
    volunteers: 3,
    programs: 2,
    hoursThisYear: 120,
    fillRate: 0.8,
    ...overrides,
  }) as ChapterView;
}

function program(programId: string, name: string): ProgramView {
  return sample('ProgramView', {
    programId,
    name,
    status: 'Active',
  }) as ProgramView;
}

const PROGRAMS = [
  program(TUTORING, 'Youth Tutoring'),
  program(FOOD_BANK, 'Food Bank'),
  program('a0QPW0000000000003', 'Old Program'),
].map((p, i) => (i === 2 ? { ...p, status: 'Closed' as const } : p));

const STAFF: StaffUserView[] = [
  {
    userId: CASEY,
    name: 'Casey Nguyen',
    email: 'casey@example.org',
    groups: ['PW_Chapter_Coordinator'],
  },
  {
    userId: '005PW0000000000002',
    name: 'Avery Lee',
    email: 'avery@example.org',
    groups: [],
  },
];

const PERSON_ROW = sample('PersonSummary', {
  contactId: PERSON,
  name: 'Jordan Park',
  chapterName: 'North Chapter',
}) as PersonSummary;

function transportWith(options: MockTransportOptions = {}) {
  return createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => PROGRAMS,
      'Setup.listStaffUsers': () => STAFF,
      'Chapters.saveChapter': ({ draft }) =>
        chapter({ name: draft.name, programs: 0, volunteers: 0 }),
      'Chapters.assignToChapter': ({ request }) =>
        request.recordIds.map(recordId => ({ recordId, success: true })),
      'Chapters.listChapters': () => [chapter()],
      'People.listPeople': () => ({
        people: [PERSON_ROW],
        pageNumber: 1,
        hasMore: false,
      }),
      ...options.handlers,
    },
  });
}

function setupWizard(options: MockTransportOptions = {}) {
  const transport = transportWith(options);
  const view = renderWithProviders(
    <ChapterWizardScreen client={createConsoleClient(transport)} />,
    { route: '/chapters/new', wizardAdapters: createMockWizardAdapters() }
  );
  return { transport, view };
}

function setupList(options: MockTransportOptions = {}) {
  const transport = transportWith(options);
  const view = renderWithProviders(
    <ChaptersScreen
      client={createConsoleClient(transport)}
      today={() => new Date(2027, 2, 6)}
    />,
    { route: '/chapters' }
  );
  return { transport, view };
}

const calls = (transport: Transport, key: string) =>
  transport.calls.filter(call => call.key === key);

const shownStep = () =>
  document
    .querySelector('[data-pw-wizard-step]')
    ?.getAttribute('data-pw-wizard-step') ?? '';

async function onStep(stepId: string) {
  await waitFor(() => expect(shownStep()).toBe(stepId));
}

/** Presses Next until the wizard shows the given step. */
async function nextTo(
  user: ReturnType<typeof userEvent.setup>,
  stepId: string
) {
  await waitFor(() => expect(shownStep()).not.toBe(''));
  while (STEPS.indexOf(shownStep()) < STEPS.indexOf(stepId)) {
    const at = STEPS.indexOf(shownStep());
    await user.click(screen.getByRole('button', { name: /^Next$/ }));
    await onStep(STEPS[at + 1] ?? '');
  }
}

async function publishRiverCity(
  user: ReturnType<typeof userEvent.setup>,
  pick: { lead?: boolean; programs?: string[] } = {}
) {
  await user.type(
    await screen.findByLabelText(/Chapter name/),
    'River City Chapter'
  );
  await nextTo(user, 'lead');
  if (pick.lead) {
    await user.selectOptions(screen.getByLabelText(/Chapter lead/), CASEY);
  }
  await nextTo(user, 'programs');
  for (const name of pick.programs ?? []) {
    await user.click(screen.getByLabelText(new RegExp(name)));
  }
  await nextTo(user, 'review');
  await user.click(screen.getByRole('button', { name: /Publish/ }));
}

describe('New chapter wizard (CHP-002)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    renderWithProviders(
      <ChapterWizardScreen
        client={createConsoleClient(createMockTransport())}
      />,
      { route: '/chapters/new', wizardAdapters: createMockWizardAdapters() }
    );
    expect(
      await screen.findByText(en['chapters.name.question'])
    ).toBeInTheDocument();
  });

  it('passes the blue-button test and calls Chapters.saveChapter only', async () => {
    let transport!: Transport;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setupWizard().transport;
      },
      answers: { name: { name: 'River City Chapter' } },
    });
    expect(visited).toEqual(STEPS);
    expect(calls(transport, 'Chapters.saveChapter')[0]?.input).toEqual({
      draft: {
        chapterId: null,
        name: 'River City Chapter',
        region: null,
        coordinatorUserId: null,
      },
    });
    expect(calls(transport, 'Chapters.assignToChapter')).toHaveLength(0);
    expect(
      screen.getByText('River City Chapter is ready.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /See all chapters/ })
    ).toHaveAttribute('href', '/chapters');
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setupWizard(),
      answers: { name: { name: 'River City Chapter' } },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('adds a chapter with Casey as lead and moves both programs in through assignToChapter', async () => {
    const user = userEvent.setup();
    const { transport } = setupWizard();
    await user.type(
      await screen.findByLabelText(/Chapter name/),
      'River City Chapter'
    );
    await nextTo(user, 'lead');
    await user.selectOptions(screen.getByLabelText(/Chapter lead/), CASEY);
    await nextTo(user, 'programs');
    expect(screen.queryByLabelText(/Old Program/)).toBeNull();
    await user.click(screen.getByLabelText(/Youth Tutoring/));
    await user.click(screen.getByLabelText(/Food Bank/));
    await nextTo(user, 'review');
    expect(
      screen.getByText('Casey Nguyen leads it and sees only this chapter.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('2 programs move in: Food Bank and Youth Tutoring.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText(
        'River City Chapter is ready, and 2 programs moved in.'
      )
    ).toBeInTheDocument();
    expect(calls(transport, 'Chapters.saveChapter')[0]?.input).toEqual({
      draft: {
        chapterId: null,
        name: 'River City Chapter',
        region: null,
        coordinatorUserId: CASEY,
      },
    });
    expect(calls(transport, 'Chapters.assignToChapter')[0]?.input).toEqual({
      request: { chapterId: CHAPTER_ID, recordIds: [FOOD_BANK, TUTORING] },
    });
  });

  it('says how many programs could not move', async () => {
    const user = userEvent.setup();
    setupWizard({
      handlers: {
        'Chapters.assignToChapter': () => [
          { recordId: FOOD_BANK, success: true },
          {
            recordId: TUTORING,
            success: false,
            errorKey: 'PW_Error_Not_Found',
          },
        ],
      },
    });
    await publishRiverCity(user, { programs: ['Youth Tutoring', 'Food Bank'] });
    expect(
      await screen.findByText(
        'River City Chapter is ready, but 1 program could not move. Try it again from Chapters.'
      )
    ).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Validation', 'Chapters.saveChapter', 'name'],
    ['PW_Error_Chp_Not_Coordinator_User', 'Chapters.saveChapter', 'lead'],
    ['PW_Error_Too_Many', 'Chapters.assignToChapter', 'programs'],
    ['PW_Error_Chp_Wrong_Object', 'Chapters.assignToChapter', 'programs'],
  ])(
    'shows the %s message in plain words on the %s step',
    async (label, op, step) => {
      const user = userEvent.setup();
      setupWizard({ failures: { [op]: label } });
      await publishRiverCity(user, { lead: true, programs: ['Food Bank'] });
      await onStep(step);
      expect(await screen.findByText(errorText(label))).toBeInTheDocument();
    }
  );

  it('saves the same chapter again after its programs failed to move', async () => {
    const user = userEvent.setup();
    let failOnce = true;
    const { transport } = setupWizard({
      handlers: {
        'Chapters.assignToChapter': ({ request }) => {
          if (failOnce) {
            failOnce = false;
            throw new PwApiError(
              'PW_Error_Too_Many',
              'Chapters.assignToChapter'
            );
          }
          return request.recordIds.map(recordId => ({
            recordId,
            success: true,
          }));
        },
      },
    });
    await publishRiverCity(user, { programs: ['Food Bank'] });
    await onStep('programs');
    await nextTo(user, 'review');
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText(
        'River City Chapter is ready, and 1 program moved in.'
      )
    ).toBeInTheDocument();
    const saves = calls(transport, 'Chapters.saveChapter');
    expect(saves).toHaveLength(2);
    expect(saves[1]?.input).toMatchObject({ draft: { chapterId: CHAPTER_ID } });
  });

  it('turns answers into a ChapterDraft and errors into steps', () => {
    expect(
      toChapterDraft({ name: ' North ', region: ' ', coordinatorUserId: '' })
    ).toEqual({
      chapterId: null,
      name: 'North',
      region: null,
      coordinatorUserId: null,
    });
    expect(chapterPublishError(new Error('boom'))).toBeNull();
    expect(
      chapterPublishError(new ChapterSavedError(CHAPTER_ID, new Error('boom')))
    ).toEqual({
      key: 'common.error.generic',
      answers: { chapterId: CHAPTER_ID },
    });
    expect(
      chapterPublishError(
        new PwApiError('PW_Error_Feature_Off', 'Chapters.saveChapter')
      )
    ).toEqual({ key: keyByCustomLabel['PW_Error_Feature_Off'] });
  });
});

describe('Chapters list (CHP-002)', () => {
  it('calls Chapters.listChapters for this year and shows its answer', async () => {
    const { transport, view } = setupList();
    const row = (await screen.findByText('River City Chapter')).closest('tr');
    expect(row).not.toBeNull();
    const cells = within(row as HTMLElement);
    expect(cells.getByText('Casey Nguyen')).toBeInTheDocument();
    expect(cells.getByText('80%')).toBeInTheDocument();
    expect(calls(transport, 'Chapters.listChapters')[0]?.input).toEqual({
      range: { startDate: '2027-01-01', endDate: '2027-12-31' },
    });
    expect(screen.getByRole('link', { name: /New chapter/ })).toHaveAttribute(
      'href',
      '/chapters/new'
    );
    await expectNoAxeViolations(view.container);
  });

  it('renders from the generated fixtures on the mock transport', async () => {
    renderWithProviders(
      <ChaptersScreen client={createConsoleClient(createMockTransport())} />,
      { route: '/chapters' }
    );
    expect(await screen.findByText('Sample name')).toBeInTheDocument();
  });

  it('keeps 200 chapters usable: paged, sorted, and reachable by keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      chapter({
        chapterId: `a0PPW${String(i).padStart(13, '0')}`,
        name: `Chapter ${String(200 - i).padStart(3, '0')}`,
        volunteers: i,
      })
    );
    setupList({ handlers: { 'Chapters.listChapters': () => many } });
    expect(await screen.findByText('Chapter 001')).toBeInTheDocument();
    expect(screen.getAllByRole('row')).toHaveLength(CHAPTERS_PAGE_SIZE + 1);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    screen.getByRole('button', { name: /Next page/ }).focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Chapter 026')).toBeInTheDocument();
    await user.selectOptions(screen.getByLabelText(/Sort by/), 'volunteers');
    expect(await screen.findByText('Page 1 of 8')).toBeInTheDocument();
    const first = screen.getAllByRole('row')[1] as HTMLElement;
    expect(within(first).getByText('Chapter 001')).toBeInTheDocument();
  });

  it('shows PW_Error_Feature_Off in plain words when chapters are off', async () => {
    setupList({
      failures: { 'Chapters.listChapters': 'PW_Error_Feature_Off' },
    });
    expect(
      await screen.findByText(errorText('PW_Error_Feature_Off'))
    ).toBeInTheDocument();
  });

  it('says chapters are turned off, with a link to Settings and no Try again', async () => {
    const { transport, view } = setupList({
      failures: { 'Chapters.listChapters': 'PW_Error_Feature_Off' },
    });
    const title = await screen.findByText('Chapters are turned off');
    const notice = title.closest('[role="status"]');
    expect(notice).not.toBeNull();
    expect(
      within(notice as HTMLElement).getByRole('link', {
        name: /Open Settings/,
      })
    ).toHaveAttribute('href', '/settings');
    expect(screen.queryByRole('button', { name: /Try again/ })).toBeNull();
    expect(screen.queryByRole('table')).toBeNull();
    expect(screen.queryByRole('link', { name: /New chapter/ })).toBeNull();
    expect(calls(transport, 'Chapters.listChapters')).toHaveLength(1);
    await expectNoAxeViolations(view.container);
  });

  it('still offers Try again when the list fails for another reason', async () => {
    setupList({
      failures: { 'Chapters.listChapters': 'PW_Error_Validation' },
    });
    expect(
      await screen.findByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
    expect(screen.queryByText('Chapters are turned off')).toBeNull();
  });

  it('moves a program and a person in through assignToChapter and shows its answer', async () => {
    const user = userEvent.setup();
    const { transport } = setupList();
    await user.click(
      await screen.findByRole('button', {
        name: /Move into River City Chapter/,
      })
    );
    const dialog = await screen.findByRole('dialog');
    const box = within(dialog);
    await user.click(await box.findByLabelText('Youth Tutoring'));
    expect(box.queryByLabelText('Old Program')).toBeNull();
    await user.type(box.getByLabelText(/Find people/), 'j');
    await user.click(box.getByRole('button', { name: /^Find$/ }));
    expect(
      await box.findByText('Type at least 2 letters.')
    ).toBeInTheDocument();
    await user.type(box.getByLabelText(/Find people/), 'or');
    await user.click(box.getByRole('button', { name: /^Find$/ }));
    await user.click(await box.findByLabelText('Jordan Park'));
    expect(box.getByText('Now in North Chapter')).toBeInTheDocument();
    expect(box.getByText('2 picked')).toBeInTheDocument();
    await user.click(box.getByRole('button', { name: /Move them/ }));
    expect(
      await box.findByText('2 moved into River City Chapter.')
    ).toBeInTheDocument();
    expect(calls(transport, 'People.listPeople')[0]?.input).toEqual({
      query: { text: 'jor', pageSize: 25 },
    });
    expect(calls(transport, 'Chapters.assignToChapter')[0]?.input).toEqual({
      request: { chapterId: CHAPTER_ID, recordIds: [TUTORING, PERSON] },
    });
    await waitFor(() =>
      expect(calls(transport, 'Chapters.listChapters')).toHaveLength(2)
    );
  });

  it('lists what could not move, and shows a refused move in plain words', async () => {
    const user = userEvent.setup();
    let refuse = false;
    setupList({
      handlers: {
        'Chapters.assignToChapter': () => {
          if (refuse) {
            throw new PwApiError(
              'PW_Error_Too_Many',
              'Chapters.assignToChapter'
            );
          }
          return [
            {
              recordId: TUTORING,
              success: false,
              errorKey: 'PW_Error_Chp_Wrong_Object',
            },
          ];
        },
      },
    });
    await user.click(
      await screen.findByRole('button', {
        name: /Move into River City Chapter/,
      })
    );
    const box = within(await screen.findByRole('dialog'));
    await user.click(await box.findByLabelText('Youth Tutoring'));
    await user.click(box.getByRole('button', { name: /Move them/ }));
    expect(await box.findByText('1 could not move.')).toBeInTheDocument();
    expect(
      box.getByText(`Youth Tutoring: ${errorText('PW_Error_Chp_Wrong_Object')}`)
    ).toBeInTheDocument();
    refuse = true;
    await user.click(box.getByLabelText('Youth Tutoring'));
    await user.click(box.getByRole('button', { name: /Move them/ }));
    expect(
      await box.findByText(errorText('PW_Error_Too_Many'))
    ).toBeInTheDocument();
  });
});
