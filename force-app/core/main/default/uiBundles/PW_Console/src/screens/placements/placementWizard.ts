// The New placement wizard (PLC-002): find the person, pick them, the role,
// the supervisor, the schedule, and the dates. Publish saves the placement
// through Placements.savePlacement.
import { createElement } from 'react';
import {
  PwApiError,
  type ConsoleClient,
  type PersonSummary,
  type PlacementDraft,
  type ProgramView,
  type StaffUserView,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import { Notice } from '@/ui';
import type {
  Answers,
  ChoiceOption,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';

export const PLACEMENT_WIZARD_ID = 'placement-wizard';
export const PLACEMENTS_HELP = 'place-someone-in-an-ongoing-role';
export const PLACEMENTS_ROUTE = '/placements';
export const NEW_PLACEMENT_ROUTE = '/placements/new';
const PEOPLE_PAGE_SIZE = 25;

export type PlacementAnswers = Answers & {
  personSearch?: string;
  contactId?: string;
  roleId?: string;
  supervisorUserId?: string;
  scheduleText?: string;
  hoursPerWeek?: number | string;
  startDate?: string;
  endDate?: string;
};

/** One role a placement can use, named with its program. */
export interface RoleChoice {
  roleId: string;
  roleName: string;
  programName: string;
}

/** A service error's catalog key, so it shows in plain words. */
export function placementsErrorKey(error: unknown): MessageKey {
  return error instanceof PwApiError
    ? (keyByCustomLabel[error.labelKey] ?? 'common.error.generic')
    : 'common.error.generic';
}

const STEP_BY_ERROR: Record<string, { stepId: string; field?: string }> = {
  PW_Error_Validation: { stepId: 'term', field: 'startDate' },
  PW_Error_Plc_Overlap: { stepId: 'term', field: 'startDate' },
  PW_Error_Not_Found: { stepId: 'person', field: 'contactId' },
};

/** A refused Publish in plain words, on the step that fixes it. */
export function placementPublishError(
  error: unknown
): WizardErrorTarget<PlacementAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  return { key: placementsErrorKey(error), ...STEP_BY_ERROR[error.labelKey] };
}

/** Every role of the open programs, by program and then role. */
export function roleChoices(programs: ProgramView[]): RoleChoice[] {
  return programs
    .filter(p => p.status !== 'Closed')
    .flatMap(p =>
      p.roles.map(r => ({
        roleId: r.roleId,
        roleName: r.name,
        programName: p.name,
      }))
    );
}

function hours(value: PlacementAnswers['hoursPerWeek']): number | null {
  if (value === undefined || value === '') return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

export function toPlacementDraft(a: PlacementAnswers): PlacementDraft {
  return {
    placementId: null,
    contactId: a.contactId ?? '',
    roleId: a.roleId ?? '',
    supervisorUserId: a.supervisorUserId || null,
    scheduleText: (a.scheduleText ?? '').trim(),
    startDate: a.startDate ?? '',
    endDate: a.endDate || null,
    hoursPerWeek: hours(a.hoursPerWeek),
  };
}

export interface PlacementWizardOptions {
  client: ConsoleClient;
  roles: RoleChoice[];
  /** Staff who can supervise, by name. */
  staff: StaffUserView[];
  /** Today as YYYY-MM-DD, the first day's default. */
  today: string;
}

export function createPlacementWizard({
  client,
  roles,
  staff,
  today,
}: PlacementWizardOptions): WizardDefinition<PlacementAnswers> {
  const help = { helpSlug: PLACEMENTS_HELP };
  const people = new Map<string, PersonSummary>();
  const personName = (id?: string) => people.get(id ?? '')?.name ?? '';
  const role = (id?: string) => roles.find(r => r.roleId === id);
  const supervisor = (id?: string) => staff.find(s => s.userId === id)?.name;

  const findPeople = async (a: PlacementAnswers): Promise<ChoiceOption[]> => {
    const page = await client.people.listPeople({
      query: {
        text: (a.personSearch ?? '').trim(),
        pageSize: PEOPLE_PAGE_SIZE,
      },
    });
    for (const person of page.people) people.set(person.contactId, person);
    return page.people.map(p => ({
      value: p.contactId,
      label: p.name,
      hint: [p.email, p.chapterName].filter(Boolean).join(' · ') || undefined,
    }));
  };

  return {
    id: PLACEMENT_WIZARD_ID,
    titleKey: 'placements.wizard.title',
    steps: [
      {
        id: 'find',
        nameKey: 'placements.find.name',
        questionKey: 'placements.find.question',
        hintKey: 'placements.find.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'personSearch',
            labelKey: 'placements.find.field',
            required: true,
            maxLength: 80,
          },
        ],
        validate: a =>
          (a.personSearch ?? '').trim().length < 2
            ? [{ field: 'personSearch', key: 'placements.find.tooShort' }]
            : [],
      },
      {
        id: 'person',
        nameKey: 'placements.person.name',
        questionKey: 'placements.person.question',
        hintKey: 'placements.person.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'radioCards',
            name: 'contactId',
            labelKey: 'placements.person.field',
            labelHidden: true,
            required: true,
            options: findPeople,
          },
        ],
      },
      {
        id: 'role',
        nameKey: 'placements.role.name',
        questionKey: 'placements.role.question',
        hintKey: 'placements.role.hint',
        ...help,
        helpStep: 4,
        fields: [
          {
            kind: 'select',
            name: 'roleId',
            labelKey: 'placements.role.field',
            required: true,
            options: (_a, i18n) =>
              roles.map(r => ({
                value: r.roleId,
                label: i18n.t('placements.role.option', {
                  program: r.programName,
                  role: r.roleName,
                }),
              })),
          },
        ],
        content: roles.length
          ? undefined
          : ({ i18n }) =>
              createElement(Notice, {
                tone: 'info',
                title: i18n.t('placements.role.none'),
              }),
      },
      {
        id: 'supervisor',
        nameKey: 'placements.supervisor.name',
        questionKey: 'placements.supervisor.question',
        hintKey: 'placements.supervisor.hint',
        ...help,
        helpStep: 5,
        fields: [
          {
            kind: 'select',
            name: 'supervisorUserId',
            labelKey: 'placements.supervisor.field',
            options: [
              { value: '', labelKey: 'placements.supervisor.none' },
              ...staff.map(s => ({ value: s.userId, label: s.name })),
            ],
          },
        ],
      },
      {
        id: 'schedule',
        nameKey: 'placements.schedule.name',
        questionKey: 'placements.schedule.question',
        hintKey: 'placements.schedule.hint',
        ...help,
        helpStep: 6,
        fields: [
          {
            kind: 'text',
            name: 'scheduleText',
            labelKey: 'placements.schedule.field',
            required: true,
            maxLength: 255,
          },
          {
            kind: 'number',
            name: 'hoursPerWeek',
            labelKey: 'placements.schedule.hours',
            min: 0,
            max: 168,
            decimals: true,
          },
        ],
      },
      {
        id: 'term',
        nameKey: 'placements.term.name',
        questionKey: 'placements.term.question',
        hintKey: 'placements.term.hint',
        ...help,
        helpStep: 7,
        fields: [
          {
            kind: 'date',
            name: 'startDate',
            labelKey: 'placements.term.start',
            required: true,
          },
          { kind: 'date', name: 'endDate', labelKey: 'placements.term.end' },
        ],
        defaults: () => ({ startDate: today }),
        validate: a =>
          a.endDate && a.startDate && a.endDate < a.startDate
            ? [{ field: 'endDate', key: 'placements.term.endBeforeStart' }]
            : [],
      },
    ],
    review: {
      ...help,
      helpStep: 8,
      sentences: (a, i18n): ReviewSentence[] => {
        const picked = role(a.roleId);
        const boss = supervisor(a.supervisorUserId);
        const perWeek = hours(a.hoursPerWeek);
        const start = a.startDate ? i18n.formatDate(a.startDate) : '';
        return [
          {
            key: 'placements.review.person',
            params: {
              name: personName(a.contactId),
              role: picked?.roleName ?? '',
            },
            stepId: 'person',
          },
          boss
            ? {
                key: 'placements.review.supervisor',
                params: { supervisor: boss },
                stepId: 'supervisor',
              }
            : { key: 'placements.review.noSupervisor', stepId: 'supervisor' },
          {
            key: 'placements.review.schedule',
            params: { schedule: (a.scheduleText ?? '').trim() },
            stepId: 'schedule',
          },
          ...(perWeek === null
            ? []
            : [
                {
                  key: 'placements.review.hours' as const,
                  params: { hours: i18n.formatNumber(perWeek) },
                  stepId: 'schedule',
                },
              ]),
          a.endDate
            ? {
                key: 'placements.review.term',
                params: { start, end: i18n.formatDate(a.endDate) },
                stepId: 'term',
              }
            : {
                key: 'placements.review.openTerm',
                params: { start },
                stepId: 'term',
              },
        ];
      },
    },
    draftTitle: (a, i18n) => {
      const name = personName(a.contactId);
      return name
        ? i18n.t('placements.wizard.draftTitle', { name })
        : i18n.t('placements.wizard.draftUntitled');
    },
    async publish(a) {
      const saved = await client.placements.savePlacement({
        draft: toPlacementDraft(a),
      });
      return {
        message: {
          key: 'placements.done',
          params: { name: saved.contactName, role: saved.roleName },
        },
        recordId: saved.placementId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? placementPublishError(error) : null,
    whatsNext: () => [
      {
        id: 'list',
        labelKey: 'placements.next.list',
        icon: 'list',
        to: PLACEMENTS_ROUTE,
      },
      {
        id: 'another',
        labelKey: 'placements.next.another',
        icon: 'add',
        to: NEW_PLACEMENT_ROUTE,
      },
    ],
  };
}
