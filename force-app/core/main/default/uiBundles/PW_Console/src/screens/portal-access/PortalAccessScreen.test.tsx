import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type PersonSummary,
  type RecordResult,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { contactFixtures } from '@/test/fixtures';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import { PortalAccessScreen } from './PortalAccessScreen';
import { readContactIds, RESULTS_PAGE_SIZE, sortResults } from './portalAccess';

const [sam, maya] = contactFixtures as [
  (typeof contactFixtures)[number],
  (typeof contactFixtures)[number],
];
const ana = sam.Id;
const samId = maya.Id;

/** The fixture people as People.listPeople answers them. */
const directory: PersonSummary[] = contactFixtures.map(contact => ({
  contactId: contact.Id,
  name: contact.Name,
  email: contact.Email,
  volunteerStatus: contact.PW_Volunteer_Status__c,
  chapterName: null,
}));

/** 200 Contact Ids shaped like the fixtures' Ids. */
const twoHundred = Array.from(
  { length: 200 },
  (_, index) => `003PW${String(index + 1).padStart(10, '0')}YAA`
);

function setup(options: MockTransportOptions = {}, route = '/portal-access') {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Setup.getSettings': () =>
        sample('SettingsView', { identityMode: 'Large' }),
      'PortalIdentity.revokeSessions': ({ contactIds }) =>
        contactIds.length * 2,
      'PortalIdentity.createPortalUsers': ({ contactIds }) =>
        contactIds.map(recordId => ({ recordId, success: true })),
      'People.listPeople': ({ query }) => ({
        people: directory.filter(person =>
          person.name.toLowerCase().includes(query.text.toLowerCase())
        ),
        pageNumber: 1,
        hasMore: false,
      }),
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  const view = renderWithProviders(
    <PortalAccessScreen client={createConsoleClient(transport)} />,
    { route }
  );
  return { transport, user, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const peopleBox = () =>
  screen.getByLabelText(en['portalAccess.search.label'], { exact: false });

/** Find each person by name and tick them: no Contact Id is typed. */
async function listPeople(
  user: ReturnType<typeof userEvent.setup>,
  ids: string[]
) {
  for (const id of ids) {
    const name = directory.find(person => person.contactId === id)!.name;
    await user.clear(peopleBox());
    await user.type(peopleBox(), name);
    await user.click(await screen.findByRole('checkbox', { name }));
  }
}

describe('Portal access (IDN-003)', () => {
  it('renders from the mock transport with every word from the catalog', async () => {
    setup();
    expect(
      screen.getByRole('heading', { level: 1, name: en['portalAccess.title'] })
    ).toBeInTheDocument();
    expect(screen.getByText(en['portalAccess.intro'])).toBeInTheDocument();
    expect(
      await screen.findByRole('button', {
        name: en['portalAccess.create.button'],
      })
    ).toBeInTheDocument();
  });

  it('ends every session for the people listed through revokeSessions and says how many', async () => {
    const { transport, user } = setup({
      handlers: { 'PortalIdentity.revokeSessions': () => 2 },
    });
    await listPeople(user, [ana]);
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.end.button'] })
    );
    expect(
      await screen.findByText(
        en['portalAccess.end.done.other'].replace('{count}', '2')
      )
    ).toBeInTheDocument();
    expect(calls(transport, 'PortalIdentity.revokeSessions')[0]?.input).toEqual(
      { contactIds: [ana] }
    );
  });

  it('fills the list from the deep link a record page opens', () => {
    setup({}, `/portal-access?contact=${ana}&contact=${samId}`);
    for (const id of [ana, samId]) {
      expect(
        screen.getByText(
          en['portalAccess.picked.fromRecord'].replace('{id}', id)
        )
      ).toBeInTheDocument();
    }
  });

  it('makes portal users through createPortalUsers and lists each result in plain words', async () => {
    const { transport, user } = setup({
      handlers: {
        'PortalIdentity.createPortalUsers': () => [
          { recordId: ana, success: true },
          { recordId: samId, success: false, errorKey: 'PW_Error_Validation' },
        ],
      },
    });
    await listPeople(user, [ana, samId]);
    await user.click(
      await screen.findByRole('button', {
        name: en['portalAccess.create.button'],
      })
    );
    const table = await screen.findByRole('table');
    const rows = within(table).getAllByRole('row').slice(1);
    // The one to fix comes first.
    expect(within(rows[0]!).getByText(maya.Name)).toBeInTheDocument();
    expect(
      within(rows[0]!).getByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(within(rows[1]!).getByText(sam.Name)).toBeInTheDocument();
    expect(
      within(rows[1]!).getByText(en['portalAccess.results.ready'])
    ).toBeInTheDocument();
    expect(
      calls(transport, 'PortalIdentity.createPortalUsers')[0]?.input
    ).toEqual({ contactIds: [ana, samId] });
  });

  it('hides Create portal users in small org mode and says why', async () => {
    setup({
      handlers: {
        'Setup.getSettings': () =>
          sample('SettingsView', { identityMode: 'Small' }),
      },
    });
    expect(
      await screen.findByText(en['portalAccess.create.smallMode'])
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: en['portalAccess.create.button'] })
    ).not.toBeInTheDocument();
  });

  it('shows the PW_Error_Feature_Off message in plain words when the call is refused', async () => {
    const { user } = setup({
      failures: { 'PortalIdentity.createPortalUsers': 'PW_Error_Feature_Off' },
    });
    await listPeople(user, [ana]);
    await user.click(
      await screen.findByRole('button', {
        name: en['portalAccess.create.button'],
      })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.featureOff']
    );
  });

  it('shows the PW_Error_Too_Many message in plain words on the list', async () => {
    const { user } = setup({
      failures: { 'PortalIdentity.revokeSessions': 'PW_Error_Too_Many' },
    });
    await listPeople(user, [ana]);
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.end.button'] })
    );
    await waitFor(() =>
      expect(peopleBox()).toHaveAccessibleDescription(
        expect.stringContaining(en['shared.error.tooMany'])
      )
    );
  });

  it('checks the list before calling anything', async () => {
    const { transport, user } = setup();
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.end.button'] })
    );
    expect(peopleBox()).toHaveAccessibleDescription(
      expect.stringContaining(en['portalAccess.people.blank'])
    );
    expect(calls(transport, 'PortalIdentity.revokeSessions')).toHaveLength(0);
  });

  it('leaves out anything in a record link that is not a Contact Id', async () => {
    const { transport, user } = setup({}, '/portal-access?contact=Ana');
    expect(screen.getByText(en['portalAccess.picked.none'])).toBeVisible();
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.end.button'] })
    );
    expect(peopleBox()).toHaveAccessibleDescription(
      expect.stringContaining(en['portalAccess.people.blank'])
    );
    expect(calls(transport, 'PortalIdentity.revokeSessions')).toHaveLength(0);
  });

  it('reads Ids one a line, leaves out repeats, and refuses more than 200', () => {
    expect(readContactIds(`${ana}\n\n${ana}, ${samId}`)).toEqual({
      ok: true,
      contactIds: [ana, samId],
    });
    expect(
      readContactIds([...twoHundred, `003PW9999999999YAA`].join('\n'))
    ).toEqual({
      ok: false,
      key: 'portalAccess.people.tooMany',
    });
    expect(readContactIds('001PW0000000001AAA')).toMatchObject({
      ok: false,
      key: 'portalAccess.people.badId',
    });
  });

  it('keeps 200 results usable with the keyboard alone: paged, sorted, and axe-clean', async () => {
    const results: RecordResult[] = twoHundred.map((recordId, index) => ({
      recordId,
      success: index % 10 !== 0,
      errorKey: index % 10 === 0 ? 'PW_Error_Validation' : null,
    }));
    const { user, view } = setup(
      { handlers: { 'PortalIdentity.createPortalUsers': () => results } },
      `/portal-access?${twoHundred.map(id => `contact=${id}`).join('&')}`
    );
    await screen.findByRole('button', {
      name: en['portalAccess.create.button'],
    });
    // Tab from the last person on the list to End sessions, then to Create
    // portal users.
    const removes = screen.getAllByRole('button', {
      name: new RegExp(
        en['portalAccess.picked.remove'].replace('{name}', '').trim()
      ),
    });
    expect(removes).toHaveLength(200);
    removes.at(-1)!.focus();
    await user.tab();
    expect(
      screen.getByRole('button', { name: en['portalAccess.end.button'] })
    ).toHaveFocus();
    await user.tab();
    expect(
      screen.getByRole('button', { name: en['portalAccess.create.button'] })
    ).toHaveFocus();
    await user.keyboard('{Enter}');
    const table = await screen.findByRole('table');
    expect(within(table).getAllByRole('row')).toHaveLength(
      RESULTS_PAGE_SIZE + 1
    );
    const sorted = sortResults(results);
    expect(within(table).getAllByRole('row')[1]).toHaveTextContent(
      sorted[0]!.recordId!
    );
    expect(sorted.slice(0, 20).every(result => !result.success)).toBe(true);
    expect(
      screen.getByText(
        en['portalAccess.results.page']
          .replace('{page}', '1')
          .replace('{pages}', '8')
      )
    ).toBeInTheDocument();
    const next = screen.getByRole('button', {
      name: en['portalAccess.results.next'],
    });
    next.focus();
    await user.keyboard('{Enter}');
    expect(
      screen.getByText(
        en['portalAccess.results.page']
          .replace('{page}', '2')
          .replace('{pages}', '8')
      )
    ).toBeInTheDocument();
    expect(
      within(screen.getByRole('table')).getAllByRole('row')[1]
    ).toHaveTextContent(sorted[RESULTS_PAGE_SIZE]!.recordId!);
    await expectNoAxeViolations(view.container);
  });
});
