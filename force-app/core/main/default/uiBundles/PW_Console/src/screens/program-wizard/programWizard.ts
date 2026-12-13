// The New program wizard (SHF-004): name, roles, and who checks hours, then
// Publish. Stop saves the program as a Draft through saveProgramDraft.
import { createElement } from 'react';
import {
  PwApiError,
  type ConsoleClient,
  type LocationSummary,
  type ProgramDraft,
  type ProgramView,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import { Notice } from '@/ui';
import type {
  Answers,
  DraftAdapter,
  ReviewSentence,
  WizardDefinition,
  WizardDraft,
  WizardErrorTarget,
} from '@/wizard';

export const PROGRAM_WIZARD_ID = 'shf-program-wizard';
export const PROGRAM_WIZARD_HELP = 'start-a-new-program';
export const PROGRAMS_ROUTE = '/programs';
export const NEW_PROGRAM_ROUTE = '/programs/new';
export const NEW_SCHEDULE_ROUTE = '/schedules/new';

type HoursApprover = ProgramDraft['hoursApprover'];

export type ProgramAnswers = Answers & {
  /** Set once the program is saved (Stop or Publish), so it is never made twice. */
  programId?: string;
  name?: string;
  roles?: string;
  hoursApprover?: string;
  /** The place each new role gets (SHF-010); blank leaves it for later. */
  locationId?: string;
};

const HOURS: { value: HoursApprover; key: string }[] = [
  { value: 'Org Default', key: 'orgDefault' },
  { value: 'Automatic', key: 'automatic' },
  { value: 'Coordinator', key: 'coordinator' },
  { value: 'Shift Lead', key: 'lead' },
];

const ROLE_NAME_MAX = 80;

/** The role names typed one per line, trimmed, blank lines and repeats left out. */
export function roleNames(text: string | undefined): string[] {
  const seen = new Set<string>();
  const names: string[] = [];
  for (const line of (text ?? '').split(/\r?\n/)) {
    const name = line.trim();
    const folded = name.toLocaleLowerCase();
    if (name && !seen.has(folded)) {
      seen.add(folded);
      names.push(name);
    }
  }
  return names;
}

function hoursApprover(a: ProgramAnswers): HoursApprover {
  return HOURS.find(h => h.value === a.hoursApprover)?.value ?? 'Org Default';
}

/** The wizard's answers as the service's ProgramDraft. */
export function toProgramDraft(a: ProgramAnswers): ProgramDraft {
  return {
    programId: a.programId || undefined,
    name: (a.name ?? '').trim(),
    hoursApprover: hoursApprover(a),
    roles: roleNames(a.roles).map(name => ({
      name,
      locationId: a.locationId || undefined,
      visibility: 'Same as Program',
      requirementIds: [],
      skillIds: [],
    })),
  };
}

/** The catalog key for a service error, so the step shows it in plain words. */
export function errorMessageKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? 'common.error.generic';
  }
  return 'common.error.generic';
}

/** The step a service error belongs on. */
export function stepForError(labelKey: string): string {
  if (labelKey === 'PW_Error_Shf_No_Roles') return 'roles';
  if (labelKey === 'PW_Error_Validation') return 'name';
  return 'review';
}

/**
 * A refused Publish in plain words, on the step that fixes it (CON-003 error
 * mapper). A program someone deleted cannot be published, so the next try
 * makes a new one. Errors that are not service answers keep the generic message.
 */
export function programPublishError(
  error: unknown
): WizardErrorTarget<ProgramAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  const stepId = stepForError(error.labelKey);
  return {
    key: errorMessageKey(error),
    stepId: stepId === 'review' ? undefined : stepId,
    field: stepId === 'review' ? undefined : stepId,
    answers:
      error.labelKey === 'PW_Error_Not_Found'
        ? { programId: undefined }
        : undefined,
  };
}

/**
 * Stop saves the program itself as a Draft (with its roles), then keeps the
 * wizard draft with the program's id, so opening it again picks up the same
 * program.
 */
export function programDraftAdapter(
  base: DraftAdapter,
  client: ConsoleClient
): DraftAdapter {
  return {
    ...base,
    async saveDraft(draft: WizardDraft) {
      const answers = draft.answers as ProgramAnswers;
      if (!answers.name?.trim()) return base.saveDraft(draft);
      const saved = await client.shiftGeneration.saveProgramDraft({
        draft: toProgramDraft(answers),
      });
      return base.saveDraft({
        ...draft,
        answers: { ...answers, programId: saved.programId },
      });
    },
  };
}

/** The places the Where step offers: active ones only, by name. */
export function activePlaces(found: LocationSummary[]): LocationSummary[] {
  return found
    .filter(place => place.active)
    .sort((a, b) =>
      a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
    );
}

/**
 * The org's places, read once per wizard when the Where step opens. A failed
 * read leaves the list empty, so the step says so and the program can still
 * be made; the place can be added later.
 */
function placeList(client: ConsoleClient): PlaceList {
  const known = placeLists.get(client);
  if (known) return known;
  const list = newPlaceList(client);
  placeLists.set(client, list);
  return list;
}

type PlaceList = ReturnType<typeof newPlaceList>;

// One list per client, so the screen building its wizard again reads the
// places only once. It is read again after PLACES_FRESH_MS, so a place added
// meanwhile shows up the next time someone starts a program.
const placeLists = new WeakMap<ConsoleClient, PlaceList>();

export const PLACES_FRESH_MS = 60_000;

function newPlaceList(client: ConsoleClient) {
  let loading: Promise<LocationSummary[]> | undefined;
  let readAt = 0;
  const state = { places: [] as LocationSummary[], failed: false };
  return {
    state,
    load(): Promise<LocationSummary[]> {
      if (loading && Date.now() - readAt > PLACES_FRESH_MS) loading = undefined;
      readAt = loading ? readAt : Date.now();
      loading ??= client.shiftGeneration.listLocations({}).then(
        found => {
          state.failed = false;
          state.places = activePlaces(found);
          return state.places;
        },
        () => {
          state.failed = true;
          loading = undefined;
          return [];
        }
      );
      return loading;
    },
    nameOf(locationId: string | undefined): string | undefined {
      return state.places.find(place => place.locationId === locationId)?.name;
    },
  };
}

export interface ProgramWizardOptions {
  client: ConsoleClient;
  /** The org's programs, to catch a name already in use. */
  programs: ProgramView[];
}

export function createProgramWizard({
  client,
  programs,
}: ProgramWizardOptions): WizardDefinition<ProgramAnswers> {
  const help = { helpSlug: PROGRAM_WIZARD_HELP };
  const places = placeList(client);
  // Read the places now, so a draft reopened on the review step can still
  // read its place back.
  void places.load();
  return {
    id: PROGRAM_WIZARD_ID,
    titleKey: 'programs.wizard.title',
    steps: [
      {
        id: 'name',
        nameKey: 'programs.wizard.name.name',
        questionKey: 'programs.wizard.name.question',
        hintKey: 'programs.wizard.name.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'name',
            labelKey: 'programs.wizard.name.field',
            labelHidden: true,
            required: true,
            maxLength: 80,
          },
        ],
        validate: a => {
          const name = (a.name ?? '').trim().toLocaleLowerCase();
          const taken = programs.some(
            p =>
              p.programId !== a.programId &&
              p.name.trim().toLocaleLowerCase() === name
          );
          return taken
            ? [{ field: 'name', key: 'programs.wizard.name.taken' }]
            : [];
        },
      },
      {
        id: 'where',
        nameKey: 'programs.wizard.where.name',
        questionKey: 'programs.wizard.where.question',
        hintKey: 'programs.wizard.where.hint',
        ...help,
        helpStep: 2,
        content: ({ i18n }) =>
          places.state.places.length > 0
            ? null
            : createElement(
                Notice,
                { tone: 'info' },
                i18n.t(
                  places.state.failed
                    ? 'programs.wizard.where.loadFailed'
                    : 'programs.wizard.where.none'
                )
              ),
        fields: [
          {
            kind: 'select',
            name: 'locationId',
            labelKey: 'programs.wizard.where.field',
            options: async () =>
              (await places.load()).map(place => ({
                value: place.locationId,
                label: place.name,
              })),
          },
        ],
      },
      {
        id: 'roles',
        nameKey: 'programs.wizard.roles.name',
        questionKey: 'programs.wizard.roles.question',
        hintKey: 'programs.wizard.roles.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'textarea',
            name: 'roles',
            labelKey: 'programs.wizard.roles.field',
            required: true,
            rows: 5,
          },
        ],
        validate: a => {
          const names = roleNames(a.roles);
          if (names.length === 0)
            return [{ field: 'roles', key: 'shiftGeneration.error.noRoles' }];
          return names.some(n => n.length > ROLE_NAME_MAX)
            ? [{ field: 'roles', key: 'programs.wizard.roles.tooLong' }]
            : [];
        },
      },
      {
        id: 'hours',
        nameKey: 'programs.wizard.hours.name',
        questionKey: 'programs.wizard.hours.question',
        hintKey: 'programs.wizard.hours.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'radioCards',
            name: 'hoursApprover',
            labelKey: 'programs.wizard.hours.field',
            labelHidden: true,
            required: true,
            options: HOURS.map(h => ({
              value: h.value,
              labelKey: `programs.wizard.hours.${h.key}` as MessageKey,
              hintKey: `programs.wizard.hours.${h.key}Hint` as MessageKey,
              icon: h.value === 'Automatic' ? 'check' : 'people',
            })),
          },
        ],
        defaults: () => ({ hoursApprover: 'Org Default' }),
      },
    ],
    review: {
      ...help,
      helpStep: 4,
      sentences: (a, i18n): ReviewSentence[] => {
        const names = roleNames(a.roles);
        const hours = HOURS.find(h => h.value === hoursApprover(a));
        return [
          {
            key: 'programs.wizard.review.name',
            params: { name: (a.name ?? '').trim() },
            stepId: 'name',
          },
          places.nameOf(a.locationId)
            ? {
                key: 'programs.wizard.review.where',
                params: { place: places.nameOf(a.locationId) ?? '' },
                stepId: 'where',
              }
            : { key: 'programs.wizard.review.noWhere', stepId: 'where' },
          {
            pluralKey: 'programs.wizard.review.roles',
            count: names.length,
            params: { roles: i18n.formatList(names) },
            stepId: 'roles',
          },
          {
            key: 'programs.wizard.review.hours',
            params: {
              who: i18n.t(
                `programs.wizard.hours.${hours?.key ?? 'orgDefault'}` as MessageKey
              ),
            },
            stepId: 'hours',
          },
        ];
      },
    },
    draftTitle: (a, i18n) => a.name?.trim() || i18n.t('programs.wizard.title'),
    async publish(a) {
      const saved = await client.shiftGeneration.saveProgramDraft({
        draft: toProgramDraft(a),
      });
      const published = await client.shiftGeneration.publishProgram({
        programId: saved.programId,
      });
      return {
        message: {
          key: 'programs.wizard.done',
          params: { name: published.name },
        },
        recordId: published.programId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? programPublishError(error) : null,
    whatsNext: result => [
      {
        id: 'schedule',
        labelKey: 'programs.wizard.next.schedule',
        icon: 'calendar',
        to: result.recordId
          ? `${NEW_SCHEDULE_ROUTE}?program=${encodeURIComponent(result.recordId)}`
          : NEW_SCHEDULE_ROUTE,
      },
      {
        id: 'programs',
        labelKey: 'programs.wizard.next.list',
        icon: 'list',
        to: PROGRAMS_ROUTE,
      },
    ],
  };
}
