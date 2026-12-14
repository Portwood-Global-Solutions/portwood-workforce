import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createFetchTransport, OPERATIONS, PwApiError } from '@/api/generated';
import { sample, type MockTransportOptions } from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { PortalProviders } from '../../App';
import { buildRoutes } from '../../routes';
import { expectNoAxeViolations } from '../../test/axe';
import {
  memorySessionStore,
  renderPortal,
  TEST_PAGES,
} from '../../test/portal';
import {
  DEVICES_PAGE_SIZE,
  sortDevices,
  toSave,
  type DeviceSession,
  type MyProfile,
} from './myProfile';
import { route } from './route';

const ANA: MyProfile = sample('MyProfile', {
  firstName: 'Ana',
  lastName: 'Ruiz',
  email: 'ana.ruiz@example.org',
  phone: '555-0100',
  mailingCity: 'Springfield',
  mailingPostalCode: '62701',
  emergencyContactName: 'Rosa Ruiz',
  emergencyContactPhone: '555-0101',
  preferredLanguage: 'en_US',
}) as MyProfile;

function device(
  sessionId: string,
  deviceLabel: string,
  current = false,
  lastUsedAt: string | null = '2026-12-12T15:00:00Z'
): DeviceSession {
  return {
    sessionId,
    deviceLabel,
    current,
    lastUsedAt,
    expiresAt: '2026-12-20T15:00:00Z',
  };
}

const LAPTOP = device('a0SPW0000000001AAA', "Ana's laptop", true);
const PHONE = device('a0SPW0000000002AAA', "Ana's phone");

const PAGES = [...TEST_PAGES, route];

function setup(
  options: MockTransportOptions = {},
  signedInAs: string | null = 'ana-key'
) {
  const user = userEvent.setup();
  const view = renderPortal({
    at: '/profile',
    signedInAs,
    pages: PAGES,
    ...options,
    handlers: {
      'PortalIdentity.getMyProfile': () => structuredClone(ANA),
      'PortalIdentity.saveMyProfile': ({ profile }) => structuredClone(profile),
      'PortalIdentity.listMySessions': () => [LAPTOP, PHONE],
      'PortalIdentity.revokeMySession': ({ sessionId }) =>
        [LAPTOP, PHONE].filter(d => d.sessionId !== sessionId),
      'PortalIdentity.referFriend': () => ({
        accepted: true,
        messageKey: 'myProfile.refer.sent',
      }),
      ...options.handlers,
    },
  });
  return { user, ...view };
}

const calls = (
  transport: { calls: { key: string; input: unknown }[] },
  key: string
) => transport.calls.filter(call => call.key === key);

const signedInCalls = (transport: { calls: { key: string }[] }) =>
  transport.calls.filter(
    call =>
      call.key !== 'PortalIdentity.whoAmI' &&
      OPERATIONS[call.key as keyof typeof OPERATIONS].audience === 'portal'
  );

const escape = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** A box by its label, with or without the optional tag. */
const box = (key: keyof typeof en) =>
  screen.getByLabelText(
    new RegExp(
      `^${escape(en[key])}\\s*(${escape(en['common.field.optional'])})?$`
    )
  );

async function loaded() {
  await screen.findByDisplayValue('ana.ruiz@example.org');
}

afterEach(() => vi.restoreAllMocks());

describe('My profile (IDN-005)', () => {
  it('shows the profile from getMyProfile with every word from the catalog', async () => {
    const { transport } = setup();
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: en['myProfile.title'],
      })
    ).toBeInTheDocument();
    await loaded();
    expect(box('myProfile.field.phone')).toHaveValue('555-0100');
    expect(box('myProfile.field.language')).toHaveValue('en_US');
    expect(calls(transport, 'PortalIdentity.getMyProfile')).toHaveLength(1);
  });

  it('saves a new phone through saveMyProfile and says so', async () => {
    const { user, transport } = setup();
    await loaded();
    await user.clear(box('myProfile.field.phone'));
    await user.type(box('myProfile.field.phone'), '555-0199');
    await user.click(
      screen.getByRole('button', { name: en['myProfile.save'] })
    );
    expect(await screen.findByText(en['myProfile.saved'])).toBeInTheDocument();
    expect(box('myProfile.field.phone')).toHaveValue('555-0199');
    expect(calls(transport, 'PortalIdentity.saveMyProfile')[0]?.input).toEqual({
      profile: { ...ANA, phone: '555-0199' },
    });
  });

  it('shows the PW_Error_Idn_Email_Taken message next to the email, using only the keyboard', async () => {
    const { user, container } = setup({
      failures: { 'PortalIdentity.saveMyProfile': 'PW_Error_Idn_Email_Taken' },
    });
    await loaded();
    const email = box('myProfile.field.email');
    email.focus();
    await user.clear(email);
    await user.type(email, 'ben.cole@example.org{Enter}');
    await waitFor(() =>
      expect(box('myProfile.field.email')).toHaveAccessibleDescription(
        expect.stringContaining(en['portalIdentity.error.emailTaken'])
      )
    );
    await expectNoAxeViolations(container);
  });

  it('shows the PW_Error_Validation message in plain words on the form', async () => {
    const { user } = setup({
      failures: { 'PortalIdentity.saveMyProfile': 'PW_Error_Validation' },
    });
    await loaded();
    await user.click(
      screen.getByRole('button', { name: en['myProfile.save'] })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.validation']
    );
  });

  it('asks for the required answers before calling anything', async () => {
    const { user, transport } = setup();
    await loaded();
    await user.clear(box('myProfile.field.firstName'));
    await user.click(
      screen.getByRole('button', { name: en['myProfile.save'] })
    );
    expect(box('myProfile.field.firstName')).toHaveAccessibleDescription(
      expect.stringContaining(en['myProfile.required'])
    );
    expect(calls(transport, 'PortalIdentity.saveMyProfile')).toHaveLength(0);
  });

  it('keeps the email and the session after a new email, and says to check the current inbox (IDN-008)', async () => {
    const { user, session, transport } = setup({
      handlers: {
        'PortalIdentity.saveMyProfile': ({ profile }) => ({
          ...structuredClone(profile),
          email: ANA.email,
          messageKey: 'myProfile.email.checkCurrent',
          pendingEmail: profile.email,
        }),
      },
    });
    await loaded();
    await user.clear(box('myProfile.field.email'));
    await user.type(box('myProfile.field.email'), 'ana.new@example.org');
    await user.click(
      screen.getByRole('button', { name: en['myProfile.save'] })
    );
    expect(await screen.findByRole('status')).toHaveTextContent(
      en['myProfile.email.checkCurrent']
        .replace('{email}', 'ana.ruiz@example.org')
        .replace('{newEmail}', 'ana.new@example.org')
    );
    expect(box('myProfile.field.email')).toHaveValue('ana.ruiz@example.org');
    expect(session.get()).toBe('ana-key');
    expect(screen.queryByText('Sign in page')).not.toBeInTheDocument();
    expect(
      calls(transport, 'PortalIdentity.saveMyProfile')[0]?.input
    ).toMatchObject({ profile: { email: 'ana.new@example.org' } });
  });

  it('says the profile is saved when the email did not change', async () => {
    const { user } = setup();
    await loaded();
    await user.click(
      screen.getByRole('button', { name: en['myProfile.save'] })
    );
    expect(await screen.findByRole('status')).toHaveTextContent(
      en['myProfile.saved']
    );
    expect(screen.queryByText(/ana\.new@example\.org/)).not.toBeInTheDocument();
  });

  it('shows the rate limit in plain words when too many email changes were asked for', async () => {
    const { user } = setup({
      failures: { 'PortalIdentity.saveMyProfile': 'PW_Error_Rate_Limited' },
    });
    await loaded();
    await user.clear(box('myProfile.field.email'));
    await user.type(box('myProfile.field.email'), 'ana.new@example.org');
    await user.click(
      screen.getByRole('button', { name: en['myProfile.save'] })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.rateLimited']
    );
    expect(box('myProfile.field.email')).toHaveValue('ana.new@example.org');
  });

  it('lists devices from listMySessions and signs out a lost phone through revokeMySession', async () => {
    const { user, transport } = setup();
    const table = await screen.findByRole('table');
    const phoneRow = (await within(table).findByText("Ana's phone")).closest(
      'tr'
    )!;
    await user.click(
      within(phoneRow).getByRole('button', { name: /Ana's phone/ })
    );
    expect(
      await screen.findByText(
        en['myProfile.devices.signedOut'].replace('{device}', "Ana's phone")
      )
    ).toBeInTheDocument();
    expect(within(table).queryByText("Ana's phone")).toBeNull();
    const laptopRow = within(table).getByText("Ana's laptop").closest('tr')!;
    expect(
      within(laptopRow).getByText(en['myProfile.devices.this'])
    ).toBeInTheDocument();
    expect(
      calls(transport, 'PortalIdentity.revokeMySession')[0]?.input
    ).toEqual({
      sessionId: PHONE.sessionId,
    });
  });

  it('shows the PW_Error_Not_Found message in plain words when the device is gone', async () => {
    const { user } = setup({
      failures: { 'PortalIdentity.revokeMySession': 'PW_Error_Not_Found' },
    });
    await user.click(
      await screen.findByRole('button', { name: /Ana's phone/ })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.notFound']
    );
  });

  it('sends one invite through referFriend and thanks the volunteer', async () => {
    const { user, transport } = setup();
    await loaded();
    await user.type(box('myProfile.refer.name'), 'Dev Shah');
    await user.type(box('myProfile.refer.email'), 'dev.shah@example.org');
    await user.click(
      screen.getByRole('button', { name: en['myProfile.refer.send'] })
    );
    expect(
      await screen.findByText(en['myProfile.refer.sent'])
    ).toBeInTheDocument();
    expect(calls(transport, 'PortalIdentity.referFriend')).toEqual([
      expect.objectContaining({
        input: {
          referral: {
            friendName: 'Dev Shah',
            friendEmail: 'dev.shah@example.org',
            note: null,
          },
        },
      }),
    ]);
    expect(box('myProfile.refer.name')).toHaveValue('');
  });

  it('shows the PW_Error_Rate_Limited message in plain words on Refer a friend', async () => {
    const { user } = setup({
      failures: { 'PortalIdentity.referFriend': 'PW_Error_Rate_Limited' },
    });
    await loaded();
    await user.type(box('myProfile.refer.name'), 'Dev Shah');
    await user.type(box('myProfile.refer.email'), 'dev.shah@example.org');
    await user.click(
      screen.getByRole('button', { name: en['myProfile.refer.send'] })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.rateLimited']
    );
  });

  it('sends a person with no session to Sign in and calls no signed-in operation', async () => {
    const { transport } = setup({}, null);
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(signedInCalls(transport)).toEqual([]);
  });

  it('clears the stored session on a 401 and shows Sign in, with no later signed-in call', async () => {
    const { transport, session } = setup({
      failures: { 'PortalIdentity.getMyProfile': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(session.get()).toBeNull();
    const after = signedInCalls(transport).length;
    await new Promise(resolve => setTimeout(resolve, 20));
    expect(signedInCalls(transport)).toHaveLength(after);
    expect(calls(transport, 'PortalIdentity.saveMyProfile')).toHaveLength(0);
  });

  it('sends the session only in the POST body, never in a URL or a log line', async () => {
    const session = memorySessionStore('ana-secret-session');
    const sent: { url: string; body: Record<string, unknown> }[] = [];
    const answers: Record<string, unknown> = {
      whoAmI: sample('WhoAmI', {}),
      getMyProfile: ANA,
      listMySessions: [LAPTOP],
    };
    const fakeFetch = vi.fn(async (url: string, init?: RequestInit) => {
      const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
      sent.push({ url, body });
      const name = Object.keys(answers).find(op =>
        url.toLowerCase().includes(op.toLowerCase())
      );
      return new Response(JSON.stringify(name ? answers[name] : {}), {
        status: 200,
      });
    });
    const logged = [
      vi.spyOn(console, 'log'),
      vi.spyOn(console, 'info'),
      vi.spyOn(console, 'warn'),
      vi.spyOn(console, 'error'),
      vi.spyOn(console, 'debug'),
    ];
    const router = createMemoryRouter(buildRoutes(PAGES), {
      initialEntries: ['/profile'],
    });
    render(
      <PortalProviders
        locale="en"
        session={session}
        transport={createFetchTransport({
          session: session.get,
          fetch: fakeFetch as unknown as typeof fetch,
          apiPath: '/volunteer',
        })}
      >
        <RouterProvider router={router} />
      </PortalProviders>
    );
    await waitFor(() =>
      expect(
        sent.some(call => call.url.toLowerCase().includes('getmyprofile'))
      ).toBe(true)
    );
    const portalPaths = Object.values(OPERATIONS)
      .filter(info => info.audience === 'portal')
      .map(info => info.path);
    for (const call of sent) {
      expect(call.url).not.toContain('ana-secret-session');
      const signedIn = portalPaths.some(path => call.url.endsWith(path));
      // Signed-in calls carry it in the body; public calls never carry it.
      expect(call.body['session']).toBe(
        signedIn ? 'ana-secret-session' : undefined
      );
    }
    for (const spy of logged) {
      expect(JSON.stringify(spy.mock.calls)).not.toContain(
        'ana-secret-session'
      );
    }
  });

  it('keeps 200 devices usable with the keyboard alone: paged, sorted, and axe-clean', async () => {
    const many = Array.from({ length: 200 }, (_, index) =>
      device(
        `a0SPW${String(index + 1).padStart(10, '0')}AAA`,
        `Device ${String(index + 1).padStart(3, '0')}`,
        index === 150,
        `2026-12-${String(1 + (index % 12)).padStart(2, '0')}T10:00:00Z`
      )
    );
    const { user, container } = setup({
      handlers: { 'PortalIdentity.listMySessions': () => many },
    });
    const table = await screen.findByRole('table');
    await within(table).findByText('Device 151');
    const sorted = sortDevices(many);
    const rows = within(table).getAllByRole('row').slice(1);
    expect(rows).toHaveLength(DEVICES_PAGE_SIZE);
    // This device first, then the most recently used.
    expect(rows[0]).toHaveTextContent('Device 151');
    expect(rows[1]).toHaveTextContent(sorted[1]!.deviceLabel);
    const next = screen.getByRole('button', {
      name: en['myProfile.devices.next'],
    });
    next.focus();
    await user.keyboard('{Enter}');
    expect(
      screen.getByText(
        en['myProfile.devices.page']
          .replace('{page}', '2')
          .replace(
            '{pages}',
            String(Math.ceil(many.length / DEVICES_PAGE_SIZE))
          )
      )
    ).toBeInTheDocument();
    expect(within(table).getAllByRole('row')[1]).toHaveTextContent(
      sorted[DEVICES_PAGE_SIZE]!.deviceLabel
    );
    await expectNoAxeViolations(container);
  });

  it('opens like every page, with one blue button and the device count in the heading', async () => {
    const { container } = setup();
    await loaded();
    expect(screen.getByText(en['myProfile.eyebrow'])).toBeInTheDocument();
    expect(screen.getByText(en['myProfile.intro'])).toBeInTheDocument();
    expect(
      await screen.findByRole('heading', {
        level: 2,
        name: en['myProfile.devices.titleCount'].replace('{count}', '2'),
      })
    ).toBeInTheDocument();
    expect(
      container.querySelectorAll('main [data-pw-action="go"]')
    ).toHaveLength(1);
  });

  it('shows when a device was last used as a short date and time', async () => {
    setup({
      handlers: {
        'PortalIdentity.listMySessions': () => [
          LAPTOP,
          { ...PHONE, lastUsedAt: null },
        ],
      },
    });
    const table = await screen.findByRole('table');
    const laptopRow = (await within(table).findByText("Ana's laptop")).closest(
      'tr'
    )!;
    expect(laptopRow).toHaveTextContent(
      new Intl.DateTimeFormat('en', {
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(LAPTOP.lastUsedAt!))
    );
    const phoneRow = within(table).getByText("Ana's phone").closest('tr')!;
    expect(phoneRow).toHaveTextContent(en['myProfile.devices.notUsed']);
  });

  it('says it could not get the profile, and Try again loads it', async () => {
    let tries = 0;
    const { user } = setup({
      handlers: {
        'PortalIdentity.getMyProfile': () => {
          tries += 1;
          if (tries === 1) throw new PwApiError('PW_Error_Unexpected', 'x');
          return structuredClone(ANA);
        },
      },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['myProfile.loadFailed']
    );
    await user.click(
      screen.getByRole('button', { name: en['common.action.retry'] })
    );
    await loaded();
    expect(tries).toBe(2);
  });

  it('says what to do when no devices come back, and Check again keeps what was typed', async () => {
    let lists = 0;
    const { user, transport } = setup({
      handlers: {
        'PortalIdentity.listMySessions': () => {
          lists += 1;
          return lists === 1 ? [] : [LAPTOP];
        },
      },
    });
    await loaded();
    await user.clear(box('myProfile.field.phone'));
    await user.type(box('myProfile.field.phone'), '555-0199');
    expect(
      await screen.findByText(en['myProfile.devices.empty'])
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['myProfile.devices.emptyAction'] })
    );
    expect(await screen.findByText("Ana's laptop")).toBeInTheDocument();
    expect(box('myProfile.field.phone')).toHaveValue('555-0199');
    expect(calls(transport, 'PortalIdentity.getMyProfile')).toHaveLength(1);
  });

  it.each([
    ['PortalIdentity.saveMyProfile', 'myProfile.save', 'myProfile.saveFailed'],
    [
      'PortalIdentity.referFriend',
      'myProfile.refer.send',
      'myProfile.refer.failed',
    ],
  ] as const)(
    'names the part that failed when %s fails for a reason the page cannot name',
    async (operation, button, words) => {
      const { user } = setup({
        failures: { [operation]: 'PW_Error_Unknown_To_The_Page' },
      });
      await loaded();
      if (operation === 'PortalIdentity.referFriend') {
        await user.type(box('myProfile.refer.name'), 'Dev Shah');
        await user.type(box('myProfile.refer.email'), 'dev.shah@example.org');
      }
      await user.click(screen.getByRole('button', { name: en[button] }));
      expect(await screen.findByRole('alert')).toHaveTextContent(en[words]);
    }
  );

  it('names the device sign-out when it fails for a reason the page cannot name', async () => {
    const { user } = setup({
      failures: {
        'PortalIdentity.revokeMySession': 'PW_Error_Unknown_To_The_Page',
      },
    });
    await user.click(
      await screen.findByRole('button', { name: /Ana's phone/ })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['myProfile.devices.signOutFailed']
    );
  });

  it('trims answers and sends blank optional answers as null', () => {
    expect(
      toSave({
        ...ANA,
        firstName: ' Ana ',
        phone: '  ',
        // An old "en" from before the language list reads as English.
        preferredLanguage: 'en' as MyProfile['preferredLanguage'],
      })
    ).toEqual({ ...ANA, phone: null, preferredLanguage: 'en_US' });
  });
});
