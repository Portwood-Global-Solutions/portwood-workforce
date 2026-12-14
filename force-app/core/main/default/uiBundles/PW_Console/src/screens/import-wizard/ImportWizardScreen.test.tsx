import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type ImportPreview,
  type ImportRunResult,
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
import { expectKeyboardOnlyReachesPublish } from '@/wizard/testing';
import { driveWizard, fillWithPointer } from '@/wizard/testing/harness';
import { ImportWizardScreen } from './ImportWizardScreen';
import {
  IMPORT_WIZARD_ID,
  checkMatch,
  importDraftAdapter,
  importError,
  toMapping,
} from './importWizard';

const BATCH_ID = 'a0PPW0000000000301';
const CSV = 'First Name,Last Name,Email Address\nAva,Reed,ava@example.org\n';

const preview = sample('ImportPreview', {
  batchId: BATCH_ID,
  kind: 'Volunteers',
  status: 'Draft',
  rowCount: 25,
  likelyDuplicates: 1,
  columns: [
    { column: 'First Name', targetField: 'FirstName', sampleValues: ['Ava'] },
    { column: 'Last Name', targetField: 'LastName', sampleValues: ['Reed'] },
    {
      column: 'Email Address',
      targetField: 'Email',
      sampleValues: ['ava@example.org'],
    },
  ],
  issues: [
    {
      rowNumber: 4,
      column: 'Email Address',
      messageKey: 'PW_Error_Email_Format',
    },
    {
      rowNumber: 9,
      column: 'Email Address',
      messageKey: 'PW_Error_Email_Format',
    },
  ],
}) as ImportPreview;

function run(overrides: Partial<ImportRunResult>): ImportRunResult {
  return sample('ImportRunResult', {
    batchId: BATCH_ID,
    created: 0,
    updated: 0,
    skipped: 0,
    failed: 0,
    ...overrides,
  }) as ImportRunResult;
}

function csvFile(): File {
  return new File([CSV], 'people.csv', { type: 'text/csv' });
}

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters(),
  route = '/import'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Import.stageFile': () => preview,
      'Import.saveMapping': () => ({ ...preview, status: 'Mapped' }),
      'Import.runTrial': () => run({ status: 'Checked', created: 10 }),
      'Import.runImport': () => run({ status: 'Importing', created: 10 }),
      'Import.undoImport': () =>
        run({ status: 'Undone', created: 24, updated: 1 }),
      ...options.handlers,
    },
  });
  renderWithProviders(
    <ImportWizardScreen client={createConsoleClient(transport)} />,
    { wizardAdapters, route }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const blue = (name: string) => screen.getByRole('button', { name });

/** Picks the file on the file step and goes on with the blue button. */
async function throughFile(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await screen.findByRole('button', { name: en['common.action.next'] })
  );
  const input = await screen.findByLabelText(
    new RegExp(en['importWizard.file.field'])
  );
  await user.upload(input, csvFile());
  await user.click(blue(en['common.action.next']));
  await screen.findByRole('table', { name: en['importWizard.match.caption'] });
}

/** Goes from the Columns step to the review with the blue button. */
async function toReview(user: ReturnType<typeof userEvent.setup>) {
  await user.click(blue(en['common.action.next']));
  await screen.findByRole('heading', {
    name: en['importWizard.dupes.question'],
  });
  await user.click(blue(en['common.action.next']));
  await screen.findByText(/First 10 rows: 10 added/);
  await user.click(blue(en['common.action.next']));
  await screen.findByRole('button', { name: en['common.action.publish'] });
}

describe('Import wizard (MIG-003)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    renderWithProviders(
      <ImportWizardScreen
        client={createConsoleClient(createMockTransport())}
      />,
      { route: '/import' }
    );
    expect(
      await screen.findByRole('heading', {
        name: en['importWizard.kind.question'],
      })
    ).toBeInTheDocument();
    expect(screen.getByRole('radio', { name: /People/ })).toBeChecked();
  });

  it('passes the blue-button test: stages the file, saves the matches, runs the trial, and imports the rest', async () => {
    const user = userEvent.setup();
    let transport!: ReturnType<typeof createMockTransport>;
    const visited = await driveWizard({
      render: () => {
        transport = setup();
      },
      answers: { file: { file: 'people.csv' } },
      maxSteps: 20,
      label: 'The blue button',
      act: async (shown, given) => {
        for (const [name, value] of Object.entries(given)) {
          if (name === 'file') {
            const input =
              shown.form.querySelector<HTMLInputElement>('input[type="file"]');
            if (input) await user.upload(input, csvFile());
          } else await fillWithPointer(user, shown.form, name, value);
        }
        await user.click(shown.go);
      },
    });
    expect(visited).toEqual([
      'kind',
      'file',
      'match',
      'dupes',
      'trial',
      'review',
    ]);
    const [stageCall] = calls(transport, 'Import.stageFile');
    expect(stageCall?.input).toEqual({
      upload: {
        kind: 'Volunteers',
        file: { fileName: 'people.csv', fileBase64: btoa(CSV) },
      },
    });
    expect(calls(transport, 'Import.saveMapping')[0]?.input).toEqual({
      mapping: {
        batchId: BATCH_ID,
        columns: preview.columns,
        duplicateAction: 'Update Existing',
      },
    });
    expect(calls(transport, 'Import.runTrial')[0]?.input).toEqual({
      batchId: BATCH_ID,
    });
    expect(calls(transport, 'Import.runImport')[0]?.input).toEqual({
      batchId: BATCH_ID,
    });
    expect(
      screen.getByText('The rest is importing now. 10 added so far.')
    ).toBeInTheDocument();
  });

  it('passes the keyboard-only test from a staged draft', async () => {
    const drafts = createMemoryDraftAdapter();
    const { draftId } = await drafts.saveDraft({
      wizardId: IMPORT_WIZARD_ID,
      stepId: 'kind',
      stepNumber: 1,
      title: 'people.csv',
      answers: {
        kind: 'Volunteers',
        batchId: BATCH_ID,
        stagedFile: 'people.csv|60|1',
        fileName: 'people.csv',
        rowCount: '25',
        columns: JSON.stringify(preview.columns),
        issues: '[]',
      },
    });
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => {
        setup(
          {},
          { ...createMockWizardAdapters(), drafts },
          `/import?draft=${draftId}`
        );
      },
    });
    expect(visited.at(-1)).toBe('review');
    await expectNoAxeViolations();
  });

  it('lists rows with a bad email on the trial step, with the column and plain words', async () => {
    const user = userEvent.setup();
    setup();
    await throughFile(user);
    await user.click(blue(en['common.action.next']));
    await user.click(
      await screen.findByRole('button', { name: en['common.action.next'] })
    );
    const problems = await screen.findByRole('table', {
      name: en['importWizard.trial.problems'],
    });
    const rows = within(problems).getAllByRole('row').slice(1);
    expect(rows.map(r => within(r).getByRole('rowheader').textContent)).toEqual(
      ['4', '9']
    );
    expect(within(rows[0]!).getByText('Email Address')).toBeInTheDocument();
    expect(
      within(rows[0]!).getByText(en['platform.error.emailFormat'])
    ).toBeInTheDocument();
  });

  it('marks the CSV file as needed and asks for it before Columns', async () => {
    const user = userEvent.setup();
    setup();
    await user.click(
      await screen.findByRole('button', { name: en['common.action.next'] })
    );
    const input = await screen.findByLabelText(en['importWizard.file.field']);
    expect(input).toBeRequired();
    expect(
      screen.queryByText(en['common.field.optional'])
    ).not.toBeInTheDocument();
    await user.click(blue(en['common.action.next']));
    expect(input).toHaveAccessibleDescription(
      expect.stringContaining(en['common.error.required'])
    );
    expect(
      screen.queryByRole('table', { name: en['importWizard.match.caption'] })
    ).not.toBeInTheDocument();
  });

  it('asks for an Email column before the trial', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await throughFile(user);
    await user.selectOptions(
      screen.getByLabelText(/Where Email Address goes/),
      ''
    );
    await user.click(blue(en['common.action.next']));
    expect(
      await screen.findAllByText(en['import.error.noEmailColumn'])
    ).not.toHaveLength(0);
    expect(calls(transport, 'Import.saveMapping')).toHaveLength(0);
  });

  it('saves a draft on Stop and resumes at Columns with the file still staged; Back is a link', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = { ...createMockWizardAdapters(), drafts };
    setup({}, adapters);
    await throughFile(user);
    expect(
      screen.getByRole('button', { name: en['common.action.back'] })
    ).toHaveClass('pw-link-button');
    await user.click(blue(en['common.action.stop']));
    const [saved] = await waitFor(async () => {
      const list = await drafts.listDrafts(IMPORT_WIZARD_ID);
      expect(list).toHaveLength(1);
      return list;
    });
    expect(saved?.stepId).toBe('match');
    expect(saved?.answers.batchId).toBe(BATCH_ID);
    expect(saved?.answers).not.toHaveProperty('file');
  });

  it.each([
    ['PW_Error_Mig_Bad_File', 'import.error.badFile'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows %s from stageFile on the Columns step',
    async (labelKey, key) => {
      const user = userEvent.setup();
      setup({ failures: { 'Import.stageFile': labelKey } });
      await user.click(
        await screen.findByRole('button', { name: en['common.action.next'] })
      );
      await user.upload(
        await screen.findByLabelText(new RegExp(en['importWizard.file.field'])),
        csvFile()
      );
      await user.click(blue(en['common.action.next']));
      await screen.findByRole('heading', {
        name: en['importWizard.match.question'],
      });
      await user.click(blue(en['common.action.next']));
      expect(await screen.findAllByText(en[key])).not.toHaveLength(0);
    }
  );

  it.each([
    ['PW_Error_Not_Found', 'shared.error.notFound'],
    ['PW_Error_Mig_No_Email_Column', 'import.error.noEmailColumn'],
  ] as const)(
    'shows %s from saveMapping on the trial step',
    async (labelKey, key) => {
      const user = userEvent.setup();
      const transport = setup({ failures: { 'Import.saveMapping': labelKey } });
      await throughFile(user);
      await user.click(blue(en['common.action.next']));
      await user.click(
        await screen.findByRole('button', { name: en['common.action.next'] })
      );
      await screen.findByRole('heading', {
        name: en['importWizard.trial.name'],
      });
      await user.click(blue(en['common.action.next']));
      expect(await screen.findAllByText(en[key])).not.toHaveLength(0);
      expect(calls(transport, 'Import.runTrial')).toHaveLength(0);
    }
  );

  it('shows PW_Error_Mig_Trial_First from runImport on the trial step', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Import.runImport': 'PW_Error_Mig_Trial_First' } });
    await throughFile(user);
    await toReview(user);
    await user.click(blue(en['common.action.publish']));
    expect(
      await screen.findAllByText(en['import.error.trialFirst'])
    ).not.toHaveLength(0);
    expect(
      screen.getByRole('heading', { name: en['importWizard.trial.name'] })
    ).toBeInTheDocument();
  });

  it('undoes a finished import through Import.undoImport after a confirm', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await throughFile(user);
    await toReview(user);
    await user.click(blue(en['common.action.publish']));
    await user.click(
      await screen.findByRole('button', { name: en['importWizard.next.undo'] })
    );
    const dialog = await screen.findByRole('dialog', {
      name: en['importWizard.undo.title'],
    });
    const confirm = within(dialog).getByRole('button', {
      name: en['importWizard.undo.confirm'],
    });
    // Undo removes records, so its confirm is the red danger button.
    expect(confirm).toHaveAttribute('data-pw-action', 'stop');
    await user.click(confirm);
    await waitFor(() =>
      expect(calls(transport, 'Import.undoImport')).toHaveLength(1)
    );
    expect(calls(transport, 'Import.undoImport')[0]?.input).toEqual({
      batchId: BATCH_ID,
    });
    expect(
      await screen.findByText('Undone: 24 removed, 1 put back.')
    ).toBeInTheDocument();
  });

  it('shows an expired undo in plain words in the Undo box', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Import.undoImport': 'PW_Error_Mig_Undo_Expired' } });
    await throughFile(user);
    await toReview(user);
    await user.click(blue(en['common.action.publish']));
    await user.click(
      await screen.findByRole('button', { name: en['importWizard.next.undo'] })
    );
    const dialog = await screen.findByRole('dialog');
    await user.click(
      within(dialog).getByRole('button', {
        name: en['importWizard.undo.confirm'],
      })
    );
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['import.error.undoExpired']
    );
  });
});

describe('importWizard helpers', () => {
  const staged = {
    kind: 'Volunteers',
    batchId: BATCH_ID,
    columns: JSON.stringify(preview.columns),
  };

  it('builds the mapping with Update Existing by default', () => {
    expect(toMapping(staged)).toEqual({
      batchId: BATCH_ID,
      columns: preview.columns,
      duplicateAction: 'Update Existing',
    });
  });

  it('checks the matches each kind needs', () => {
    expect(checkMatch(staged)).toEqual([]);
    expect(checkMatch({ ...staged, kind: 'Shifts' })).toEqual([
      { key: 'importWizard.match.needsShiftColumns' },
    ]);
    const twice = preview.columns.map(c => ({ ...c, targetField: 'Email' }));
    expect(checkMatch({ ...staged, columns: JSON.stringify(twice) })).toEqual([
      { key: 'importWizard.match.twice' },
    ]);
    expect(checkMatch({ kind: 'Volunteers' })).toEqual([
      { key: 'importWizard.match.reading' },
    ]);
  });

  it('leaves errors it does not know to the engine', () => {
    expect(importError(new Error('x'))).toBeNull();
  });

  it('keeps the file out of a draft', async () => {
    const base = createMemoryDraftAdapter();
    const { draftId } = await importDraftAdapter(base).saveDraft({
      wizardId: IMPORT_WIZARD_ID,
      stepId: 'match',
      stepNumber: 3,
      title: 'people.csv',
      answers: { file: [csvFile()], batchId: BATCH_ID },
    });
    expect((await base.loadDraft(draftId))?.answers).toEqual({
      batchId: BATCH_ID,
    });
  });
});
