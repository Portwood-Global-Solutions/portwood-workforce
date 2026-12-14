import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type ImpactReport,
  type ProgramView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import { ImpactReportScreen } from './ImpactReportScreen';
import {
  checkFilters,
  defaultFilters,
  fileHref,
  periodRange,
  toQuery,
  withPeriod,
} from './impactReport';

const PANTRY_ID = 'a0PPW0000000000001';
const VERSION_ID = '068PW0000000000001';
const ORG = 'https://example.lightning.force.com';

const lastYear = periodRange('lastYear', new Date());

const pantryReport = sample('ImpactReport', {
  range: lastYear,
  hours: 120,
  valueOfTime: 4174.8,
  hourlyRate: 34.79,
  unduplicatedVolunteers: 12,
  suppressedGroups: 1,
  rows: [
    {
      metricName: 'Meals Served',
      unit: 'meals',
      programName: 'Food Pantry',
      value: 1000,
      suppressed: false,
    },
    {
      metricName: 'Students Tutored',
      unit: 'students',
      programName: 'Tutoring',
      value: 0,
      suppressed: true,
    },
  ],
}) as ImpactReport;

function setup(options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => [
        sample('ProgramView', {
          programId: PANTRY_ID,
          name: 'Food Pantry',
        }) as ProgramView,
      ],
      'Impact.getImpactReport': () => pantryReport,
      'Impact.exportHoursCsv': () => ({
        contentVersionId: VERSION_ID,
        fileName: 'Impact report.csv',
        downloadUrl: `/sfc/servlet.shepherd/version/download/${VERSION_ID}`,
      }),
      'Impact.generateFunderDocument': ({ format }) => ({
        contentVersionId: VERSION_ID,
        fileName: `Impact report.${format === 'Pdf' ? 'pdf' : 'docx'}`,
        downloadUrl: `/sfc/servlet.shepherd/version/download/${VERSION_ID}`,
      }),
      ...options.handlers,
    },
  });
  renderWithProviders(
    <ImpactReportScreen client={createConsoleClient(transport)} orgUrl={ORG} />,
    { route: '/impact/report' }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const field = (name: string) => screen.getByLabelText(new RegExp(name));

async function showLastYearForPantry(user: ReturnType<typeof userEvent.setup>) {
  await screen.findByRole('option', { name: 'Food Pantry' });
  await user.selectOptions(
    field(en['impactReport.filters.period']),
    'lastYear'
  );
  await user.selectOptions(
    field(en['impactReport.filters.program']),
    PANTRY_ID
  );
  await user.click(
    screen.getByRole('button', { name: en['impactReport.filters.show'] })
  );
}

describe('Impact report (IMP-004)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const user = userEvent.setup();
    renderWithProviders(
      <ImpactReportScreen client={createConsoleClient(createMockTransport())} />
    );
    expect(
      screen.getByRole('heading', {
        level: 1,
        name: en['impactReport.menu.title'],
      })
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['impactReport.filters.show'] })
    );
    expect(
      await screen.findByRole('rowheader', { name: /Sample metric name/ })
    ).toBeInTheDocument();
  });

  it('calls Impact.getImpactReport for last year and one program and shows its answer', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await showLastYearForPantry(user);
    await screen.findByRole('rowheader', { name: 'Meals Served' });
    expect(calls(transport, 'Impact.getImpactReport')[0]?.input).toEqual({
      query: { range: lastYear, programIds: [PANTRY_ID], grantName: null },
    });
    expect(screen.getByText('120')).toBeInTheDocument();
    expect(screen.getByText('12')).toBeInTheDocument();
    expect(screen.getByText('4,174.8')).toBeInTheDocument();
    expect(screen.getByText('At 34.79 an hour')).toBeInTheDocument();
    expect(screen.getByText('1,000 meals')).toBeInTheDocument();
    const hidden = screen.getByRole('row', { name: /Students Tutored/ });
    expect(
      within(hidden).getByText(en['impactReport.result.hidden'])
    ).toBeInTheDocument();
    expect(
      screen.getByText('1 small groups are hidden to keep people private.')
    ).toBeInTheDocument();
  });

  it('says where to log impact when the dates have no outcomes', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'Impact.getImpactReport': () => ({
          ...pantryReport,
          rows: [],
          suppressedGroups: 0,
        }),
      },
    });
    await showLastYearForPantry(user);
    expect(
      await screen.findByText(en['impactReport.result.noOutcomes'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['impactReport.result.metrics'] })
    ).toHaveAttribute('href', expect.stringContaining('impact/metrics'));
  });

  it('calls Impact.exportHoursCsv with the shown query and links the file on the org host', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await showLastYearForPantry(user);
    await user.click(
      await screen.findByRole('button', { name: en['impactReport.files.csv'] })
    );
    const link = await screen.findByRole('link', {
      name: 'Open Impact report.csv',
    });
    expect(link).toHaveAttribute(
      'href',
      `${ORG}/sfc/servlet.shepherd/version/download/${VERSION_ID}`
    );
    expect(link).toHaveAttribute('target', '_blank');
    expect(calls(transport, 'Impact.exportHoursCsv')[0]?.input).toEqual({
      query: { range: lastYear, programIds: [PANTRY_ID], grantName: null },
    });
  });

  it('calls Impact.generateFunderDocument for a PDF and shows the file', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await showLastYearForPantry(user);
    await user.click(
      await screen.findByRole('button', { name: en['impactReport.files.pdf'] })
    );
    expect(
      await screen.findByRole('link', { name: 'Open Impact report.pdf' })
    ).toBeInTheDocument();
    expect(
      calls(transport, 'Impact.generateFunderDocument')[0]?.input
    ).toMatchObject({ format: 'Pdf' });
  });

  it('shows PW_Error_Rec_No_Document_Provider for Word, and Print as PDF still works', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'Impact.generateFunderDocument': ({ format }) => {
          if (format === 'Word') {
            throw new PwApiError(
              'PW_Error_Rec_No_Document_Provider',
              'Impact.generateFunderDocument'
            );
          }
          return {
            contentVersionId: VERSION_ID,
            fileName: 'Impact report.pdf',
            downloadUrl: `/sfc/servlet.shepherd/version/download/${VERSION_ID}`,
          };
        },
      },
    });
    await showLastYearForPantry(user);
    await user.click(
      await screen.findByRole('button', { name: en['impactReport.files.word'] })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['recognition.error.noDocumentProvider']
    );
    await user.click(
      screen.getByRole('button', { name: en['impactReport.files.pdf'] })
    );
    expect(
      await screen.findByRole('link', { name: 'Open Impact report.pdf' })
    ).toBeInTheDocument();
    expect(screen.queryByRole('alert')).toBeNull();
  });

  it('shows the PW_Error_Rec_No_Document_Provider message when printing as Word fails with it', async () => {
    const user = userEvent.setup();
    setup({
      failures: {
        'Impact.generateFunderDocument': 'PW_Error_Rec_No_Document_Provider',
      },
    });
    await showLastYearForPantry(user);
    await user.click(
      await screen.findByRole('button', { name: en['impactReport.files.word'] })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['recognition.error.noDocumentProvider']
    );
    expect(screen.queryByRole('link')).toBeNull();
  });

  it('refuses an end date before the start on the dates and shows no report', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await screen.findByRole('option', { name: 'Food Pantry' });
    const start = field(en['impactReport.filters.start']);
    const end = field(en['impactReport.filters.end']);
    await user.clear(start);
    await user.type(start, '2027-03-31');
    await user.clear(end);
    await user.type(end, '2027-03-01');
    await user.click(
      screen.getByRole('button', { name: en['impactReport.filters.show'] })
    );
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(end).toHaveAttribute('aria-invalid', 'true');
    expect(calls(transport, 'Impact.getImpactReport')).toHaveLength(0);
    expect(screen.queryByRole('table')).toBeNull();
  });

  it('shows PW_Error_Validation from the service on the dates', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Impact.getImpactReport': 'PW_Error_Validation' } });
    await showLastYearForPantry(user);
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(field(en['impactReport.filters.end'])).toHaveAttribute(
      'aria-invalid',
      'true'
    );
    expect(screen.queryByRole('table')).toBeNull();
  });

  it('shows a refusal that is not about the dates above the report', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'Impact.getImpactReport': 'PW_Error_Not_Authorized' },
    });
    await showLastYearForPantry(user);
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.notAuthorized']
    );
  });

  it('works with the keyboard alone and has no axe violations', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await screen.findByRole('option', { name: 'Food Pantry' });
    field(en['impactReport.filters.period']).focus();
    for (let i = 0; i < 5; i += 1) await user.tab();
    expect(document.activeElement).toHaveAccessibleName(
      en['impactReport.filters.show']
    );
    await user.keyboard('{Enter}');
    await screen.findByRole('rowheader', { name: 'Meals Served' });
    await user.tab();
    expect(document.activeElement).toHaveAccessibleName(
      en['impactReport.files.csv']
    );
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(calls(transport, 'Impact.exportHoursCsv')).toHaveLength(1)
    );
    await expectNoAxeViolations();
  });
});

describe('impactReport helpers', () => {
  const today = new Date(2027, 2, 15);

  it('works out the quick periods', () => {
    expect(periodRange('lastMonth', today)).toEqual({
      startDate: '2027-02-01',
      endDate: '2027-02-28',
    });
    expect(periodRange('thisYear', today)).toEqual({
      startDate: '2027-01-01',
      endDate: '2027-03-15',
    });
    expect(periodRange('lastYear', new Date(2027, 0, 10))).toEqual({
      startDate: '2026-01-01',
      endDate: '2026-12-31',
    });
    expect(periodRange('lastMonth', new Date(2027, 0, 10))).toEqual({
      startDate: '2026-12-01',
      endDate: '2026-12-31',
    });
  });

  it('keeps the dates when Pick dates is chosen', () => {
    const start = defaultFilters(today);
    expect(withPeriod(start, 'custom', today)).toEqual({
      ...start,
      period: 'custom',
    });
  });

  it('builds the query and checks the filters', () => {
    const f = { ...defaultFilters(today), grantName: '  City Grant ' };
    expect(toQuery(f)).toEqual({
      range: { startDate: '2027-02-01', endDate: '2027-02-28' },
      programIds: [],
      grantName: 'City Grant',
    });
    expect(checkFilters(f)).toEqual([]);
    expect(checkFilters({ ...f, startDate: '', endDate: '' })).toHaveLength(2);
    expect(checkFilters({ ...f, grantName: 'x'.repeat(121) })).toEqual([
      { field: 'grantName', key: 'common.error.tooLong' },
    ]);
  });

  it('opens an org path on the org host and leaves a full address alone', () => {
    expect(fileHref('/sfc/x', `${ORG}/`)).toBe(`${ORG}/sfc/x`);
    expect(fileHref('sfc/x', undefined)).toBe('/sfc/x');
    expect(fileHref('https://files.example.com/a', ORG)).toBe(
      'https://files.example.com/a'
    );
  });
});
