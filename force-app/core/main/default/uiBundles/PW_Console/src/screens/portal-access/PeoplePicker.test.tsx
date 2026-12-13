import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type PeopleQuery,
  type PersonSummary,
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
import { describePerson, pickAll, SEARCH_PAGE_SIZE } from './portalAccess';

/** 200 people who all match "vol", sorted by name as the service sorts them. */
const crowd: PersonSummary[] = Array.from({ length: 200 }, (_, index) => {
  const fixture = contactFixtures[index % contactFixtures.length]!;
  const number = String(index + 1).padStart(3, '0');
  return {
    contactId: `003PW${String(index + 1).padStart(10, '0')}ZAA`,
    name: `${fixture.LastName} Volunteer ${number}`,
    email: fixture.Email,
    volunteerStatus: fixture.PW_Volunteer_Status__c,
    chapterName: null,
  };
}).sort((a, b) => a.name.localeCompare(b.name));

/** People.listPeople over the crowd: a page of matches at a time. */
function answer({ text, pageNumber, pageSize }: PeopleQuery) {
  const size = pageSize ?? 25;
  const page = pageNumber ?? 1;
  const matches = crowd.filter(person =>
    person.name.toLowerCase().includes(text.toLowerCase())
  );
  return {
    people: matches.slice((page - 1) * size, page * size),
    pageNumber: page,
    hasMore: matches.length > page * size,
  };
}

function renderPicker(options: MockTransportOptions = {}, route?: string) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Setup.getSettings': () =>
        sample('SettingsView', { identityMode: 'Large' }),
      'People.listPeople': ({ query }) => answer(query),
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <PortalAccessScreen client={createConsoleClient(transport)} />,
    route ? { route } : {}
  );
  const searches = () =>
    transport.calls
      .filter(call => call.key === 'People.listPeople')
      .map(call => (call.input as { query: PeopleQuery }).query);
  return { transport, view, searches, user: userEvent.setup() };
}

const searchBox = () =>
  screen.getByRole('textbox', {
    name: new RegExp(en['portalAccess.search.label']),
  });
const matchList = () =>
  screen.getByRole('list', { name: en['portalAccess.search.caption'] });
const pageLabel = (page: number) =>
  en['portalAccess.search.page'].replace('{page}', String(page));

describe('People picker on Portal access (IDN-010)', () => {
  it('renders the answer the generated mocks give, with every word from the catalog', async () => {
    // No handler for People.listPeople: the generated fixture answers.
    renderWithProviders(
      <PortalAccessScreen client={createConsoleClient(createMockTransport())} />
    );
    const user = userEvent.setup();
    const mocked = sample('PeoplePage').people[0]!;
    expect(screen.getByText(en['portalAccess.people.label'])).toBeVisible();
    expect(screen.getByText(en['portalAccess.people.hint'])).toBeVisible();
    expect(screen.getByText(en['portalAccess.picked.none'])).toBeVisible();
    await user.type(searchBox(), 'sa');
    expect(
      await screen.findByRole('checkbox', { name: mocked.name })
    ).toHaveAccessibleDescription(describePerson(mocked));
  });

  it('calls People.listPeople as the admin types, and pages the answers', async () => {
    const { user, searches } = renderPicker();
    await user.type(searchBox(), 'v');
    // One letter is not enough to search.
    await new Promise(resolve => setTimeout(resolve, 400));
    expect(searches()).toHaveLength(0);
    await user.type(searchBox(), 'ol');
    await within(
      await screen.findByRole('list', {
        name: en['portalAccess.search.caption'],
      })
    ).findAllByRole('checkbox');
    expect(searches()).toEqual([
      { text: 'vol', pageNumber: 1, pageSize: SEARCH_PAGE_SIZE },
    ]);
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.search.next'] })
    );
    expect(await screen.findByText(pageLabel(2))).toBeInTheDocument();
    expect(searches().at(-1)).toEqual({
      text: 'vol',
      pageNumber: 2,
      pageSize: SEARCH_PAGE_SIZE,
    });
    expect(
      within(matchList()).getAllByRole('checkbox')[0]
    ).toHaveAccessibleName(crowd[SEARCH_PAGE_SIZE]!.name);
  });

  it('sends the people picked to revokeSessions and createPortalUsers as Ids, with no Id typed', async () => {
    const { user, transport } = renderPicker({
      handlers: {
        'PortalIdentity.revokeSessions': () => 3,
        'PortalIdentity.createPortalUsers': ({ contactIds }) =>
          contactIds.map(recordId => ({ recordId, success: true })),
      },
    });
    const [first, second] = crowd as [PersonSummary, PersonSummary];
    await user.type(searchBox(), 'vol');
    await user.click(await screen.findByRole('checkbox', { name: first.name }));
    await user.click(screen.getByRole('checkbox', { name: second.name }));
    expect(
      screen.getByRole('heading', {
        name: en['portalAccess.picked.title.other'].replace('{count}', '2'),
      })
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.end.button'] })
    );
    await user.click(
      await screen.findByRole('button', {
        name: en['portalAccess.create.button'],
      })
    );
    await screen.findByRole('table');
    const sent = transport.calls
      .filter(call => call.key.startsWith('PortalIdentity.'))
      .map(call => call.input);
    expect(sent).toEqual([
      { contactIds: [first.contactId, second.contactId] },
      { contactIds: [first.contactId, second.contactId] },
    ]);
    // The results name the people, not their Ids.
    expect(
      within(screen.getByRole('table')).getByText(first.name)
    ).toBeInTheDocument();
  });

  it('takes a person off the list with Remove, and unticks them', async () => {
    const { user } = renderPicker();
    const [first] = crowd as [PersonSummary];
    await user.type(searchBox(), 'vol');
    const box = await screen.findByRole('checkbox', { name: first.name });
    await user.click(box);
    await user.click(
      screen.getByRole('button', {
        name: en['portalAccess.picked.remove'].replace('{name}', first.name),
      })
    );
    expect(box).not.toBeChecked();
    expect(screen.getByText(en['portalAccess.picked.none'])).toBeVisible();
  });

  it('says so when no one matches', async () => {
    const { user } = renderPicker();
    await user.type(searchBox(), 'zz');
    expect(
      await screen.findByText(en['portalAccess.search.none'])
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Validation message in plain words when the search fails with it', async () => {
    const { user } = renderPicker({
      failures: { 'People.listPeople': 'PW_Error_Validation' },
    });
    await user.type(searchBox(), 'vol{Enter}');
    await waitFor(() =>
      expect(searchBox()).toHaveAccessibleDescription(
        expect.stringContaining(en['shared.error.validation'])
      )
    );
  });

  it('asks for 2 letters when Enter is pressed too soon', async () => {
    const { user, searches } = renderPicker();
    await user.type(searchBox(), 'v{Enter}');
    expect(searchBox()).toHaveAccessibleDescription(
      expect.stringContaining(en['portalAccess.search.hint'])
    );
    expect(searches()).toHaveLength(0);
  });

  it('refuses a pick past 200 and says so', async () => {
    const outsider = sample('PersonSummary', {
      contactId: '003PW9999999999ZAA',
      name: 'Outside Person',
    });
    const full = crowd.map(person => `contact=${person.contactId}`).join('&');
    const { user } = renderPicker(
      {
        handlers: {
          'People.listPeople': () => ({
            people: [outsider],
            pageNumber: 1,
            hasMore: false,
          }),
        },
      },
      `/portal-access?${full}`
    );
    await user.type(searchBox(), 'Outside');
    const box = await screen.findByRole('checkbox', { name: outsider.name });
    await user.click(box);
    expect(box).not.toBeChecked();
    expect(searchBox()).toHaveAccessibleDescription(
      expect.stringContaining(en['portalAccess.people.tooMany'])
    );
    expect(
      screen.getByRole('heading', {
        name: en['portalAccess.picked.title.other'].replace('{count}', '200'),
      })
    ).toBeInTheDocument();
    // Pick everyone on this page is refused the same way.
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.search.pickPage'] })
    );
    expect(box).not.toBeChecked();
    expect(pickAll(crowd, [outsider])).toHaveLength(201);
  });

  it('keeps a search with 200 matches usable: paged, sorted, and reachable by keyboard', async () => {
    const { user, view } = renderPicker();
    await user.click(searchBox());
    await user.keyboard('vol');
    const first = await within(
      await screen.findByRole('list', {
        name: en['portalAccess.search.caption'],
      })
    ).findAllByRole('checkbox');
    // One page at a time, in the order the service sorts.
    expect(first).toHaveLength(SEARCH_PAGE_SIZE);
    expect(first.map(box => box.getAttribute('name'))).toEqual(
      crowd.slice(0, SEARCH_PAGE_SIZE).map(p => `person-${p.contactId}`)
    );
    expect(first[0]).toHaveAccessibleDescription(describePerson(crowd[0]!));
    // Tab from the search box to the first match and tick it with Space.
    await user.tab();
    expect(first[0]).toHaveFocus();
    await user.keyboard(' ');
    expect(first[0]).toBeChecked();
    // Reach More matches by keyboard and walk to the last page.
    const more = screen.getByRole('button', {
      name: en['portalAccess.search.next'],
    });
    for (let page = 2; page <= 200 / SEARCH_PAGE_SIZE; page += 1) {
      more.focus();
      await user.keyboard('{Enter}');
      expect(await screen.findByText(pageLabel(page))).toBeInTheDocument();
    }
    expect(more).toBeDisabled();
    // Pick everyone on the last page.
    await user.click(
      screen.getByRole('button', { name: en['portalAccess.search.pickPage'] })
    );
    expect(
      screen.getByRole('heading', {
        name: en['portalAccess.picked.title.other'].replace(
          '{count}',
          String(SEARCH_PAGE_SIZE + 1)
        ),
      })
    ).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
  });
});
