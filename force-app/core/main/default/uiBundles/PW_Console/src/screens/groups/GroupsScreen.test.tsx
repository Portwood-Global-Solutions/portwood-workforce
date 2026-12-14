import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type GroupMemberView,
  type GroupView,
  type MemberInput,
  type PersonSummary,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { GroupScreen } from './GroupScreen';
import { GroupsScreen } from './GroupsScreen';
import { NewGroupScreen } from './NewGroupScreen';
import { allMembers, groupLink, publishGroup, writeMembers } from './groups';

const RIVERA = 'a0GPW0000000000101';
const OAK = 'a0GPW0000000000102';
const MARIA = '003PW0000000000201';
const CARLOS = '003PW0000000000202';
const ANA = '003PW0000000000203';
const BEN = '003PW0000000000204';
const LEO = '003PW0000000000205';

function group(overrides: Partial<GroupView> = {}): GroupView {
  return sample('GroupView', {
    groupId: RIVERA,
    name: 'Rivera Family',
    kind: 'Family',
    leaderName: 'Maria Rivera',
    memberCount: 3,
    hoursThisYear: 12,
    accountId: null,
    ...overrides,
  }) as GroupView;
}

function member(
  contactId: string,
  name: string,
  overrides: Partial<GroupMemberView> = {}
) {
  return sample('GroupMemberView', {
    memberId: `a0MPW${contactId.slice(5)}`,
    contactId,
    name,
    role: 'Member',
    minor: false,
    waiverCurrent: true,
    ...overrides,
  }) as GroupMemberView;
}

function person(contactId: string, name: string): PersonSummary {
  return sample('PersonSummary', {
    contactId,
    name,
    email: null,
  }) as PersonSummary;
}

const PEOPLE = [
  person(MARIA, 'Maria Rivera'),
  person(CARLOS, 'Carlos Rivera'),
  person(ANA, 'Ana Ruiz'),
];

function transportWith(options: MockTransportOptions = {}) {
  return createMockTransport({
    ...options,
    handlers: {
      'Groups.listGroups': () => [group()],
      'People.listPeople': ({ query }) => ({
        people: PEOPLE.filter(p =>
          p.name.toLowerCase().includes(query.text.toLowerCase())
        ),
        pageNumber: 1,
        hasMore: false,
      }),
      'Groups.saveGroup': ({ draft }) =>
        group({
          groupId: draft.groupId ?? RIVERA,
          name: draft.name,
          kind: draft.kind,
        }),
      'Groups.addMembers': ({ members }) =>
        members.map((m: MemberInput, i: number) =>
          member(
            m.contactId ?? LEO,
            m.contactId ? `Person ${i}` : `${m.firstName} ${m.lastName}`,
            {
              role: m.role,
            }
          )
        ),
      ...options.handlers,
    },
  });
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

function renderList(options: MockTransportOptions = {}) {
  const transport = transportWith(options);
  const view = renderWithProviders(
    <GroupsScreen client={createConsoleClient(transport)} />,
    {
      route: '/groups',
    }
  );
  return { transport, view };
}

function renderWizard(options: MockTransportOptions = {}) {
  const transport = transportWith(options);
  renderWithProviders(
    <NewGroupScreen client={createConsoleClient(transport)} />,
    {
      route: '/groups/new',
    }
  );
  return transport;
}

function renderGroup(
  members: GroupMemberView[],
  options: MockTransportOptions = {}
) {
  const transport = transportWith({
    ...options,
    handlers: {
      'Groups.getGroup': () => ({
        details: group({
          groupId: OAK,
          name: 'Oak Street Neighbors',
          kind: 'Community Group',
          leaderName: '',
        }),
        members,
      }),
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <GroupScreen client={createConsoleClient(transport)} />,
    {
      route: groupLink(OAK),
    }
  );
  return { transport, view };
}

const user = () => userEvent.setup();

async function findAndAdd(
  u: ReturnType<typeof userEvent.setup>,
  text: string,
  name: string,
  role: string
) {
  await u.clear(screen.getByLabelText(en['groups.adder.search']));
  await u.type(screen.getByLabelText(en['groups.adder.search']), text);
  await u.click(
    screen.getByRole('button', { name: en['groups.adder.searchButton'] })
  );
  await u.click(
    await screen.findByRole('radio', { name: new RegExp(`^${name}`) })
  );
  await u.selectOptions(screen.getByLabelText(en['groups.adder.role']), role);
  await u.click(screen.getByRole('button', { name: en['groups.adder.add'] }));
}

async function next(u: ReturnType<typeof userEvent.setup>) {
  await u.click(
    screen.getByRole('button', {
      name: new RegExp(`^${en['common.action.next']}`),
    })
  );
}

describe('Groups list (GRP-004)', () => {
  it('lists groups from listGroups, sorted by name, with the people and leader', async () => {
    const { transport, view } = renderList({
      handlers: {
        'Groups.listGroups': () => [
          group(),
          group({ groupId: OAK, name: 'Oak Street Neighbors', leaderName: '' }),
        ],
      },
    });
    expect(
      await screen.findByRole('rowheader', { name: 'Rivera Family' })
    ).toBeInTheDocument();
    expect(calls(transport, 'Groups.listGroups')[0]?.input).toEqual({
      sortBy: 'Name',
    });
    expect(
      screen.getByText(en['groups.list.caption'].replace('{count}', '2'))
    ).toBeInTheDocument();
    expect(screen.getByText(en['groups.list.noLeader'])).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'Open Rivera Family' })
    ).toHaveAttribute('href', expect.stringContaining(groupLink(RIVERA)));
    await expectNoAxeViolations(view.container);
  });

  it('asks the service for the picked order', async () => {
    const u = user();
    const { transport } = renderList();
    await screen.findByRole('rowheader', { name: 'Rivera Family' });
    await u.selectOptions(
      screen.getByLabelText(en['groups.list.sort']),
      'Largest'
    );
    await waitFor(() =>
      expect(calls(transport, 'Groups.listGroups').at(-1)?.input).toEqual({
        sortBy: 'Largest',
      })
    );
  });

  it('pages 200 groups by keyboard, 25 at a time', async () => {
    const u = user();
    const many = Array.from({ length: 200 }, (_, i) =>
      group({
        groupId: `a0GPW${String(i).padStart(13, '0')}`,
        name: `Group ${String(i + 1).padStart(3, '0')}`,
      })
    );
    renderList({ handlers: { 'Groups.listGroups': () => many } });
    await screen.findByRole('rowheader', { name: 'Group 001' });
    expect(screen.getAllByRole('rowheader')).toHaveLength(25);
    const nextButton = screen.getByRole('button', {
      name: en['groups.list.next'],
    });
    nextButton.focus();
    for (let i = 0; i < 7; i += 1) await u.keyboard('{Enter}');
    expect(
      screen.getByRole('rowheader', { name: 'Group 200' })
    ).toBeInTheDocument();
    expect(nextButton).toBeDisabled();
  });

  it('says what to do when there are no groups, and offers a retry when the list fails', async () => {
    renderList({ handlers: { 'Groups.listGroups': () => [] } });
    expect(
      await screen.findByText(en['groups.list.empty'])
    ).toBeInTheDocument();
    expect(
      screen.getAllByRole('link', { name: en['groups.list.new'] })
    ).toHaveLength(2);
  });

  it('shows a Try again button when listGroups fails', async () => {
    renderList({ failures: { 'Groups.listGroups': 'PW_Error_Validation' } });
    expect(
      await screen.findByRole('button', { name: /try again/i })
    ).toBeInTheDocument();
  });
});

describe('New group wizard (GRP-004)', () => {
  it('reaches Publish with the blue button only and saves the group and its person', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = renderWizard();
      },
      answers: {
        details: { groupName: 'Rivera Family' },
        members: { memberWay: 'new', lastName: 'Rivera' },
      },
    });
    expect(visited).toEqual(['details', 'members', 'review']);
    expect(calls(transport, 'Groups.saveGroup')[0]?.input).toEqual({
      draft: {
        groupId: null,
        name: 'Rivera Family',
        kind: 'Family',
        leaderContactId: null,
      },
    });
    expect(calls(transport, 'Groups.addMembers')[0]?.input).toEqual({
      groupId: RIVERA,
      members: [
        {
          firstName: '',
          lastName: 'Rivera',
          email: null,
          birthdate: null,
          role: 'Member',
        },
      ],
    });
  });

  it('reaches Publish by keyboard alone', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => renderWizard(),
      answers: {
        details: { groupName: 'Rivera Family' },
        members: { memberWay: 'new', lastName: 'Rivera' },
      },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('creates a family with a leader, a member, and a new minor', async () => {
    const u = user();
    const transport = renderWizard();
    await u.type(
      await screen.findByLabelText(en['groups.wizard.details.groupName']),
      'Rivera Family'
    );
    await next(u);
    await screen.findByRole('heading', {
      name: en['groups.wizard.members.question'],
    });
    await findAndAdd(u, 'Maria', 'Maria Rivera', 'Leader');
    await findAndAdd(u, 'Carlos', 'Carlos Rivera', 'Member');
    await u.click(screen.getByRole('radio', { name: en['groups.adder.new'] }));
    await u.type(
      screen.getByLabelText(new RegExp(`^${en['groups.adder.firstName']}`)),
      'Leo'
    );
    await u.type(screen.getByLabelText(en['groups.adder.lastName']), 'Rivera');
    await u.selectOptions(
      screen.getByLabelText(en['groups.adder.role']),
      'Minor'
    );
    await u.click(screen.getByRole('button', { name: en['groups.adder.add'] }));
    expect(
      screen.getByText(en['groups.adder.minorBirthdate'])
    ).toBeInTheDocument();
    await u.type(
      screen.getByLabelText(en['groups.adder.birthdate']),
      '2011-05-01'
    );
    await u.click(screen.getByRole('button', { name: en['groups.adder.add'] }));
    const list = screen.getByRole('table', {
      name: en['groups.adder.caption'].replace('{count}', '3'),
    });
    expect(
      within(list)
        .getAllByRole('rowheader')
        .map(c => c.textContent)
    ).toEqual(['Maria Rivera', 'Carlos Rivera', 'Leo Rivera']);
    await next(u);
    expect(
      await screen.findByText(
        en['groups.wizard.review.leader'].replace('{name}', 'Maria Rivera')
      )
    ).toBeInTheDocument();
    await u.click(
      screen.getByRole('button', {
        name: new RegExp(en['common.action.publish']),
      })
    );
    await waitFor(() =>
      expect(calls(transport, 'Groups.addMembers')).toHaveLength(1)
    );
    expect(calls(transport, 'Groups.saveGroup')[0]?.input).toMatchObject({
      draft: { name: 'Rivera Family', kind: 'Family', leaderContactId: MARIA },
    });
    expect(calls(transport, 'Groups.addMembers')[0]?.input).toEqual({
      groupId: RIVERA,
      members: [
        { contactId: CARLOS, firstName: '', lastName: '', role: 'Member' },
        {
          firstName: 'Leo',
          lastName: 'Rivera',
          email: null,
          birthdate: '2011-05-01',
          role: 'Minor',
        },
      ],
    });
  });

  it('never lists a person twice, and allows one leader', async () => {
    const u = user();
    renderWizard();
    await u.type(
      await screen.findByLabelText(en['groups.wizard.details.groupName']),
      'Oak Street'
    );
    await next(u);
    await screen.findByRole('heading', {
      name: en['groups.wizard.members.question'],
    });
    await findAndAdd(u, 'Ana', 'Ana Ruiz', 'Leader');
    await findAndAdd(u, 'Ana', 'Ana Ruiz', 'Member');
    expect(
      screen.getByText(en['groups.adder.already'].replace('{name}', 'Ana Ruiz'))
    ).toBeInTheDocument();
    await findAndAdd(u, 'Maria', 'Maria Rivera', 'Leader');
    await next(u);
    expect(
      await screen.findAllByText(en['groups.wizard.members.twoLeaders'])
    ).not.toHaveLength(0);
    await expectNoAxeViolations(document.body);
  });

  it('shows the minor-needs-guardian message on the People step when Publish fails with it', async () => {
    const u = user();
    renderWizard({
      failures: { 'Groups.addMembers': 'PW_Error_Grp_Minor_Needs_Guardian' },
    });
    await u.type(
      await screen.findByLabelText(en['groups.wizard.details.groupName']),
      'Northside High Key Club'
    );
    await next(u);
    await screen.findByRole('heading', {
      name: en['groups.wizard.members.question'],
    });
    await u.click(screen.getByRole('radio', { name: en['groups.adder.new'] }));
    await u.type(
      screen.getByLabelText(new RegExp(`^${en['groups.adder.firstName']}`)),
      'Leo'
    );
    await u.type(screen.getByLabelText(en['groups.adder.lastName']), 'Rivera');
    await u.selectOptions(
      screen.getByLabelText(en['groups.adder.role']),
      'Minor'
    );
    await u.type(
      screen.getByLabelText(en['groups.adder.birthdate']),
      '2011-05-01'
    );
    await next(u);
    await u.click(
      await screen.findByRole('button', {
        name: new RegExp(en['common.action.publish']),
      })
    );
    expect(
      (await screen.findAllByText(en['groups.error.minorNeedsGuardian'])).length
    ).toBeGreaterThan(0);
    expect(
      screen.getByRole('heading', {
        name: en['groups.wizard.members.question'],
      })
    ).toBeInTheDocument();
  });

  it('shows the validation message on the group step when saveGroup refuses', async () => {
    const u = user();
    renderWizard({ failures: { 'Groups.saveGroup': 'PW_Error_Validation' } });
    await u.type(
      await screen.findByLabelText(en['groups.wizard.details.groupName']),
      'Rivera Family'
    );
    await next(u);
    await screen.findByRole('heading', {
      name: en['groups.wizard.members.question'],
    });
    await findAndAdd(u, 'Ana', 'Ana Ruiz', 'Member');
    await next(u);
    await u.click(
      await screen.findByRole('button', {
        name: new RegExp(en['common.action.publish']),
      })
    );
    expect(
      (await screen.findAllByText(en['shared.error.validation'])).length
    ).toBeGreaterThan(0);
    expect(
      screen.getByLabelText(en['groups.wizard.details.groupName'])
    ).toBeInTheDocument();
  });
});

describe('publishGroup and the People answers', () => {
  it('names a new person as leader once they are a contact, and reuses the saved group on a retry', async () => {
    const transport = transportWith();
    const client = createConsoleClient(transport);
    const saved: { groupId?: string } = {};
    await publishGroup(
      client,
      {
        name: ' Cole Family ',
        kind: 'Family',
        members: [
          {
            name: 'Ben Cole',
            lastName: 'Cole',
            firstName: 'Ben',
            role: 'Leader',
          },
        ],
      },
      saved
    );
    const saves = calls(transport, 'Groups.saveGroup').map(c => c.input);
    expect(saves).toEqual([
      {
        draft: {
          groupId: null,
          name: 'Cole Family',
          kind: 'Family',
          leaderContactId: null,
        },
      },
      {
        draft: {
          groupId: RIVERA,
          name: 'Cole Family',
          kind: 'Family',
          leaderContactId: LEO,
        },
      },
    ]);
    expect(saved.groupId).toBe(RIVERA);
  });

  it('counts a person filled in but not added yet, once', () => {
    const ana = { contactId: ANA, name: 'Ana Ruiz', role: 'Member' as const };
    const ben = { contactId: BEN, name: 'Ben Cole', role: 'Member' as const };
    expect(
      allMembers({ members: writeMembers([ana]), pending: JSON.stringify(ben) })
    ).toEqual([ana, ben]);
    expect(
      allMembers({ members: writeMembers([ana]), pending: JSON.stringify(ana) })
    ).toEqual([ana]);
    expect(allMembers({ members: 'not json', pending: '' })).toEqual([]);
  });
});

describe('One group (GRP-004)', () => {
  it('shows the people, names Ana the leader, and says she can sign up members', async () => {
    const u = user();
    const { transport, view } = renderGroup([
      member(ANA, 'Ana Ruiz'),
      member(BEN, 'Ben Cole', { waiverCurrent: false }),
    ]);
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Oak Street Neighbors',
      })
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['groups.group.leader.none'])
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['groups.group.waiverMissing'])
    ).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
    await u.selectOptions(
      screen.getByLabelText(en['groups.group.leader.field']),
      ANA
    );
    await u.click(
      screen.getByRole('button', { name: en['groups.group.leader.save'] })
    );
    await waitFor(() =>
      expect(calls(transport, 'Groups.saveGroup')).toHaveLength(1)
    );
    expect(calls(transport, 'Groups.saveGroup')[0]?.input).toEqual({
      draft: {
        groupId: OAK,
        name: 'Oak Street Neighbors',
        kind: 'Community Group',
        leaderContactId: ANA,
        accountId: null,
      },
    });
    expect(calls(transport, 'Groups.getGroup')).toHaveLength(2);
  });

  it('adds a person who is already in another group', async () => {
    const u = user();
    const { transport } = renderGroup([member(BEN, 'Ben Cole')]);
    await screen.findByRole('heading', {
      level: 1,
      name: 'Oak Street Neighbors',
    });
    await findAndAdd(u, 'Ana', 'Ana Ruiz', 'Member');
    await waitFor(() =>
      expect(calls(transport, 'Groups.addMembers')).toHaveLength(1)
    );
    expect(calls(transport, 'Groups.addMembers')[0]?.input).toEqual({
      groupId: OAK,
      members: [
        { contactId: ANA, firstName: '', lastName: '', role: 'Member' },
      ],
    });
  });

  it('explains why a minor cannot be added', async () => {
    const u = user();
    renderGroup([member(BEN, 'Ben Cole')], {
      failures: { 'Groups.addMembers': 'PW_Error_Grp_Minor_Needs_Guardian' },
    });
    await screen.findByRole('heading', {
      level: 1,
      name: 'Oak Street Neighbors',
    });
    await u.click(screen.getByRole('radio', { name: en['groups.adder.new'] }));
    await u.type(screen.getByLabelText(en['groups.adder.lastName']), 'Rivera');
    await u.selectOptions(
      screen.getByLabelText(en['groups.adder.role']),
      'Minor'
    );
    await u.type(
      screen.getByLabelText(en['groups.adder.birthdate']),
      '2011-05-01'
    );
    await u.click(screen.getByRole('button', { name: en['groups.adder.add'] }));
    expect(
      await screen.findByText(en['groups.error.minorNeedsGuardian'])
    ).toBeInTheDocument();
  });

  it('says the group is gone when getGroup answers Not found', async () => {
    renderGroup([], { failures: { 'Groups.getGroup': 'PW_Error_Not_Found' } });
    expect(
      await screen.findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['groups.group.back'] })
    ).toBeInTheDocument();
  });
});
