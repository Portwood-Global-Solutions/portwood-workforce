// The Recurring schedule wizard (SHF-005): program, one of its roles, an
// optional event, days, times, people, and dates; a preview of the shifts on
// the review step; Publish makes them through publishPattern.
import {
  PwApiError,
  type ConsoleClient,
  type EventView,
  type ProgramView,
  type ShiftPatternDraft,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { parseLocalDate, toIsoDate, type Translator } from '@/i18n';
import {
  parseNumber,
  type Answers,
  type ChoiceOption,
  type ReviewSentence,
  type ValidationIssue,
  type WizardDefinition,
  type WizardErrorTarget,
} from '@/wizard';
import { SchedulePreview } from './SchedulePreview';

export const SCHEDULE_WIZARD_ID = 'shf-schedule-wizard';
export const SCHEDULE_WIZARD_HELP = 'plan-a-recurring-schedule';
export const CALENDAR_ROUTE = '/calendar';

/** Weekdays as Date.getDay() numbers, Monday first, with their RRULE codes. */
const WEEK = [1, 2, 3, 4, 5, 6, 0] as const;
const RRULE_DAY = ['SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'] as const;
const dayField = (day: number) => `day${day}`;

export type ScheduleAnswers = Answers & {
  program?: string;
  role?: string;
  event?: string;
  start?: string;
  end?: string;
  people?: string;
  firstDay?: string;
  weeks?: string;
};

/** The weekdays picked, as Date.getDay() numbers, Monday first. */
export function pickedDays(a: ScheduleAnswers): number[] {
  return WEEK.filter(day => a[dayField(day)] === true);
}

/** FREQ=WEEKLY;BYDAY=MO,SA for the picked days; empty when none is picked. */
export function weeklyRule(a: ScheduleAnswers): string {
  const days = pickedDays(a);
  return days.length
    ? `FREQ=WEEKLY;BYDAY=${days.map(d => RRULE_DAY[d]).join(',')}`
    : '';
}

function minutes(time: string | undefined): number | null {
  const match = /^(\d{2}):(\d{2})$/.exec(time ?? '');
  return match ? Number(match[1]) * 60 + Number(match[2]) : null;
}

/** The wizard's answers as the service's ShiftPatternDraft. */
export function toPatternDraft(a: ScheduleAnswers): ShiftPatternDraft {
  const start = minutes(a.start) ?? 0;
  const end = minutes(a.end) ?? start;
  return {
    roleId: a.role ?? '',
    eventId: a.event || undefined,
    rule: weeklyRule(a),
    startTime: a.start ?? '',
    durationMinutes: end - start,
    capacity: parseNumber(a.people ?? '') ?? 0,
    startsOn: a.firstDay ?? '',
    weeksAhead: parseNumber(a.weeks ?? '') ?? 0,
    skipDates: [],
    visibility: 'Same as Role',
  };
}

/** The first day on or after today that is one of the picked days. */
export function firstPickedDay(today: Date, days: number[]): string {
  for (let offset = 0; offset < 7; offset++) {
    const day = new Date(
      today.getFullYear(),
      today.getMonth(),
      today.getDate() + offset
    );
    if (days.includes(day.getDay())) return toIsoDate(day);
  }
  return toIsoDate(today);
}

/** Where each publishPattern error is fixed: the step, and its field when there is one. */
const FIX_ON: Record<string, { stepId: string; field?: string }> = {
  PW_Error_Shf_Bad_Rule: { stepId: 'days' },
  PW_Error_Shf_Too_Many_Shifts: { stepId: 'dates', field: 'weeks' },
  PW_Error_Validation: { stepId: 'people', field: 'people' },
};

/**
 * A refused Publish in plain words, on the step that fixes it (CON-003 error
 * mapper). Other service answers stay on the review; errors that are not
 * service answers keep the generic message.
 */
export function schedulePublishError(
  error: unknown
): WizardErrorTarget<ScheduleAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  return {
    key: keyByCustomLabel[error.labelKey] ?? 'common.error.generic',
    ...FIX_ON[error.labelKey],
  };
}

/** Draft and Published events from today to a year ahead, soonest first. */
export async function listUpcomingEvents(
  client: ConsoleClient,
  today: Date
): Promise<EventView[]> {
  const end = new Date(
    today.getFullYear() + 1,
    today.getMonth(),
    today.getDate()
  );
  const found = await client.eventRegistration.listEvents({
    query: {
      range: { startDate: toIsoDate(today), endDate: toIsoDate(end) },
      programIds: [],
      statuses: ['Draft', 'Published'],
    },
  });
  return [...found].sort((x, y) => x.startsAt.localeCompare(y.startsAt));
}

export interface ScheduleWizardOptions {
  client: ConsoleClient;
  /** Programs with at least one role. */
  programs: ProgramView[];
  /** Upcoming Draft and Published events, soonest first (see listUpcomingEvents). */
  events: EventView[];
  /** The program to start on, such as the one just published. */
  programId?: string | null;
  i18n: Translator;
  today?: () => Date;
}

export function createScheduleWizard({
  client,
  programs,
  events,
  programId,
  i18n,
  today = () => new Date(),
}: ScheduleWizardOptions): WizardDefinition<ScheduleAnswers> {
  const programOf = (a: ScheduleAnswers) =>
    programs.find(p => p.programId === a.program);
  const roleOf = (a: ScheduleAnswers) =>
    programOf(a)?.roles.find(r => r.roleId === a.role);
  const todayIso = () => toIsoDate(today());
  const eventOptions: ChoiceOption[] = [
    { value: '', labelKey: 'schedules.wizard.event.none' },
    ...events.map(e => ({
      value: e.eventId,
      label: `${e.name} (${i18n.formatDate(new Date(e.startsAt))})`,
    })),
  ];
  const help = { helpSlug: SCHEDULE_WIZARD_HELP };

  return {
    id: SCHEDULE_WIZARD_ID,
    titleKey: 'schedules.wizard.title',
    steps: [
      {
        id: 'program',
        nameKey: 'schedules.wizard.program.name',
        questionKey: 'schedules.wizard.program.question',
        hintKey: 'schedules.wizard.program.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'select',
            name: 'program',
            labelKey: 'schedules.wizard.program.field',
            labelHidden: true,
            required: true,
            options: programs.map(p => ({ value: p.programId, label: p.name })),
          },
        ],
        defaults: () => ({
          program:
            programs.find(p => p.programId === programId)?.programId ??
            (programs.length === 1 ? programs[0]?.programId : undefined),
        }),
      },
      {
        id: 'role',
        nameKey: 'schedules.wizard.role.name',
        questionKey: 'schedules.wizard.role.question',
        hintKey: 'schedules.wizard.role.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'role',
            labelKey: 'schedules.wizard.role.field',
            labelHidden: true,
            required: true,
            options: a =>
              (programOf(a)?.roles ?? []).map(r => ({
                value: r.roleId,
                label: r.name,
                icon: 'people' as const,
              })),
          },
        ],
        defaults: ({ answers }) => {
          const roles = programOf(answers)?.roles ?? [];
          return { role: roles.length === 1 ? roles[0]?.roleId : undefined };
        },
      },
      {
        id: 'event',
        nameKey: 'schedules.wizard.event.name',
        questionKey: 'schedules.wizard.event.question',
        hintKey: 'schedules.wizard.event.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'select',
            name: 'event',
            labelKey: 'schedules.wizard.event.field',
            labelHidden: true,
            options: eventOptions,
          },
        ],
        defaults: () => ({ event: '' }),
      },
      {
        id: 'days',
        nameKey: 'schedules.wizard.days.name',
        questionKey: 'schedules.wizard.days.question',
        hintKey: 'schedules.wizard.days.hint',
        ...help,
        helpStep: 3,
        fields: WEEK.map(day => ({
          kind: 'checkbox' as const,
          name: dayField(day),
          label: i18n.weekdayName(day),
        })),
        validate: (a): ValidationIssue[] =>
          pickedDays(a).length === 0
            ? [{ key: 'shiftGeneration.error.badRule' }]
            : [],
      },
      {
        id: 'times',
        nameKey: 'schedules.wizard.times.name',
        questionKey: 'schedules.wizard.times.question',
        hintKey: 'schedules.wizard.times.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'time',
            name: 'start',
            labelKey: 'schedules.wizard.times.start',
            required: true,
          },
          {
            kind: 'time',
            name: 'end',
            labelKey: 'schedules.wizard.times.end',
            required: true,
          },
        ],
        defaults: () => ({ start: '09:00', end: '12:00' }),
        validate: a =>
          (minutes(a.end) ?? 0) <= (minutes(a.start) ?? 0)
            ? [{ field: 'end', key: 'shiftGeneration.error.endsBeforeStart' }]
            : [],
      },
      {
        id: 'people',
        nameKey: 'schedules.wizard.people.name',
        questionKey: 'schedules.wizard.people.question',
        hintKey: 'schedules.wizard.people.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'number',
            name: 'people',
            labelKey: 'schedules.wizard.people.field',
            labelHidden: true,
            required: true,
            max: 500,
          },
        ],
        defaults: () => ({ people: '6' }),
        validate: a =>
          (parseNumber(a.people ?? '') ?? 0) < 1
            ? [{ field: 'people', key: 'shared.error.validation' }]
            : [],
      },
      {
        id: 'dates',
        nameKey: 'schedules.wizard.dates.name',
        questionKey: 'schedules.wizard.dates.question',
        hintKey: 'schedules.wizard.dates.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'date',
            name: 'firstDay',
            labelKey: 'schedules.wizard.dates.first',
            required: true,
            min: todayIso(),
          },
          {
            kind: 'number',
            name: 'weeks',
            labelKey: 'schedules.wizard.dates.weeks',
            required: true,
            min: 1,
            max: 104,
          },
        ],
        defaults: ({ answers }) => ({
          firstDay: firstPickedDay(today(), pickedDays(answers)),
          weeks: '8',
        }),
        validate: a =>
          a.firstDay && a.firstDay < todayIso()
            ? [{ field: 'firstDay', key: 'schedules.wizard.dates.past' }]
            : [],
      },
    ],
    review: {
      ...help,
      helpStep: 4,
      sentences: (a, t): ReviewSentence[] => {
        const event = events.find(e => e.eventId === a.event);
        return [
          {
            key: 'schedules.review.what',
            params: {
              role: roleOf(a)?.name ?? '',
              program: programOf(a)?.name ?? '',
            },
            stepId: 'role',
          },
          event
            ? {
                key: 'schedules.review.event',
                params: { event: event.name },
                stepId: 'event',
              }
            : { key: 'schedules.review.noEvent', stepId: 'event' },
          {
            pluralKey: 'schedules.review.when',
            count: parseNumber(a.people ?? '') ?? 0,
            params: {
              days: t.formatList(pickedDays(a).map(d => t.weekdayName(d))),
              start: t.formatTime(a.start ?? ''),
              end: t.formatTime(a.end ?? ''),
            },
            stepId: 'days',
          },
          {
            pluralKey: 'schedules.review.dates',
            count: parseNumber(a.weeks ?? '') ?? 0,
            params: {
              first: parseLocalDate(a.firstDay ?? '')
                ? t.formatDate(a.firstDay ?? '', 'full')
                : '',
            },
            stepId: 'dates',
          },
        ];
      },
      preview: a => (
        <SchedulePreview client={client} draft={toPatternDraft(a)} />
      ),
    },
    draftTitle: (a, t) =>
      [roleOf(a)?.name, programOf(a)?.name].filter(Boolean).join(', ') ||
      t.t('schedules.wizard.title'),
    async publish(a) {
      const result = await client.shiftGeneration.publishPattern({
        draft: toPatternDraft(a),
      });
      return {
        message: { pluralKey: 'schedules.done', count: result.created },
        recordId: result.firstShiftId ?? result.patternId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? schedulePublishError(error) : null,
    whatsNext: () => [
      {
        id: 'calendar',
        labelKey: 'schedules.next.calendar',
        icon: 'calendar',
        to: CALENDAR_ROUTE,
      },
    ],
  };
}
