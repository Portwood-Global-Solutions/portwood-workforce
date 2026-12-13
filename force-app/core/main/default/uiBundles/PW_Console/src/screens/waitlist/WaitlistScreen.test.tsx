import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import {
  createConsoleClient,
  type PromotionResult,
  type WaitlistEntry,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { renderRoutes, renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { contactFixtures } from '@/test/fixtures';
import { WaitlistScreen } from './WaitlistScreen';
import { moved, sortLine } from './waitlist';
import { route } from './route';

const i18n = createTranslator('en', { strict: true });
const { t } = i18n;

const SHIFT = 'a0PPW0000000001AAA';
const nameOf = (index: number) => {
  const c = contactFixtures[index]!;
  return `${c.FirstName ?? ''} ${c.LastName}`.trim();
};

function entry(
  index: number,
  position: number,
  overrides: Partial<WaitlistEntry> = {}
) {
  return sample('WaitlistEntry', {
    assignmentId: `a0QPW${String(index).padStart(10, '0')}AA`,
    contactId: contactFixtures[index % contactFixtures.length]!.Id,
    contactName: nameOf(index % contactFixtures.length),
    position,
    requestedAt: new Date(2027, 0, 2, 9, index).toISOString(),
    stillEligible: true,
    ...overrides,
  }) as WaitlistEntry;
}

const ANA = entry(0, 1);
const BEN = entry(1, 2);
const CARA = entry(2, 3, { stillEligible: false });

function promotion(promoted: string[], skipped: string[] = []) {
  return sample('PromotionResult', {
    shiftId: SHIFT,
    promotedAssignmentIds: promoted,
    skippedAssignmentIds: skipped,
    openSpotsLeft: 0,
  }) as PromotionResult;
}

/** A waitlist the mock keeps, so promote and reorder change what the next list call answers. */
function setup(
  options: MockTransportOptions = {},
  start: WaitlistEntry[] = [ANA, BEN, CARA],
  shiftId: string | null = SHIFT
) {
  let line = [...start];
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Waitlist.listWaitlist': () => line,
      'Waitlist.promoteManually': ({ assignmentIds }) => {
        line = line
          .filter(row => !assignmentIds.includes(row.assignmentId))
          .map((row, i) => ({ ...row, position: i + 1 }));
        return [promotion(assignmentIds)];
      },
      'Waitlist.reorderWaitlist': ({ orderedAssignmentIds }) => {
        line = orderedAssignmentIds.map((id, i) => ({
          ...line.find(row => row.assignmentId === id)!,
          position: i + 1,
        }));
        return line;
      },
      ...options.handlers,
    },
  });
  renderWithProviders(
    <WaitlistScreen client={createConsoleClient(transport)} shiftId={shiftId} />
  );
  return { transport, user: userEvent.setup() };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const names = () =>
  screen.getAllByRole('rowheader').map(cell => cell.textContent);

describe('WaitlistScreen', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <WaitlistScreen client={createConsoleClient(transport)} shiftId={SHIFT} />
    );
    expect(
      await screen.findByRole('rowheader', { name: 'Sample contact name' })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('heading', { level: 1, name: t('waitlist.title') })
    ).toBeInTheDocument();
  });

  it('calls Waitlist.listWaitlist through the generated client and shows its answer', async () => {
    const { transport } = setup({}, [CARA, ANA, BEN]);
    await screen.findByRole('rowheader', { name: nameOf(0) });
    expect(callsTo(transport, 'Waitlist.listWaitlist')[0]?.input).toEqual({
      shiftId: SHIFT,
    });
    expect(names()).toEqual([nameOf(0), nameOf(1), nameOf(2)]);
    const caraRow = screen
      .getByRole('rowheader', { name: nameOf(2) })
      .closest('tr')!;
    expect(
      within(caraRow).getByText(t('waitlist.eligible.no'))
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: t('waitlist.toRoster') })
    ).toHaveAttribute('href', `/shifts/roster?shift=${SHIFT}`);
  });

  it('points to the Calendar when no shift is given', () => {
    setup({}, [], null);
    expect(screen.getByText(t('waitlist.noShift'))).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: t('waitlist.toCalendar') })
    ).toHaveAttribute('href', '/calendar');
  });

  it('says so when no one is waiting', async () => {
    setup({}, []);
    expect(await screen.findByText(t('waitlist.empty'))).toBeInTheDocument();
  });

  it('calls Waitlist.promoteManually through the generated client and shows its answer', async () => {
    const { transport, user } = setup();
    await user.click(
      await screen.findByRole('button', {
        name: t('waitlist.row.promote', { person: nameOf(1) }),
      })
    );
    expect(callsTo(transport, 'Waitlist.promoteManually')[0]?.input).toEqual({
      assignmentIds: [BEN.assignmentId],
    });
    expect(await screen.findByRole('status')).toHaveTextContent(
      t('waitlist.promoted', { person: nameOf(1) })
    );
    await waitFor(() => expect(names()).toEqual([nameOf(0), nameOf(2)]));
    expect(callsTo(transport, 'Waitlist.listWaitlist')).toHaveLength(2);
  });

  it('says when the service skipped the person', async () => {
    const { user } = setup({
      handlers: {
        'Waitlist.promoteManually': ({ assignmentIds }) => [
          promotion([], assignmentIds),
        ],
      },
    });
    await user.click(
      await screen.findByRole('button', {
        name: t('waitlist.row.promote', { person: nameOf(2) }),
      })
    );
    expect(await screen.findByRole('status')).toHaveTextContent(
      t('waitlist.skipped', { person: nameOf(2) })
    );
  });

  it('calls Waitlist.reorderWaitlist through the generated client and shows its answer', async () => {
    const { transport, user } = setup();
    const up = () =>
      screen.getByRole('button', {
        name: t('waitlist.row.up', { person: nameOf(2) }),
      });
    await screen.findByRole('rowheader', { name: nameOf(2) });
    await user.click(up());
    expect(callsTo(transport, 'Waitlist.reorderWaitlist')[0]?.input).toEqual({
      shiftId: SHIFT,
      orderedAssignmentIds: [
        ANA.assignmentId,
        CARA.assignmentId,
        BEN.assignmentId,
      ],
    });
    await waitFor(() => expect(up()).toHaveFocus());
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(names()).toEqual([nameOf(2), nameOf(0), nameOf(1)])
    );
    expect(screen.getByRole('status')).toHaveTextContent(
      t('waitlist.moved', { person: nameOf(2), position: 1 })
    );
    expect(up()).toBeDisabled();
    expect(
      screen.getByRole('button', {
        name: t('waitlist.row.down', { person: nameOf(2) }),
      })
    ).toHaveFocus();
  });

  it('moves a person down', async () => {
    const { transport, user } = setup();
    await user.click(
      await screen.findByRole('button', {
        name: t('waitlist.row.down', { person: nameOf(0) }),
      })
    );
    expect(callsTo(transport, 'Waitlist.reorderWaitlist')[0]?.input).toEqual({
      shiftId: SHIFT,
      orderedAssignmentIds: [
        BEN.assignmentId,
        ANA.assignmentId,
        CARA.assignmentId,
      ],
    });
    await waitFor(() =>
      expect(names()).toEqual([nameOf(1), nameOf(0), nameOf(2)])
    );
  });

  it('shows the PW_Error_Not_Found message in plain words when the list fails', async () => {
    setup({ failures: { 'Waitlist.listWaitlist': 'PW_Error_Not_Found' } });
    expect(
      await screen.findByText(t('shared.error.notFound'))
    ).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Not_Found', 'shared.error.notFound'],
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Wtl_Not_Waitlisted', 'waitlist.error.notWaitlisted'],
    ['PW_Error_Asg_Shift_Full', 'assignment.error.shiftFull'],
  ] as const)(
    'shows the %s message in plain words when Promote fails with it',
    async (label, key) => {
      const { user } = setup({
        failures: { 'Waitlist.promoteManually': label },
      });
      await user.click(
        await screen.findByRole('button', {
          name: t('waitlist.row.promote', { person: nameOf(0) }),
        })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(t(key));
      expect(names()[0]).toBe(nameOf(0));
    }
  );

  it('shows the PW_Error_Validation message in plain words when a move fails with it', async () => {
    const { transport, user } = setup({
      failures: { 'Waitlist.reorderWaitlist': 'PW_Error_Validation' },
    });
    await user.click(
      await screen.findByRole('button', {
        name: t('waitlist.row.down', { person: nameOf(0) }),
      })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      t('shared.error.validation')
    );
    expect(callsTo(transport, 'Waitlist.listWaitlist')).toHaveLength(1);
  });

  it('shows the PW_Error_Wtl_Order_Mismatch message in plain words and reloads the list', async () => {
    const { transport, user } = setup({
      failures: { 'Waitlist.reorderWaitlist': 'PW_Error_Wtl_Order_Mismatch' },
    });
    await user.click(
      await screen.findByRole('button', {
        name: t('waitlist.row.down', { person: nameOf(0) }),
      })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      t('waitlist.error.orderMismatch')
    );
    await waitFor(() =>
      expect(callsTo(transport, 'Waitlist.listWaitlist')).toHaveLength(2)
    );
  });

  it('keeps 200 rows usable: paged, sorted, and reachable by keyboard', async () => {
    const rows = Array.from({ length: 200 }, (_, i) => entry(i, 200 - i));
    const { user } = setup({}, rows);
    await screen.findByText(t('waitlist.page', { page: 1, pages: 4 }));
    expect(screen.getAllByRole('rowheader')).toHaveLength(50);
    expect(
      screen.getAllByRole('row')[1]!.querySelector('td')!.textContent
    ).toBe('1');
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByRole('link', { name: t('waitlist.toRoster') })
    );
    await user.tab();
    expect(document.activeElement).toHaveAttribute('data-pw-move', 'down');
    await user.click(
      screen.getByRole('button', { name: t('waitlist.page.next') })
    );
    expect(
      screen.getAllByRole('row')[1]!.querySelector('td')!.textContent
    ).toBe('51');
    await expectNoAxeViolations();
  });

  it('moves the last person on a page onto the next page and keeps focus on them', async () => {
    const rows = Array.from({ length: 60 }, (_, i) => entry(i, i + 1));
    const { user } = setup({}, rows);
    const fiftieth = rows[49]!;
    const down = await screen.findAllByRole('button', {
      name: t('waitlist.row.down', { person: fiftieth.contactName }),
    });
    await user.click(down.at(-1)!);
    await screen.findByText(t('waitlist.page', { page: 2, pages: 2 }));
    await waitFor(() =>
      expect(document.activeElement).toHaveAttribute(
        'data-pw-row',
        fiftieth.assignmentId
      )
    );
  });

  it('has no axe violations and words in Spanish', async () => {
    renderWithProviders(
      <WaitlistScreen
        client={createConsoleClient(
          createMockTransport({
            handlers: { 'Waitlist.listWaitlist': () => [ANA, BEN] },
          })
        )}
        shiftId={SHIFT}
      />,
      { locale: 'es' }
    );
    await screen.findByRole('rowheader', { name: nameOf(0) });
    expect(
      screen.getByRole('heading', {
        level: 1,
        name: createTranslator('es').t('waitlist.title'),
      })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('opens from its route with the shift in the address', async () => {
    const transport = createMockTransport({
      handlers: { 'Waitlist.listWaitlist': () => [ANA] },
    });
    renderRoutes(
      [
        {
          path: `/${route.path}`,
          element: (
            <ApiProvider client={createConsoleClient(transport)}>
              {route.element}
            </ApiProvider>
          ),
        },
      ],
      { route: `/shifts/waitlist?shift=${SHIFT}` }
    );
    expect(
      await screen.findByRole('rowheader', { name: nameOf(0) })
    ).toBeInTheDocument();
    expect(transport.calls[0]?.input).toEqual({ shiftId: SHIFT });
    expect(route.menu).toBeUndefined();
  });
});

describe('waitlist helpers', () => {
  it('sorts by place, then by when they asked', () => {
    const tie = entry(5, 1, { requestedAt: '2027-01-01T00:00:00.000Z' });
    expect(sortLine([BEN, ANA, tie]).map(row => row.assignmentId)).toEqual([
      tie.assignmentId,
      ANA.assignmentId,
      BEN.assignmentId,
    ]);
  });

  it('never moves someone off either end of the line', () => {
    const line = [ANA, BEN, CARA];
    expect(moved(line, ANA.assignmentId, -1)).toBeNull();
    expect(moved(line, CARA.assignmentId, 1)).toBeNull();
    expect(moved(line, 'a0QPW_unknown', 1)).toBeNull();
    expect(moved(line, BEN.assignmentId, -1)).toEqual([
      BEN.assignmentId,
      ANA.assignmentId,
      CARA.assignmentId,
    ]);
  });
});
