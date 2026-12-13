import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Route, Routes } from 'react-router';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import type {
  AnswerResult,
  InsightsResult,
  QuestionItem,
  QuestionKey,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import type { Locale } from '@/i18n';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { InsightsScreen } from './InsightsScreen';
import { lastMonths, lastWeek, QUESTION_PAGE_SIZE } from './insightsModel';
import { RebuildScreen } from './RebuildScreen';
import { routes } from './route';

// A Wednesday, so last week is Monday Dec 7 to Sunday Dec 13, 2026.
const TODAY = new Date(2026, 11, 16);

function monthsBack(count: number): string[] {
  return Array.from({ length: count }, (_, index) => {
    const day = new Date(2026, 11 - (count - 1) + index, 1);
    return `${day.getFullYear()}-${String(day.getMonth() + 1).padStart(2, '0')}-01`;
  });
}

/** Twelve months of Active People, 20 and up, as INS-002 answers them. */
const activePeople: InsightsResult = sample('InsightsResult', {
  tiles: [
    sample('MetricTile', {
      metricKey: 'Active People',
      labelKey: 'insights.metric.activePeople',
      value: 31,
      previousValue: 29,
      unit: 'Count',
      suppressed: false,
    }),
  ],
  trend: monthsBack(12).map((periodStart, index) =>
    sample('TrendPoint', {
      metricKey: 'Active People',
      periodStart,
      value: 20 + index,
      suppressed: false,
    })
  ),
  suppressedCount: 0,
});

const newVolunteers = sample('QuestionItem', {
  questionKey: 'how-many-new-volunteers',
  labelKey: 'insights.question.how.many.new.volunteers',
  metricKeys: ['New People'],
  defaultDays: 90,
});

const questions: QuestionItem[] = [
  sample('QuestionItem', {
    questionKey: 'how-many-hours',
    labelKey: 'insights.question.how.many.hours',
    metricKeys: ['Hours'],
    defaultDays: 365,
  }),
  newVolunteers,
];

const answer47: AnswerResult = sample('AnswerResult', {
  questionKey: 'how-many-new-volunteers',
  value: 47,
  unit: 'Count',
  suppressed: false,
  reportDeveloperName: 'PW_New_People_By_Month',
  points: monthsBack(3).map((periodStart, index) =>
    sample('TrendPoint', {
      metricKey: 'New People',
      periodStart,
      value: [12, 15, 20][index] ?? 0,
      suppressed: false,
    })
  ),
});

function setup(
  options: MockTransportOptions = {},
  { locale = 'en' as Locale, route = '/insights' } = {}
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Insights.getInsights': () => structuredClone(activePeople),
      'Insights.listQuestions': () => structuredClone(questions),
      'Insights.answerQuestion': () => structuredClone(answer47),
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  renderWithProviders(
    <ApiProvider transport={transport}>
      <Routes>
        <Route path="/insights" element={<InsightsScreen today={TODAY} />} />
        <Route
          path="/insights/rebuild"
          element={<RebuildScreen today={TODAY} />}
        />
      </Routes>
    </ApiProvider>,
    { locale, route }
  );
  return { transport, user };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const tableRows = (caption: string) =>
  within(screen.getByRole('table', { name: caption }))
    .getAllByRole('row')
    .slice(1);

describe('Insights page (INS-005)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <ApiProvider transport={transport}>
        <InsightsScreen today={TODAY} />
      </ApiProvider>
    );
    expect(
      screen.getByRole('heading', { level: 1, name: 'Insights' })
    ).toBeInTheDocument();
    expect(
      await screen.findAllByText('Too few people to show')
    ).not.toHaveLength(0);
  });

  it('shows Active People for the last 12 months, with last month beside it', async () => {
    const { transport } = setup();
    expect(await screen.findByText('Last month: 29')).toBeInTheDocument();
    expect(screen.getAllByText('31')).toHaveLength(2); // the tile and this month's row
    expect(callsTo(transport, 'Insights.getInsights')[0]?.input).toEqual({
      query: {
        range: lastMonths(12, TODAY),
        programIds: [],
        chapterId: null,
        metricKeys: ['Active People'],
        granularity: 'Month',
      },
    });
    const rows = tableRows('Active people by month');
    expect(rows).toHaveLength(12);
    expect(within(rows[0]!).getByText('January 2026')).toBeInTheDocument();
    expect(within(rows[11]!).getByText('31')).toBeInTheDocument();
  });

  it('asks again when the number or the months change', async () => {
    const { transport, user } = setup();
    await screen.findByText('Last month: 29');
    await user.selectOptions(
      screen.getByLabelText('Number', { exact: false }),
      'Hours'
    );
    await user.selectOptions(
      screen.getByLabelText('How far back', { exact: false }),
      '6'
    );
    await waitFor(() =>
      expect(callsTo(transport, 'Insights.getInsights').at(-1)?.input).toEqual({
        query: expect.objectContaining({
          metricKeys: ['Hours'],
          range: lastMonths(6, TODAY),
        }),
      })
    );
  });

  it('downloads the CSV for the numbers on show', async () => {
    const { transport, user } = setup({
      handlers: {
        'Insights.exportInsightsCsv': () =>
          sample('FileLink', {
            fileName: 'insights-active-people.csv',
            downloadUrl: '/sfc/servlet.shepherd/version/download/068',
          }),
      },
    });
    await screen.findByText('Last month: 29');
    await user.click(screen.getByRole('button', { name: 'Download CSV' }));
    expect(
      await screen.findByText('Your file insights-active-people.csv is ready.')
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Open the file' })).toHaveAttribute(
      'href',
      '/sfc/servlet.shepherd/version/download/068'
    );
    expect(callsTo(transport, 'Insights.exportInsightsCsv')[0]?.input).toEqual(
      callsTo(transport, 'Insights.getInsights')[0]?.input
    );
  });

  it('answers a ready-made question with a number and a list by month', async () => {
    const { transport, user } = setup();
    await user.click(screen.getByRole('button', { name: 'Ask a question' }));
    const row = (
      await screen.findByText('How many new volunteers did we get?')
    ).closest('tr')!;
    await user.click(within(row).getByRole('button', { name: 'Answer it' }));
    expect(await screen.findByText('47')).toBeInTheDocument();
    expect(screen.getByText('October 2026: 12')).toBeInTheDocument();
    expect(screen.getByText('November 2026: 15')).toBeInTheDocument();
    expect(screen.getByText('December 2026: 20')).toBeInTheDocument();
    expect(
      screen.getByRole('link', {
        name: 'Open the report PW_New_People_By_Month',
      })
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Insights.answerQuestion')[0]?.input).toEqual({
      questionKey: 'how-many-new-volunteers',
      query: expect.objectContaining({ range: lastMonths(12, TODAY) }),
    });
  });

  it('pages 200 questions in a steady order, usable by keyboard', async () => {
    const many = Array.from({ length: 200 }, (_, index) =>
      sample('QuestionItem', {
        questionKey: `q-${String(index).padStart(3, '0')}` as QuestionKey,
        labelKey: 'unknown.key',
        metricKeys: ['Hours'],
        defaultDays: 30,
      })
    ).reverse();
    const { user } = setup({
      handlers: { 'Insights.listQuestions': () => many },
    });
    await user.click(screen.getByRole('button', { name: 'Ask a question' }));
    await screen.findByText('Page 1 of 8');
    const rows = tableRows('Questions you can ask');
    expect(rows).toHaveLength(QUESTION_PAGE_SIZE);
    expect(within(rows[0]!).getByText('q-000')).toBeInTheDocument();
    screen.getByRole('button', { name: 'More' }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    expect(
      within(tableRows('Questions you can ask')[0]!).getByText('q-025')
    ).toBeInTheDocument();
  });

  it('shows Rebuild past days to an admin only', async () => {
    setup();
    expect(
      await screen.findByRole('link', { name: 'Rebuild past days' })
    ).toHaveAttribute('href', '/insights/rebuild');
  });

  it('hides Rebuild past days from a coordinator', async () => {
    const { transport } = setup({
      failures: { 'Setup.getSetupStatus': 'PW_Error_Set_Not_Admin' },
    });
    await screen.findByText('Last month: 29');
    await waitFor(() =>
      expect(callsTo(transport, 'Setup.getSetupStatus')).toHaveLength(1)
    );
    expect(
      screen.queryByRole('link', { name: 'Rebuild past days' })
    ).not.toBeInTheDocument();
  });

  it.each([
    [
      'PW_Error_Validation',
      'Something needs a fix. Check the answers marked in red.',
    ],
    [
      'PW_Error_Ins_Unknown_Metric',
      "We don't know that number. Pick one from the list.",
    ],
  ])('shows %s from getInsights in plain words', async (labelKey, message) => {
    setup({ failures: { 'Insights.getInsights': labelKey } });
    expect(await screen.findByText(message)).toBeInTheDocument();
    expect(document.body.textContent).not.toContain('PW_Error');
  });

  it('shows PW_Error_Ins_Unknown_Question from answerQuestion in plain words', async () => {
    const { user } = setup({
      failures: { 'Insights.answerQuestion': 'PW_Error_Ins_Unknown_Question' },
    });
    await user.click(screen.getByRole('button', { name: 'Ask a question' }));
    const row = (
      await screen.findByText('How many hours did people give?')
    ).closest('tr')!;
    await user.click(within(row).getByRole('button', { name: 'Answer it' }));
    expect(
      await screen.findByText(
        "We don't know that question. Pick one from the list."
      )
    ).toBeInTheDocument();
  });

  it('works by keyboard and axe finds nothing', async () => {
    const { user } = setup();
    await screen.findByText('Last month: 29');
    await user.tab();
    expect(document.activeElement).not.toBe(document.body);
    await expectNoAxeViolations();
  });

  it('uses the catalog for every word, in Spanish too', async () => {
    setup({}, { locale: 'es' });
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Datos' })
    ).toBeInTheDocument();
    expect(screen.getByText('Mes pasado: 29')).toBeInTheDocument();
  });

  it('puts Insights in the Reports menu and runs the rebuild wizard', () => {
    expect(routes.map(r => r.path)).toEqual(['insights', 'insights/rebuild']);
    expect(routes[0]?.menu?.section).toBe('reports');
    expect(routes[1]?.wizardIds).toEqual(['insights-rebuild']);
  });
});

describe('Rebuild past days (INS-005)', () => {
  const renderWizard = (options: MockTransportOptions = {}) => {
    const result = setup(options, { route: '/insights/rebuild' });
    return result;
  };

  it('reaches Publish with the blue button alone and rebuilds last week', async () => {
    let transport: ReturnType<typeof createMockTransport> | undefined;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = renderWizard({
          handlers: {
            'Insights.rebuildSnapshots': ({ range }) =>
              (Date.parse(range.endDate) - Date.parse(range.startDate)) /
                86_400_000 +
              1,
          },
        }).transport;
      },
    });
    expect(visited.at(-1)).toBe('review');
    expect(
      await screen.findByText('7 days will be rebuilt.')
    ).toBeInTheDocument();
    expect(callsTo(transport!, 'Insights.rebuildSnapshots')[0]?.input).toEqual({
      range: lastWeek(TODAY),
    });
  });

  it('works with the keyboard alone', async () => {
    await expectKeyboardOnlyReachesPublish({ render: () => renderWizard() });
  });

  it('refuses days that have not passed yet, on the step', async () => {
    const { user } = renderWizard();
    const end = await screen.findByLabelText('Last day', { exact: false });
    await user.clear(end);
    await user.type(end, '2026-12-20');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText('Pick days that have already passed.')
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Ins_Range_Too_Long words on the step, before calling', async () => {
    const { transport, user } = renderWizard();
    const start = await screen.findByLabelText('First day', { exact: false });
    await user.clear(start);
    await user.type(start, '2021-12-01');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText('Pick a range of five years or less.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Insights.rebuildSnapshots')).toHaveLength(0);
  });

  it('keeps the answers and says nothing went live when the service refuses', async () => {
    const { user } = renderWizard({
      failures: { 'Insights.rebuildSnapshots': 'PW_Error_Ins_Range_Too_Long' },
    });
    await screen.findByLabelText('First day', { exact: false });
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.click(await screen.findByRole('button', { name: 'Publish' }));
    expect(
      await screen.findByText('We could not publish this', { exact: false })
    ).toBeInTheDocument();
  });
});
