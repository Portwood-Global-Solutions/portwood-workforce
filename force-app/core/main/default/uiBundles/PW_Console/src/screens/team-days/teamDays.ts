// Team days (GRP-005): the request list, the Make shift wizard that turns one
// request into an event with reserved spots and a shift, and the partner report.
import {
  PwApiError,
  type ClosedDayFlag,
  type ConsoleClient,
  type ConvertTeamDay,
  type ProgramView,
  type RoleSummary,
  type TeamDayView,
} from '@/api/generated';
import { readSfdcEnv } from '@/host/sfdcEnv';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type { Answers, ReviewSentence, WizardDefinition } from '@/wizard';

export const TEAM_DAYS_ROUTE = '/groups/team-days';
export const MAKE_SHIFT_ROUTE = '/groups/team-days/make-shift';
export const PARTNER_REPORT_ROUTE = '/groups/team-days/partner-report';
export const MAKE_SHIFT_WIZARD_ID = 'grp-make-shift';
export const TEAM_DAYS_HELP = 'plan-a-company-team-day';
export const TEAM_DAYS_PAGE_SIZE = 25;
/** The most spots one team day may hold (the service's limit). */
export const MAX_SPOTS = 500;
const EVENT_NAME_MAX = 80;

/** Requests staff can still turn into a shift. */
export function isOpen(request: TeamDayView): boolean {
  return (
    (request.status === 'New' || request.status === 'In Review') &&
    !request.eventId
  );
}

/** Where Make shift opens for one request. */
export function makeShiftLink(requestId: string): string {
  return `${MAKE_SHIFT_ROUTE}?request=${encodeURIComponent(requestId)}`;
}

export type MakeShiftAnswers = Answers & {
  requestId?: string;
  programId?: string;
  roleId?: string;
  date?: string;
  start?: string;
  end?: string;
  spots?: string;
  eventName?: string;
};

/** Programs a team day can go in: the running ones, by name. */
export function activePrograms(programs: ProgramView[]): ProgramView[] {
  return programs
    .filter(p => p.status === 'Active')
    .sort((a, b) =>
      a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
    );
}

/** Only the roles of the picked program. */
export function rolesFor(
  programs: ProgramView[],
  programId: string | undefined
): RoleSummary[] {
  return programs.find(p => p.programId === programId)?.roles ?? [];
}

/** The closed date on a day, if the request has one there. */
export function closedOn(
  request: TeamDayView,
  day: string | undefined
): ClosedDayFlag | undefined {
  return request.closedDays.find(c => c.closedOn === day);
}

/** A day as YYYY-MM-DD, plus some days. */
function addDays(day: string, days: number): string {
  const at = new Date(`${day}T00:00:00`);
  at.setDate(at.getDate() + days);
  const month = String(at.getMonth() + 1).padStart(2, '0');
  const date = String(at.getDate()).padStart(2, '0');
  return `${at.getFullYear()}-${month}-${date}`;
}

/** The first day in the request's dates that is not closed, else its first day. */
export function firstOpenDay(request: TeamDayView): string | undefined {
  const first = request.earliestDate ?? undefined;
  const last = request.latestDate ?? first;
  if (!first || !last) return first;
  for (let day = first; day <= last; day = addDays(day, 1)) {
    if (!closedOn(request, day)) return day;
  }
  return first;
}

/** A day and a time of day, in the browser's time zone, as an ISO date-time. */
export function toIsoDateTime(date: string, time: string): string {
  return new Date(`${date}T${time}:00`).toISOString();
}

/** The wizard's answers as the service's ConvertTeamDay. */
export function toConvertTeamDay(a: MakeShiftAnswers): ConvertTeamDay {
  return {
    requestId: a.requestId ?? '',
    eventName: (a.eventName ?? '').trim(),
    programId: a.programId ?? '',
    roleId: a.roleId ?? '',
    startsAt: toIsoDateTime(a.date ?? '', a.start ?? ''),
    endsAt: toIsoDateTime(a.date ?? '', a.end ?? ''),
    reservedSpots: Number(a.spots ?? ''),
  };
}

/** The catalog key for a service error, so the step shows it in plain words. */
export function errorMessageKey(error: unknown): MessageKey {
  const labelKey = error instanceof PwApiError ? error.labelKey : '';
  return keyByCustomLabel[labelKey] ?? 'common.error.generic';
}

/** The step a service error belongs on. */
export function stepForError(labelKey: string): string {
  switch (labelKey) {
    case 'PW_Error_Validation':
      return 'role';
    case 'PW_Error_Shf_Ends_Before_Start':
      return 'when';
    default:
      return 'review';
  }
}

export interface MakeShiftOptions {
  client: ConsoleClient;
  request: TeamDayView;
  programs: ProgramView[];
  /** The event name the wizard fills in first, in the reader's language. */
  defaultEventName: string;
  /** Called with the answers when Publish fails, before the engine sees it. */
  onPublishError?: (
    error: unknown,
    answers: MakeShiftAnswers,
    draftId?: string
  ) => void;
}

/** The Make shift wizard for one request. */
export function createMakeShiftWizard({
  client,
  request,
  programs,
  defaultEventName,
  onPublishError,
}: MakeShiftOptions): WizardDefinition<MakeShiftAnswers> {
  const help = { helpSlug: TEAM_DAYS_HELP };
  const offered = activePrograms(programs);
  let eventId: string | null | undefined;
  return {
    id: MAKE_SHIFT_WIZARD_ID,
    titleKey: 'teamDays.wizard.title',
    steps: [
      {
        id: 'program',
        nameKey: 'teamDays.wizard.program.name',
        questionKey: 'teamDays.wizard.program.question',
        hintKey: 'teamDays.wizard.program.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'programId',
            labelKey: 'teamDays.wizard.program.field',
            labelHidden: true,
            required: offered.length > 0,
            options: offered.map(p => ({
              value: p.programId,
              label: p.name,
              icon: 'list',
            })),
          },
        ],
        defaults: () => ({
          requestId: request.requestId,
          ...(offered.length === 1 ? { programId: offered[0]?.programId } : {}),
        }),
        validate: () =>
          offered.length === 0
            ? [{ field: 'programId', key: 'teamDays.wizard.program.none' }]
            : [],
      },
      {
        id: 'role',
        nameKey: 'teamDays.wizard.role.name',
        questionKey: 'teamDays.wizard.role.question',
        hintKey: 'teamDays.wizard.role.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'select',
            name: 'roleId',
            labelKey: 'teamDays.wizard.role.field',
            labelHidden: true,
            required: true,
            options: a =>
              rolesFor(offered, a.programId).map(r => ({
                value: r.roleId,
                label: r.name,
              })),
          },
        ],
        defaults: ({ answers }) => {
          const roles = rolesFor(offered, answers.programId);
          return roles.length === 1 ? { roleId: roles[0]?.roleId } : {};
        },
        validate: a =>
          a.roleId &&
          !rolesFor(offered, a.programId).some(r => r.roleId === a.roleId)
            ? [{ field: 'roleId', key: 'teamDays.wizard.role.notInProgram' }]
            : [],
      },
      {
        id: 'when',
        nameKey: 'teamDays.wizard.when.name',
        questionKey: 'teamDays.wizard.when.question',
        hintKey: 'teamDays.wizard.when.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'date',
            name: 'date',
            labelKey: 'teamDays.wizard.when.date',
            required: true,
          },
          {
            kind: 'time',
            name: 'start',
            labelKey: 'teamDays.wizard.when.start',
            required: true,
          },
          {
            kind: 'time',
            name: 'end',
            labelKey: 'teamDays.wizard.when.end',
            required: true,
          },
        ],
        defaults: () => ({
          date: firstOpenDay(request),
          start: '09:00',
          end: '12:00',
        }),
        validate: (a, i18n) => {
          const closed = closedOn(request, a.date);
          if (closed) {
            return [
              {
                field: 'date',
                key: 'teamDays.wizard.when.closed',
                params: {
                  date: i18n.formatDate(closed.closedOn),
                  reason: closed.reason ?? '',
                },
              },
            ];
          }
          return a.start && a.end && a.end <= a.start
            ? [{ field: 'end', key: 'shiftGeneration.error.endsBeforeStart' }]
            : [];
        },
      },
      {
        id: 'spots',
        nameKey: 'teamDays.wizard.spots.name',
        questionKey: 'teamDays.wizard.spots.question',
        hintKey: 'teamDays.wizard.spots.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'number',
            name: 'spots',
            labelKey: 'teamDays.wizard.spots.field',
            labelHidden: true,
            required: true,
            min: 1,
            max: MAX_SPOTS,
          },
        ],
        defaults: () => ({ spots: String(request.headcount) }),
      },
      {
        id: 'eventName',
        nameKey: 'teamDays.wizard.eventName.name',
        questionKey: 'teamDays.wizard.eventName.question',
        hintKey: 'teamDays.wizard.eventName.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'eventName',
            labelKey: 'teamDays.wizard.eventName.field',
            labelHidden: true,
            required: true,
            maxLength: EVENT_NAME_MAX,
          },
        ],
        defaults: () => ({ eventName: defaultEventName }),
      },
    ],
    review: {
      ...help,
      helpStep: 3,
      sentences: (a, i18n): ReviewSentence[] => {
        const program = offered.find(p => p.programId === a.programId);
        const role = rolesFor(offered, a.programId).find(
          r => r.roleId === a.roleId
        );
        return [
          {
            key: 'teamDays.wizard.review.company',
            params: { company: request.companyName },
          },
          {
            key: 'teamDays.wizard.review.program',
            params: { program: program?.name ?? '', role: role?.name ?? '' },
            stepId: 'role',
          },
          {
            key: 'teamDays.wizard.review.when',
            params: {
              date: i18n.formatDate(a.date ?? '', 'full'),
              time: i18n.formatTimeRange(a.start ?? '', a.end ?? ''),
            },
            stepId: 'when',
          },
          {
            key: 'teamDays.wizard.review.spots',
            params: { spots: i18n.formatNumber(Number(a.spots ?? 0)) },
            stepId: 'spots',
          },
          {
            key: 'teamDays.wizard.review.eventName',
            params: { name: (a.eventName ?? '').trim() },
            stepId: 'eventName',
          },
        ];
      },
    },
    draftTitle: () => request.companyName,
    async publish(a, context) {
      try {
        const done = await client.groups.convertTeamDay({
          request: toConvertTeamDay({ ...a, requestId: request.requestId }),
        });
        eventId = done.eventId;
        return {
          message: {
            key: 'teamDays.wizard.done',
            params: { company: done.companyName },
          },
          recordId: done.eventId ?? done.requestId,
        };
      } catch (error) {
        onPublishError?.(error, a, context.draftId);
        throw error;
      }
    },
    whatsNext: () => [
      ...(eventId
        ? [
            {
              id: 'event',
              labelKey: 'teamDays.wizard.next.event' as MessageKey,
              icon: 'link' as const,
              onSelect: () => {
                window.open(
                  eventLink(eventId ?? '', readSfdcEnv().orgUrl),
                  '_blank',
                  'noopener'
                );
              },
            },
          ]
        : []),
      {
        id: 'list',
        labelKey: 'teamDays.wizard.next.list',
        icon: 'list',
        to: TEAM_DAYS_ROUTE,
      },
    ],
  };
}

/** The event's record page in the org. */
export function eventLink(eventId: string, orgUrl = ''): string {
  return `${orgUrl}/lightning/r/PW_Event__c/${encodeURIComponent(eventId)}/view`;
}
