import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { sample, type MockTransportOptions } from '@/api/mocks';
import type { WaiverToSign } from '@/api/generated';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal, TEST_PAGES } from '../../test/portal';
import { route } from './route';
import { sameWaiver, sortToSign, waiverKey } from './signWaivers';

// WVR-011 (A38): the background check form on the Waivers page.

const CY = '003PW0000000000005';
const BC5 = 'a0PPW0000000000005';
const BC6 = 'a0PPW0000000000006';
const FORM = 'a0WPW0000000000077';

function entry(overrides: Partial<WaiverToSign> = {}): WaiverToSign {
  return sample('WaiverToSign', {
    templateId: FORM,
    name: 'Background Check Authorization',
    version: 1,
    bodyHtml: '<p>I allow Portwood to request a background check about me.</p>',
    textDigest: 'c'.repeat(64),
    forContactId: CY,
    forContactName: 'Cy Lane',
    guardianSigning: false,
    backgroundCheckId: BC5,
    checkPackage: 'Driving Record',
    ...overrides,
  }) as WaiverToSign;
}

const DRIVING = entry();
const CRIMINAL = entry({ backgroundCheckId: BC6, checkPackage: 'Criminal' });
const WAREHOUSE = entry({
  templateId: 'a0WPW0000000000001',
  name: 'Warehouse Waiver',
  backgroundCheckId: null,
  checkPackage: null,
});

function setup(
  options: MockTransportOptions = {},
  signedInAs: string | null = 'cy-key'
) {
  const user = userEvent.setup();
  const view = renderPortal({
    at: '/waivers',
    signedInAs,
    pages: [...TEST_PAGES, route],
    ...options,
    handlers: {
      'Waiver.listWaiversToSign': () =>
        structuredClone([DRIVING, CRIMINAL, WAREHOUSE]),
      'Waiver.listMySignedWaivers': () => [],
      'Waiver.signWaiver': () => ({
        acceptanceId: 'a0XPW0000000000005',
        signedPdf: null,
        expiresOn: null,
      }),
      ...options.handlers,
    },
  });
  return { user, ...view };
}

async function openDriving(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await screen.findByRole('button', {
      name: 'Background check form: Driving Record for Cy Lane',
    })
  );
  return screen.findByRole('heading', {
    level: 2,
    name: 'Background check form: Driving Record',
  });
}

async function fillAndSign(
  user: ReturnType<typeof userEvent.setup>,
  consentKey:
    | 'signWaivers.checkForm.consent'
    | 'signWaivers.sign.consent' = 'signWaivers.checkForm.consent'
) {
  await screen.findByText(en['signWaivers.sign.readDone']);
  await user.click(screen.getByRole('checkbox', { name: en[consentKey] }));
  await user.type(
    screen.getByRole('textbox', { name: /Type your full name/ }),
    'Cy Lane'
  );
  await user.click(screen.getByRole('button', { name: 'Sign' }));
}

// jsdom has no canvas: the drawing box and axe both ask for one.
beforeEach(() => {
  vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue(null);
});

afterEach(() => {
  vi.restoreAllMocks();
});

describe('the background check form on the Waivers page', () => {
  it('lists each check form by its package, apart from the waivers', async () => {
    setup();
    const table = await screen.findByRole('table', {
      name: 'Waivers to sign (3)',
    });
    const names = within(table)
      .getAllByRole('button')
      .map(button => button.textContent);
    expect(names).toEqual([
      'Background check form: Criminal',
      'Background check form: Driving Record',
      'Warehouse Waiver',
    ]);
    await expectNoAxeViolations();
  });

  it('signs the form for its check and sends that backgroundCheckId', async () => {
    const { user, transport } = setup();
    await openDriving(user);
    expect(
      screen.getByText(en['signWaivers.checkForm.note'])
    ).toBeInTheDocument();
    await expectNoAxeViolations();
    await fillAndSign(user);
    expect(
      await screen.findByText(
        'You signed Background check form: Driving Record.'
      )
    ).toBeInTheDocument();
    const sent = transport.calls.find(call => call.key === 'Waiver.signWaiver');
    expect(sent?.input).toEqual({
      request: {
        templateId: FORM,
        forContactId: CY,
        typedName: 'Cy Lane',
        inkImage: '',
        consentGiven: true,
        scrolledToEnd: true,
        textDigestShown: DRIVING.textDigest,
        backgroundCheckId: BC5,
      },
    });
    await user.click(
      screen.getByRole('button', { name: en['signWaivers.sign.back'] })
    );
    const table = await screen.findByRole('table', {
      name: 'Waivers to sign (2)',
    });
    expect(
      within(table).queryByRole('button', { name: /Driving Record/ })
    ).not.toBeInTheDocument();
    expect(
      within(table).getByRole('button', { name: /Criminal/ })
    ).toBeInTheDocument();
  });

  it('asks to agree to the background check form, and to the waiver on a waiver', async () => {
    const { user } = setup();
    await openDriving(user);
    expect(
      screen.getByRole('checkbox', {
        name: en['signWaivers.checkForm.consent'],
      })
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('checkbox', { name: en['signWaivers.sign.consent'] })
    ).not.toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['signWaivers.sign.back'] })
    );
    await user.click(
      await screen.findByRole('button', {
        name: 'Warehouse Waiver for Cy Lane',
      })
    );
    expect(
      await screen.findByRole('checkbox', {
        name: en['signWaivers.sign.consent'],
      })
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('checkbox', {
        name: en['signWaivers.checkForm.consent'],
      })
    ).not.toBeInTheDocument();
  });

  it('sends no backgroundCheckId for an ordinary waiver', async () => {
    const { user, transport } = setup();
    await user.click(
      await screen.findByRole('button', {
        name: 'Warehouse Waiver for Cy Lane',
      })
    );
    await fillAndSign(user, 'signWaivers.sign.consent');
    await screen.findByText('You signed Warehouse Waiver.');
    const sent = transport.calls.find(call => call.key === 'Waiver.signWaiver');
    expect(sent?.input).not.toHaveProperty('request.backgroundCheckId');
    expect(
      screen.queryByText(en['signWaivers.checkForm.note'])
    ).not.toBeInTheDocument();
  });

  it('says in plain words on the form when the check no longer waits for it', async () => {
    const { user } = setup({
      failures: { 'Waiver.signWaiver': 'PW_Error_Not_Found' },
    });
    await openDriving(user);
    await fillAndSign(user);
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['signWaivers.checkForm.notFound']
    );
    expect(
      screen.getByRole('heading', {
        level: 2,
        name: 'Background check form: Driving Record',
      })
    ).toBeInTheDocument();
  });

  it('can be opened and signed by keyboard alone', async () => {
    const { user, transport } = setup();
    const open = await screen.findByRole('button', {
      name: 'Background check form: Driving Record for Cy Lane',
    });
    open.focus();
    await user.keyboard('{Enter}');
    const heading = await screen.findByRole('heading', {
      level: 2,
      name: 'Background check form: Driving Record',
    });
    await waitFor(() => expect(heading).toHaveFocus());
    await screen.findByText(en['signWaivers.sign.readDone']);
    const consent = screen.getByRole('checkbox', {
      name: en['signWaivers.checkForm.consent'],
    });
    while (document.activeElement !== consent) await user.tab();
    await user.keyboard(' ');
    await user.tab();
    await user.keyboard('Cy Lane{Enter}');
    await screen.findByText(
      'You signed Background check form: Driving Record.'
    );
    expect(transport.calls.map(call => call.key)).toContain(
      'Waiver.signWaiver'
    );
  });

  it('sends a signed-out person to Sign in and calls no signed-in operation', async () => {
    const { router, transport } = setup({}, null);
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(
      transport.calls.filter(call => call.key.startsWith('Waiver.'))
    ).toEqual([]);
  });
});

describe('a list of 200 entries, some of them check forms', () => {
  const many = Array.from({ length: 200 }, (_, i) =>
    i % 4 === 0
      ? entry({
          backgroundCheckId: `a0PPW${String(i).padStart(13, '0')}`,
          checkPackage: `Package ${String(i).padStart(3, '0')}`,
        })
      : entry({
          templateId: `a0WPW${String(i).padStart(13, '0')}`,
          name: `Waiver ${String(i).padStart(3, '0')}`,
          backgroundCheckId: null,
          checkPackage: null,
        })
  );

  it('stays paged and sorted, with every page reachable by keyboard', async () => {
    const { user } = setup({
      handlers: { 'Waiver.listWaiversToSign': () => many },
    });
    const table = await screen.findByRole('table', {
      name: 'Waivers to sign (200)',
    });
    const first = within(table).getAllByRole('button');
    expect(first).toHaveLength(25);
    expect(first[0]).toHaveTextContent('Background check form: Package 000');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', {
      name: en['signWaivers.page.next'],
    });
    for (let page = 2; page <= 8; page++) {
      next.focus();
      await user.keyboard('{Enter}');
    }
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    const last = within(table).getAllByRole('button');
    expect(last[last.length - 1]).toHaveTextContent('Waiver 199');
  });
});

describe('the check form rules', () => {
  it('keys, sorts, and finds again each check form by its own check', () => {
    expect(waiverKey(DRIVING)).not.toBe(waiverKey(CRIMINAL));
    expect(waiverKey(WAREHOUSE)).toBe(`${WAREHOUSE.templateId}-${CY}`);
    expect(
      sortToSign([DRIVING, CRIMINAL], 'en').map(w => w.checkPackage)
    ).toEqual(['Criminal', 'Driving Record']);
    const fresh = [
      CRIMINAL,
      { ...DRIVING, templateId: 'a0WPW0000000000078', version: 2 },
    ];
    expect(sameWaiver(fresh, DRIVING)?.backgroundCheckId).toBe(BC5);
    expect(sameWaiver([CRIMINAL], DRIVING)).toBeUndefined();
  });
});
