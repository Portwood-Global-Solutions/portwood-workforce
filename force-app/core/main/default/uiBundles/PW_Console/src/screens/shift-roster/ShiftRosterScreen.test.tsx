import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import {
  createConsoleClient,
  type AssignmentResult,
  type AssignmentView,
  type EligibilityResult,
  type PersonSummary,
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
import { ShiftRosterScreen } from './ShiftRosterScreen';
import { clock, reasonKey, sortRoster, tally } from './roster';
import { route } from './route';

const i18n = createTranslator('en', { strict: true });
const { t } = i18n;

const SHIFT = 'a0PPW0000000001AAA';
const sam = contactFixtures[0]!;
const second = contactFixtures[1]!;
const nameOf = (c: typeof sam) => `${c.FirstName ?? ''} ${c.LastName}`.trim();

function row(index: number, overrides: Partial<AssignmentView> = {}) {
  return sample('AssignmentView', {
    assignmentId: `a0QPW${String(index).padStart(10, '0')}AA`,
    shiftId: SHIFT,
    shiftName: 'Saturday sort',
    contactId: `003PW${String(index).padStart(10, '0')}AA`,
    contactName: `Person ${String(index).padStart(3, '0')}`,
    status: 'Confirmed',
    firstShift: false,
    startsAt: new Date(2027, 0, 9, 9).toISOString(),
    endsAt: new Date(2027, 0, 9, 12).toISOString(),
    locationName: 'Main Warehouse',
    ...overrides,
  }) as AssignmentView;
}

const ANA = row(1, { contactName: 'Ana Lopez', firstShift: true });
const BO = row(2, { contactName: 'Bo Chen', status: 'Completed' });

function person(c: typeof sam): PersonSummary {
  return sample('PersonSummary', {
    contactId: c.Id,
    name: nameOf(c),
    email: c.Email ?? null,
  }) as PersonSummary;
}

function eligibility(contactId: string, blockedBy?: 'MissingWaiver') {
  return sample('EligibilityResult', {
    contactId,
    shiftId: SHIFT,
    eligible: !blockedBy,
    reasons: blockedBy
      ? [
          sample('EligibilityReason', {
            code: blockedBy,
            blocking: true,
            messageKey: 'PW_Elg_Not_A_Known_Label',
          }),
        ]
      : [],
  }) as EligibilityResult;
}

function result(
  contactId: string,
  status: AssignmentResult['status'],
  placed = true
) {
  return sample('AssignmentResult', {
    contactId,
    shiftId: SHIFT,
    assignmentId: placed ? `a0Q${contactId.slice(3)}` : null,
    status,
    reasons: [],
  }) as AssignmentResult;
}

function setup(
  options: MockTransportOptions = {},
  rows = [ANA, BO],
  shiftId: string | null = SHIFT
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Assignment.listShiftRoster': () => rows,
      'People.listPeople': () =>
        sample('PeoplePage', {
          people: [person(sam), person(second)],
          pageNumber: 1,
          hasMore: false,
        }),
      'Eligibility.checkEligibility': ({ contactIds }) =>
        contactIds.map(id =>
          eligibility(id, id === second.Id ? 'MissingWaiver' : undefined)
        ),
      ...options.handlers,
    },
  });
  renderWithProviders(
    <ShiftRosterScreen
      client={createConsoleClient(transport)}
      shiftId={shiftId}
    />
  );
  return { transport, user: userEvent.setup() };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

async function openAdd(user: ReturnType<typeof userEvent.setup>) {
  await screen.findByRole('rowheader', { name: /Ana Lopez/ });
  await user.click(
    screen.getByRole('button', { name: t('shiftRoster.action.add') })
  );
  return screen.findByRole('dialog', { name: t('shiftRoster.add.title') });
}

describe('ShiftRosterScreen', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <ShiftRosterScreen
        client={createConsoleClient(transport)}
        shiftId={SHIFT}
      />
    );
    const fixture = sample('AssignmentView') as AssignmentView;
    expect(
      await screen.findByRole('rowheader', {
        name: new RegExp(fixture.contactName),
      })
    ).toBeInTheDocument();
    expect(
      screen.getByText(t('shiftRoster.row.firstShift'))
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('calls Assignment.listShiftRoster through the generated client and shows its answer', async () => {
    const { transport } = setup();
    expect(
      await screen.findByRole('rowheader', { name: /Ana Lopez/ })
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Assignment.listShiftRoster')[0]?.input).toEqual({
      shiftId: SHIFT,
    });
    const bo = screen
      .getByRole('rowheader', { name: /Bo Chen/ })
      .closest('tr')!;
    expect(
      within(bo).getByText(t('shiftRoster.status.completed'))
    ).toBeInTheDocument();
    expect(screen.getByText(/Main Warehouse/)).toBeInTheDocument();
    expect(screen.getByText(/Saturday sort/)).toBeInTheDocument();
  });

  it('points to the Calendar when no shift is given', () => {
    setup({}, [], null);
    expect(screen.getByText(t('shiftRoster.noShift'))).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: t('shiftRoster.toCalendar') })
    ).toHaveAttribute('href', '/calendar');
  });

  it('links to the waitlist screen only when someone is waiting', async () => {
    setup({}, [
      ANA,
      row(3, { contactName: 'Cy Park', status: 'Waitlisted' }),
      row(4, { contactName: 'Di Ross', status: 'Waitlisted' }),
    ]);
    const link = await screen.findByRole('link', {
      name: i18n.plural('shiftRoster.toWaitlist', 2),
    });
    expect(link).toHaveAttribute('href', `/shifts/waitlist?shift=${SHIFT}`);
    await expectNoAxeViolations();
  });

  it('shows no waitlist link when no one is waiting', async () => {
    setup();
    await screen.findByRole('rowheader', { name: /Ana Lopez/ });
    expect(
      screen.queryByRole('link', { name: /waitlist/i })
    ).not.toBeInTheDocument();
  });

  it('calls Eligibility.checkEligibility and shows why someone cannot come before saving', async () => {
    const { transport, user } = setup();
    const dialog = await openAdd(user);
    await user.type(
      within(dialog).getByLabelText(t('shiftRoster.add.search')),
      'ba'
    );
    await user.click(
      within(dialog).getByRole('button', { name: t('shiftRoster.add.find') })
    );
    expect(callsTo(transport, 'People.listPeople')[0]?.input).toEqual({
      query: { text: 'ba', pageSize: 25 },
    });
    await user.click(
      await within(dialog).findByRole('checkbox', {
        name: new RegExp(nameOf(sam)),
      })
    );
    await user.click(
      within(dialog).getByRole('checkbox', { name: new RegExp(nameOf(second)) })
    );
    expect(
      await within(dialog).findByText(t('shiftRoster.reason.missingWaiver'))
    ).toBeInTheDocument();
    expect(
      within(dialog).getByText(t('shiftRoster.add.canCome'))
    ).toBeInTheDocument();
    const last = callsTo(transport, 'Eligibility.checkEligibility').at(-1);
    expect(last?.input).toEqual({
      contactIds: [sam.Id, second.Id],
      shiftIds: [SHIFT],
    });
    expect(callsTo(transport, 'Assignment.assignPeople')).toHaveLength(0);
  });

  it('calls Assignment.assignPeople through the generated client and shows its answer', async () => {
    const { transport, user } = setup({
      handlers: {
        'Assignment.assignPeople': ({ request }) =>
          request.contactIds.map(id =>
            id === sam.Id
              ? result(id, 'Confirmed')
              : result(id, 'Requested', false)
          ),
      },
    });
    const dialog = await openAdd(user);
    await user.type(
      within(dialog).getByLabelText(t('shiftRoster.add.search')),
      'ba{Enter}'
    );
    await user.click(
      await within(dialog).findByRole('checkbox', {
        name: new RegExp(nameOf(sam)),
      })
    );
    await user.click(
      within(dialog).getByRole('checkbox', { name: new RegExp(nameOf(second)) })
    );
    await user.click(
      within(dialog).getByRole('button', { name: t('shiftRoster.add.save') })
    );
    expect(
      await screen.findByText(
        t('shiftRoster.add.done', { placed: 1, waiting: 0, missed: 1 })
      )
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Assignment.assignPeople')[0]?.input).toEqual({
      request: {
        shiftId: SHIFT,
        contactIds: [sam.Id, second.Id],
        notify: 'Email',
      },
    });
    await waitFor(() =>
      expect(callsTo(transport, 'Assignment.listShiftRoster')).toHaveLength(2)
    );
  });

  it('asks for two letters and for someone picked before it calls anything', async () => {
    const { transport, user } = setup();
    const dialog = await openAdd(user);
    await user.type(
      within(dialog).getByLabelText(t('shiftRoster.add.search')),
      'b{Enter}'
    );
    expect(
      within(dialog).getAllByText(t('shiftRoster.add.searchHint')).length
    ).toBeGreaterThan(1);
    await user.click(
      within(dialog).getByRole('button', { name: t('shiftRoster.add.save') })
    );
    expect(within(dialog).getByRole('alert')).toHaveTextContent(
      t('shiftRoster.add.pickSomeone')
    );
    expect(callsTo(transport, 'People.listPeople')).toHaveLength(0);
    expect(callsTo(transport, 'Assignment.assignPeople')).toHaveLength(0);
  });

  it('calls Assignment.cancelAssignments through the generated client and shows its answer', async () => {
    const { transport, user } = setup({
      handlers: {
        'Assignment.cancelAssignments': () => [
          result(ANA.contactId, 'Cancelled'),
        ],
      },
    });
    await user.click(
      await screen.findByRole('checkbox', {
        name: t('shiftRoster.row.pick', { person: 'Ana Lopez' }),
      })
    );
    expect(
      screen.getByText(i18n.plural('shiftRoster.picked', 1))
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: t('shiftRoster.action.cancel') })
    );
    const dialog = await screen.findByRole('dialog', {
      name: t('shiftRoster.cancel.title'),
    });
    await user.type(
      within(dialog).getByLabelText(
        new RegExp(`^${t('shiftRoster.cancel.reason')}`)
      ),
      'Sick'
    );
    await user.click(
      within(dialog).getByRole('checkbox', {
        name: t('shiftRoster.cancel.email'),
      })
    );
    await user.click(
      within(dialog).getByRole('button', { name: t('shiftRoster.cancel.save') })
    );
    expect(
      await screen.findByText(i18n.plural('shiftRoster.cancel.done', 1))
    ).toBeInTheDocument();
    expect(
      callsTo(transport, 'Assignment.cancelAssignments')[0]?.input
    ).toEqual({
      request: {
        assignmentIds: [ANA.assignmentId],
        reason: 'Sick',
        notify: 'None',
      },
    });
  });

  it('calls Assignment.rateAssignments through the generated client and shows its answer', async () => {
    const { transport, user } = setup({
      handlers: {
        'Assignment.rateAssignments': ({ ratings }) =>
          ratings.map(line =>
            sample('RecordResult', {
              recordId: line.assignmentId,
              success: true,
              errorKey: null,
            })
          ),
      },
    });
    expect(
      screen.queryByLabelText(
        new RegExp(`^${t('shiftRoster.row.rate', { person: 'Ana Lopez' })}`)
      )
    ).not.toBeInTheDocument();
    await user.selectOptions(
      await screen.findByLabelText(
        new RegExp(`^${t('shiftRoster.row.rate', { person: 'Bo Chen' })}`)
      ),
      '4'
    );
    await user.click(
      screen.getByRole('button', { name: t('shiftRoster.action.saveRatings') })
    );
    expect(
      await screen.findByText(i18n.plural('shiftRoster.rate.done', 1))
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Assignment.rateAssignments')[0]?.input).toEqual({
      ratings: [{ assignmentId: BO.assignmentId, rating: 4 }],
    });
  });

  it('says when a rating was refused', async () => {
    const { user } = setup({
      handlers: {
        'Assignment.rateAssignments': () => [
          sample('RecordResult', {
            recordId: BO.assignmentId,
            success: false,
            errorKey: 'PW_Error_Validation',
          }),
        ],
      },
    });
    await user.selectOptions(
      await screen.findByLabelText(
        new RegExp(`^${t('shiftRoster.row.rate', { person: 'Bo Chen' })}`)
      ),
      '2'
    );
    await user.click(
      screen.getByRole('button', { name: t('shiftRoster.action.saveRatings') })
    );
    expect(
      await screen.findByText(
        new RegExp(i18n.plural('shiftRoster.rate.failed', 1).slice(0, 20))
      )
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Not_Found message in plain words when the roster fails', async () => {
    setup({ failures: { 'Assignment.listShiftRoster': 'PW_Error_Not_Found' } });
    expect(
      await screen.findByText(t('shared.error.notFound'))
    ).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Too_Many', 'shared.error.tooMany'],
    ['PW_Error_Asg_Shift_Full', 'assignment.error.shiftFull'],
  ] as const)(
    'shows the %s message in plain words on the step',
    async (label, key) => {
      const { user } = setup({
        failures: { 'Assignment.assignPeople': label },
      });
      const dialog = await openAdd(user);
      await user.type(
        within(dialog).getByLabelText(t('shiftRoster.add.search')),
        'ba{Enter}'
      );
      await user.click(
        await within(dialog).findByRole('checkbox', {
          name: new RegExp(nameOf(sam)),
        })
      );
      await user.click(
        within(dialog).getByRole('button', { name: t('shiftRoster.add.save') })
      );
      expect(await within(dialog).findByRole('alert')).toHaveTextContent(
        t(key)
      );
    }
  );

  it('shows the PW_Error_Elg_Unknown_Shift message in plain words on the step', async () => {
    const { user } = setup({
      failures: {
        'Eligibility.checkEligibility': 'PW_Error_Elg_Unknown_Shift',
      },
    });
    const dialog = await openAdd(user);
    await user.type(
      within(dialog).getByLabelText(t('shiftRoster.add.search')),
      'ba{Enter}'
    );
    await user.click(
      await within(dialog).findByRole('checkbox', {
        name: new RegExp(nameOf(sam)),
      })
    );
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      t('eligibility.error.unknownShift')
    );
  });

  it('keeps 200 rows usable: paged, sorted, and reachable by keyboard', async () => {
    const rows = Array.from({ length: 200 }, (_, i) => row(200 - i));
    const { user } = setup({}, rows);
    expect(
      await screen.findByRole('rowheader', { name: 'Person 001' })
    ).toBeInTheDocument();
    expect(screen.getAllByRole('rowheader')).toHaveLength(50);
    expect(
      screen.getByText(t('shiftRoster.page', { page: 1, pages: 4 }))
    ).toBeInTheDocument();
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByRole('button', { name: t('shiftRoster.action.add') })
    );
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByRole('checkbox', {
        name: t('shiftRoster.row.pick', { person: 'Person 001' }),
      })
    );
    await user.click(
      screen.getByRole('button', { name: t('shiftRoster.page.next') })
    );
    expect(
      screen.getByRole('rowheader', { name: 'Person 051' })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('opens from its route with the shift in the address', async () => {
    const transport = createMockTransport({
      handlers: { 'Assignment.listShiftRoster': () => [ANA] },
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
      { route: `/shifts/roster?shift=${SHIFT}` }
    );
    expect(
      await screen.findByRole('rowheader', { name: /Ana Lopez/ })
    ).toBeInTheDocument();
    expect(transport.calls[0]?.input).toEqual({ shiftId: SHIFT });
    expect(route.menu).toBeUndefined();
  });
});

describe('roster helpers', () => {
  it('counts the added, the waiting, and the left out', () => {
    expect(
      tally([
        result('003A', 'Confirmed'),
        result('003B', 'Waitlisted'),
        result('003C', 'Requested', false),
      ])
    ).toEqual({ placed: 1, waiting: 1, missed: 1 });
  });

  it('uses the service label when the catalog has it, else the reason code', () => {
    const known = sample('EligibilityReason', {
      code: 'Overlap',
      messageKey: 'PW_Error_Asg_Overlap',
    });
    const unknown = sample('EligibilityReason', {
      code: 'DoNotPlace',
      messageKey: 'PW_Nothing',
    });
    expect(reasonKey(known as never)).toBe('assignment.error.overlap');
    expect(reasonKey(unknown as never)).toBe('shiftRoster.reason.doNotPlace');
  });

  it('sorts by name and writes times as HH:MM', () => {
    expect(sortRoster([BO, ANA]).map(r => r.contactName)).toEqual([
      'Ana Lopez',
      'Bo Chen',
    ]);
    expect(clock(new Date(2027, 0, 9, 9, 5).toISOString())).toBe('09:05');
  });
});
