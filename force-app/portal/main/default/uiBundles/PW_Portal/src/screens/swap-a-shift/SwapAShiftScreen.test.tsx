import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  type PortalClient,
  type SwapOffer,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { I18nProvider, type Locale } from '@/i18n';
import { en, keyByCustomLabel } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { SwapAShiftScreen } from './SwapAShiftScreen';
import {
  OFFER_KEY,
  cleanId,
  labelOf,
  messageFor,
  pageCount,
  sortOffers,
  tabStore,
} from './swapAShift';

/** The person's own booking, from the generated SwapOffer sample. */
const BOOKING = sample('SwapOffer').assignmentId;

/** Offers from the generated SwapOffer sample, one day apart. */
function offers(count: number): SwapOffer[] {
  return Array.from({ length: count }, (_, index) => {
    const base = sample('SwapOffer');
    const start = new Date(base.startsAt);
    start.setUTCDate(start.getUTCDate() + index);
    return {
      ...base,
      swapId: `${base.swapId.slice(0, 12)}${String(index).padStart(6, '0')}`,
      shiftName: `${base.shiftName} ${index + 1}`,
      startsAt: start.toISOString(),
      claimedByName: null,
      note: index === 0 ? base.note : null,
    };
  });
}

interface Setup {
  options?: MockTransportOptions;
  client?: PortalClient;
  signedIn?: boolean;
  offer?: string | null;
  locale?: Locale;
  list?: SwapOffer[];
}

function setup({
  options = {},
  client,
  signedIn = true,
  offer = null,
  locale = 'en',
  list = offers(3),
}: Setup = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Swaps.listSwapOffers': () => Promise.resolve(structuredClone(list)),
      'Swaps.offerMyShift': ({ assignmentId, note }) =>
        Promise.resolve(
          sample('SwapOffer', {
            assignmentId,
            note: note ?? null,
            status: 'Offered',
            claimedByName: null,
          })
        ),
      'Swaps.withdrawMyOffer': ({ swapId }) =>
        Promise.resolve(sample('SwapOffer', { swapId, status: 'Withdrawn' })),
      'Swaps.claimSwap': ({ swapId }) => {
        const taken = list.find(o => o.swapId === swapId)!;
        return Promise.resolve({ ...taken, status: 'Claimed' as const });
      },
      ...options.handlers,
    },
  });
  const onSignIn = vi.fn();
  const onSessionExpired = vi.fn();
  const user = userEvent.setup();
  const view = render(
    <I18nProvider locale={locale} strict>
      <SwapAShiftScreen
        client={client ?? createPortalClient(transport)}
        signedIn={signedIn}
        offer={offer}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
      />
    </I18nProvider>
  );
  return { transport, onSignIn, onSessionExpired, user, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const words = (labelKey: string) => en[keyByCustomLabel[labelKey]!];

const items = () => within(screen.getByRole('list')).getAllByRole('listitem');

const claimButton = (offer: SwapOffer) =>
  screen.getByRole('button', {
    name: new RegExp(`^Take ${offer.shiftName} on `),
  });

afterEach(() => sessionStorage.clear());

describe('Swap a shift (SWP-004)', () => {
  it('renders the offers from the generated fixtures on the mock transport', async () => {
    const list = offers(3);
    const { transport } = setup({ list });
    expect(
      screen.getByRole('heading', { level: 1, name: en['swaps.portal.title'] })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('3 shifts you can take.')
    ).toBeInTheDocument();
    expect(items()).toHaveLength(3);
    expect(screen.getByText(list[0]!.note!)).toBeInTheDocument();
    expect(
      screen.getAllByText(`Given away by ${list[0]!.offeredByName}`)
    ).toHaveLength(3);
    expect(callsTo(transport, 'Swaps.listSwapOffers')).toHaveLength(1);
    expect(
      screen.queryByRole('heading', { name: en['swaps.portal.offer.heading'] })
    ).toBeNull();
  });

  it('offers the booking from the link through Swaps.offerMyShift and shows the answer', async () => {
    const { transport, user } = setup({ offer: BOOKING });
    await screen.findByText('3 shifts you can take.');
    await user.type(
      screen.getByLabelText(/^Note for the person who takes it/),
      '  I have a cold  '
    );
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
    );
    expect(
      await screen.findByText(en['swaps.portal.offer.done'])
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.offerMyShift')[0]?.input).toEqual({
      assignmentId: BOOKING,
      note: 'I have a cold',
    });
    expect(screen.getByText(sample('SwapOffer').shiftName)).toBeInTheDocument();
  });

  it('offers with no note as null', async () => {
    const { transport, user } = setup({ offer: BOOKING });
    await screen.findByText('3 shifts you can take.');
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
    );
    await screen.findByText(en['swaps.portal.offer.done']);
    expect(callsTo(transport, 'Swaps.offerMyShift')[0]?.input).toEqual({
      assignmentId: BOOKING,
      note: null,
    });
  });

  it('takes the offer back through Swaps.withdrawMyOffer and shows the answer', async () => {
    const { transport, user } = setup({ offer: BOOKING });
    await screen.findByText('3 shifts you can take.');
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
    );
    await user.click(
      await screen.findByRole('button', {
        name: en['swaps.portal.offer.withdraw'],
      })
    );
    expect(
      await screen.findByText(en['swaps.portal.offer.withdrawn'])
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.withdrawMyOffer')[0]?.input).toEqual({
      swapId: sample('SwapOffer').swapId,
    });
    expect(
      screen.queryByRole('button', { name: en['swaps.portal.offer.withdraw'] })
    ).toBeNull();
  });

  it('claims a shift through Swaps.claimSwap, drops it from the list, and says a coordinator will check', async () => {
    const list = offers(2);
    const { transport, user } = setup({ list });
    await screen.findByText('2 shifts you can take.');
    await user.click(claimButton(list[0]!));
    expect(
      await screen.findByText(
        `You asked for ${list[0]!.shiftName}. A coordinator will check it and let you know.`
      )
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.claimSwap')[0]?.input).toEqual({
      swapId: list[0]!.swapId,
    });
    expect(items()).toHaveLength(1);
  });

  it('says the shift is the person’s own when the org approves swaps by itself', async () => {
    const list = offers(1);
    const { user } = setup({
      list,
      options: {
        handlers: {
          'Swaps.claimSwap': () =>
            Promise.resolve({ ...list[0]!, status: 'Approved' as const }),
        },
      },
    });
    await screen.findByText('1 shift you can take.');
    await user.click(claimButton(list[0]!));
    expect(
      await screen.findByText(
        `${list[0]!.shiftName} is yours now. It is on your schedule.`
      )
    ).toBeInTheDocument();
    expect(screen.getByText(en['swaps.portal.list.empty'])).toBeInTheDocument();
  });

  it.each([
    'PW_Error_Swp_Too_Late',
    'PW_Error_Swp_Already_Claimed',
    'PW_Error_Swp_Own_Offer',
    'PW_Error_Asg_Overlap',
  ])('shows %s in plain words when a claim fails with it', async labelKey => {
    const list = offers(1);
    const { onSessionExpired, user } = setup({
      list,
      options: { failures: { 'Swaps.claimSwap': labelKey } },
    });
    await screen.findByText('1 shift you can take.');
    await user.click(claimButton(list[0]!));
    expect(await screen.findByRole('alert')).toHaveTextContent(words(labelKey));
    expect(screen.queryByText(labelKey)).toBeNull();
    expect(items()).toHaveLength(1);
    expect(onSessionExpired).not.toHaveBeenCalled();
  });

  it.each(['PW_Error_Swp_Not_Yours', 'PW_Error_Swp_Already_Claimed'])(
    'shows %s in plain words when taking an offer back fails with it',
    async labelKey => {
      const { user } = setup({
        offer: BOOKING,
        options: { failures: { 'Swaps.withdrawMyOffer': labelKey } },
      });
      await screen.findByText('3 shifts you can take.');
      await user.click(
        screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
      );
      await user.click(
        await screen.findByRole('button', {
          name: en['swaps.portal.offer.withdraw'],
        })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(
        words(labelKey)
      );
    }
  );

  it.each(['PW_Error_Swp_Not_Yours', 'PW_Error_Swp_Too_Late'])(
    'shows %s in plain words when offering fails with it',
    async labelKey => {
      const { user } = setup({
        offer: BOOKING,
        options: { failures: { 'Swaps.offerMyShift': labelKey } },
      });
      await screen.findByText('3 shifts you can take.');
      await user.click(
        screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(
        words(labelKey)
      );
      expect(
        screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
      ).toBeInTheDocument();
    }
  );

  it('shows the PW_Error_Not_Authorized message, clears the session, keeps the booking, and shows Sign in on a 401', async () => {
    const { onSessionExpired, onSignIn, user } = setup({
      offer: BOOKING,
      options: {
        failures: { 'Swaps.offerMyShift': 'PW_Error_Not_Authorized' },
      },
    });
    await screen.findByText('3 shifts you can take.');
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      words('PW_Error_Not_Authorized')
    );
    expect(onSessionExpired).toHaveBeenCalledTimes(1);
    expect(sessionStorage.getItem(OFFER_KEY)).toBe(BOOKING);
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.signIn.go'] })
    );
    expect(onSignIn).toHaveBeenCalledTimes(1);
  });

  it('a 401 on the list clears the session and shows Sign in', async () => {
    const { onSessionExpired } = setup({
      options: {
        failures: { 'Swaps.listSwapOffers': 'PW_Error_Not_Authorized' },
      },
    });
    expect(
      await screen.findByRole('button', { name: en['swaps.portal.signIn.go'] })
    ).toBeInTheDocument();
    expect(onSessionExpired).toHaveBeenCalledTimes(1);
  });

  it('with no session sends the person to Sign in, keeps the booking for later, and calls nothing', async () => {
    const first = setup({ signedIn: false, offer: BOOKING });
    expect(first.onSignIn).toHaveBeenCalledTimes(1);
    expect(sessionStorage.getItem(OFFER_KEY)).toBe(BOOKING);
    expect(first.transport.calls).toHaveLength(0);
    expect(screen.getByText(en['swaps.portal.signIn.needed'])).toBeVisible();
    first.view.unmount();

    const back = setup({ offer: null });
    await screen.findByText('3 shifts you can take.');
    await back.user.click(
      screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
    );
    await screen.findByText(en['swaps.portal.offer.done']);
    expect(callsTo(back.transport, 'Swaps.offerMyShift')[0]?.input).toEqual({
      assignmentId: BOOKING,
      note: null,
    });
    expect(sessionStorage.getItem(OFFER_KEY)).toBeNull();
  });

  it('ignores a booking in the link that cannot be a record Id', async () => {
    setup({ offer: 'a0P"><script>' });
    await screen.findByText('3 shifts you can take.');
    expect(
      screen.queryByRole('button', { name: en['swaps.portal.offer.send'] })
    ).toBeNull();
    expect(sessionStorage.getItem(OFFER_KEY)).toBeNull();
  });

  it('sends the session only in the POST body, never in a URL or a log line', async () => {
    const SESSION = 'session-key-789';
    const list = offers(1);
    const fetchMock = vi.fn(async (url: string) => {
      const answer = url.endsWith('/listSwapOffers')
        ? list
        : { ...list[0]!, status: 'Claimed' };
      return new Response(JSON.stringify(answer), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => SESSION,
        fetch: fetchMock as unknown as typeof fetch,
      })
    );
    const logs = [
      vi.spyOn(console, 'log'),
      vi.spyOn(console, 'info'),
      vi.spyOn(console, 'warn'),
      vi.spyOn(console, 'error'),
    ];
    const { user } = setup({ client, list });
    await screen.findByText('1 shift you can take.');
    await user.click(claimButton(list[0]!));
    await screen.findByText(new RegExp(`^You asked for ${list[0]!.shiftName}`));
    expect(fetchMock).toHaveBeenCalledTimes(2);
    for (const [url, init] of fetchMock.mock.calls as unknown as [
      string,
      RequestInit,
    ][]) {
      expect(url).not.toContain(SESSION);
      expect(url).not.toContain(list[0]!.swapId);
      expect(init.method).toBe('POST');
      expect(JSON.parse(String(init.body))).toMatchObject({ session: SESSION });
    }
    const [, claim] = fetchMock.mock.calls[1] as unknown as [
      string,
      RequestInit,
    ];
    expect(JSON.parse(String(claim.body))).toMatchObject({
      swapId: list[0]!.swapId,
    });
    const logged = logs.flatMap(spy => spy.mock.calls.flat()).join(' ');
    expect(logged).not.toContain(SESSION);
    logs.forEach(spy => spy.mockRestore());
  });

  it('keeps 200 offers usable: sorted, paged, and reachable by keyboard', async () => {
    const list = offers(200).reverse();
    const { user } = setup({ list });
    await screen.findByText('200 shifts you can take.');
    expect(items()).toHaveLength(10);
    const soonest = sortOffers(list, 'soonest');
    expect(within(items()[0]!).getByText(soonest[0]!.shiftName)).toBeVisible();
    expect(screen.getByText('Page 1 of 20')).toBeInTheDocument();
    screen.getByRole('button', { name: en['swaps.portal.pageNext'] }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 20')).toBeInTheDocument();
    expect(within(items()[0]!).getByText(soonest[10]!.shiftName)).toBeVisible();
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.pagePrevious'] })
    );
    expect(screen.getByText('Page 1 of 20')).toBeInTheDocument();
    await user.selectOptions(
      screen.getByRole('combobox', { name: /^Sort by/ }),
      'latest'
    );
    expect(
      within(items()[0]!).getByText(soonest[199]!.shiftName)
    ).toBeVisible();
  });

  it('shows a failed list in plain words and loads it again on request', async () => {
    const { transport, user } = setup({
      options: { failures: { 'Swaps.listSwapOffers': 'PW_Error_Unexpected' } },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.unexpected']
    );
    await user.click(
      screen.getByRole('button', { name: en['swaps.portal.list.retry'] })
    );
    await waitFor(() =>
      expect(callsTo(transport, 'Swaps.listSwapOffers')).toHaveLength(2)
    );
  });

  it('works by keyboard alone with no axe violations', async () => {
    const list = offers(2);
    const { transport, user, view } = setup({ list, offer: BOOKING });
    await screen.findByText('2 shifts you can take.');
    await expectNoAxeViolations(view.container);
    await user.tab();
    expect(
      screen.getByLabelText(/^Note for the person who takes it/)
    ).toHaveFocus();
    await user.tab();
    expect(
      screen.getByRole('button', { name: en['swaps.portal.offer.send'] })
    ).toHaveFocus();
    await user.tab();
    expect(screen.getByRole('combobox', { name: /^Sort by/ })).toHaveFocus();
    await user.tab();
    expect(claimButton(list[0]!)).toHaveFocus();
    await user.keyboard('{Enter}');
    await screen.findByText(new RegExp(`^You asked for ${list[0]!.shiftName}`));
    expect(callsTo(transport, 'Swaps.claimSwap')).toHaveLength(1);
    await expectNoAxeViolations(view.container);
  });

  it('works at 320 px wide with every control still on the page', async () => {
    const width = window.innerWidth;
    Object.defineProperty(window, 'innerWidth', {
      value: 320,
      configurable: true,
    });
    window.dispatchEvent(new Event('resize'));
    const { view } = setup({ offer: BOOKING });
    await screen.findByText('3 shifts you can take.');
    expect(view.container.querySelector('.pw-swap')).not.toBeNull();
    expect(screen.getAllByRole('button').length).toBeGreaterThan(3);
    await expectNoAxeViolations(view.container);
    Object.defineProperty(window, 'innerWidth', {
      value: width,
      configurable: true,
    });
  });

  it('takes every word from the message catalog, in Spanish too', async () => {
    setup({ locale: 'es' });
    expect(
      screen.getByRole('heading', { level: 1, name: 'Cambiar un turno' })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('3 turnos que puedes tomar.')
    ).toBeInTheDocument();
  });

  it('works out ids, pages, sorting, and messages', () => {
    expect(cleanId(` ${BOOKING} `)).toBe(BOOKING);
    expect(cleanId('a0P')).toBeNull();
    expect(cleanId(null)).toBeNull();
    expect(pageCount(0)).toBe(1);
    expect(pageCount(21)).toBe(3);
    expect(labelOf(new Error('boom'))).toBe('PW_Error_Unexpected');
    expect(messageFor('PW_Error_Nobody_Knows')).toBe('shared.error.unexpected');
    const [a, b] = offers(2);
    expect(
      sortOffers([a!, { ...b!, startsAt: a!.startsAt }], 'latest')
    ).toHaveLength(2);
    expect(tabStore()).toBe(sessionStorage);
  });
});
