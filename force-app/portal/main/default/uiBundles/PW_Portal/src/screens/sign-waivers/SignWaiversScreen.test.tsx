import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { sample, type MockTransportOptions } from '@/api/mocks';
import type { SignedWaiverView, WaiverToSign } from '@/api/generated';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal, TEST_PAGES } from '../../test/portal';
import { route } from './route';
import {
  inkToSend,
  pageCount,
  safeDownloadUrl,
  sameWaiver,
  sortSigned,
  sortToSign,
  waiverParagraphs,
} from './signWaivers';

const SELF = '003PW0000000000001';
const MIA = '003PW0000000000002';

function toSign(overrides: Partial<WaiverToSign> = {}): WaiverToSign {
  return sample('WaiverToSign', {
    templateId: 'a0WPW0000000000001',
    name: 'Warehouse Waiver',
    version: 2,
    bodyHtml:
      '<p>I know warehouse work has risks.</p><p>I will follow the safety rules.</p>',
    textDigest: 'd'.repeat(64),
    forContactId: SELF,
    forContactName: 'Ana Ruiz',
    guardianSigning: false,
    // An ordinary waiver: the generated sample is a background check form.
    backgroundCheckId: null,
    checkPackage: null,
    ...overrides,
  }) as WaiverToSign;
}

function signed(overrides: Partial<SignedWaiverView> = {}): SignedWaiverView {
  return sample('SignedWaiverView', {
    acceptanceId: 'a0XPW0000000000001',
    templateName: 'Warehouse Waiver',
    version: 2,
    signedOn: '2027-02-03T17:00:00.000Z',
    signedByName: 'Ana Ruiz',
    forContactName: 'Ana Ruiz',
    status: 'Valid',
    expiresOn: '2028-02-03',
    expiresSoon: false,
    signedPdf: {
      contentVersionId: '068PW0000000000001',
      fileName: 'Warehouse Waiver v2 - Ana Ruiz.pdf',
      downloadUrl:
        '/volunteer/sfc/servlet.shepherd/version/download/068PW0000000000001',
    },
    ...overrides,
  }) as SignedWaiverView;
}

const WAREHOUSE = toSign();
const PAGES = [...TEST_PAGES, route];

function setup(
  options: MockTransportOptions = {},
  signedInAs: string | null = 'ana-key'
) {
  const user = userEvent.setup();
  const view = renderPortal({
    at: '/waivers',
    signedInAs,
    pages: PAGES,
    ...options,
    handlers: {
      'Waiver.listWaiversToSign': () => [structuredClone(WAREHOUSE)],
      'Waiver.listMySignedWaivers': () => [signed()],
      'Waiver.signWaiver': () => ({
        acceptanceId: 'a0XPW0000000000009',
        signedPdf: {
          contentVersionId: '068PW0000000000009',
          fileName: 'Warehouse Waiver v2 - Ana Ruiz.pdf',
          downloadUrl:
            '/volunteer/sfc/servlet.shepherd/version/download/068PW0000000000009',
        },
        expiresOn: '2028-03-06',
      }),
      ...options.handlers,
    },
  });
  return { user, ...view };
}

const calls = (transport: { calls: { key: string }[] }) =>
  transport.calls.map(call => call.key);

async function openWarehouse(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await screen.findByRole('button', { name: 'Warehouse Waiver for Ana Ruiz' })
  );
  return screen.findByRole('heading', { level: 2, name: 'Warehouse Waiver' });
}

async function fillAndSign(
  user: ReturnType<typeof userEvent.setup>,
  name = 'Ana Ruiz'
) {
  await screen.findByText(en['signWaivers.sign.readDone']);
  await user.click(
    screen.getByRole('checkbox', { name: en['signWaivers.sign.consent'] })
  );
  await user.type(
    screen.getByRole('textbox', { name: /Type your full name/ }),
    name
  );
  await user.click(screen.getByRole('button', { name: 'Sign' }));
}

// jsdom has no canvas: the drawing box and axe both ask for one.
beforeEach(() => {
  vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue(null);
});

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe('the Waivers route', () => {
  it('is a signed-in page at #/waivers in the menu, named like its title', () => {
    expect(route).toMatchObject({
      path: 'waivers',
      access: 'signedIn',
      menu: { labelKey: 'signWaivers.title', icon: 'waiver' },
    });
  });

  it('sends a signed-out person to Sign in and calls no signed-in operation', async () => {
    const { router, transport } = setup({}, null);
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(calls(transport).filter(key => key.startsWith('Waiver.'))).toEqual(
      []
    );
  });

  it('forgets an expired session (a 401) and shows Sign in', async () => {
    const { router, session } = setup({
      failures: { 'Waiver.listWaiversToSign': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });

  it('sends the session only in the call, never in the address', async () => {
    const { router, transport } = setup();
    await screen.findByRole('button', {
      name: 'Warehouse Waiver for Ana Ruiz',
    });
    expect(calls(transport)).toContain('Waiver.listWaiversToSign');
    expect(
      router.state.location.pathname + router.state.location.search
    ).not.toContain('ana-key');
    expect(window.location.href).not.toContain('ana-key');
  });
});

describe('the Waivers page', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    renderPortal({ at: '/waivers', signedInAs: 'ana-key', pages: PAGES });
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: en['signWaivers.title'],
      })
    ).toBeInTheDocument();
    expect(screen.getByText(en['signWaivers.intro'])).toBeInTheDocument();
    expect(
      await screen.findByRole('table', { name: 'Waivers to sign (1)' })
    ).toBeInTheDocument();
  });

  it('lists the waivers to sign from listWaiversToSign, with who signs', async () => {
    const mia = toSign({
      forContactId: MIA,
      forContactName: 'Mia Cole',
      guardianSigning: true,
    });
    const { transport } = setup({
      handlers: { 'Waiver.listWaiversToSign': () => [WAREHOUSE, mia] },
    });
    const table = await screen.findByRole('table', {
      name: 'Waivers to sign (2)',
    });
    const row = within(table).getByRole('row', { name: /Mia Cole/ });
    expect(
      within(row).getByText(en['signWaivers.signer.guardian'])
    ).toBeInTheDocument();
    expect(calls(transport)).toContain('Waiver.listWaiversToSign');
    await expectNoAxeViolations();
  });

  it('signs a waiver by typing a name, then shows it signed with a link to the PDF', async () => {
    const { user, transport } = setup();
    await openWarehouse(user);
    expect(
      screen.getByText('I will follow the safety rules.')
    ).toBeInTheDocument();
    await expectNoAxeViolations();
    await fillAndSign(user);
    expect(
      await screen.findByText('You signed Warehouse Waiver.')
    ).toBeInTheDocument();
    expect(
      screen.getByText(/It lasts until March 6, 2028/)
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['signWaivers.done.download'] })
    ).toHaveAttribute('href', expect.stringContaining('/volunteer/sfc/'));
    const sent = transport.calls.find(call => call.key === 'Waiver.signWaiver');
    expect(sent?.input).toEqual({
      request: {
        templateId: WAREHOUSE.templateId,
        forContactId: SELF,
        typedName: 'Ana Ruiz',
        inkImage: '',
        consentGiven: true,
        scrolledToEnd: true,
        textDigestShown: WAREHOUSE.textDigest,
      },
    });
    expect(JSON.stringify(sent?.input)).not.toContain('ana-key');
    await user.click(
      screen.getByRole('button', { name: en['signWaivers.sign.back'] })
    );
    expect(
      await screen.findByRole('table', { name: 'Waivers to sign (0)' })
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['signWaivers.toSign.empty'])
    ).toBeInTheDocument();
  });

  it('asks a parent for their own name on a minor waiver', async () => {
    const mia = toSign({
      forContactId: MIA,
      forContactName: 'Mia Cole',
      guardianSigning: true,
    });
    const { user, transport } = setup({
      handlers: { 'Waiver.listWaiversToSign': () => [mia] },
    });
    await user.click(
      await screen.findByRole('button', {
        name: 'Warehouse Waiver for Mia Cole',
      })
    );
    expect(await screen.findByText(/Mia Cole is under 18/)).toBeInTheDocument();
    expect(
      screen.getByRole('textbox', { name: /parent or guardian/ })
    ).toBeInTheDocument();
    await fillAndSign(user, 'Ben Cole');
    await screen.findByText('You signed Warehouse Waiver.');
    const sent = transport.calls.find(call => call.key === 'Waiver.signWaiver');
    expect(sent?.input).toMatchObject({
      request: { forContactId: MIA, typedName: 'Ben Cole' },
    });
  });

  it('shows a signed waiver with its date, end date, and Download link', async () => {
    const { user, transport } = setup();
    await user.click(
      await screen.findByRole('button', { name: en['signWaivers.view.signed'] })
    );
    const table = await screen.findByRole('table', {
      name: 'Waivers you signed (1)',
    });
    expect(within(table).getByText('February 3, 2027')).toBeInTheDocument();
    expect(within(table).getByText('February 3, 2028')).toBeInTheDocument();
    expect(
      within(table).getByRole('link', { name: 'Download Warehouse Waiver' })
    ).toHaveAttribute('href', expect.stringContaining('/volunteer/sfc/'));
    expect(calls(transport)).toContain('Waiver.listMySignedWaivers');
    await expectNoAxeViolations();
  });

  it('says what to do next when nothing is signed, with a button that does it', async () => {
    const { user } = setup({
      handlers: { 'Waiver.listMySignedWaivers': () => [] },
    });
    await user.click(
      await screen.findByRole('button', { name: en['signWaivers.view.signed'] })
    );
    expect(
      await screen.findByText(en['signWaivers.signed.empty'])
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['signWaivers.signed.emptyAction'] })
    );
    expect(
      await screen.findByRole('table', { name: 'Waivers to sign (1)' })
    ).toBeInTheDocument();
  });

  it('shows a load failure in plain words with Try again', async () => {
    setup({ failures: { 'Waiver.listWaiversToSign': 'PW_Error_Unexpected' } });
    expect(
      await screen.findByText(en['shared.error.unexpected'])
    ).toBeInTheDocument();
  });

  it('has at most one blue button on each view', async () => {
    const { user } = setup();
    await screen.findByRole('table', { name: 'Waivers to sign (1)' });
    expect(
      document.querySelectorAll('main [data-pw-action="go"]').length
    ).toBeLessThanOrEqual(1);
    await openWarehouse(user);
    expect(
      document.querySelectorAll('main [data-pw-action="go"]')
    ).toHaveLength(1);
  });
});

describe('the signing step', () => {
  it.each([
    ['PW_Error_Wvr_Text_Changed', 'waiver.error.textChanged'],
    ['PW_Error_Wvr_Consent_Missing', 'waiver.error.consentMissing'],
    ['PW_Error_Wvr_Not_Scrolled', 'waiver.error.notScrolled'],
    ['PW_Error_Wvr_Guardian_Required', 'waiver.error.guardianRequired'],
  ] as const)('shows %s in plain words on the step', async (label, key) => {
    const { user } = setup({ failures: { 'Waiver.signWaiver': label } });
    await openWarehouse(user);
    await fillAndSign(user);
    expect(await screen.findByRole('alert')).toHaveTextContent(en[key]);
    expect(
      screen.queryByText('You signed Warehouse Waiver.')
    ).not.toBeInTheDocument();
  });

  it('shows Sign in, with the session gone, when signing answers PW_Error_Not_Authorized', async () => {
    const { user, router, session } = setup({
      failures: { 'Waiver.signWaiver': 'PW_Error_Not_Authorized' },
    });
    await openWarehouse(user);
    await fillAndSign(user);
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });

  it('shows the new version to read again when the text changed', async () => {
    const v3 = toSign({
      templateId: 'a0WPW0000000000003',
      version: 3,
      bodyHtml: '<p>Version three adds a rule about ladders.</p>',
      textDigest: 'e'.repeat(64),
    });
    let listed = 0;
    const { user } = setup({
      handlers: {
        'Waiver.listWaiversToSign': () => (listed++ === 0 ? [WAREHOUSE] : [v3]),
      },
      failures: { 'Waiver.signWaiver': 'PW_Error_Wvr_Text_Changed' },
    });
    await openWarehouse(user);
    await fillAndSign(user);
    expect(
      await screen.findByText('Version three adds a rule about ladders.')
    ).toBeInTheDocument();
    expect(screen.getByText('Version 3')).toBeInTheDocument();
    expect(
      screen.getByRole('checkbox', { name: en['signWaivers.sign.consent'] })
    ).not.toBeChecked();
  });

  it('asks to read to the end before it calls the service', async () => {
    vi.stubGlobal(
      'IntersectionObserver',
      class {
        observe() {}
        disconnect() {}
      }
    );
    const { user, transport } = setup();
    await openWarehouse(user);
    expect(
      screen.getByText(en['signWaivers.sign.readHint'])
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('checkbox', { name: en['signWaivers.sign.consent'] })
    );
    await user.type(
      screen.getByRole('textbox', { name: /Type your full name/ }),
      'Ana Ruiz'
    );
    await user.click(screen.getByRole('button', { name: 'Sign' }));
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['waiver.error.notScrolled']
    );
    expect(calls(transport)).not.toContain('Waiver.signWaiver');
  });

  it('asks for the agree box and a typed name before it calls the service', async () => {
    const { user, transport } = setup();
    await openWarehouse(user);
    await screen.findByText(en['signWaivers.sign.readDone']);
    await user.click(screen.getByRole('button', { name: 'Sign' }));
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['waiver.error.consentMissing']
    );
    await user.click(
      screen.getByRole('checkbox', { name: en['signWaivers.sign.consent'] })
    );
    await user.click(screen.getByRole('button', { name: 'Sign' }));
    expect(
      await screen.findByText(en['signWaivers.sign.nameMissing'])
    ).toBeInTheDocument();
    expect(calls(transport)).not.toContain('Waiver.signWaiver');
  });

  it('can be done by keyboard alone, and Back returns focus to the row', async () => {
    const { user, transport } = setup();
    const open = await screen.findByRole('button', {
      name: 'Warehouse Waiver for Ana Ruiz',
    });
    open.focus();
    await user.keyboard('{Enter}');
    const heading = await screen.findByRole('heading', {
      level: 2,
      name: 'Warehouse Waiver',
    });
    await waitFor(() => expect(heading).toHaveFocus());
    await screen.findByText(en['signWaivers.sign.readDone']);
    const consent = screen.getByRole('checkbox', {
      name: en['signWaivers.sign.consent'],
    });
    while (document.activeElement !== consent) await user.tab();
    await user.keyboard(' ');
    await user.tab();
    await user.keyboard('Ana Ruiz{Enter}');
    expect(
      await screen.findByText('You signed Warehouse Waiver.')
    ).toBeInTheDocument();
    expect(calls(transport)).toContain('Waiver.signWaiver');
  });
});

describe('a list of 200 waivers to sign', () => {
  const many = Array.from({ length: 200 }, (_, i) =>
    toSign({
      templateId: `a0WPW${String(i).padStart(13, '0')}`,
      name: `Waiver ${String(200 - i).padStart(3, '0')}`,
      forContactId: MIA,
      forContactName: 'Mia Cole',
    })
  );

  it('pages 25 at a time, sorted by name, and every page is reachable by keyboard', async () => {
    const { user } = setup({
      handlers: { 'Waiver.listWaiversToSign': () => many },
    });
    const table = await screen.findByRole('table', {
      name: 'Waivers to sign (200)',
    });
    const rows = within(table).getAllByRole('button', {
      name: /^Waiver \d+ for Mia Cole$/,
    });
    expect(rows).toHaveLength(25);
    expect(rows[0]).toHaveTextContent('Waiver 001');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', {
      name: en['signWaivers.page.next'],
    });
    for (let page = 2; page <= 8; page++) {
      next.focus();
      await user.keyboard('{Enter}');
    }
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(
      within(table).getAllByRole('button', { name: /^Waiver/ })[24]
    ).toHaveTextContent('Waiver 200');
  });
});

describe('the waiver rules', () => {
  it('shows the waiver HTML as plain paragraphs, never as markup', () => {
    expect(
      waiverParagraphs(
        '<p>One &amp; two</p><script>alert(1)</script><div>Three<br>four</div><img src=x onerror=alert(1)>'
      )
    ).toEqual(['One & two', 'Three\nfour']);
    expect(waiverParagraphs(null)).toEqual([]);
  });

  it('keeps only download links on this site', () => {
    expect(safeDownloadUrl('/volunteer/sfc/file', 'https://x.example')).toBe(
      '/volunteer/sfc/file'
    );
    expect(safeDownloadUrl('//evil.example/a', 'https://x.example')).toBeNull();
    expect(
      safeDownloadUrl('javascript:alert(1)', 'https://x.example')
    ).toBeNull();
    expect(
      safeDownloadUrl('https://evil.example/a', 'https://x.example')
    ).toBeNull();
    expect(safeDownloadUrl('https://x.example/a', 'https://x.example')).toBe(
      'https://x.example/a'
    );
    expect(safeDownloadUrl(undefined)).toBeNull();
  });

  it('sends a drawn mark as base64 PNG only, and nothing too big', () => {
    expect(inkToSend('data:image/png;base64,iVBORw0KGgo')).toBe('iVBORw0KGgo');
    expect(inkToSend('data:image/jpeg;base64,abc')).toBe('');
    expect(inkToSend(`data:image/png;base64,${'a'.repeat(400001)}`)).toBe('');
    expect(inkToSend(null)).toBe('');
  });

  it('sorts, pages, and finds the new version of the same waiver', () => {
    const b = toSign({ name: 'B' });
    const a = toSign({ name: 'A' });
    expect(sortToSign([b, a], 'en').map(w => w.name)).toEqual(['A', 'B']);
    const old = signed({
      acceptanceId: 'a1',
      signedOn: '2026-01-01T00:00:00Z',
    });
    const recent = signed({
      acceptanceId: 'a2',
      signedOn: '2027-01-01T00:00:00Z',
    });
    expect(sortSigned([old, recent]).map(s => s.acceptanceId)).toEqual([
      'a2',
      'a1',
    ]);
    expect(pageCount(0)).toBe(1);
    expect(pageCount(26)).toBe(2);
    const v3 = toSign({ templateId: 'a0WPW0000000000003', version: 3 });
    expect(sameWaiver([v3], WAREHOUSE)).toBe(v3);
    expect(
      sameWaiver([toSign({ forContactId: MIA })].slice(1), WAREHOUSE)
    ).toBeUndefined();
  });
});
