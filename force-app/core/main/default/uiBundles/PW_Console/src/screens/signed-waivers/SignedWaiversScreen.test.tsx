import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type SignedWaiverView,
  type WaiverRosterRow,
  type WaiverTemplateView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import { newestFirst } from './SignedCopiesDialog';
import { SignedWaiversScreen } from './SignedWaiversScreen';
import {
  needsRequest,
  rowState,
  SIGNED_PAGE_SIZE,
  toQuery,
} from './signedWaivers';

const WAREHOUSE = 'a0WPW0000000000001';
const KITCHEN = 'a0WPW0000000000002';

function row(overrides: Partial<WaiverRosterRow>): WaiverRosterRow {
  return sample('WaiverRosterRow', {
    templateId: WAREHOUSE,
    templateName: 'Warehouse Waiver',
    signed: false,
    status: null,
    expiresOn: null,
    expiresSoon: false,
    nextShiftStart: '2027-03-06T15:00:00.000Z',
    ...overrides,
  }) as WaiverRosterRow;
}

const ANA = row({
  contactId: '003PW0000000000001',
  contactName: 'Ana Ruiz',
  signed: true,
  status: 'Valid',
});
const BEN = row({ contactId: '003PW0000000000002', contactName: 'Ben Cole' });
const CARA = row({ contactId: '003PW0000000000003', contactName: 'Cara Diaz' });
const DEV = row({
  contactId: '003PW0000000000004',
  contactName: 'Dev Shah',
  templateId: KITCHEN,
  templateName: 'Kitchen Waiver',
  status: 'Expired',
});

function setup(options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Waiver.listTemplates': () => [
        sample('WaiverTemplateView', {
          templateId: WAREHOUSE,
          name: 'Warehouse Waiver',
          status: 'Active',
        }) as WaiverTemplateView,
      ],
      'Waiver.listWaiverRoster': ({ query }) =>
        query.notSignedOnly ? [BEN, CARA, DEV] : [ANA, BEN, CARA, DEV],
      'Waiver.sendWaiverRequests': ({ contactIds }) =>
        contactIds.map(recordId => ({ recordId, success: true })),
      'Waiver.listSignedWaivers': () => [],
      ...options.handlers,
    },
  });
  renderWithProviders(
    <SignedWaiversScreen client={createConsoleClient(transport)} />,
    {
      route: '/waivers/signed',
    }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

describe('Signed waivers (WVR-004)', () => {
  it('shows who has not signed for a shift day, filtered through listWaiverRoster', async () => {
    const user = userEvent.setup();
    const transport = setup();
    expect(
      await screen.findByRole('rowheader', { name: 'Ana Ruiz' })
    ).toBeInTheDocument();
    await user.selectOptions(
      screen.getByRole('combobox', { name: /^Show/ }),
      'notSigned'
    );
    await waitFor(() =>
      expect(screen.queryByText('Ana Ruiz')).not.toBeInTheDocument()
    );
    expect(
      screen.getByRole('checkbox', { name: 'Ben Cole' })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('checkbox', { name: 'Cara Diaz' })
    ).toBeInTheDocument();
    expect(calls(transport, 'Waiver.listWaiverRoster').at(-1)?.input).toEqual({
      query: { templateId: null, range: null, notSignedOnly: true },
    });
  });

  it('sends a request to every picked person, one call per waiver, and says how many went', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await screen.findByRole('checkbox', { name: 'Ben Cole' });
    await user.click(
      screen.getByLabelText('Pick everyone on this page who needs to sign')
    );
    await user.click(screen.getByRole('button', { name: /Send request/ }));
    expect(
      await screen.findByText('3 requests were sent.')
    ).toBeInTheDocument();
    expect(
      calls(transport, 'Waiver.sendWaiverRequests').map(c => c.input)
    ).toEqual([
      { templateId: WAREHOUSE, contactIds: [BEN.contactId, CARA.contactId] },
      { templateId: KITCHEN, contactIds: [DEV.contactId] },
    ]);
  });

  it('shows an expired signature in words, with a pick box for a new request', async () => {
    setup();
    const devRow = (await screen.findByText('Dev Shah')).closest(
      'tr'
    ) as HTMLElement;
    expect(within(devRow).getByText('Expired')).toBeInTheDocument();
    expect(
      within(devRow).getByRole('checkbox', { name: 'Dev Shah' })
    ).toBeInTheDocument();
    const anaRow = screen.getByText('Ana Ruiz').closest('tr') as HTMLElement;
    expect(within(anaRow).queryByRole('checkbox')).not.toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Too_Many', 'shared.error.tooMany'],
    ['PW_Error_Wvr_Not_Active', 'waiver.error.notActive'],
  ] as const)(
    'shows %s in plain words when Send request is refused',
    async (labelKey, key) => {
      const user = userEvent.setup();
      setup({ failures: { 'Waiver.sendWaiverRequests': labelKey } });
      await user.click(
        await screen.findByRole('checkbox', { name: 'Ben Cole' })
      );
      await user.click(screen.getByRole('button', { name: /Send request/ }));
      expect(await screen.findByRole('alert')).toHaveTextContent(en[key]);
    }
  );

  it('asks to pick someone before sending', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await screen.findByRole('checkbox', { name: 'Ben Cole' });
    await user.click(screen.getByRole('button', { name: /Send request/ }));
    expect(await screen.findByRole('alert')).toHaveTextContent(
      'Pick at least one person first.'
    );
    expect(calls(transport, 'Waiver.sendWaiverRequests')).toHaveLength(0);
  });

  it('opens a person’s signed copies, newest first, with a link to each copy', async () => {
    const user = userEvent.setup();
    const copies = [
      sample('SignedWaiverView', {
        acceptanceId: 'a1',
        templateName: 'Warehouse Waiver',
        version: 1,
        signedOn: '2026-01-02T10:00:00.000Z',
        status: 'Expired',
        signedPdf: null,
      }),
      sample('SignedWaiverView', {
        acceptanceId: 'a2',
        templateName: 'Warehouse Waiver',
        version: 2,
        signedOn: '2027-01-02T10:00:00.000Z',
        status: 'Valid',
        signedPdf: {
          contentVersionId: '068PW0000000000001',
          fileName: 'a.pdf',
          downloadUrl:
            '/sfc/servlet.shepherd/version/download/068PW0000000000001',
        },
      }),
    ] as SignedWaiverView[];
    expect(newestFirst(copies)[0]?.version).toBe(2);
    setup({ handlers: { 'Waiver.listSignedWaivers': () => copies } });
    await user.click(
      await screen.findByRole('button', {
        name: 'See signed copies for Ana Ruiz',
      })
    );
    const dialog = await screen.findByRole('dialog');
    expect(
      within(dialog).getByRole('link', { name: /Open the signed copy/ })
    ).toHaveAttribute(
      'href',
      '/sfc/servlet.shepherd/version/download/068PW0000000000001'
    );
    expect(within(dialog).getAllByRole('row')[1]).toHaveTextContent(
      'version 2'
    );
  });

  it('keeps 200 rows usable: 25 a page, every page reachable, one blue button, no axe problems', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      row({
        contactId: `003PW${String(i).padStart(13, '0')}`,
        contactName: `Person ${i}`,
      })
    );
    setup({ handlers: { 'Waiver.listWaiverRoster': () => many } });
    const table = await screen.findByRole('table');
    expect(within(table).getAllByRole('row')).toHaveLength(
      SIGNED_PAGE_SIZE + 1
    );
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    for (let i = 0; i < 7; i++)
      await user.click(screen.getByRole('button', { name: /^Next/ }));
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(
      screen.getByRole('checkbox', { name: 'Person 199' })
    ).toBeInTheDocument();
    expect(document.querySelectorAll('[data-pw-action="go"]')).toHaveLength(1);
    await expectNoAxeViolations(document.body);
  });
});

describe('signed waiver helpers', () => {
  it('names each row state and which rows need a request', () => {
    expect(rowState(ANA)).toBe('signed');
    expect(rowState({ ...ANA, expiresSoon: true })).toBe('expiresSoon');
    expect(rowState(DEV)).toBe('expired');
    expect(rowState(BEN)).toBe('notSigned');
    expect([ANA, BEN, DEV].map(needsRequest)).toEqual([false, true, true]);
    expect(
      toQuery({ templateId: WAREHOUSE, show: 'all', day: '2027-03-06' })
    ).toEqual({
      templateId: WAREHOUSE,
      range: { startDate: '2027-03-06', endDate: '2027-03-06' },
      notSignedOnly: false,
    });
  });
});
