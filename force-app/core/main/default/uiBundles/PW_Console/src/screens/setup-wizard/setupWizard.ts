// The Set up Portwood wizard (SET-004): organization, sign-in, team, portal,
// and sample data, then Finish saves them through the Setup service (SET-001).
import {
  PwApiError,
  type ConsoleClient,
  type IdentityMode,
  type PermissionAssignment,
  type SampleSize,
  type SetupStatus,
  type StaffUserView,
} from '@/api/generated';
import type { MessageKey, MessageRef, Translator } from '@/i18n';
import type {
  PublishResult,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';
import { createElement } from 'react';
import { PortalCheck } from './PortalCheck';
import {
  GROUPS,
  JOB_PREFIX,
  setupErrorKey,
  type SetupAnswers,
} from './setupAnswers';
import { TeamStep } from './TeamStep';

export const SETUP_WIZARD_ID = 'setup-wizard';
export const SETUP_HELP = 'set-up-portwood';
export const SETUP_ROUTE = '/setup';
const NO_SAMPLE = 'None';

const MODES: { value: IdentityMode; key: string }[] = [
  { value: 'Small', key: 'small' },
  { value: 'Large', key: 'large' },
  { value: 'Both', key: 'both' },
];

const SIZES: { value: string; key: MessageKey }[] = [
  { value: NO_SAMPLE, key: 'setupScreen.sample.none' },
  { value: 'Small', key: 'setupScreen.sample.small' },
  { value: 'Medium', key: 'setupScreen.sample.medium' },
  { value: 'Large', key: 'setupScreen.sample.large' },
];

/** The browser's time zone, the likeliest answer. */
export function browserTimeZone(): string {
  return Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC';
}

/** Every time zone the browser knows, with the given one first if it is missing. */
export function timeZones(current: string): string[] {
  const known =
    typeof Intl.supportedValuesOf === 'function'
      ? Intl.supportedValuesOf('timeZone')
      : [];
  return known.includes(current) ? known : [current, ...known];
}

function mode(a: SetupAnswers): IdentityMode {
  return MODES.find(m => m.value === a.identityMode)?.value ?? 'Small';
}

/** The jobs picked on Your team that the person does not hold yet. */
export function newAssignments(
  a: SetupAnswers,
  users: StaffUserView[]
): PermissionAssignment[] {
  return users.flatMap(user => {
    const job = a[JOB_PREFIX + user.userId];
    const group = GROUPS.find(g => g.value === job)?.value;
    return group && !user.groups.includes(group)
      ? [{ userId: user.userId, groupName: group }]
      : [];
  });
}

const STEP_OF_ERROR: Record<string, { stepId: string; field?: string }> = {
  PW_Error_Validation: { stepId: 'organization', field: 'organizationName' },
  PW_Error_Too_Many: { stepId: 'team' },
};

/** A refused Finish in plain words, on the step that fixes it. */
export function setupPublishError(
  error: unknown
): WizardErrorTarget<SetupAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  return { key: setupErrorKey(error), ...STEP_OF_ERROR[error.labelKey] };
}

function teamSentence(
  a: SetupAnswers,
  users: StaffUserView[],
  i18n: Translator
): ReviewSentence {
  const picked = users.flatMap(user => {
    const group = GROUPS.find(g => g.value === a[JOB_PREFIX + user.userId]);
    return group ? [`${user.name} (${i18n.t(group.key)})`] : [];
  });
  return picked.length === 0
    ? { key: 'setupScreen.review.noTeam', stepId: 'team' }
    : {
        pluralKey: 'setupScreen.review.team',
        count: picked.length,
        params: { people: i18n.formatList(picked) },
        stepId: 'team',
      };
}

function doneMessage(failed: number, sample: number | null): MessageRef {
  if (failed > 0) {
    return { pluralKey: 'setupScreen.done.teamFailed', count: failed };
  }
  return sample === null
    ? { key: 'setupScreen.done' }
    : { pluralKey: 'setupScreen.done.sample', count: sample };
}

export interface SetupWizardOptions {
  client: ConsoleClient;
  status: SetupStatus;
  users: StaffUserView[];
}

export function createSetupWizard({
  client,
  status,
  users,
}: SetupWizardOptions): WizardDefinition<SetupAnswers> {
  const help = { helpSlug: SETUP_HELP };
  const portal = status.steps.find(step => step.stepKey === 'Portal');
  return {
    id: SETUP_WIZARD_ID,
    titleKey: 'setupScreen.title',
    steps: [
      {
        id: 'organization',
        nameKey: 'setupScreen.org.name',
        questionKey: 'setupScreen.org.question',
        hintKey: 'setupScreen.org.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'organizationName',
            labelKey: 'setupScreen.org.field',
            required: true,
            maxLength: 120,
          },
          {
            kind: 'select',
            name: 'timeZone',
            labelKey: 'setupScreen.org.timeZone',
            hintKey: 'setupScreen.org.timeZoneHint',
            required: true,
            options: a =>
              timeZones(a.timeZone || browserTimeZone()).map(zone => ({
                value: zone,
                label: zone,
              })),
          },
        ],
        defaults: () => ({ timeZone: browserTimeZone() }),
      },
      {
        id: 'signIn',
        nameKey: 'setupScreen.signIn.name',
        questionKey: 'setupScreen.signIn.question',
        hintKey: 'setupScreen.signIn.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'radioCards',
            name: 'identityMode',
            labelKey: 'setupScreen.signIn.question',
            labelHidden: true,
            required: true,
            options: MODES.map(m => ({
              value: m.value,
              labelKey: `setupScreen.signIn.${m.key}` as MessageKey,
              hintKey: `setupScreen.signIn.${m.key}Hint` as MessageKey,
              icon: m.value === 'Small' ? 'link' : 'people',
            })),
          },
        ],
        defaults: () => ({ identityMode: status.identityMode }),
      },
      {
        id: 'team',
        nameKey: 'setupScreen.team.name',
        questionKey: 'setupScreen.team.question',
        hintKey: 'setupScreen.team.hint',
        ...help,
        helpStep: 4,
        fields: [],
        content: ({ answers, setAnswer }) =>
          createElement(TeamStep, { users, answers, setAnswer }),
      },
      {
        id: 'portal',
        nameKey: 'setupScreen.portal.name',
        questionKey: 'setupScreen.portal.question',
        hintKey: 'setupScreen.portal.hint',
        ...help,
        helpStep: 5,
        fields: [],
        content: () =>
          createElement(PortalCheck, {
            client,
            done: portal?.done ?? false,
            setupUrl: portal?.setupUrl ?? undefined,
          }),
      },
      {
        id: 'sampleData',
        nameKey: 'setupScreen.sample.name',
        questionKey: 'setupScreen.sample.question',
        hintKey: 'setupScreen.sample.hint',
        ...help,
        helpStep: 6,
        fields: [
          {
            kind: 'radioCards',
            name: 'sampleSize',
            labelKey: 'setupScreen.sample.question',
            labelHidden: true,
            required: true,
            options: SIZES.map(s => ({ value: s.value, labelKey: s.key })),
          },
        ],
        defaults: () => ({ sampleSize: NO_SAMPLE }),
      },
    ],
    review: {
      ...help,
      helpStep: 7,
      sentences: (a, i18n): ReviewSentence[] => [
        {
          key: 'setupScreen.review.org',
          params: {
            name: (a.organizationName ?? '').trim(),
            timeZone: a.timeZone ?? '',
          },
          stepId: 'organization',
        },
        {
          key: 'setupScreen.review.signIn',
          params: {
            mode: i18n.t(
              `setupScreen.signIn.${MODES.find(m => m.value === mode(a))?.key ?? 'small'}` as MessageKey
            ),
          },
          stepId: 'signIn',
        },
        teamSentence(a, users, i18n),
        {
          key: 'setupScreen.review.sample',
          params: {
            size: i18n.t(
              SIZES.find(s => s.value === a.sampleSize)?.key ??
                'setupScreen.sample.none'
            ),
          },
          stepId: 'sampleData',
        },
      ],
    },
    draftTitle: (_a, i18n) => i18n.t('setupScreen.draftTitle'),
    async publish(a): Promise<PublishResult> {
      await client.setup.saveOrgProfile({
        input: {
          organizationName: (a.organizationName ?? '').trim(),
          identityMode: mode(a),
          timeZone: a.timeZone || browserTimeZone(),
        },
      });
      const assignments = newAssignments(a, users);
      const results = assignments.length
        ? await client.setup.assignPermissions({ assignments })
        : [];
      const size = SIZES.find(s => s.value === a.sampleSize)?.value;
      const sample =
        size && size !== NO_SAMPLE
          ? await client.setup.loadSampleData({ size: size as SampleSize })
          : null;
      return {
        message: doneMessage(results.filter(r => !r.success).length, sample),
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? setupPublishError(error) : null,
    whatsNext: () => [
      {
        id: 'program',
        labelKey: 'setupScreen.next.program',
        icon: 'add',
        to: '/programs/new',
      },
      {
        id: 'settings',
        labelKey: 'setupScreen.next.settings',
        icon: 'list',
        to: '/settings',
      },
      {
        id: 'home',
        labelKey: 'setupScreen.next.home',
        icon: 'home',
        to: '/',
      },
    ],
  };
}
