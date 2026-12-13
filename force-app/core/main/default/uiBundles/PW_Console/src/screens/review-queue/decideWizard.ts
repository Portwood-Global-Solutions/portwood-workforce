import type {
  ConsoleClient,
  RecordResult,
  ReviewOutcome,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { Answers, PublishResult, WizardDefinition } from '@/wizard';
import {
  idsFrom,
  OUTCOME_ACTIONS,
  OUTCOME_HINTS,
  OUTCOME_REVIEW,
  OUTCOMES,
} from './reviewModel';
import { REVIEW_HELP } from './ReviewQueueScreen';

export const DECIDE_WIZARD_ID = 'intake-decide';

export interface DecideAnswers extends Answers {
  /** The applications, comma-separated; kept in the draft. */
  applicationIds?: string;
  outcome?: string;
  note?: string;
}

/** What the done view says: how many changed, and why the rest did not. */
function outcomeMessage(results: RecordResult[]): PublishResult {
  const failed = results.filter(r => !r.success);
  const changed = results.length - failed.length;
  if (failed.length === 0) {
    return {
      message: { pluralKey: 'review.decide.done.changed', count: changed },
    };
  }
  const reason = keyByCustomLabel[failed[0]?.errorKey ?? ''];
  return {
    message: reason
      ? { key: reason }
      : { pluralKey: 'review.decide.done.notChanged', count: failed.length },
  };
}

/** Approve, waitlist, or decline: the decision, a note (needed to decline), a review, then Publish. */
export function createDecideWizard(
  client: ConsoleClient,
  ids: string[],
  outcome: ReviewOutcome | null
): WizardDefinition<DecideAnswers> {
  return {
    id: DECIDE_WIZARD_ID,
    titleKey: 'review.decide.title',
    steps: [
      {
        id: 'outcome',
        nameKey: 'review.decide.outcome.name',
        questionKey: 'review.decide.outcome.question',
        hintKey: 'review.decide.outcome.hint',
        helpSlug: REVIEW_HELP,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'outcome',
            labelKey: 'review.decide.outcome.name',
            labelHidden: true,
            required: true,
            options: OUTCOMES.map(value => ({
              value,
              labelKey: OUTCOME_ACTIONS[value],
              hintKey: OUTCOME_HINTS[value],
            })),
          },
        ],
        defaults: () => ({
          applicationIds: ids.join(','),
          ...(outcome ? { outcome } : {}),
        }),
      },
      {
        id: 'note',
        nameKey: 'review.decide.note.name',
        questionKey: 'review.decide.note.question',
        hintKey: 'review.decide.note.hint',
        helpSlug: REVIEW_HELP,
        helpStep: 2,
        fields: [
          {
            kind: 'textarea',
            name: 'note',
            labelKey: 'review.decide.note.field',
            maxLength: 1000,
          },
        ],
        validate: answers =>
          answers.outcome === 'Declined' && !(answers.note ?? '').trim()
            ? [{ field: 'note', key: 'intake.error.needsReason' }]
            : [],
      },
    ],
    review: {
      helpSlug: REVIEW_HELP,
      helpStep: 3,
      sentences: answers => [
        {
          pluralKey:
            OUTCOME_REVIEW[(answers.outcome ?? 'Approved') as ReviewOutcome],
          count: idsFrom(answers.applicationIds ?? null).length,
          stepId: 'outcome',
        },
      ],
    },
    publish: async answers => {
      const results = await client.intake.decideApplications({
        decision: {
          applicationIds: idsFrom(answers.applicationIds ?? null),
          outcome: (answers.outcome ?? 'Approved') as ReviewOutcome,
          note: (answers.note ?? '').trim() || null,
          mergeIntoContactId: null,
        },
      });
      return outcomeMessage(results);
    },
    whatsNext: () => [
      {
        id: 'queue',
        labelKey: 'review.decide.next.queue',
        icon: 'list',
        to: '/applications',
      },
    ],
  };
}
