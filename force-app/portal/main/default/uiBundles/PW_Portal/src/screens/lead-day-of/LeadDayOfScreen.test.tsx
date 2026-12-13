import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import {
  createPortalClient,
  PwApiError,
  type AssignmentStatus,
  type AssignmentView,
  type OperationKey,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { I18nProvider } from '@/i18n';
import {
  en,
  keyByCustomLabel,
  type MessageKey,
} from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { AVA, TEST_PAGES, renderPortal } from '../../test/portal';
import { LeadDayOf } from './LeadDayOfScreen';
import { actionsFor, cleanId, closeOutSplit, isoDay } from './leadDayOf';
import { route } from './route';

const TODAY = new Date(2027, 2, 6, 9, 30);
const SHIFT = sample('ShiftView').shiftId;
const words = (key: MessageKey, params: Record<string, string | number> = {}) =>
  Object.entries(params).reduce(
    (text, [name, value]) => text.replace(`{${name}}`, String(value)),
    en[key] as string
  );
const errorWords = (labelKey: string) =>
  en[keyByCustomLabel[labelKey] ?? 'shared.error.unexpected'] as string;
const refuse = (labelKey: string, op: OperationKey) => () => {
  throw new PwApiError(labelKey, op);
};

function person(
  index: number,
  name: string,
  status: AssignmentStatus = 'Confirmed'
): AssignmentView {
  const base = sample('AssignmentView');
  return {
    ...base,
    assignmentId: `${base.assignmentId.slice(0, 12)}${String(index).padStart(6, '0')}`,
    shiftId: SHIFT,
    contactName: name,
    status,
    firstShift: index === 0,
  };
}

const TEAM = [
  person(0, 'Ana Ruiz'),
  person(1, 'Ben Cole'),
  person(2, 'Dee Shah'),
];

function setup(
  handlers: MockTransportOptions['handlers'] = {},
  shiftId: string | null = SHIFT,
  signedIn = true
) {
  const roster = TEAM.map(row => ({ ...row }));
  const transport = createMockTransport({
    handlers: {
      'Assignment.listLedRoster': () => structuredClone(roster),
      'Hours.applyLedRosterActions': ({ actions }) =>
        actions.map(action => {
          const row = roster.find(r => r.assignmentId === action.assignmentId)!;
          row.status = action.action === 'CheckIn' ? 'Checked In' : 'No Show';
          return { assignmentId: row.assignmentId, status: row.status };
        }),
      ...handlers,
    },
  });
  const onSignIn = vi.fn();
  const onPickShift = vi.fn();
  const view = render(
    <I18nProvider locale="en">
      <MemoryRouter>
        <LeadDayOf
          client={createPortalClient(transport)}
          signedIn={signedIn}
          shiftId={shiftId}
          today={TODAY}
          onSignIn={onSignIn}
          onPickShift={onPickShift}
        />
      </MemoryRouter>
    </I18nProvider>
  );
  const callsTo = (key: OperationKey) =>
    transport.calls.filter(call => call.key === key);
  return {
    ...view,
    transport,
    onSignIn,
    onPickShift,
    callsTo,
    user: userEvent.setup(),
  };
}

describe('the lead Today page', () => {
  it('lists the shifts the lead leads in the next 7 days, soonest first, and opens one', async () => {
    const later = sample('ShiftView', {
      shiftId: 'a0PPW0000000000002',
      roleName: 'Tuesday Pantry',
      startsAt: '2027-03-09T15:00:00.000Z',
      endsAt: '2027-03-09T18:00:00.000Z',
    });
    const soon = sample('ShiftView', {
      roleName: 'Saturday Food Sort',
      startsAt: '2027-03-06T15:00:00.000Z',
      endsAt: '2027-03-06T18:00:00.000Z',
    });
    const { callsTo, onPickShift, user } = setup(
      { 'Assignment.listMyLedShifts': () => [later, soon] },
      null
    );
    const buttons = await screen.findAllByRole('button', { name: /^Open / });
    expect(buttons.map(b => b.textContent)).toEqual([
      words('leadDayOf.shifts.open', { shift: 'Saturday Food Sort' }),
      words('leadDayOf.shifts.open', { shift: 'Tuesday Pantry' }),
    ]);
    expect(callsTo('Assignment.listMyLedShifts')[0]?.input).toEqual({
      fromDate: '2027-03-06',
      toDate: '2027-03-12',
    });
    await user.click(buttons[0]!);
    expect(onPickShift).toHaveBeenCalledWith(soon.shiftId);
  });

  it('says so when the lead leads no shifts', async () => {
    setup({ 'Assignment.listMyLedShifts': () => [] }, null);
    expect(
      await screen.findByText(words('leadDayOf.shifts.none'))
    ).toBeInTheDocument();
  });

  it('checks the team in and closes out with 2 completed and 1 no-show', async () => {
    const { callsTo, user } = setup({
      'Hours.closeOutLedShift': ({ request }) =>
        sample('CloseOutResult', {
          shiftId: request.shiftId,
          completed: request.attendedAssignmentIds.length,
          noShows: request.noShowAssignmentIds.length,
        }),
    });
    await user.click(
      await screen.findByRole('button', { name: 'Check in Ana Ruiz' })
    );
    await user.click(
      await screen.findByRole('button', { name: 'Check in Ben Cole' })
    );
    expect(
      await screen.findByText(words('leadDayOf.roster.firstShift'))
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(
        screen.getAllByText(words('leadDayOf.status.checkedIn'))
      ).toHaveLength(2)
    );
    expect(
      callsTo('Hours.applyLedRosterActions').map(c => c.input)
    ).toMatchObject([
      { actions: [{ assignmentId: TEAM[0]!.assignmentId, action: 'CheckIn' }] },
      { actions: [{ assignmentId: TEAM[1]!.assignmentId, action: 'CheckIn' }] },
    ]);

    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.closeOut.open') })
    );
    expect(
      screen.getByText(words('leadDayOf.closeOut.came', { count: 2 }))
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.closeOut.confirm') })
    );
    expect(
      await screen.findByText(
        words('leadDayOf.closeOut.done', { completed: 2, noShows: 1 })
      )
    ).toBeInTheDocument();
    expect(callsTo('Hours.closeOutLedShift')[0]?.input).toMatchObject({
      request: {
        shiftId: SHIFT,
        attendedAssignmentIds: [TEAM[0]!.assignmentId, TEAM[1]!.assignmentId],
        noShowAssignmentIds: [TEAM[2]!.assignmentId],
      },
    });
  });

  it.each(['PW_Error_Hrs_Not_Your_Shift', 'PW_Error_Not_Authorized'])(
    'shows %s in plain words and no roster for a shift the lead does not lead',
    async labelKey => {
      setup({
        'Assignment.listLedRoster': refuse(
          labelKey,
          'Assignment.listLedRoster'
        ),
      });
      expect(await screen.findByRole('alert')).toHaveTextContent(
        errorWords(labelKey)
      );
      expect(screen.queryByRole('table')).not.toBeInTheDocument();
    }
  );

  it.each([
    'PW_Error_Not_Found',
    'PW_Error_Hrs_Not_Checked_In',
    'PW_Error_Hrs_Shift_Not_Today',
  ])(
    'shows %s in plain words when a roster tap fails with it',
    async labelKey => {
      const { user } = setup({
        'Hours.applyLedRosterActions': refuse(
          labelKey,
          'Hours.applyLedRosterActions'
        ),
      });
      await user.click(
        await screen.findByRole('button', { name: 'Check in Ana Ruiz' })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(
        errorWords(labelKey)
      );
    }
  );

  it('shows a refusal a roster result carries', async () => {
    const { user } = setup({
      'Hours.applyLedRosterActions': ({ actions }) => [
        sample('RosterActionResult', {
          assignmentId: actions[0]!.assignmentId,
          errorKey: 'PW_Error_Hrs_Not_Checked_In',
        }),
      ],
    });
    await user.click(
      await screen.findByRole('button', { name: 'Dee Shah did not come' })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      errorWords('PW_Error_Hrs_Not_Checked_In')
    );
  });

  it('adds a walk-in and says when they still need a waiver', async () => {
    const { callsTo, user } = setup({
      'Hours.addLedWalkIn': () =>
        sample('WalkInResult', { waiverNeeded: true }),
    });
    await user.click(
      await screen.findByRole('button', {
        name: words('leadDayOf.walkIn.open'),
      })
    );
    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.walkIn.save') })
    );
    expect(
      screen.getAllByText(words('leadDayOf.walkIn.missing')).length
    ).toBeGreaterThan(0);
    expect(callsTo('Hours.addLedWalkIn')).toHaveLength(0);

    await user.type(
      screen.getByLabelText(words('leadDayOf.walkIn.firstName')),
      'Sam'
    );
    await user.type(
      screen.getByLabelText(words('leadDayOf.walkIn.lastName')),
      'Lee'
    );
    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.walkIn.save') })
    );
    expect(
      await screen.findByText(
        words('leadDayOf.walkIn.waiver', { name: 'Sam Lee' }),
        { exact: false }
      )
    ).toBeInTheDocument();
    expect(callsTo('Hours.addLedWalkIn')[0]?.input).toMatchObject({
      request: {
        shiftId: SHIFT,
        firstName: 'Sam',
        lastName: 'Lee',
        email: null,
      },
    });
  });

  it('logs 1200 Pounds Sorted and reports a Near Miss', async () => {
    const metric = sample('ImpactMetricView', {
      name: 'Pounds Sorted',
      unit: 'pounds',
    });
    const { callsTo, user } = setup({
      'Impact.listActiveMetricsForLead': () => [metric],
      'Impact.logLedImpact': () => [sample('RecordResult', { success: true })],
    });
    await user.click(
      await screen.findByRole('button', {
        name: words('leadDayOf.impact.open'),
      })
    );
    await user.type(
      await screen.findByLabelText(
        words('leadDayOf.impact.value', {
          name: 'Pounds Sorted',
          unit: 'pounds',
        }),
        { exact: false }
      ),
      '1200'
    );
    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.impact.save') })
    );
    expect(
      await screen.findByText(words('leadDayOf.impact.saved'))
    ).toBeInTheDocument();
    expect(callsTo('Impact.logLedImpact')[0]?.input).toEqual({
      entries: [
        {
          metricId: metric.metricId,
          shiftId: SHIFT,
          value: 1200,
          entryDate: isoDay(TODAY),
        },
      ],
    });

    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.incident.open') })
    );
    await user.type(
      screen.getByLabelText(words('leadDayOf.incident.description')),
      'Pallet slipped off the jack'
    );
    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.incident.send') })
    );
    expect(
      await screen.findByText(words('leadDayOf.incident.sent'))
    ).toBeInTheDocument();
    expect(callsTo('Incidents.reportLedIncident')[0]?.input).toMatchObject({
      draft: {
        shiftId: SHIFT,
        kind: 'Near Miss',
        description: 'Pallet slipped off the jack',
      },
    });
  });

  it('pages a roster of 200, sorted by name, and every tap is reachable by keyboard', async () => {
    const many = Array.from({ length: 200 }, (_, i) =>
      person(i, `Person ${String(199 - i).padStart(3, '0')}`)
    );
    const { user } = setup({ 'Assignment.listLedRoster': () => many });
    const table = await screen.findByRole('table');
    const names = within(table).getAllByRole('rowheader');
    expect(names).toHaveLength(25);
    expect(names[0]).toHaveTextContent('Person 000');
    expect(
      screen.getByText(words('leadDayOf.roster.page', { page: 1, pages: 8 }))
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: words('leadDayOf.roster.next') })
    );
    expect(
      within(screen.getByRole('table')).getAllByRole('rowheader')[0]
    ).toHaveTextContent('Person 025');

    await user.tab();
    await user.tab();
    expect(document.activeElement).toHaveAttribute('type', 'button');
  });

  it('has no WCAG 2.1 AA problems and no raw message keys', async () => {
    const { container } = setup();
    await screen.findByRole('table');
    await expectNoAxeViolations(container);
    expect(container.textContent).not.toMatch(/leadDayOf\./);
  });

  it('sends a person with no session to Sign in and calls nothing', () => {
    const { onSignIn, transport } = setup({}, SHIFT, false);
    expect(onSignIn).toHaveBeenCalled();
    expect(transport.calls).toHaveLength(0);
  });

  it('keeps only real record Ids from the address', () => {
    expect(cleanId(`${SHIFT}'--`)).toBeNull();
    expect(cleanId(` ${SHIFT} `)).toBe(SHIFT);
    expect(actionsFor('Cancelled')).toEqual([]);
    expect(closeOutSplit([person(5, 'Wait', 'Waitlisted')])).toEqual({
      came: [],
      missed: [],
    });
  });
});

describe('the lead Today route', () => {
  const SIGN_IN = TEST_PAGES.filter(page => page.path === 'sign-in');
  const LEAD = { 'PortalIdentity.whoAmI': () => ({ ...AVA, lead: true }) };

  it('is a lead page at #/lead/today, in the menu as Lead tools', async () => {
    expect(route).toMatchObject({
      path: 'lead/today',
      access: 'lead',
      menu: { labelKey: 'leadDayOf.menu' },
    });
    const { transport } = renderPortal({
      at: '/lead/today',
      signedInAs: 'lee-key',
      pages: [route, ...SIGN_IN],
      handlers: {
        ...LEAD,
        'Assignment.listMyLedShifts': () => [sample('ShiftView')],
      },
    });
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: words('leadDayOf.title'),
      })
    ).toBeInTheDocument();
    const menu = screen.getByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu).getByRole('link', { name: /Lead tools/ })
    ).toHaveAttribute('href', '/lead/today');
    await screen.findByRole('button', { name: /^Open / });
    // The session goes in the transport's POST body, never in an operation's input.
    expect(JSON.stringify(transport.calls)).not.toContain('lee-key');
  });

  it('clears the session and shows Sign in when the org answers 401', async () => {
    const { session } = renderPortal({
      at: '/lead/today',
      signedInAs: 'lee-key',
      pages: [route, ...SIGN_IN],
      handlers: {
        ...LEAD,
        'Assignment.listMyLedShifts': refuse(
          'PW_Error_Not_Authorized',
          'Assignment.listMyLedShifts'
        ),
      },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(session.get()).toBeNull();
  });
});
