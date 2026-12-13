import { PwApiError, type ConsoleClient } from '@/api/generated';
import { toIsoDate, type Translator } from '@/i18n';
import type {
  Answers,
  ReviewSentence,
  FieldSpec,
  PublishResult,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';

export const LOG_HOURS_ID = 'log-hours';
export const LOG_HOURS_HELP = 'log-hours-for-someone';

/** LogHoursRequest takes at most 200 people. */
export const MAX_PEOPLE = 200;
/** No one works more hours than a day holds; the org's own daily limit is checked by the service. */
export const MAX_HOURS = 24;

/** Where each logHours error is fixed, in plain words (CON-003 error mapper). */
const PUBLISH_ERRORS: Record<string, WizardErrorTarget> = {
  PW_Error_Hrs_Hours_Too_High: {
    key: 'hours.error.hoursTooHigh',
    stepId: 'hours',
    field: 'hours',
  },
  PW_Error_Too_Many: { key: 'shared.error.tooMany', stepId: 'who' },
  PW_Error_Validation: { key: 'shared.error.validation' },
};

/** The plain message, and the step to reopen, for a refused Publish; null keeps the generic one. */
export function logHoursError(error: unknown): WizardErrorTarget | null {
  return error instanceof PwApiError
    ? (PUBLISH_ERRORS[error.labelKey] ?? null)
    : null;
}

/** Someone hours can be logged for: a volunteer today, any worker later. */
export interface PersonChoice {
  contactId: string;
  name: string;
}

export interface LogHoursAnswers extends Answers {
  workDate?: string;
  hours?: string;
  description?: string;
}

/** Each person is a checkbox answer named after their Contact Id. */
export const personField = (contactId: string) => `person_${contactId}`;

/** The people picked, in the order they were offered. */
export function pickedPeople(
  answers: Answers,
  people: PersonChoice[]
): PersonChoice[] {
  return people.filter(p => answers[personField(p.contactId)] === true);
}

export interface LogHoursOptions {
  client: ConsoleClient;
  people: PersonChoice[];
  i18n: Translator;
  /** For tests; defaults to now. */
  today?: () => Date;
}

/** The Log hours wizard: who, which day, how many hours, and what they did. */
export function createLogHoursWizard({
  client,
  people,
  i18n,
  today = () => new Date(),
}: LogHoursOptions): WizardDefinition<LogHoursAnswers> {
  const todayIso = () => toIsoDate(today());
  const names = (a: Answers) =>
    i18n.formatList(pickedPeople(a, people).map(p => p.name));

  const whoFields: FieldSpec<LogHoursAnswers>[] = people.map(p => ({
    kind: 'checkbox',
    name: personField(p.contactId),
    label: p.name,
  }));

  const totalsMessage = async (
    picked: PersonChoice[]
  ): Promise<PublishResult> => {
    const contactIds = picked.map(p => p.contactId);
    try {
      const totals = await client.hours.getHoursTotals({ contactIds });
      const lines = totals.map(total =>
        i18n.t('hours.log.done.total', {
          name:
            picked.find(p => p.contactId === total.contactId)?.name ??
            total.contactId,
          hours: i18n.formatNumber(total.lifetimeHours),
        })
      );
      return {
        message: {
          pluralKey: 'hours.log.done',
          count: picked.length,
          params: { totals: i18n.formatList(lines) },
        },
      };
    } catch {
      // The hours are saved; only the totals could not be read. Never ask to save twice.
      return {
        message: { pluralKey: 'hours.log.saved', count: picked.length },
      };
    }
  };

  return {
    id: LOG_HOURS_ID,
    titleKey: 'hours.log.title',
    steps: [
      {
        id: 'who',
        nameKey: 'hours.log.who.name',
        questionKey: 'hours.log.who.question',
        hintKey: 'hours.log.who.hint',
        helpSlug: LOG_HOURS_HELP,
        helpStep: 2,
        fields: whoFields,
        validate: a => {
          const count = pickedPeople(a, people).length;
          if (count === 0) return [{ key: 'hours.log.who.none' }];
          if (count > MAX_PEOPLE) return [{ key: 'shared.error.tooMany' }];
          return [];
        },
      },
      {
        id: 'when',
        nameKey: 'hours.log.when.name',
        questionKey: 'hours.log.when.question',
        hintKey: 'hours.log.when.hint',
        helpSlug: LOG_HOURS_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'date',
            name: 'workDate',
            labelKey: 'hours.log.when.field',
            required: true,
            max: todayIso(),
          },
        ],
        defaults: () => ({ workDate: todayIso() }),
        validate: a =>
          a.workDate && a.workDate > todayIso()
            ? [{ field: 'workDate', key: 'hours.log.when.future' }]
            : [],
      },
      {
        id: 'hours',
        nameKey: 'hours.log.hours.name',
        questionKey: 'hours.log.hours.question',
        hintKey: 'hours.log.hours.hint',
        helpSlug: LOG_HOURS_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'number',
            name: 'hours',
            labelKey: 'hours.log.hours.field',
            required: true,
            min: 0.25,
            decimals: true,
          },
        ],
        validate: a =>
          Number(a.hours) > MAX_HOURS
            ? [{ field: 'hours', key: 'hours.error.hoursTooHigh' }]
            : [],
      },
      {
        id: 'what',
        nameKey: 'hours.log.what.name',
        questionKey: 'hours.log.what.question',
        hintKey: 'hours.log.what.hint',
        helpSlug: LOG_HOURS_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'textarea',
            name: 'description',
            labelKey: 'hours.log.what.field',
            required: true,
            maxLength: 1000,
            rows: 3,
          },
        ],
      },
    ],
    review: {
      helpSlug: LOG_HOURS_HELP,
      helpStep: 4,
      sentences: (a): ReviewSentence[] => [
        {
          pluralKey: 'hours.log.review.who',
          count: pickedPeople(a, people).length,
          params: { names: names(a) },
          stepId: 'who',
        },
        {
          key: 'hours.log.review.when',
          params: {
            hours: i18n.formatNumber(Number(a.hours ?? 0)),
            date: i18n.formatDate(a.workDate ?? todayIso()),
          },
          stepId: 'when',
        },
        {
          key: 'hours.log.review.what',
          params: { description: a.description ?? '' },
          stepId: 'what',
        },
      ],
    },
    draftTitle: a => names(a),
    publish: async a => {
      const picked = pickedPeople(a, people);
      await client.hours.logHours({
        request: {
          contactIds: picked.map(p => p.contactId),
          entries: [
            {
              programId: null,
              placementId: null,
              entryDate: a.workDate ?? todayIso(),
              hours: Number(a.hours),
              description: (a.description ?? '').trim(),
            },
          ],
        },
      });
      return totalsMessage(picked);
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? logHoursError(error) : null,
    whatsNext: () => [
      {
        id: 'approve',
        labelKey: 'hours.log.next.approve',
        icon: 'check',
        to: '/hours/approve',
      },
    ],
  };
}
