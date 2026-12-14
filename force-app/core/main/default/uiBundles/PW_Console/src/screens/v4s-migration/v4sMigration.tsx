// The Volunteers for Salesforce move (MIG-004): what was found, a check that
// nobody is changing V4S, then Start stages every job, shift, and hours record
// as one Import Batch to check and import.
import {
  PwApiError,
  type ConsoleClient,
  type V4sDetection,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { useI18n, type MessageKey } from '@/i18n';
import { StatTile } from '@/ui';
import type {
  Answers,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';

export const V4S_WIZARD_ID = 'mig-v4s-migration';
export const V4S_WIZARD_HELP = 'move-from-volunteers-for-salesforce';

export type V4sAnswers = Answers & { paused?: boolean };

const TILES: {
  key: MessageKey;
  icon: 'list' | 'calendar' | 'clock' | 'people';
  count: keyof V4sDetection;
}[] = [
  { key: 'v4sMigration.found.jobs', icon: 'list', count: 'jobs' },
  { key: 'v4sMigration.found.shifts', icon: 'calendar', count: 'shifts' },
  { key: 'v4sMigration.found.hours', icon: 'clock', count: 'hours' },
  { key: 'v4sMigration.found.volunteers', icon: 'people', count: 'volunteers' },
];

/** The counts on the first step. */
export function FoundCounts({ found }: { found: V4sDetection }) {
  const { t, formatNumber } = useI18n();
  return (
    <div className="pw-v4s__tiles">
      {TILES.map(tile => (
        <StatTile
          key={tile.count}
          icon={tile.icon}
          label={t(tile.key)}
          value={formatNumber(Number(found[tile.count]))}
        />
      ))}
    </div>
  );
}

/** A refused Start in plain words: not installed goes back to the counts. */
export function startError(
  error: unknown
): WizardErrorTarget<V4sAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  const key = keyByCustomLabel[error.labelKey] ?? 'common.error.generic';
  return error.labelKey === 'PW_Error_Mig_No_V4s'
    ? { key, stepId: 'found' }
    : { key };
}

export function createV4sWizard({
  client,
  found,
}: {
  client: ConsoleClient;
  found: V4sDetection;
}): WizardDefinition<V4sAnswers> {
  const help = { helpSlug: V4S_WIZARD_HELP };
  return {
    id: V4S_WIZARD_ID,
    titleKey: 'v4sMigration.menu.title',
    steps: [
      {
        id: 'found',
        nameKey: 'v4sMigration.found.name',
        questionKey: 'v4sMigration.found.question',
        hintKey: 'v4sMigration.found.hint',
        ...help,
        helpStep: 1,
        fields: [],
        content: () => <FoundCounts found={found} />,
      },
      {
        id: 'pause',
        nameKey: 'v4sMigration.pause.name',
        questionKey: 'v4sMigration.pause.question',
        hintKey: 'v4sMigration.pause.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'checkbox',
            name: 'paused',
            labelKey: 'v4sMigration.pause.field',
            required: true,
          },
        ],
        validate: a =>
          a.paused === true
            ? []
            : [{ field: 'paused', key: 'common.error.required' }],
      },
    ],
    review: {
      ...help,
      helpStep: 3,
      sentences: (_a, i18n): ReviewSentence[] => [
        {
          key: 'v4sMigration.review.counts',
          params: {
            jobs: i18n.formatNumber(found.jobs),
            shifts: i18n.formatNumber(found.shifts),
            hours: i18n.formatNumber(found.hours),
          },
          stepId: 'found',
        },
        { key: 'v4sMigration.review.after' },
      ],
    },
    draftTitle: (_a, i18n) => i18n.t('v4sMigration.menu.title'),
    async publish() {
      const staged = await client.import.stageV4sMigration();
      return {
        message: {
          key: 'v4sMigration.done',
          params: { count: staged.rowCount },
        },
        recordId: staged.batchId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? startError(error) : null,
  };
}
