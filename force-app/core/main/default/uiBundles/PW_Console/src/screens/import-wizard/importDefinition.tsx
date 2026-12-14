import type { ConsoleClient } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { ReviewSentence, WizardDefinition } from '@/wizard';
import { MatchColumns, TrialResult } from './StepContent';
import {
  DUPLICATE_ACTIONS,
  IMPORT_WIZARD_HELP,
  IMPORT_WIZARD_ID,
  KINDS,
  checkMatch,
  checkTrial,
  importError,
  runTrial,
  sheetKind,
  stage,
  type ImportAnswers,
} from './importWizard';

export interface ImportWizardOptions {
  client: ConsoleClient;
  /** Opens the Undo box for a finished import. */
  onUndo: (batchId: string) => void;
}

export function createImportWizard({
  client,
  onUndo,
}: ImportWizardOptions): WizardDefinition<ImportAnswers> {
  const help = { helpSlug: IMPORT_WIZARD_HELP };
  return {
    id: IMPORT_WIZARD_ID,
    titleKey: 'importWizard.menu.title',
    steps: [
      {
        id: 'kind',
        nameKey: 'importWizard.kind.name',
        questionKey: 'importWizard.kind.question',
        hintKey: 'importWizard.kind.hint',
        ...help,
        helpStep: 1,
        fields: [
          {
            kind: 'radioCards',
            name: 'kind',
            labelKey: 'importWizard.kind.field',
            labelHidden: true,
            required: true,
            options: KINDS.map(k => ({
              value: k.value,
              labelKey: `importWizard.kind.${k.key}` as MessageKey,
              hintKey: `importWizard.kind.${k.key}Hint` as MessageKey,
              icon: k.icon,
            })),
          },
        ],
        defaults: () => ({ kind: 'Volunteers' }),
      },
      {
        id: 'file',
        nameKey: 'importWizard.file.name',
        questionKey: 'importWizard.file.question',
        hintKey: 'importWizard.file.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'file',
            name: 'file',
            labelKey: 'importWizard.file.field',
            accept: '.csv,text/csv',
            // A resumed draft has its file staged already, so it needs no new one.
            required: false,
          },
        ],
        validate: a =>
          a.file?.length || a.batchId
            ? []
            : [{ field: 'file', key: 'common.error.required' }],
      },
      {
        id: 'match',
        nameKey: 'importWizard.match.name',
        questionKey: 'importWizard.match.question',
        hintKey: 'importWizard.match.hint',
        ...help,
        helpStep: 3,
        fields: [],
        defaults: ({ answers }) =>
          answers.stagedFile || answers.batchId ? {} : stage(client, answers),
        content: context => <MatchColumns client={client} context={context} />,
        validate: checkMatch,
      },
      {
        id: 'dupes',
        nameKey: 'importWizard.dupes.name',
        questionKey: 'importWizard.dupes.question',
        hintKey: 'importWizard.dupes.hint',
        ...help,
        helpStep: 4,
        skip: a => sheetKind(a) !== 'Volunteers',
        fields: [
          {
            kind: 'radioCards',
            name: 'duplicateAction',
            labelKey: 'importWizard.dupes.field',
            labelHidden: true,
            required: true,
            options: DUPLICATE_ACTIONS.map(d => ({
              value: d.value,
              labelKey: `importWizard.dupes.${d.key}` as MessageKey,
              hintKey: `importWizard.dupes.${d.key}Hint` as MessageKey,
              icon: d.value === 'Skip' ? 'stop' : 'people',
            })),
          },
        ],
        defaults: () => ({ duplicateAction: 'Update Existing' }),
      },
      {
        id: 'trial',
        nameKey: 'importWizard.trial.name',
        ...help,
        helpStep: 5,
        fields: [],
        defaults: ({ answers }) =>
          answers.trialFor ? {} : runTrial(client, answers),
        content: context => <TrialResult client={client} context={context} />,
        validate: checkTrial,
      },
    ],
    review: {
      ...help,
      helpStep: 6,
      sentences: (a, i18n): ReviewSentence[] => {
        const kind = KINDS.find(k => k.value === sheetKind(a)) ?? KINDS[0];
        const dupes = DUPLICATE_ACTIONS.find(
          d => d.value === (a.duplicateAction ?? 'Update Existing')
        );
        const sentences: ReviewSentence[] = [
          {
            key: 'importWizard.review.kind',
            params: {
              kind: i18n.t(
                `importWizard.kind.${kind?.key ?? 'volunteers'}` as MessageKey
              ),
            },
            stepId: 'kind',
          },
          {
            key: 'importWizard.review.rows',
            params: {
              count: i18n.formatNumber(Number(a.rowCount ?? 0)),
              fileName: a.fileName ?? '',
            },
            stepId: 'file',
          },
        ];
        if (sheetKind(a) === 'Volunteers')
          sentences.push({
            key: 'importWizard.review.dupes',
            params: {
              action: i18n.t(
                `importWizard.dupes.${dupes?.key ?? 'update'}` as MessageKey
              ),
            },
            stepId: 'dupes',
          });
        return sentences;
      },
    },
    draftTitle: (a, i18n) => a.fileName || i18n.t('importWizard.menu.title'),
    async publish(a) {
      const result = await client.import.runImport({
        batchId: a.batchId ?? '',
      });
      return {
        message: {
          key: 'importWizard.done',
          params: { created: result.created },
        },
        recordId: result.batchId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? importError(error) : null,
    whatsNext: result => [
      {
        id: 'undo',
        labelKey: 'importWizard.next.undo',
        icon: 'retry',
        onSelect: () => onUndo(result.recordId ?? ''),
      },
    ],
  };
}
