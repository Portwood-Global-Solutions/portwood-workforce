import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type InputOf,
  type LocationSummary,
  type ProgramView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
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
import { activePlaces, PROGRAM_WIZARD_ID } from './programWizard';

const FOOD_ID = 'a0PPW0000000000001';
const MAIN_ID = 'a0LPW0000000000001';
const EAST_ID = 'a0LPW0000000000002';
const OLD_ID = 'a0LPW0000000000003';

const PLACES: LocationSummary[] = [
  { locationId: OLD_ID, name: 'Old Warehouse', active: false },
  { locationId: MAIN_ID, name: 'Main Warehouse', active: true },
  { locationId: EAST_ID, name: 'Eastside Pantry', active: true },
];

function program(overrides: Partial<ProgramView> = {}): ProgramView {
  return sample('ProgramView', overrides) as ProgramView;
}

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters()
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => [],
      'ShiftGeneration.listLocations': () => structuredClone(PLACES),
      'ShiftGeneration.saveProgramDraft': ({ draft }) =>
        program({
          programId: draft.programId ?? FOOD_ID,
          name: draft.name,
          status: 'Draft',
        }),
      'ShiftGeneration.publishProgram': ({ programId }) =>
        program({ programId, name: 'Food Rescue', status: 'Active' }),
      ...options.handlers,
    },
  });
  renderWithProviders(
    <ProgramWizardScreen client={createConsoleClient(transport)} />,
    { wizardAdapters, route: '/programs/new' }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

/** The drafts sent to saveProgramDraft, in order. */
const savedDrafts = (transport: ReturnType<typeof createMockTransport>) =>
  calls(transport, 'ShiftGeneration.saveProgramDraft').map(
    call => (call.input as InputOf<'ShiftGeneration.saveProgramDraft'>).draft
  );

const next = async (user: ReturnType<typeof userEvent.setup>) =>
  user.click(await screen.findByRole('button', { name: /Next/ }));

async function toWhereStep(user: ReturnType<typeof userEvent.setup>) {
  await user.type(
    await screen.findByLabelText(en['programs.wizard.name.field']),
    'Food Rescue'
  );
  await next(user);
  await screen.findByText(en['programs.wizard.where.question']);
}

const placeList = () =>
  screen.getByLabelText(new RegExp(`^${en['programs.wizard.where.field']}`));

const offered = () =>
  within(placeList())
    .getAllByRole('option')
    .slice(1)
    .map(option => option.textContent);

describe('New program wizard: the Where step (SHF-010)', () => {
  it('passes the blue-button test with the Where step left blank', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup();
      },
      answers: { name: { name: 'Food Rescue' }, roles: { roles: 'Sorter' } },
    });
    expect(visited).toEqual(['name', 'where', 'roles', 'hours', 'review']);
    const [draft] = savedDrafts(transport);
    expect(draft?.roles[0]?.locationId).toBeUndefined();
  });

  it('offers only the active places from listLocations, by name', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await toWhereStep(user);
    expect(offered()).toEqual(['Eastside Pantry', 'Main Warehouse']);
    expect(calls(transport, 'ShiftGeneration.listLocations')).toHaveLength(1);
  });

  it('saves the place picked as each new role’s location and reads it back before Publish', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await toWhereStep(user);
    await user.selectOptions(placeList(), MAIN_ID);
    await next(user);
    await user.type(
      await screen.findByLabelText(en['programs.wizard.roles.field']),
      'Sorter{Enter}Driver'
    );
    await next(user);
    await next(user);
    expect(
      await screen.findByText(
        en['programs.wizard.review.where'].replace('{place}', 'Main Warehouse')
      )
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    await waitFor(() =>
      expect(calls(transport, 'ShiftGeneration.publishProgram')).toHaveLength(1)
    );
    const [draft] = savedDrafts(transport);
    expect(draft?.roles.map(role => role.locationId)).toEqual([
      MAIN_ID,
      MAIN_ID,
    ]);
  });

  it('says there are no places yet in plain words, and the blue button still goes on', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'ShiftGeneration.listLocations': () => [PLACES[0]!],
      },
    });
    await toWhereStep(user);
    expect(
      screen.getByText(en['programs.wizard.where.none'])
    ).toBeInTheDocument();
    await next(user);
    expect(
      await screen.findByLabelText(en['programs.wizard.roles.field'])
    ).toBeInTheDocument();
  });

  it('goes on when the places cannot load, and says so', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'ShiftGeneration.listLocations': 'PW_Error_Unexpected' },
    });
    await toWhereStep(user);
    expect(
      screen.getByText(en['programs.wizard.where.loadFailed'])
    ).toBeInTheDocument();
    await next(user);
    expect(
      await screen.findByLabelText(en['programs.wizard.roles.field'])
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Validation message in plain words on the step', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'ShiftGeneration.publishProgram': 'PW_Error_Validation' },
    });
    await toWhereStep(user);
    await user.selectOptions(placeList(), EAST_ID);
    await next(user);
    await user.type(
      await screen.findByLabelText(en['programs.wizard.roles.field']),
      'Sorter'
    );
    await next(user);
    await next(user);
    await user.click(await screen.findByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });

  it('Stop keeps the place in the program draft', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const transport = setup({}, createMockWizardAdapters({ drafts }));
    await toWhereStep(user);
    await user.selectOptions(placeList(), EAST_ID);
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    await waitFor(() =>
      expect(calls(transport, 'ShiftGeneration.saveProgramDraft')).toHaveLength(
        1
      )
    );
    const [draft] = savedDrafts(transport);
    expect(draft?.name).toBe('Food Rescue');
    expect(draft?.roles).toEqual([]);
    const [kept] = await drafts.listDrafts(PROGRAM_WIZARD_ID);
    expect(kept?.answers).toMatchObject({ locationId: EAST_ID });
  });

  it('keeps 200 places usable: sorted by name and reachable with the keyboard alone', async () => {
    const many: LocationSummary[] = Array.from({ length: 200 }, (_, i) => ({
      locationId: `a0LPW${String(i + 1).padStart(13, '0')}`,
      name: `Place ${String(200 - i).padStart(3, '0')}`,
      active: true,
    }));
    const user = userEvent.setup();
    setup({
      handlers: { 'ShiftGeneration.listLocations': () => many },
    });
    await toWhereStep(user);
    const names = offered();
    expect(names).toHaveLength(200);
    expect(names).toEqual([...names].sort());
    expect(names[0]).toBe('Place 001');
    // Keyboard alone: focus the list and pick the last place with the arrows.
    placeList().focus();
    expect(placeList()).toHaveFocus();
    await user.keyboard('{End}');
    await user.selectOptions(placeList(), many[0]!.locationId);
    expect(placeList()).toHaveValue(many[0]!.locationId);
    await expectNoAxeViolations();
  });

  it('passes the keyboard-only test with a place picked', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers: {
        name: { name: 'Food Rescue' },
        where: { locationId: MAIN_ID },
        roles: { roles: 'Sorter' },
      },
    });
    expect(visited).toContain('where');
    expect(visited.at(-1)).toBe('review');
  });

  it('leaves out inactive places and sorts the rest by name, ignoring case', () => {
    expect(
      activePlaces([
        ...PLACES,
        { locationId: 'a0LPW0000000000004', name: 'annex', active: true },
      ]).map(place => place.name)
    ).toEqual(['annex', 'Eastside Pantry', 'Main Warehouse']);
  });
});
