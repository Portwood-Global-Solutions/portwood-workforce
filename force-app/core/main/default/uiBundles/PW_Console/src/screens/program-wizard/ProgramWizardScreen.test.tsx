import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type ProgramView,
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
import { ProgramWizardScreen } from './ProgramWizardScreen';
import { ProgramsScreen, PROGRAMS_PAGE_SIZE } from './ProgramsScreen';
import {
  PROGRAM_WIZARD_ID,
  programPublishError,
  roleNames,
  toProgramDraft,
} from './programWizard';

const FOOD_ID = 'a0PPW0000000000001';

function program(overrides: Partial<ProgramView> = {}): ProgramView {
  return sample('ProgramView', overrides) as ProgramView;
}

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters(),
  route = '/programs/new'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => [program({ name: 'Garden Days' })],
      'ShiftGeneration.saveProgramDraft': ({ draft }) =>
        program({
          programId: draft.programId ?? FOOD_ID,
          name: draft.name,
          status: 'Draft',
          roleCount: draft.roles.length,
        }),
      'ShiftGeneration.publishProgram': ({ programId }) =>
        program({ programId, name: 'Food Rescue', status: 'Active' }),
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  const view = renderWithProviders(<ProgramWizardScreen client={client} />, {
    wizardAdapters,
    route,
  });
  return { transport, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

describe('New program wizard (SHF-004)', () => {
  it('passes the blue-button test and publishes through saveProgramDraft and publishProgram', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup().transport;
      },
      answers: { name: { name: 'Food Rescue' }, roles: { roles: 'Sorter' } },
    });
    expect(visited).toEqual(['name', 'where', 'roles', 'hours', 'review']);
    const [save] = calls(transport, 'ShiftGeneration.saveProgramDraft');
    expect(save?.input).toEqual({
      draft: {
        name: 'Food Rescue',
        hoursApprover: 'Org Default',
        roles: [
          {
            name: 'Sorter',
            visibility: 'Same as Program',
            requirementIds: [],
            skillIds: [],
          },
        ],
      },
    });
    expect(
      calls(transport, 'ShiftGeneration.publishProgram')[0]?.input
    ).toEqual({
      programId: FOOD_ID,
    });
    expect(
      screen.getByText('Food Rescue is ready. Now you can plan its shifts.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /Plan a schedule/ })
    ).toHaveAttribute('href', `/schedules/new?program=${FOOD_ID}`);
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers: { name: { name: 'Food Rescue' }, roles: { roles: 'Sorter' } },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('reads the name, roles, and hours back on the review step', async () => {
    const user = userEvent.setup();
    setup();
    await user.type(
      await screen.findByLabelText(en['programs.wizard.name.field']),
      'Food Rescue'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    // The Where step (SHF-010) is optional.
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    const roles = await screen.findByLabelText(
      en['programs.wizard.roles.field']
    );
    await user.type(roles, 'Sorter{Enter}Driver{Enter}sorter');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText('The program is called Food Rescue.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('It has 2 roles: Sorter and Driver.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('Hours are checked by: The usual setting.')
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('asks for a role on the Roles step and stays there', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    await user.type(
      await screen.findByLabelText(en['programs.wizard.name.field']),
      'Food Rescue'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    // The Where step (SHF-010) is optional.
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    await screen.findByLabelText(en['programs.wizard.roles.field']);
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['common.error.required'])
    ).toBeInTheDocument();
    expect(document.querySelector('[data-pw-wizard-step]')).toHaveAttribute(
      'data-pw-wizard-step',
      'roles'
    );
    expect(calls(transport, 'ShiftGeneration.publishProgram')).toHaveLength(0);
  });

  it('catches a blank name on the step', async () => {
    const user = userEvent.setup();
    setup();
    await screen.findByLabelText(en['programs.wizard.name.field']);
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['common.error.required'])
    ).toBeInTheDocument();
    expect(document.querySelector('[data-pw-wizard-step]')).toHaveAttribute(
      'data-pw-wizard-step',
      'name'
    );
  });

  it('catches a name another program has', async () => {
    const user = userEvent.setup();
    setup();
    await user.type(
      await screen.findByLabelText(en['programs.wizard.name.field']),
      'garden days'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['programs.wizard.name.taken'])
    ).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Shf_No_Roles', 'shiftGeneration.error.noRoles', 'roles'],
    ['PW_Error_Not_Found', 'shared.error.notFound', 'review'],
    ['PW_Error_Validation', 'shared.error.validation', 'name'],
  ] as const)(
    'shows %s from publishProgram in plain words and goes to the right step',
    async (labelKey, messageKey, stepId) => {
      const user = userEvent.setup();
      setup({ failures: { 'ShiftGeneration.publishProgram': labelKey } });
      await user.type(
        await screen.findByLabelText(en['programs.wizard.name.field']),
        'Food Rescue'
      );
      await user.click(screen.getByRole('button', { name: /Next/ }));
      // The Where step (SHF-010) is optional.
      await user.click(await screen.findByRole('button', { name: /Next/ }));
      await user.type(
        await screen.findByLabelText(en['programs.wizard.roles.field']),
        'Sorter'
      );
      await user.click(screen.getByRole('button', { name: /Next/ }));
      await user.click(await screen.findByRole('button', { name: /Next/ }));
      await user.click(await screen.findByRole('button', { name: /Publish/ }));
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
      await waitFor(() =>
        expect(document.querySelector('[data-pw-wizard-step]')).toHaveAttribute(
          'data-pw-wizard-step',
          stepId
        )
      );
    }
  );

  it('Stop saves the program as a Draft and keeps the wizard draft with its id; reopening resumes it', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const { transport, view } = setup({}, adapters);
    await user.type(
      await screen.findByLabelText(en['programs.wizard.name.field']),
      'Food Rescue'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    // The Where step (SHF-010) is optional.
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    await user.type(
      await screen.findByLabelText(en['programs.wizard.roles.field']),
      'Sorter'
    );
    expect(screen.getByRole('button', { name: /Back/ })).toHaveAttribute(
      'data-pw-action',
      'back'
    );
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    await waitFor(() =>
      expect(calls(transport, 'ShiftGeneration.saveProgramDraft')).toHaveLength(
        1
      )
    );
    expect(calls(transport, 'ShiftGeneration.publishProgram')).toHaveLength(0);
    const [saved] = await drafts.listDrafts(PROGRAM_WIZARD_ID);
    expect(saved).toMatchObject({
      stepId: 'roles',
      title: 'Food Rescue',
      answers: { name: 'Food Rescue', roles: 'Sorter', programId: FOOD_ID },
    });
    view.unmount();

    const reopened = setup(
      {},
      adapters,
      `/programs/new?draft=${saved?.draftId ?? ''}`
    );
    expect(
      await screen.findByLabelText<HTMLTextAreaElement>(
        en['programs.wizard.roles.field']
      )
    ).toHaveValue('Sorter');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    await user.click(await screen.findByRole('button', { name: /Publish/ }));
    await screen.findByText(
      'Food Rescue is ready. Now you can plan its shifts.'
    );
    // The same program is saved again and published, not a second one.
    const resave = calls(
      reopened.transport,
      'ShiftGeneration.saveProgramDraft'
    )[0];
    expect(resave?.input).toMatchObject({ draft: { programId: FOOD_ID } });
  });
});

describe('programPublishError', () => {
  it('reopens the step that fixes the error, and forgets a deleted program so the next try makes a new one', () => {
    const op = 'ShiftGeneration.publishProgram';
    expect(
      programPublishError(new PwApiError('PW_Error_Shf_No_Roles', op))
    ).toMatchObject({
      key: 'shiftGeneration.error.noRoles',
      stepId: 'roles',
      field: 'roles',
    });
    expect(
      programPublishError(new PwApiError('PW_Error_Not_Found', op))
    ).toEqual({
      key: 'shared.error.notFound',
      stepId: undefined,
      field: undefined,
      answers: { programId: undefined },
    });
    expect(programPublishError(new Error('down'))).toBeNull();
  });
});

describe('roleNames and toProgramDraft', () => {
  it('trims, drops blanks and repeats, and keeps the order', () => {
    expect(roleNames(' Sorter \n\nDriver\r\nsorter\n')).toEqual([
      'Sorter',
      'Driver',
    ]);
    expect(
      toProgramDraft({ name: ' X ', roles: 'A', hoursApprover: 'Shift Lead' })
    ).toMatchObject({
      name: 'X',
      hoursApprover: 'Shift Lead',
      roles: [{ name: 'A' }],
    });
  });
});

describe('Programs list (SHF-004)', () => {
  function renderList(rows: ProgramView[], options: MockTransportOptions = {}) {
    const transport = createMockTransport({
      ...options,
      handlers: { 'ShiftGeneration.listPrograms': () => rows },
    });
    renderWithProviders(
      <ProgramsScreen client={createConsoleClient(transport)} />,
      {
        route: '/programs',
      }
    );
    return transport;
  }

  it('shows 200 programs sorted by name, a page at a time, reachable by keyboard', async () => {
    const user = userEvent.setup();
    const rows = Array.from({ length: 200 }, (_, i) =>
      program({
        programId: `p${i}`,
        name: `Program ${String(200 - i).padStart(3, '0')}`,
      })
    );
    renderList(rows);
    const table = await screen.findByRole('table');
    const bodyRows = () => within(table).getAllByRole('row').slice(1);
    await waitFor(() => expect(bodyRows()).toHaveLength(PROGRAMS_PAGE_SIZE));
    expect(bodyRows()[0]).toHaveTextContent('Program 001');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const later = screen.getByRole('button', { name: /Later page/ });
    later.focus();
    for (let page = 2; page <= 8; page++) await user.keyboard('{Enter}');
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(bodyRows().at(-1)).toHaveTextContent('Program 200');
    expect(later).toBeDisabled();
    await expectNoAxeViolations();
  });

  it('shows the status in words and the New program button', async () => {
    renderList([program({ name: 'Food Rescue', status: 'Active' })]);
    expect(await screen.findByText('Food Rescue')).toBeInTheDocument();
    expect(screen.getByText('Active')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: /New program/ })).toHaveAttribute(
      'href',
      '/programs/new'
    );
  });

  it('says so when the list cannot load', async () => {
    renderList([], {
      failures: { 'ShiftGeneration.listPrograms': 'PW_Error_Unexpected' },
    });
    expect(
      await screen.findByText(en['common.table.error'])
    ).toBeInTheDocument();
  });
});
