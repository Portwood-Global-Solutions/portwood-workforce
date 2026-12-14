import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createPortalClient, type OpenShiftView } from '@/api/generated';
import { createMockTransport, sample } from '@/api/mocks';
import { I18nProvider } from '@/i18n';
import { en } from '@/i18n/generated/catalog';
import { SignUpForShiftsScreen } from './SignUpForShiftsScreen';
import {
  forgetStoredLink,
  keepLinkFromAddress,
  linkInHash,
  localDay,
  readShiftLink,
  storedLink,
  type ShiftLink,
} from './shiftLink';

// A day well ahead, so the link never counts as past while this test lives.
const AHEAD = new Date();
AHEAD.setDate(AHEAD.getDate() + 30);
const DAY = localDay(AHEAD);
const MONDAY_SORT = 'a0PPW0000000000777';

function onDay(id: string, roleName: string, hour: number, spotsLeft = 3) {
  return sample('OpenShiftView', {
    shiftId: id,
    roleName,
    spotsLeft,
    startsAt: `${DAY}T${String(hour).padStart(2, '0')}:00:00`,
    endsAt: `${DAY}T${String(hour + 2).padStart(2, '0')}:00:00`,
  });
}

function others(count: number): OpenShiftView[] {
  return Array.from({ length: count }, (_, index) =>
    onDay(
      `a0PPW${String(index).padStart(13, '0')}`,
      `Other ${index + 1}`,
      6 + (index % 12)
    )
  );
}

function setup(link: ShiftLink | null, shifts: OpenShiftView[]) {
  const listOpenShifts = vi.fn(() => Promise.resolve(shifts));
  const transport = createMockTransport({
    handlers: {
      'ShiftGeneration.listOpenShifts': listOpenShifts,
      'Eligibility.checkMyEligibility': () =>
        Promise.resolve([
          sample('EligibilityResult', {
            shiftId: MONDAY_SORT,
            eligible: true,
            reasons: [],
          }),
        ]),
    },
  });
  const user = userEvent.setup();
  const view = render(
    <I18nProvider locale="en" strict>
      <SignUpForShiftsScreen
        client={createPortalClient(transport)}
        signedIn
        onSignIn={vi.fn()}
        onSessionExpired={vi.fn()}
        link={link}
      />
    </I18nProvider>
  );
  return { listOpenShifts, user, view };
}

function askedRange(listOpenShifts: ReturnType<typeof vi.fn>, call = 0) {
  const calls = listOpenShifts.mock.calls as unknown as [
    { query: { range: unknown } },
  ][];
  return calls[call]?.[0].query.range;
}

afterEach(() => {
  vi.restoreAllMocks();
  forgetStoredLink();
  window.location.hash = '';
});

describe('reading the link', () => {
  const now = new Date(2027, 2, 1, 9);

  it('takes a shift Id and a day that has not passed', () => {
    expect(readShiftLink(MONDAY_SORT, '2027-03-01', now)).toEqual({
      shiftId: MONDAY_SORT,
      day: '2027-03-01',
    });
    expect(
      linkInHash(`#/shifts?shift=${MONDAY_SORT}&on=2027-03-02`, now)
    ).toEqual({
      shiftId: MONDAY_SORT,
      day: '2027-03-02',
    });
  });

  it.each([
    ['missing values', null, null],
    ['a malformed Id', 'not-an-id!', '2027-03-01'],
    ['a malformed day', MONDAY_SORT, '03/01/2027'],
    ['a day that does not exist', MONDAY_SORT, '2027-02-30'],
    ['a past day', MONDAY_SORT, '2027-02-28'],
  ])('ignores %s', (_, shift, on) => {
    expect(readShiftLink(shift, on, now)).toBeNull();
  });

  it('keeps the link in this tab so it survives Sign in, and nothing else', () => {
    window.location.hash = `#/shifts?shift=${MONDAY_SORT}&on=${DAY}`;
    keepLinkFromAddress();
    expect(storedLink()).toEqual({ shiftId: MONDAY_SORT, day: DAY });
    expect(sessionStorage.getItem('pw.signUp.link')).toBe(
      `${MONDAY_SORT} ${DAY}`
    );
    forgetStoredLink();
    expect(storedLink()).toBeNull();
  });
});

describe('OpenShiftFromLink', () => {
  it('asks listOpenShifts for that one day and opens the shift with Sign up in focus', async () => {
    const { listOpenShifts } = setup({ shiftId: MONDAY_SORT, day: DAY }, [
      ...others(20),
      onDay(MONDAY_SORT, 'Monday Sort', 9),
    ]);
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Monday Sort' })
    ).toBeInTheDocument();
    const signUp = await screen.findByRole('button', {
      name: en['signUp.action.signUp'],
    });
    await waitFor(() => expect(signUp).toHaveFocus());
    expect(askedRange(listOpenShifts)).toEqual({
      startDate: DAY,
      endDate: DAY,
    });
    expect(listOpenShifts).toHaveBeenCalledTimes(1);
  });

  it('a day with 200 open shifts still opens the linked one', async () => {
    setup({ shiftId: MONDAY_SORT, day: DAY }, [
      ...others(199),
      onDay(MONDAY_SORT, 'Monday Sort', 9),
    ]);
    const signUp = await screen.findByRole('button', {
      name: en['signUp.action.signUp'],
    });
    await waitFor(() => expect(signUp).toHaveFocus());
  });

  it.each([
    ['full', [onDay(MONDAY_SORT, 'Monday Sort', 9, 0), ...others(2)]],
    ['cancelled or no longer public (not listed)', others(2)],
  ])(
    'a shift that is %s gets the plain-words note and the other shifts that day',
    async (_, shifts) => {
      const { view } = setup({ shiftId: MONDAY_SORT, day: DAY }, shifts);
      expect(await screen.findByRole('alert')).toHaveTextContent(
        en['signUp.link.gone']
      );
      const table = await screen.findByRole('table');
      await waitFor(() =>
        expect(
          within(table).getByRole('button', { name: 'Other 2' })
        ).toBeInTheDocument()
      );
      expect(
        within(table).getByRole('button', { name: 'Other 1' })
      ).toBeInTheDocument();
      expect(
        within(table).queryByRole('button', { name: 'Monday Sort' })
      ).toBeNull();
      const results = await axe.run(view.container, {
        rules: {
          'color-contrast': { enabled: false },
          region: { enabled: false },
        },
      });
      expect(results.violations.map(violation => violation.id)).toEqual([]);
    }
  );

  it('See all open shifts leaves the one day and asks for every open shift', async () => {
    const { listOpenShifts, user } = setup(
      { shiftId: MONDAY_SORT, day: DAY },
      others(2)
    );
    await screen.findByRole('alert');
    await user.click(
      screen.getByRole('button', { name: en['signUp.link.all'] })
    );
    await waitFor(() => expect(listOpenShifts).toHaveBeenCalledTimes(2));
    expect(askedRange(listOpenShifts, 1)).toBeNull();
    expect(screen.queryByRole('alert')).toBeNull();
  });

  it('Back from the opened shift lists that day, named in words', async () => {
    const { user } = setup({ shiftId: MONDAY_SORT, day: DAY }, [
      onDay(MONDAY_SORT, 'Monday Sort', 9),
      ...others(2),
    ]);
    await user.click(
      await screen.findByRole('button', { name: en['signUp.details.back'] })
    );
    expect(await screen.findByText(/^Shifts on /)).toBeInTheDocument();
    expect(screen.queryByRole('alert')).toBeNull();
  });

  it('with no link the page asks for every open shift as usual', async () => {
    const { listOpenShifts } = setup(null, others(2));
    await screen.findByRole('button', { name: 'Other 1' });
    expect(askedRange(listOpenShifts)).toBeNull();
    expect(screen.queryByText(en['signUp.link.all'])).toBeNull();
  });
});
