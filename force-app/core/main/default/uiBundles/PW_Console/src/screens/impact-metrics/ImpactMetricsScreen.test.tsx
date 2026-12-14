import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type ImpactMetricView,
  type ProgramView,
  type ShiftView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import { ImpactMetricsScreen } from './ImpactMetricsScreen';
import {
  METRICS_PAGE_SIZE,
  checkEntry,
  pastShifts,
  problemFor,
  refusedEntry,
  shiftRange,
} from './impactMetrics';

const PANTRY_ID = 'a0PPW0000000000001';
const MEALS_ID = 'a0PPW0000000000101';
const POUNDS_ID = 'a0PPW0000000000102';
const SHIFT_ID = 'a0PPW0000000000201';

function metric(overrides: Partial<ImpactMetricView> = {}): ImpactMetricView {
  return sample('ImpactMetricView', overrides) as ImpactMetricView;
}

function program(overrides: Partial<ProgramView> = {}): ProgramView {
  return sample('ProgramView', overrides) as ProgramView;
}

function yesterdayAt(hour: number): string {
  const day = new Date();
  day.setDate(day.getDate() - 1);
  day.setHours(hour, 0, 0, 0);
  return day.toISOString();
}

const meals = metric({
  metricId: MEALS_ID,
  name: 'Meals Served',
  unit: 'meals',
  programId: PANTRY_ID,
  programName: 'Food Pantry',
  entryCount: 0,
  totalThisYear: 0,
});
const pounds = metric({
  metricId: POUNDS_ID,
  name: 'Pounds Sorted',
  unit: 'pounds',
  programId: null,
  programName: null,
  active: false,
  entryCount: 3,
  totalThisYear: 450,
});
const mealPack = sample('ShiftView', {
  shiftId: SHIFT_ID,
  roleName: 'Saturday Meal Pack',
  programName: 'Food Pantry',
  startsAt: yesterdayAt(9),
  endsAt: yesterdayAt(12),
}) as ShiftView;

function setup(
  options: MockTransportOptions = {},
  metrics: ImpactMetricView[] = [meals, pounds]
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Impact.listMetrics': () => metrics,
      'ShiftGeneration.listPrograms': () => [
        program({ programId: PANTRY_ID, name: 'Food Pantry' }),
      ],
      'ShiftGeneration.listCalendar': () => [mealPack],
      'Impact.saveMetric': ({ draft }) =>
        metric({
          ...draft,
          metricId: draft.metricId ?? MEALS_ID,
          entryCount: 0,
          totalThisYear: 0,
        }),
      'Impact.logImpact': ({ entries }) =>
        entries.map((_, i) => ({
          recordId: `a0QPW000000000000${i}`,
          success: true,
        })),
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  renderWithProviders(<ImpactMetricsScreen client={client} />, {
    route: '/impact/metrics',
  });
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

async function openLog(user: ReturnType<typeof userEvent.setup>) {
  await screen.findByRole('rowheader', { name: 'Meals Served' });
  await user.click(
    screen.getByRole('button', { name: en['impactMetrics.list.log'] })
  );
  return screen.findByRole('dialog', { name: en['impactMetrics.log.title'] });
}

describe('Impact metrics (IMP-003)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const client = createConsoleClient(createMockTransport());
    renderWithProviders(<ImpactMetricsScreen client={client} />);
    const row = await screen.findByRole('row', { name: /Sample name/ });
    expect(within(row).getByText('Sample unit')).toBeInTheDocument();
    expect(within(row).getByText('Sample program name')).toBeInTheDocument();
    expect(
      within(row).getByText(en['impactMetrics.status.active'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('heading', {
        level: 1,
        name: en['impactMetrics.menu.list'],
      })
    ).toBeInTheDocument();
  });

  it('calls Impact.listMetrics and shows a retired metric with its total and every program', async () => {
    const transport = setup();
    const row = await screen.findByRole('row', { name: /Pounds Sorted/ });
    expect(calls(transport, 'Impact.listMetrics')).toHaveLength(1);
    expect(
      within(row).getByText(en['impactMetrics.status.retired'])
    ).toBeInTheDocument();
    expect(within(row).getByText('450')).toBeInTheDocument();
    expect(
      within(row).getByText(en['impactMetrics.list.everyProgram'])
    ).toBeInTheDocument();
  });

  it('opens the new metric form from the empty table', async () => {
    const user = userEvent.setup();
    setup({}, []);
    await screen.findByText(en['impactMetrics.list.empty']);
    expect(
      screen.getByText(en['impactMetrics.list.caption'].replace('{count}', '0'))
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['impactMetrics.list.emptyAction'] })
    );
    expect(
      await screen.findByRole('dialog', {
        name: en['impactMetrics.form.title'],
      })
    ).toBeInTheDocument();
  });

  it('adds Meals Served for one program through Impact.saveMetric and shows the answer', async () => {
    const user = userEvent.setup();
    const transport = setup({}, []);
    await screen.findByText(en['impactMetrics.list.empty']);
    await user.click(
      screen.getByRole('button', { name: en['impactMetrics.list.new'] })
    );
    const dialog = await screen.findByRole('dialog', {
      name: en['impactMetrics.form.title'],
    });
    await user.type(
      within(dialog).getByLabelText(en['impactMetrics.form.name']),
      'Meals Served'
    );
    await user.type(
      within(dialog).getByLabelText(en['impactMetrics.form.unit']),
      'meals'
    );
    const programPicker = within(dialog).getByLabelText(
      new RegExp(en['impactMetrics.form.program'])
    );
    await within(dialog).findByRole('option', { name: 'Food Pantry' });
    await user.selectOptions(programPicker, PANTRY_ID);
    await user.click(
      within(dialog).getByRole('button', {
        name: en['impactMetrics.form.save'],
      })
    );
    await waitFor(() =>
      expect(calls(transport, 'Impact.saveMetric')).toHaveLength(1)
    );
    expect(calls(transport, 'Impact.saveMetric')[0]?.input).toEqual({
      draft: {
        name: 'Meals Served',
        unit: 'meals',
        programId: PANTRY_ID,
        showOnPortal: false,
        active: true,
      },
    });
    expect(
      await screen.findByText('Meals Served is saved.')
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(calls(transport, 'Impact.listMetrics')).toHaveLength(2)
    );
  });

  it('keeps the form open and shows required on the fields when name and unit are blank', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await screen.findByRole('rowheader', { name: 'Meals Served' });
    await user.click(
      screen.getByRole('button', { name: en['impactMetrics.list.new'] })
    );
    const dialog = await screen.findByRole('dialog');
    await user.click(
      within(dialog).getByRole('button', {
        name: en['impactMetrics.form.save'],
      })
    );
    expect(
      within(dialog).getAllByText(en['common.error.required'])
    ).toHaveLength(2);
    expect(calls(transport, 'Impact.saveMetric')).toHaveLength(0);
  });

  it('offers Retire and no Delete, and retires through saveMetric with active false', async () => {
    const user = userEvent.setup();
    const used = metric({ ...pounds, active: true, name: 'Pounds Sorted' });
    const transport = setup({}, [used]);
    const row = await screen.findByRole('row', { name: /Pounds Sorted/ });
    expect(within(row).queryByRole('button', { name: /delete/i })).toBeNull();
    const retire = within(row).getByRole('button', {
      name: 'Retire Pounds Sorted',
    });
    expect(retire).toHaveTextContent(en['impactMetrics.retire.short']);
    await user.click(retire);
    await waitFor(() =>
      expect(calls(transport, 'Impact.saveMetric')).toHaveLength(1)
    );
    expect(calls(transport, 'Impact.saveMetric')[0]?.input).toEqual({
      draft: {
        metricId: POUNDS_ID,
        name: 'Pounds Sorted',
        unit: 'pounds',
        programId: null,
        description: used.description,
        showOnPortal: used.showOnPortal,
        active: false,
      },
    });
    expect(
      await screen.findByText(
        'Pounds Sorted is retired. Its entries stay in your reports.'
      )
    ).toBeInTheDocument();
  });

  it('makes a retired metric active again', async () => {
    const user = userEvent.setup();
    const transport = setup();
    const row = await screen.findByRole('row', { name: /Pounds Sorted/ });
    await user.click(
      within(row).getByRole('button', { name: 'Use again: Pounds Sorted' })
    );
    await waitFor(() =>
      expect(calls(transport, 'Impact.saveMetric')).toHaveLength(1)
    );
    expect(calls(transport, 'Impact.saveMetric')[0]?.input).toMatchObject({
      draft: { metricId: POUNDS_ID, active: true },
    });
  });

  it('logs 120 meals for a shift through Impact.logImpact and shows the answer', async () => {
    const user = userEvent.setup();
    const transport = setup();
    const dialog = await openLog(user);
    await user.selectOptions(
      within(dialog).getByLabelText(new RegExp(en['impactMetrics.log.metric'])),
      MEALS_ID
    );
    const shiftPicker = within(dialog).getByLabelText(
      new RegExp(en['impactMetrics.log.shift'])
    );
    await within(dialog).findByRole('option', { name: /Saturday Meal Pack/ });
    await user.selectOptions(shiftPicker, SHIFT_ID);
    await user.type(
      within(dialog).getByLabelText(new RegExp(en['impactMetrics.log.amount'])),
      '120'
    );
    await user.click(
      within(dialog).getByRole('button', { name: en['impactMetrics.log.save'] })
    );
    await waitFor(() =>
      expect(calls(transport, 'Impact.logImpact')).toHaveLength(1)
    );
    const [call] = calls(transport, 'Impact.logImpact');
    const yesterday = new Date();
    yesterday.setDate(yesterday.getDate() - 1);
    const day = shiftRange(yesterday).endDate;
    expect(call?.input).toEqual({
      entries: [
        { metricId: MEALS_ID, shiftId: SHIFT_ID, value: 120, entryDate: day },
      ],
    });
    expect(
      await screen.findByText('Saved 120 meals for Meals Served.')
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(calls(transport, 'Impact.listMetrics')).toHaveLength(2)
    );
  });

  it('shows the negative number message next to the number, never offers a retired metric, and saves nothing', async () => {
    const user = userEvent.setup();
    const transport = setup();
    const dialog = await openLog(user);
    expect(
      within(dialog).queryByRole('option', { name: 'Pounds Sorted' })
    ).toBeNull();
    await user.selectOptions(
      within(dialog).getByLabelText(new RegExp(en['impactMetrics.log.metric'])),
      MEALS_ID
    );
    const amount = within(dialog).getByLabelText(
      new RegExp(en['impactMetrics.log.amount'])
    );
    await user.type(amount, '-5');
    await user.click(
      within(dialog).getByRole('button', { name: en['impactMetrics.log.save'] })
    );
    expect(
      await within(dialog).findByText(en['impact.error.negativeValue'])
    ).toBeInTheDocument();
    expect(amount).toHaveAttribute('aria-invalid', 'true');
    expect(calls(transport, 'Impact.logImpact')).toHaveLength(0);
  });

  it('shows PW_Error_Imp_Negative_Value from the service on the number', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'Impact.logImpact': () => [
          { success: false, errorKey: 'PW_Error_Imp_Negative_Value' },
        ],
      },
    });
    const dialog = await openLog(user);
    await user.selectOptions(
      within(dialog).getByLabelText(new RegExp(en['impactMetrics.log.metric'])),
      MEALS_ID
    );
    await user.type(
      within(dialog).getByLabelText(new RegExp(en['impactMetrics.log.amount'])),
      '5'
    );
    await user.click(
      within(dialog).getByRole('button', { name: en['impactMetrics.log.save'] })
    );
    expect(
      await within(dialog).findByText(en['impact.error.negativeValue'])
    ).toBeInTheDocument();
  });

  it('shows PW_Error_Imp_Metric_Inactive on the metric picker when logImpact fails with it', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Impact.logImpact': 'PW_Error_Imp_Metric_Inactive' } });
    const dialog = await openLog(user);
    const picker = within(dialog).getByLabelText(
      new RegExp(en['impactMetrics.log.metric'])
    );
    await user.selectOptions(picker, MEALS_ID);
    await user.type(
      within(dialog).getByLabelText(new RegExp(en['impactMetrics.log.amount'])),
      '5'
    );
    await user.click(
      within(dialog).getByRole('button', { name: en['impactMetrics.log.save'] })
    );
    expect(
      await within(dialog).findByText(en['impact.error.metricInactive'])
    ).toBeInTheDocument();
    expect(picker).toHaveAttribute('aria-invalid', 'true');
  });

  it.each([
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Too_Many', 'shared.error.tooMany'],
  ] as const)(
    'shows %s in plain words when saveMetric fails with it',
    async (labelKey, key) => {
      const user = userEvent.setup();
      setup({ failures: { 'Impact.saveMetric': labelKey } });
      await screen.findByRole('rowheader', { name: 'Meals Served' });
      await user.click(
        screen.getByRole('button', { name: en['impactMetrics.list.new'] })
      );
      const dialog = await screen.findByRole('dialog');
      await user.type(
        within(dialog).getByLabelText(en['impactMetrics.form.name']),
        'Trees'
      );
      await user.type(
        within(dialog).getByLabelText(en['impactMetrics.form.unit']),
        'trees'
      );
      await user.click(
        within(dialog).getByRole('button', {
          name: en['impactMetrics.form.save'],
        })
      );
      expect(await within(dialog).findByRole('alert')).toHaveTextContent(
        en[key]
      );
    }
  );

  it('pages and sorts 200 metrics and works with the keyboard alone', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      metric({
        metricId: `a0PPW${String(i).padStart(13, '0')}`,
        name: `Metric ${String(200 - i).padStart(3, '0')}`,
      })
    );
    setup({}, many);
    await screen.findByRole('rowheader', { name: 'Metric 001' });
    const names = () =>
      screen.getAllByRole('rowheader').map(cell => cell.textContent);
    expect(names()).toHaveLength(METRICS_PAGE_SIZE);
    expect(names()[1]).toBe('Metric 002');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', {
      name: en['impactMetrics.list.next'],
    });
    next.focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    expect(names()[0]).toBe('Metric 026');
    await user.tab({ shift: true });
    expect(document.activeElement).toHaveAccessibleName(
      en['impactMetrics.list.previous']
    );
    await expectNoAxeViolations();
  });

  it('opens Log impact with the keyboard and has no axe violations in the dialog', async () => {
    const user = userEvent.setup();
    setup();
    await screen.findByRole('rowheader', { name: 'Meals Served' });
    screen.getByRole('button', { name: en['impactMetrics.list.log'] }).focus();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog');
    await user.tab();
    expect(dialog).toContainElement(document.activeElement as HTMLElement);
    await expectNoAxeViolations(dialog);
  });
});

describe('impactMetrics helpers', () => {
  it('maps a service answer to its words and field', () => {
    expect(problemFor('PW_Error_Imp_Negative_Value')).toEqual({
      field: 'amount',
      key: 'impact.error.negativeValue',
    });
    expect(problemFor('PW_Error_Too_Many')).toEqual({
      key: 'shared.error.tooMany',
    });
    expect(problemFor('Not_A_Label')).toEqual({ key: 'common.error.generic' });
    expect(problemFor(undefined)).toEqual({ key: 'common.error.generic' });
  });

  it('finds the first refused entry', () => {
    expect(refusedEntry([{ success: true }])).toBeNull();
    expect(
      refusedEntry([
        { success: false, errorKey: 'PW_Error_Imp_Metric_Inactive' },
      ])
    ).toEqual({ field: 'metricId', key: 'impact.error.metricInactive' });
  });

  it('checks an entry before it is sent', () => {
    const base = {
      metricId: MEALS_ID,
      shiftId: '',
      amount: '3',
      entryDate: '2026-12-01',
    };
    expect(checkEntry(base)).toEqual([]);
    expect(checkEntry({ ...base, amount: 'abc' })).toEqual([
      { field: 'amount', key: 'common.error.number' },
    ]);
    expect(checkEntry({ ...base, metricId: '', entryDate: '' })).toHaveLength(
      2
    );
  });

  it('offers only shifts that have started, newest first', () => {
    const now = new Date('2026-12-10T12:00:00Z');
    const old = { ...mealPack, shiftId: 'a', startsAt: '2026-12-01T09:00:00Z' };
    const recent = {
      ...mealPack,
      shiftId: 'b',
      startsAt: '2026-12-09T09:00:00Z',
    };
    const later = {
      ...mealPack,
      shiftId: 'c',
      startsAt: '2026-12-11T09:00:00Z',
    };
    expect(pastShifts([old, later, recent], now).map(s => s.shiftId)).toEqual([
      'b',
      'a',
    ]);
  });
});
