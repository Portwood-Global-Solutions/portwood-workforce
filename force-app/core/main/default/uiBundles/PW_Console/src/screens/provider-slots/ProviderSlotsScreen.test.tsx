import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type SlotStatus,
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
import { ProviderSlotsScreen } from './ProviderSlotsScreen';
import {
  PAGE_SIZE,
  setupLink,
  setupPublishError,
  sortSlots,
} from './providerSlots';
import { SlotSetupScreen } from './SlotSetupScreen';

function slot(overrides: Partial<SlotStatus> = {}): SlotStatus {
  return sample('SlotStatus', {
    slot: 'Background Check',
    adapterKind: 'Manual',
    adapterName: 'Manual',
    ready: true,
    reasonKey: null,
    lastTestAt: null,
    ...overrides,
  }) as SlotStatus;
}

const FOUR: SlotStatus[] = [
  slot({ slot: 'Stipend' }),
  slot({
    slot: 'Payment',
    adapterKind: 'Manual',
    adapterName: null,
    ready: false,
    reasonKey: 'PW_Error_Prv_Slot_Not_Ready',
  }),
  slot({ slot: 'Background Check', adapterKind: 'Demo', adapterName: 'Demo' }),
  slot({ slot: 'Donation' }),
];

function client(options: MockTransportOptions = {}, rows = FOUR) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ProviderSlots.getSlotStatuses': () => rows,
      'ProviderSlots.sendTestRequest': ({ slot: name }) =>
        slot({
          slot: name,
          adapterKind: 'Demo',
          adapterName: 'Demo',
          lastTestAt: '2027-03-01T15:30:00.000Z',
        }),
      'ProviderSlots.configureSlot': ({ input }) =>
        slot({
          slot: input.slot,
          adapterKind: input.adapterKind,
          adapterName: input.adapterName ?? input.adapterKind,
        }),
      ...options.handlers,
    },
  });
  return { transport, client: createConsoleClient(transport) };
}

function showList(options: MockTransportOptions = {}, rows = FOUR) {
  const made = client(options, rows);
  renderWithProviders(<ProviderSlotsScreen client={made.client} />, {
    route: '/provider-slots',
  });
  return made;
}

function showSetup(
  options: MockTransportOptions = {},
  route = '/provider-slots/setup?slot=Background%20Check'
) {
  const made = client(options);
  renderWithProviders(<SlotSetupScreen client={made.client} />, { route });
  return made;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

describe('Providers (PRV-005)', () => {
  it('lists the four slots in order, Ready or Off in words', async () => {
    showList();
    const table = await screen.findByRole('table', {
      name: 'Provider slots (4)',
    });
    const headers = within(table)
      .getAllByRole('rowheader')
      .map(cell => cell.textContent);
    expect(headers).toEqual([
      'Background checks',
      'Payments',
      'Donations',
      'Stipends',
    ]);
    expect(within(table).getAllByText('Ready')).toHaveLength(3);
    expect(within(table).getByText('Off')).toBeInTheDocument();
  });

  it('says nothing about a test until one is sent on this visit', async () => {
    showList(
      {},
      FOUR.map(row => ({ ...row, lastTestAt: '2027-03-01T15:30:00.000Z' }))
    );
    const table = await screen.findByRole('table', {
      name: 'Provider slots (4)',
    });
    expect(within(table).queryByText(/Test sent at/)).not.toBeInTheDocument();
    expect(within(table).queryByText(/No test/)).not.toBeInTheDocument();
  });

  it('links an Off slot to the Add a provider steps', async () => {
    showList();
    const link = await screen.findByRole('link', {
      name: 'Finish setup for Payments',
    });
    expect(link).toHaveAttribute('href', setupLink('Payment'));
  });

  it('sends a test request and shows when it was sent', async () => {
    const user = userEvent.setup();
    const { transport } = showList();
    await user.click(
      await screen.findByRole('button', {
        name: /Send a test to Background checks/,
      })
    );
    expect(
      await screen.findByText(
        'The test request went to Background checks. The provider answers it like a real one.'
      )
    ).toBeInTheDocument();
    expect(calls(transport, 'ProviderSlots.sendTestRequest')[0]?.input).toEqual(
      { slot: 'Background Check' }
    );
    expect(screen.getByText(/^Test sent at \d/)).toBeInTheDocument();
  });

  it('shows PW_Error_Prv_Slot_Not_Ready in plain words', async () => {
    const user = userEvent.setup();
    showList({
      failures: {
        'ProviderSlots.sendTestRequest': 'PW_Error_Prv_Slot_Not_Ready',
      },
    });
    await user.click(
      await screen.findByRole('button', { name: /Send a test to Payments/ })
    );
    expect(
      await screen.findByText(en['providerSlots.error.slotNotReady'])
    ).toBeInTheDocument();
  });

  it('pages a list of 200 slots, sorted, by keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      slot({
        slot: (['Stipend', 'Payment'] as const)[i % 2],
        adapterName: `Adapter_${String(i).padStart(3, '0')}`,
        adapterKind: 'Apex',
      })
    );
    showList({}, many);
    const table = await screen.findByRole('table');
    expect(within(table).getAllByRole('rowheader')).toHaveLength(PAGE_SIZE);
    expect(within(table).getAllByRole('rowheader')[0]).toHaveTextContent(
      'Payments'
    );
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    screen.getByRole('button', { name: /Next page/ }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
  });

  it('sorts slots in screen order, then by adapter', () => {
    expect(
      sortSlots([
        slot({ slot: 'Stipend' }),
        slot({ slot: 'Payment', adapterName: 'B' }),
        slot({ slot: 'Payment', adapterName: 'A' }),
      ]).map(row => `${row.slot} ${row.adapterName}`)
    ).toEqual(['Payment A', 'Payment B', 'Stipend Manual']);
  });

  it('shows a retry when the slots cannot load', async () => {
    showList({
      failures: { 'ProviderSlots.getSlotStatuses': 'PW_Error_Unexpected' },
    });
    expect(
      await screen.findByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
  });

  it('passes axe on the list', async () => {
    showList();
    await screen.findByRole('table');
    await expectNoAxeViolations();
  });
});

describe('Add a provider wizard (PRV-005)', () => {
  it('passes the blue-button test and keeps the slot on its adapter', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = showSetup().transport;
      },
    });
    expect(visited).toEqual(['slot', 'kind', 'review']);
    expect(calls(transport, 'ProviderSlots.configureSlot')[0]?.input).toEqual({
      input: {
        slot: 'Background Check',
        adapterKind: 'Demo',
        adapterName: null,
        giveUrl: null,
      },
    });
    expect(
      await screen.findByText(en['slotsScreen.setup.done'])
    ).toBeInTheDocument();
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => showSetup(),
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('asks for the Flow name and saves it', async () => {
    const user = userEvent.setup();
    const { transport } = showSetup();
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    await user.click(await screen.findByRole('radio', { name: /^Flow/ }));
    await user.click(screen.getByRole('button', { name: /Next/ }));
    const name = await screen.findByLabelText(
      en['slotsScreen.setup.name.field']
    );
    await user.type(name, 'bad name!');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['slotsScreen.setup.name.badShape'])
    ).toBeInTheDocument();
    await user.clear(name);
    await user.type(name, 'Demo_Background_Check_Adapter');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText('It uses Demo_Background_Check_Adapter.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    await waitFor(() =>
      expect(calls(transport, 'ProviderSlots.configureSlot')[0]?.input).toEqual(
        {
          input: {
            slot: 'Background Check',
            adapterKind: 'Flow',
            adapterName: 'Demo_Background_Check_Adapter',
            giveUrl: null,
          },
        }
      )
    );
  });

  it('asks Donations for a secure Give link', async () => {
    const user = userEvent.setup();
    const { transport } = showSetup({}, '/provider-slots/setup?slot=Donation');
    await user.click(await screen.findByRole('button', { name: /Next/ }));
    await screen.findByRole('radio', { name: /^Manual/ });
    await user.click(screen.getByRole('button', { name: /Next/ }));
    const url = await screen.findByLabelText(
      new RegExp(`^${en['slotsScreen.setup.giveUrl.field']}`)
    );
    await user.type(url, 'http://example.org/give');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['slotsScreen.setup.giveUrl.notSecure'])
    ).toBeInTheDocument();
    await user.clear(url);
    await user.type(url, 'https://example.org/give');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.click(await screen.findByRole('button', { name: /Publish/ }));
    await waitFor(() =>
      expect(
        calls(transport, 'ProviderSlots.configureSlot')[0]?.input
      ).toMatchObject({ input: { giveUrl: 'https://example.org/give' } })
    );
  });

  it.each([
    ['PW_Error_Prv_Bad_Adapter', 'providerSlots.error.badAdapter', 'name'],
    ['PW_Error_Validation', 'shared.error.validation', 'review'],
  ] as const)(
    'shows %s from configureSlot in plain words on the right step',
    async (labelKey, messageKey, stepId) => {
      const user = userEvent.setup();
      showSetup({ failures: { 'ProviderSlots.configureSlot': labelKey } });
      await user.click(await screen.findByRole('button', { name: /Next/ }));
      await user.click(
        await screen.findByRole('radio', { name: /^Apex class/ })
      );
      await user.click(screen.getByRole('button', { name: /Next/ }));
      await user.type(
        await screen.findByLabelText(en['slotsScreen.setup.name.field']),
        'NoSuchPaymentAdapter'
      );
      await user.click(screen.getByRole('button', { name: /Next/ }));
      await user.click(await screen.findByRole('button', { name: /Publish/ }));
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
      await waitFor(() =>
        expect(document.querySelector('[data-pw-wizard-step]')).toHaveAttribute(
          'data-pw-wizard-step',
          stepId
        )
      );
    }
  );

  it('leaves errors that are not service answers to the wizard', () => {
    expect(setupPublishError(new Error('offline'))).toBeNull();
    expect(
      setupPublishError(new PwApiError('PW_Error_Prv_Bad_Adapter', 'x'))
    ).toMatchObject({ stepId: 'name', field: 'adapterName' });
  });

  it('passes axe on the first step', async () => {
    showSetup();
    await screen.findByRole('button', { name: /Next/ });
    await expectNoAxeViolations();
  });
});
