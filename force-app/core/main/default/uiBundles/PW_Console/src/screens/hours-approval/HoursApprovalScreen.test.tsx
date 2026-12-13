import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import type { HoursApprovalItem, RecordResult } from '@/api/generated';
import { createMockTransport, type MockTransportOptions } from '@/api/mocks';
import { expectNoAxeViolations } from '@/test/axe';
import {
  contactFixtures,
  fixture,
  programFixtures,
  timeEntryFixtures,
} from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import type { Locale } from '@/i18n';
import { HoursApprovalScreen } from './HoursApprovalScreen';
import { route } from './route';
import { sortItems } from './queue';

const nameOf = (contactId: string) =>
  contactFixtures.find(c => c.Id === contactId)?.Name ??
  contactFixtures[0]!.Name;

/** Approval lines built from the shared Time Entry and Contact fixtures. */
function approvalItems(count: number): HoursApprovalItem[] {
  return Array.from({ length: count }, (_, index) => {
    const entry = timeEntryFixtures[index % timeEntryFixtures.length]!;
    return {
      recordId: `${entry.Id.slice(0, 12)}${String(index).padStart(6, '0')}`,
      source: 'TimeEntry',
      contactId: entry.PW_Contact__c,
      contactName: nameOf(entry.PW_Contact__c),
      shiftName: null,
      workDate: entry.PW_Date__c,
      hours: entry.PW_Hours__c + (index % 7),
      expectedHours: null,
      flagged: index === 0,
      flagReason: index === 0 ? 'More than the shift length' : null,
    };
  });
}

const programs = programFixtures.slice(0, 2).map(p =>
  fixture({
    programId: p.Id,
    name: p.Name,
    status: 'Active' as const,
    roleCount: 0,
    upcomingShifts: 0,
    openSpots: 0,
    hoursToDate: 0,
    roles: [],
  })
);

const allSucceed = (ids: string[]): RecordResult[] =>
  ids.map(recordId => ({ recordId, success: true, errorKey: null }));

function setup(
  items: HoursApprovalItem[],
  options: MockTransportOptions = {},
  locale: Locale = 'en'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Hours.listHoursForApproval': () => structuredClone(items),
      'ShiftGeneration.listPrograms': () => programs,
      'Hours.decideHours': ({ decision }) => allSucceed(decision.recordIds),
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  const view = renderWithProviders(
    <ApiProvider transport={transport}>
      <HoursApprovalScreen />
    </ApiProvider>,
    { locale }
  );
  return { transport, user, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const rows = () => screen.getAllByRole('row').slice(1);

describe('Approve hours (HRS-005)', () => {
  it('renders the lines from the fixtures on the mock transport', async () => {
    const items = approvalItems(3);
    const { transport } = setup(items);
    expect(
      screen.getByRole('heading', { level: 1, name: 'Approve hours' })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('3 lines are waiting. 0 picked')
    ).toBeInTheDocument();
    expect(rows()).toHaveLength(3);
    expect(screen.getAllByText(items[0]!.contactName).length).toBeGreaterThan(
      0
    );
    expect(screen.getByText('Looks wrong')).toBeInTheDocument();
    expect(screen.getByText('More than the shift length')).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.listHoursForApproval')[0]?.input).toEqual({
      filter: {
        programIds: [],
        range: null,
        shiftId: null,
        flaggedOnly: false,
      },
    });
  });

  it('calls Hours.listHoursForApproval again with the program and dates picked', async () => {
    const { transport, user } = setup(approvalItems(3));
    await screen.findByText('3 lines are waiting. 0 picked');
    await user.selectOptions(
      screen.getByLabelText('Program', { exact: false }),
      programs[0]!.name
    );
    await user.type(
      screen.getByLabelText('From', { exact: false }),
      '2026-12-01'
    );
    await user.click(screen.getByLabelText('Only show hours that look wrong'));
    await waitFor(() =>
      expect(
        callsTo(transport, 'Hours.listHoursForApproval').at(-1)?.input
      ).toEqual({
        filter: {
          programIds: [programs[0]!.programId],
          range: { startDate: '2026-12-01', endDate: '2026-12-01' },
          shiftId: null,
          flaggedOnly: true,
        },
      })
    );
  });

  it('a coordinator approves ten entries at once through Hours.decideHours', async () => {
    const items = approvalItems(10);
    const { transport, user } = setup(items);
    await screen.findByText('10 lines are waiting. 0 picked');
    await user.click(screen.getByLabelText('Pick every line on this page'));
    expect(
      screen.getByText('10 lines are waiting. 10 picked')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Approve' }));
    expect(await screen.findByText('10 lines approved.')).toBeInTheDocument();
    const [call] = callsTo(transport, 'Hours.decideHours');
    expect(call?.input).toEqual({
      decision: {
        recordIds: expect.arrayContaining(items.map(i => i.recordId)),
        outcome: 'Approved',
        note: null,
      },
    });
    expect(
      screen.getByText('No hours are waiting. You are all caught up!')
    ).toBeInTheDocument();
  });

  it('a rejected entry needs a reason before anything is sent', async () => {
    const items = approvalItems(2);
    const { transport, user } = setup(items);
    await screen.findByText('2 lines are waiting. 0 picked');
    await user.click(
      screen.getAllByRole('checkbox', { name: /^Pick .+, / })[0]!
    );
    await user.click(screen.getByRole('button', { name: 'Reject' }));
    const dialog = await screen.findByRole('dialog');
    await user.click(
      within(dialog).getByRole('button', { name: 'Reject hours' })
    );
    expect(
      within(dialog).getByText('Say why these hours are not approved.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.decideHours')).toHaveLength(0);

    await user.type(within(dialog).getByLabelText('Reason'), 'Wrong date');
    await user.click(
      within(dialog).getByRole('button', { name: 'Reject hours' })
    );
    expect(await screen.findByText('1 line rejected.')).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.decideHours')[0]?.input).toEqual({
      decision: {
        recordIds: [items[0]!.recordId],
        outcome: 'Rejected',
        note: 'Wrong date',
      },
    });
    expect(rows()).toHaveLength(1);
  });

  it('asks the coordinator to pick a line first', async () => {
    const { transport, user } = setup(approvalItems(2));
    await screen.findByText('2 lines are waiting. 0 picked');
    await user.click(screen.getByRole('button', { name: 'Approve' }));
    expect(screen.getByRole('alert')).toHaveTextContent(
      'Pick at least one line first.'
    );
    expect(callsTo(transport, 'Hours.decideHours')).toHaveLength(0);
  });

  it.each([
    [
      'PW_Error_Hrs_Already_Decided',
      'These hours were already approved or rejected.',
    ],
    ['PW_Error_Too_Many', 'too many'],
  ])(
    'shows the %s message in plain words when decideHours fails with it',
    async (labelKey, words) => {
      const { user } = setup(approvalItems(2), {
        failures: { 'Hours.decideHours': labelKey },
      });
      await screen.findByText('2 lines are waiting. 0 picked');
      await user.click(screen.getByLabelText('Pick every line on this page'));
      await user.click(screen.getByRole('button', { name: 'Approve' }));
      const notice = await screen.findByText(new RegExp(words, 'i'));
      expect(notice).toBeInTheDocument();
      expect(rows()).toHaveLength(2);
    }
  );

  it('names the lines that did not change when one line was already decided', async () => {
    const items = approvalItems(2);
    const { user } = setup(items, {
      handlers: {
        'Hours.decideHours': () => [
          { recordId: items[0]!.recordId, success: true, errorKey: null },
          {
            recordId: items[1]!.recordId,
            success: false,
            errorKey: 'PW_Error_Hrs_Already_Decided',
          },
        ],
      },
    });
    await screen.findByText('2 lines are waiting. 0 picked');
    await user.click(screen.getByLabelText('Pick every line on this page'));
    await user.click(screen.getByRole('button', { name: 'Approve' }));
    expect(await screen.findByText('1 line approved.')).toBeInTheDocument();
    expect(
      screen.getByText(
        '1 line did not change. These hours were already approved or rejected.'
      )
    ).toBeInTheDocument();
    expect(rows()).toHaveLength(1);
  });

  it('shows the PW_Error_Validation message on the list and tries again', async () => {
    const { transport, user } = setup(approvalItems(2), {
      failures: { 'Hours.listHoursForApproval': 'PW_Error_Validation' },
    });
    const alert = await screen.findByRole('alert');
    expect(alert.textContent).not.toMatch(/[{}]/);
    expect(alert.textContent?.length).toBeGreaterThan(5);
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(callsTo(transport, 'Hours.listHoursForApproval')).toHaveLength(2);
  });

  it('does not load when the last day is before the first day', async () => {
    const { transport, user } = setup(approvalItems(2));
    await screen.findByText('2 lines are waiting. 0 picked');
    await user.type(
      screen.getByLabelText('From', { exact: false }),
      '2026-12-10'
    );
    const before = callsTo(transport, 'Hours.listHoursForApproval').length;
    await user.type(screen.getByLabelText(/^To\b/), '2026-12-01');
    expect(
      screen.getByText('The last day is before the first day.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.listHoursForApproval')).toHaveLength(
      before
    );
  });

  it('keeps a list of 200 lines usable: paged, sorted, and reachable by keyboard', async () => {
    const items = approvalItems(200);
    const { user } = setup(items);
    await screen.findByText('200 lines are waiting. 0 picked');
    expect(rows()).toHaveLength(25);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();

    await user.selectOptions(
      screen.getByLabelText('Sort by', { exact: false }),
      'hoursMost'
    );
    const most = Math.max(...items.map(i => i.hours));
    const firstHours = within(rows()[0]!).getAllByRole('cell')[3]!.textContent;
    expect(firstHours).toBe(String(most));

    const next = screen.getByRole('button', { name: 'Next page' });
    next.focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    await user.click(screen.getByLabelText('Pick every line on this page'));
    expect(
      screen.getByText('200 lines are waiting. 25 picked')
    ).toBeInTheDocument();
  });

  it('works by keyboard alone with no axe violations', async () => {
    const items = approvalItems(3);
    const { transport, user, view } = setup(items);
    await screen.findByText('3 lines are waiting. 0 picked');
    await expectNoAxeViolations(view.container);

    const rowBox = screen.getAllByRole('checkbox', { name: /^Pick .+, / })[0]!;
    let guard = 0;
    while (document.activeElement !== rowBox && guard++ < 40) await user.tab();
    expect(document.activeElement).toBe(rowBox);
    await user.keyboard(' ');
    const approve = screen.getByRole('button', { name: 'Approve' });
    approve.focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('1 line approved.')).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.decideHours')).toHaveLength(1);
  });

  it('takes every word from the message catalog, in Spanish too', async () => {
    setup(approvalItems(1), {}, 'es');
    expect(
      screen.getByRole('heading', { level: 1, name: 'Aprobar horas' })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('1 línea está esperando. 0 elegidas')
    ).toBeInTheDocument();
  });

  it('brings its own route, in the Hours menu', () => {
    expect(route.path).toBe('hours/approve');
    expect(route.menu).toMatchObject({
      section: 'hours',
      labelKey: 'hours.approval.title',
    });
  });
  it('sorts by date, name, and hours, with a steady order for ties', () => {
    const items = approvalItems(14);
    const dates = (sort: Parameters<typeof sortItems>[1]) =>
      sortItems(items, sort).map(i => i.workDate);
    expect(dates('dateOldest')).toEqual([...dates('dateOldest')].sort());
    expect(dates('dateNewest')).toEqual([...dates('dateOldest')].reverse());
    const names = sortItems(items, 'person').map(i => i.contactName);
    expect(names).toEqual([...names].sort((a, b) => a.localeCompare(b)));
    expect(sortItems(items, 'person')).toEqual(
      sortItems([...items].reverse(), 'person')
    );
  });

  it('shows the planned hours and closes the reject box without sending', async () => {
    const items = approvalItems(2).map((item, index) =>
      index === 0
        ? { ...item, source: 'Shift' as const, expectedHours: 3 }
        : item
    );
    const { transport, user } = setup(items);
    await screen.findByText('2 lines are waiting. 0 picked');
    expect(screen.getByText('Planned: 3')).toBeInTheDocument();
    expect(screen.getByText('Shift')).toBeInTheDocument();
    await user.click(
      screen.getAllByRole('checkbox', { name: /^Pick .+, / })[1]!
    );
    await user.click(screen.getByRole('button', { name: 'Reject' }));
    const dialog = await screen.findByRole('dialog');
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await waitFor(() =>
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
    );
    expect(callsTo(transport, 'Hours.decideHours')).toHaveLength(0);
  });

  it('goes back a page and keeps the program list optional', async () => {
    const { user } = setup(approvalItems(30), {
      failures: { 'ShiftGeneration.listPrograms': 'PW_Error_Unexpected' },
    });
    await screen.findByText('30 lines are waiting. 0 picked');
    await user.click(screen.getByRole('button', { name: 'Next page' }));
    expect(rows()).toHaveLength(5);
    await user.click(screen.getByRole('button', { name: 'Previous page' }));
    expect(screen.getByText('Page 1 of 2')).toBeInTheDocument();
    expect(
      screen
        .getByLabelText('Program', { exact: false })
        .querySelectorAll('option')
    ).toHaveLength(1);
  });
});
