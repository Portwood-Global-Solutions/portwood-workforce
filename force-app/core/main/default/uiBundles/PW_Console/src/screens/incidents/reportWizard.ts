import {
  PwApiError,
  type ConsoleClient,
  type IncidentDraft,
  type IncidentKind,
  type IncidentSeverity,
  type IncidentView,
  type ShiftView,
  type YesNoUnsure,
} from '@/api/generated';
import type { Answers, ReviewSentence, WizardDefinition } from '@/wizard';
import {
  HURT_ANSWERS,
  hurtKey,
  INCIDENTS_HELP,
  INCIDENTS_ROUTE,
  KINDS,
  kindKey,
  SEVERITIES,
  severityKey,
  TEXT_MAX,
} from './incidents';

export const REPORT_WIZARD_ID = 'incidents.report';
/** The Where answer when the incident was not on a shift. */
export const NO_SHIFT = 'none';

export interface ReportAnswers extends Answers {
  kind?: string;
  severity?: string;
  anyoneHurt?: string;
  day?: string;
  time?: string;
  shiftId?: string;
  description?: string;
  whatWasDone?: string;
}

export interface ReportWizardOptions {
  client: ConsoleClient;
  /** The moment the wizard opened, for the When defaults and the shift happening now. */
  now: () => Date;
  onSaved: (incident: IncidentView) => void;
  onPublishError: (error: unknown, answers: ReportAnswers) => void;
}

const pad = (n: number) => String(n).padStart(2, '0');

/** A local day as yyyy-mm-dd. */
export function isoDay(at: Date): string {
  return `${at.getFullYear()}-${pad(at.getMonth() + 1)}-${pad(at.getDate())}`;
}

/** A local time as HH:mm. */
export function isoTime(at: Date): string {
  return `${pad(at.getHours())}:${pad(at.getMinutes())}`;
}

/** The answered day and time, as the instant the service stores. */
export function occurredAt(answers: ReportAnswers, now: Date): string {
  const day = answers.day || isoDay(now);
  const time = answers.time || isoTime(now);
  return new Date(`${day}T${time}`).toISOString();
}

/** The report the service takes, from the answers. */
export function toDraft(answers: ReportAnswers, now: Date): IncidentDraft {
  const shift = answers.shiftId;
  const done = (answers.whatWasDone ?? '').trim();
  return {
    shiftId: shift && shift !== NO_SHIFT ? shift : null,
    eventId: null,
    occurredAt: occurredAt(answers, now),
    kind: answers.kind as IncidentKind,
    severity: answers.severity as IncidentSeverity,
    anyoneHurt: answers.anyoneHurt as YesNoUnsure,
    description: (answers.description ?? '').trim(),
    involvedContactId: null,
    whatWasDone: done || null,
  };
}

/** The step to send someone back to when the service refuses the report. */
export function stepForError(error: unknown): string {
  const label = error instanceof PwApiError ? error.labelKey : '';
  return label === 'PW_Error_Not_Found' ? 'where' : 'what';
}

/** The shift running at the answered moment, if exactly one is. */
export function shiftAt(shifts: ShiftView[], at: string): ShiftView | null {
  const running = shifts.filter(
    shift => shift.startsAt <= at && at <= shift.endsAt
  );
  return running.length === 1 ? (running[0] ?? null) : null;
}

const help = { helpSlug: INCIDENTS_HELP };

/** Report an incident: what kind, how serious, anyone hurt, when, where, and what happened. */
export function createReportWizard({
  client,
  now,
  onSaved,
  onPublishError,
}: ReportWizardOptions): WizardDefinition<ReportAnswers> {
  const started = now();
  const shiftsByDay = new Map<string, Promise<ShiftView[]>>();
  // One call per day answered; without the calendar the report still goes in with no shift.
  const shiftsOn = (day: string) => {
    let found = shiftsByDay.get(day);
    if (!found) {
      found = client.shiftGeneration
        .listCalendar({
          query: {
            range: { startDate: day, endDate: day },
            programIds: [],
            locationIds: [],
          },
        })
        .catch(() => []);
      shiftsByDay.set(day, found);
    }
    return found;
  };

  return {
    id: REPORT_WIZARD_ID,
    titleKey: 'incidents.report.title',
    steps: [
      {
        id: 'kind',
        nameKey: 'incidents.report.kind.name',
        questionKey: 'incidents.report.kind.question',
        hintKey: 'incidents.report.kind.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'kind',
            labelKey: 'incidents.report.kind.field',
            labelHidden: true,
            required: true,
            options: KINDS.map(kind => ({
              value: kind,
              labelKey: kindKey(kind),
            })),
          },
        ],
      },
      {
        id: 'severity',
        nameKey: 'incidents.report.severity.name',
        questionKey: 'incidents.report.severity.question',
        hintKey: 'incidents.report.severity.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'severity',
            labelKey: 'incidents.report.severity.field',
            labelHidden: true,
            required: true,
            options: [...SEVERITIES].reverse().map(severity => ({
              value: severity,
              labelKey: severityKey(severity),
            })),
          },
        ],
      },
      {
        id: 'hurt',
        nameKey: 'incidents.report.hurt.name',
        questionKey: 'incidents.report.hurt.question',
        hintKey: 'incidents.report.hurt.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'anyoneHurt',
            labelKey: 'incidents.report.hurt.field',
            labelHidden: true,
            required: true,
            options: HURT_ANSWERS.map(answer => ({
              value: answer,
              labelKey: hurtKey(answer),
            })),
          },
        ],
      },
      {
        id: 'when',
        nameKey: 'incidents.report.when.name',
        questionKey: 'incidents.report.when.question',
        hintKey: 'incidents.report.when.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'date',
            name: 'day',
            labelKey: 'incidents.report.when.day',
            required: true,
            max: isoDay(started),
          },
          {
            kind: 'time',
            name: 'time',
            labelKey: 'incidents.report.when.time',
            required: true,
          },
        ],
        defaults: () => ({ day: isoDay(started), time: isoTime(started) }),
        validate: answers =>
          new Date(occurredAt(answers, started)).getTime() >
          now().getTime() + 5 * 60 * 1000
            ? [{ field: 'time', key: 'incidents.report.when.future' }]
            : [],
      },
      {
        id: 'where',
        nameKey: 'incidents.report.where.name',
        questionKey: 'incidents.report.where.question',
        hintKey: 'incidents.report.where.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'select',
            name: 'shiftId',
            labelKey: 'incidents.report.where.field',
            required: true,
            options: async answers => [
              { value: NO_SHIFT, labelKey: 'incidents.report.where.none' },
              ...(await shiftsOn(answers.day || isoDay(started))).map(
                shift => ({
                  value: shift.shiftId,
                  label: `${shift.roleName} (${shift.programName})`,
                })
              ),
            ],
          },
        ],
        defaults: async ({ answers }) => {
          const shifts = await shiftsOn(answers.day || isoDay(started));
          const running = shiftAt(shifts, occurredAt(answers, started));
          return { shiftId: running?.shiftId ?? NO_SHIFT };
        },
      },
      {
        id: 'what',
        nameKey: 'incidents.report.what.name',
        questionKey: 'incidents.report.what.question',
        hintKey: 'incidents.report.what.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'textarea',
            name: 'description',
            labelKey: 'incidents.report.what.field',
            labelHidden: true,
            required: true,
            maxLength: TEXT_MAX,
            rows: 5,
          },
        ],
      },
      {
        id: 'done',
        nameKey: 'incidents.report.done.name',
        questionKey: 'incidents.report.done.question',
        hintKey: 'incidents.report.done.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'textarea',
            name: 'whatWasDone',
            labelKey: 'incidents.report.done.field',
            labelHidden: true,
            maxLength: TEXT_MAX,
            rows: 4,
          },
        ],
      },
    ],
    review: {
      ...help,
      helpStep: 2,
      sentences: (answers, i18n): ReviewSentence[] => [
        {
          key: 'incidents.report.review.what',
          params: {
            kind: i18n.t(kindKey(answers.kind as IncidentKind)),
            severity: i18n.t(severityKey(answers.severity as IncidentSeverity)),
          },
          stepId: 'kind',
        },
        {
          key: 'incidents.report.review.hurt',
          params: {
            answer: i18n.t(hurtKey(answers.anyoneHurt as YesNoUnsure)),
          },
          stepId: 'hurt',
        },
        {
          key: 'incidents.report.review.when',
          params: {
            date: i18n.formatDate(answers.day ?? isoDay(started), 'long'),
            time: i18n.formatTime(answers.time ?? isoTime(started)),
          },
          stepId: 'when',
        },
        { key: 'incidents.report.review.told' },
      ],
    },
    draftTitle: (_answers, i18n) => i18n.t('incidents.report.title'),
    async publish(answers) {
      try {
        const saved = await client.incidents.reportIncident({
          draft: toDraft(answers, started),
        });
        onSaved(saved);
        return {
          message: {
            key: 'incidents.report.saved',
            params: { name: saved.name },
          },
          recordId: saved.incidentId,
        };
      } catch (error) {
        onPublishError(error, answers);
        throw error;
      }
    },
    whatsNext: () => [
      {
        id: 'list',
        labelKey: 'incidents.report.next.list',
        icon: 'list',
        to: INCIDENTS_ROUTE,
      },
    ],
  };
}
