// Groups (GRP-004): the list, the New group wizard, and one group with its people and leader.
import type {
  ConsoleClient,
  GroupKind,
  GroupMemberView,
  GroupRole,
  GroupSort,
  GroupView,
  MemberInput,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import {
  labeledErrorKey,
  type Answers,
  type ReviewSentence,
  type WizardDefinition,
  type WizardErrorTarget,
} from '@/wizard';
import { createElement } from 'react';
import { MembersStep } from './MemberAdder';

export const GROUPS_ROUTE = '/groups';
export const NEW_GROUP_ROUTE = '/groups/new';
export const GROUP_ROUTE = '/groups/view';
export const NEW_GROUP_WIZARD_ID = 'grp-new-group';
export const GROUPS_HELP = 'manage-groups-and-families';
export const GROUPS_PAGE_SIZE = 25;
const NAME_MAX = 80;

export const KINDS: { value: GroupKind; key: MessageKey }[] = [
  { value: 'Family', key: 'groups.kind.family' },
  { value: 'Company Team', key: 'groups.kind.companyTeam' },
  { value: 'School', key: 'groups.kind.school' },
  { value: 'Faith Group', key: 'groups.kind.faithGroup' },
  { value: 'Community Group', key: 'groups.kind.communityGroup' },
  { value: 'Other', key: 'groups.kind.other' },
];

export const ROLES: { value: GroupRole; key: MessageKey }[] = [
  { value: 'Member', key: 'groups.role.member' },
  { value: 'Leader', key: 'groups.role.leader' },
  { value: 'Minor', key: 'groups.role.minor' },
];

export const SORTS: { value: GroupSort; key: MessageKey }[] = [
  { value: 'Name', key: 'groups.list.sort.name' },
  { value: 'Newest', key: 'groups.list.sort.newest' },
  { value: 'Largest', key: 'groups.list.sort.largest' },
];

export function kindKey(kind: GroupKind): MessageKey {
  return KINDS.find(k => k.value === kind)?.key ?? 'groups.kind.other';
}

export function roleKey(role: GroupRole): MessageKey {
  return ROLES.find(r => r.value === role)?.key ?? 'groups.role.member';
}

/** Where one group opens. */
export function groupLink(groupId: string): string {
  return `${GROUP_ROUTE}?group=${encodeURIComponent(groupId)}`;
}

/** One person on the list to add: someone found (contactId) or someone new. */
export interface MemberDraft {
  contactId?: string;
  name: string;
  firstName?: string;
  lastName?: string;
  email?: string;
  birthdate?: string;
  role: GroupRole;
}

/** The list lives in one wizard answer, so drafts keep it. */
export function readMembers(value: unknown): MemberDraft[] {
  if (typeof value !== 'string' || value === '') return [];
  try {
    const parsed: unknown = JSON.parse(value);
    return Array.isArray(parsed) ? (parsed as MemberDraft[]) : [];
  } catch {
    return [];
  }
}

/** A person filled in on the People step but not added to the list yet. */
export function readPending(value: unknown): MemberDraft | null {
  if (typeof value !== 'string' || value === '') return null;
  try {
    const parsed = JSON.parse(value) as MemberDraft | null;
    return parsed && typeof parsed.name === 'string' ? parsed : null;
  } catch {
    return null;
  }
}

/** Everyone the wizard will add: the list, plus a person filled in but not added. */
export function allMembers(answers: {
  members?: unknown;
  pending?: unknown;
}): MemberDraft[] {
  const members = readMembers(answers.members);
  const pending = readPending(answers.pending);
  return pending && !members.some(m => samePerson(m, pending))
    ? [...members, pending]
    : members;
}

export function writeMembers(members: MemberDraft[]): string {
  return JSON.stringify(members);
}

/** The same person twice: the same contact, or a new person with the same name and birthdate. */
export function samePerson(a: MemberDraft, b: MemberDraft): boolean {
  if (a.contactId || b.contactId) return a.contactId === b.contactId;
  return (
    a.name.toLocaleLowerCase() === b.name.toLocaleLowerCase() &&
    (a.birthdate ?? '') === (b.birthdate ?? '')
  );
}

export function toMemberInput(member: MemberDraft): MemberInput {
  return member.contactId
    ? {
        contactId: member.contactId,
        firstName: '',
        lastName: '',
        role: member.role,
      }
    : {
        firstName: (member.firstName ?? '').trim(),
        lastName: (member.lastName ?? '').trim(),
        email: member.email?.trim() || null,
        birthdate: member.birthdate || null,
        role: member.role,
      };
}

/** Saves the group, adds its people, and names the leader. A retry reuses the saved group. */
export async function publishGroup(
  client: ConsoleClient,
  answers: { name: string; kind: GroupKind; members: MemberDraft[] },
  saved: { groupId?: string }
): Promise<GroupView> {
  const name = answers.name.trim();
  const leader = answers.members.find(m => m.role === 'Leader');
  const knownLeader = leader?.contactId ?? null;
  let group = await client.groups.saveGroup({
    draft: {
      groupId: saved.groupId ?? null,
      name,
      kind: answers.kind,
      leaderContactId: knownLeader,
    },
  });
  saved.groupId = group.groupId;
  const rest = answers.members.filter(
    m => !knownLeader || m.contactId !== knownLeader
  );
  const added: GroupMemberView[] =
    rest.length > 0
      ? await client.groups.addMembers({
          groupId: group.groupId,
          members: rest.map(toMemberInput),
        })
      : [];
  if (leader && !knownLeader) {
    const newLeader = added.find(m => m.role === 'Leader');
    if (newLeader) {
      group = await client.groups.saveGroup({
        draft: {
          groupId: group.groupId,
          name,
          kind: answers.kind,
          leaderContactId: newLeader.contactId,
        },
      });
    }
  }
  return group;
}

const STEP_FOR_ERROR: Partial<
  Record<MessageKey, { stepId: string; field?: string }>
> = {
  'groups.error.minorNeedsGuardian': { stepId: 'members' },
  'shared.error.validation': { stepId: 'details', field: 'groupName' },
};

/** A failed Publish shows its plain message on the step that fixes it. */
export function publishError(
  error: unknown
): WizardErrorTarget<NewGroupAnswers> | null {
  const key = labeledErrorKey(error);
  if (!key) return null;
  return { key, ...STEP_FOR_ERROR[key] };
}

export type NewGroupAnswers = Answers & {
  groupName?: string;
  kind?: string;
  members?: string;
  pending?: string;
};

export function createNewGroupWizard(
  client: ConsoleClient
): WizardDefinition<NewGroupAnswers> {
  const help = { helpSlug: GROUPS_HELP };
  const saved: { groupId?: string } = {};
  return {
    id: NEW_GROUP_WIZARD_ID,
    titleKey: 'groups.wizard.title',
    steps: [
      {
        id: 'details',
        nameKey: 'groups.wizard.details.name',
        questionKey: 'groups.wizard.details.question',
        hintKey: 'groups.wizard.details.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'groupName',
            labelKey: 'groups.wizard.details.groupName',
            required: true,
            maxLength: NAME_MAX,
          },
          {
            kind: 'select',
            name: 'kind',
            labelKey: 'groups.wizard.details.kind',
            required: true,
            options: (_answers, i18n) =>
              KINDS.map(k => ({ value: k.value, label: i18n.t(k.key) })),
          },
        ],
        defaults: () => ({ kind: 'Family' }),
      },
      {
        id: 'members',
        nameKey: 'groups.wizard.members.name',
        questionKey: 'groups.wizard.members.question',
        hintKey: 'groups.wizard.members.hint',
        ...help,
        helpStep: 3,
        fields: [],
        content: context => createElement(MembersStep, { client, context }),
        validate: a => {
          const members = allMembers(a);
          if (members.length === 0)
            return [{ key: 'groups.wizard.members.none' }];
          return members.filter(m => m.role === 'Leader').length > 1
            ? [{ key: 'groups.wizard.members.twoLeaders' }]
            : [];
        },
      },
    ],
    review: {
      ...help,
      helpStep: 4,
      sentences: (a, i18n): ReviewSentence[] => {
        const members = allMembers(a);
        const leader = members.find(m => m.role === 'Leader');
        return [
          {
            key: 'groups.wizard.review.name',
            params: { name: (a.groupName ?? '').trim() },
            stepId: 'details',
          },
          {
            key: 'groups.wizard.review.kind',
            params: { kind: i18n.t(kindKey((a.kind ?? 'Other') as GroupKind)) },
            stepId: 'details',
          },
          {
            key: 'groups.wizard.review.people',
            params: {
              count: i18n.formatNumber(members.length),
              names: members.map(m => m.name).join(', '),
            },
            stepId: 'members',
          },
          leader
            ? {
                key: 'groups.wizard.review.leader',
                params: { name: leader.name },
                stepId: 'members',
              }
            : { key: 'groups.wizard.review.noLeader', stepId: 'members' },
        ];
      },
    },
    draftTitle: a => (a.groupName ?? '').trim(),
    async publish(a) {
      const members = allMembers(a);
      const group = await publishGroup(
        client,
        {
          name: a.groupName ?? '',
          kind: (a.kind ?? 'Other') as GroupKind,
          members,
        },
        saved
      );
      return {
        message: {
          key: 'groups.wizard.done',
          params: { name: group.name, count: members.length },
        },
        recordId: group.groupId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? publishError(error) : null,
    whatsNext: ({ recordId }) => [
      ...(recordId
        ? [
            {
              id: 'open',
              labelKey: 'groups.wizard.next.open' as MessageKey,
              icon: 'people' as const,
              to: groupLink(recordId),
            },
          ]
        : []),
      {
        id: 'list',
        labelKey: 'groups.wizard.next.list' as MessageKey,
        icon: 'list' as const,
        to: GROUPS_ROUTE,
      },
    ],
  };
}
