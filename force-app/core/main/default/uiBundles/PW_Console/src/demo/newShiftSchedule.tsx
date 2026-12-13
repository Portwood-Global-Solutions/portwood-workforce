// The Movement 0 demo wizard: "New shift schedule" on mock data. It proves
// the wizard engine end to end; the shifts module replaces it in Movement 1.
import { parseLocalDate, toIsoDate, type Translator } from '@/i18n';
import { Icon } from '@/ui';
import {
  parseNumber,
  type Answers,
  type ReviewSentence,
  type WizardDefinition,
} from '@/wizard';
import type { ShiftScheduleData } from './shiftScheduleMock';

export const NEW_SHIFT_SCHEDULE_ID = 'demo-new-shift-schedule';
export const NEW_SHIFT_SCHEDULE_HELP = 'new-shift-schedule';

export type ShiftScheduleAnswers = Answers & {
  program?: string;
  role?: string;
  repeat?: string;
  weekday?: string;
  date?: string;
  start?: string;
  end?: string;
  firstDay?: string;
  weeks?: string;
  people?: string;
  place?: string;
  skipHolidays?: boolean;
};

export interface ShiftScheduleOptions {
  data: ShiftScheduleData;
  /** Today, so tests can pin the calendar. */
  today?: () => Date;
  /** What the "What's next" buttons do in the demo. */
  onPractice?: () => void;
  /** Mock save; resolves with the record id. */
  save?: (answers: ShiftScheduleAnswers, dates: string[]) => Promise<string>;
}

function addDays(date: Date, days: number): Date {
  const next = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  next.setDate(next.getDate() + days);
  return next;
}

/** The first given weekday after today. */
export function nextWeekday(today: Date, weekday: number): string {
  const offset = (weekday - today.getDay() + 7) % 7 || 7;
  return toIsoDate(addDays(today, offset));
}

/** Every shift date the answers describe, without holidays when asked. */
export function shiftDates(
  answers: ShiftScheduleAnswers,
  holidays: string[]
): string[] {
  if (answers.repeat === 'once') return answers.date ? [answers.date] : [];
  const first = parseLocalDate(answers.firstDay ?? '');
  const weeks = parseNumber(answers.weeks ?? '');
  if (!first || weeks === null) return [];
  const dates: string[] = [];
  for (let week = 0; week < weeks; week++) {
    const day = toIsoDate(addDays(first, week * 7));
    if (!(answers.skipHolidays && holidays.includes(day))) dates.push(day);
  }
  return dates;
}

export function createNewShiftScheduleWizard({
  data,
  today = () => new Date(),
  onPractice,
  save = async () => 'mock-schedule-1',
}: ShiftScheduleOptions): WizardDefinition<ShiftScheduleAnswers> {
  const program = (a: ShiftScheduleAnswers) =>
    data.programs.find(p => p.id === a.program);
  const role = (a: ShiftScheduleAnswers) =>
    program(a)?.roles.find(r => r.id === a.role);
  const place = (a: ShiftScheduleAnswers) =>
    data.places.find(p => p.id === a.place);
  const todayIso = () => toIsoDate(today());
  const endBeforeStart = (a: ShiftScheduleAnswers) =>
    a.start && a.end && a.end <= a.start
      ? [
          {
            field: 'end',
            key: 'common.demo.shift.when.endBeforeStart' as const,
          },
        ]
      : [];
  const weekdayOptions = (_a: ShiftScheduleAnswers, i18n: Translator) =>
    [1, 2, 3, 4, 5, 6, 0].map(day => ({
      value: String(day),
      label: i18n.weekdayName(day),
    }));

  return {
    id: NEW_SHIFT_SCHEDULE_ID,
    titleKey: 'common.demo.shift.title',
    customFields: {
      objectApiName: 'PW_Shift__c',
      helpSlug: NEW_SHIFT_SCHEDULE_HELP,
      helpStep: 9,
    },
    steps: [
      {
        id: 'program',
        nameKey: 'common.demo.shift.program.name',
        questionKey: 'common.demo.shift.program.question',
        hintKey: 'common.demo.shift.program.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 1,
        fields: [
          {
            kind: 'select',
            name: 'program',
            labelKey: 'common.demo.shift.program.field',
            required: true,
            options: data.programs.map(p => ({ value: p.id, label: p.name })),
          },
        ],
        defaults: () => ({ program: data.history.programId }),
      },
      {
        id: 'role',
        nameKey: 'common.demo.shift.role.name',
        questionKey: 'common.demo.shift.role.question',
        hintKey: 'common.demo.shift.role.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'role',
            labelKey: 'common.demo.shift.role.field',
            labelHidden: true,
            required: true,
            options: a =>
              (program(a)?.roles ?? []).map(r => ({
                value: r.id,
                label: r.name,
              })),
          },
        ],
        defaults: ({ answers }) => ({ role: program(answers)?.usualRoleId }),
      },
      {
        id: 'repeat',
        nameKey: 'common.demo.shift.repeat.name',
        questionKey: 'common.demo.shift.repeat.question',
        hintKey: 'common.demo.shift.repeat.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'radioCards',
            name: 'repeat',
            labelKey: 'common.demo.shift.repeat.field',
            labelHidden: true,
            required: true,
            options: [
              {
                value: 'weekly',
                labelKey: 'common.demo.shift.repeat.weekly',
                hintKey: 'common.demo.shift.repeat.weeklyHint',
                icon: 'repeat',
              },
              {
                value: 'once',
                labelKey: 'common.demo.shift.repeat.once',
                hintKey: 'common.demo.shift.repeat.onceHint',
                icon: 'calendar',
              },
            ],
          },
        ],
        defaults: () => ({ repeat: 'weekly' }),
      },
      {
        id: 'when-weekly',
        nameKey: 'common.demo.shift.when.name',
        questionKey: 'common.demo.shift.when.questionWeekly',
        hintKey: 'common.demo.shift.when.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 4,
        skip: a => a.repeat === 'once',
        fields: [
          {
            kind: 'select',
            name: 'weekday',
            labelKey: 'common.demo.shift.when.day',
            required: true,
            options: weekdayOptions,
          },
          {
            kind: 'time',
            name: 'start',
            labelKey: 'common.demo.shift.when.start',
            required: true,
          },
          {
            kind: 'time',
            name: 'end',
            labelKey: 'common.demo.shift.when.end',
            required: true,
          },
        ],
        defaults: () => ({
          weekday: String(data.history.weekday),
          start: data.history.start,
          end: data.history.end,
        }),
        validate: endBeforeStart,
      },
      {
        id: 'when-once',
        nameKey: 'common.demo.shift.when.name',
        questionKey: 'common.demo.shift.when.questionOnce',
        hintKey: 'common.demo.shift.when.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 4,
        skip: a => a.repeat !== 'once',
        fields: [
          {
            kind: 'date',
            name: 'date',
            labelKey: 'common.demo.shift.when.date',
            required: true,
          },
          {
            kind: 'time',
            name: 'start',
            labelKey: 'common.demo.shift.when.start',
            required: true,
          },
          {
            kind: 'time',
            name: 'end',
            labelKey: 'common.demo.shift.when.end',
            required: true,
          },
        ],
        defaults: () => ({
          date: nextWeekday(today(), data.history.weekday),
          start: data.history.start,
          end: data.history.end,
        }),
        validate: a => [
          ...(a.date && a.date < todayIso()
            ? [
                {
                  field: 'date',
                  key: 'common.demo.shift.when.pastDate' as const,
                },
              ]
            : []),
          ...endBeforeStart(a),
        ],
      },
      {
        id: 'weeks',
        nameKey: 'common.demo.shift.weeks.name',
        questionKey: 'common.demo.shift.weeks.question',
        hintKey: 'common.demo.shift.weeks.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 5,
        skip: a => a.repeat === 'once',
        fields: [
          {
            kind: 'date',
            name: 'firstDay',
            labelKey: 'common.demo.shift.weeks.first',
            required: true,
          },
          {
            kind: 'number',
            name: 'weeks',
            labelKey: 'common.demo.shift.weeks.count',
            required: true,
            min: 1,
            max: 52,
          },
        ],
        defaults: ({ answers }) => ({
          firstDay: nextWeekday(
            today(),
            Number(answers.weekday ?? data.history.weekday)
          ),
          weeks: '12',
        }),
        validate: (a, i18n) => {
          const first = parseLocalDate(a.firstDay ?? '');
          if (!first) return [];
          if (a.firstDay && a.firstDay < todayIso()) {
            return [
              { field: 'firstDay', key: 'common.demo.shift.when.pastDate' },
            ];
          }
          const weekday = Number(a.weekday);
          return first.getDay() === weekday
            ? []
            : [
                {
                  field: 'firstDay',
                  key: 'common.demo.shift.weeks.wrongDay',
                  params: { day: i18n.weekdayName(weekday) },
                },
              ];
        },
      },
      {
        id: 'people',
        nameKey: 'common.demo.shift.people.name',
        questionKey: 'common.demo.shift.people.question',
        hintKey: 'common.demo.shift.people.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 6,
        fields: [
          {
            kind: 'number',
            name: 'people',
            labelKey: 'common.demo.shift.people.field',
            required: true,
            min: 1,
            max: 500,
          },
        ],
        defaults: () => ({ people: String(data.history.people) }),
      },
      {
        id: 'where',
        nameKey: 'common.demo.shift.where.name',
        questionKey: 'common.demo.shift.where.question',
        hintKey: 'common.demo.shift.where.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 7,
        fields: [
          {
            kind: 'select',
            name: 'place',
            labelKey: 'common.demo.shift.where.field',
            required: true,
            options: data.places.map(p => ({ value: p.id, label: p.name })),
          },
        ],
        defaults: ({ answers }) => ({ place: program(answers)?.usualPlaceId }),
      },
      {
        id: 'skip',
        nameKey: 'common.demo.shift.skip.name',
        questionKey: 'common.demo.shift.skip.question',
        hintKey: 'common.demo.shift.skip.hint',
        helpSlug: NEW_SHIFT_SCHEDULE_HELP,
        helpStep: 8,
        skip: a => a.repeat === 'once',
        fields: [
          {
            kind: 'checkbox',
            name: 'skipHolidays',
            labelKey: 'common.demo.shift.skip.field',
          },
        ],
        defaults: () => ({ skipHolidays: true }),
      },
    ],
    review: {
      helpSlug: NEW_SHIFT_SCHEDULE_HELP,
      helpStep: 10,
      sentences(a, i18n) {
        const sentences: ReviewSentence[] = [];
        const dates = shiftDates(a, data.holidays);
        const start = i18n.formatTime(a.start ?? '');
        const end = i18n.formatTime(a.end ?? '');
        if (a.repeat === 'once') {
          sentences.push({
            key: 'common.demo.shift.review.once',
            params: { date: i18n.formatDate(a.date ?? ''), start, end },
            stepId: 'when-once',
          });
        } else {
          sentences.push({
            pluralKey: 'common.demo.shift.review.weekly',
            count: dates.length,
            params: {
              day: i18n.weekdayName(Number(a.weekday)),
              start,
              end,
              first: i18n.formatDate(dates[0] ?? ''),
            },
            stepId: 'when-weekly',
          });
        }
        sentences.push({
          pluralKey: 'common.demo.shift.review.people',
          count: parseNumber(a.people ?? '') ?? 0,
          params: { place: place(a)?.name ?? '' },
          stepId: 'people',
        });
        sentences.push({
          key: 'common.demo.shift.review.program',
          params: {
            program: program(a)?.name ?? '',
            role: role(a)?.name ?? '',
          },
          stepId: 'program',
        });
        if (a.repeat === 'weekly') {
          sentences.push({
            key: a.skipHolidays
              ? 'common.demo.shift.review.skipHolidays'
              : 'common.demo.shift.review.keepHolidays',
            stepId: 'skip',
          });
        }
        return sentences;
      },
      preview(a, i18n) {
        const dates = shiftDates(a, data.holidays);
        const shown = dates.slice(0, 3);
        const more = dates.length - shown.length;
        const times = i18n.formatTimeRange(a.start ?? '', a.end ?? '');
        return (
          <div className="pw-preview">
            <p className="pw-preview__title">{role(a)?.name}</p>
            <p className="pw-preview__meta">
              <Icon name="list" size="sm" />
              {program(a)?.name}
            </p>
            <p className="pw-preview__meta">
              <Icon name="place" size="sm" />
              {place(a)?.name}
            </p>
            <p className="pw-preview__meta">
              <Icon name="clock" size="sm" />
              {times}
            </p>
            <ul className="pw-preview__dates">
              {shown.map(day => (
                <li key={day}>
                  <Icon name="calendar" size="sm" />
                  {i18n.formatDate(day, 'full')}
                </li>
              ))}
              {more > 0 && (
                <li className="pw-preview__more">
                  {i18n.plural('common.demo.shift.preview.more', more)}
                </li>
              )}
            </ul>
          </div>
        );
      },
    },
    draftTitle: (a, i18n) =>
      program(a)?.name ?? i18n.t('common.demo.shift.title'),
    async publish(a) {
      const dates = shiftDates(a, data.holidays);
      const recordId = await save(a, dates);
      return {
        message: { pluralKey: 'common.demo.shift.done', count: dates.length },
        recordId,
      };
    },
    whatsNext: () => [
      {
        id: 'share',
        labelKey: 'common.demo.shift.next.share',
        icon: 'share',
        onSelect: onPractice,
      },
      {
        id: 'waiver',
        labelKey: 'common.demo.shift.next.waiver',
        icon: 'waiver',
        onSelect: onPractice,
      },
      {
        id: 'invite',
        labelKey: 'common.demo.shift.next.invite',
        icon: 'invite',
        onSelect: onPractice,
      },
    ],
  };
}
