import { useEffect, useState } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type {
  AnswerResult,
  InsightsQuery,
  QuestionItem,
} from '@/api/generated';
import { readSfdcEnv } from '@/host/sfdcEnv';
import { useI18n } from '@/i18n';
import {
  Button,
  Card,
  Heading,
  Notice,
  Table,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  formatMonth,
  formatValue,
  QUESTION_PAGE_SIZE,
  questionText,
  sortQuestions,
} from './insightsModel';

type Listed =
  | { status: 'loading' }
  | { status: 'loaded'; items: QuestionItem[] }
  | { status: 'failed'; message: string };

type Answered =
  | { status: 'none' }
  | { status: 'working'; item: QuestionItem }
  | { status: 'answered'; item: QuestionItem; answer: AnswerResult }
  | { status: 'failed'; item: QuestionItem; message: string };

/** The Salesforce reports list, on the org's Lightning host, for an answer's report. */
function reportsLink(): string {
  return `${readSfdcEnv().orgUrl ?? ''}/lightning/o/Report/home?queryScope=everything`;
}

/** Ask a question: the ready-made questions, paged, and the answer to the one picked. */
export function QuestionsPanel({ query }: { query: InsightsQuery }) {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  const [listed, setListed] = useState<Listed>({ status: 'loading' });
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(1);
  const [answered, setAnswered] = useState<Answered>({ status: 'none' });

  useEffect(() => {
    let active = true;
    client.insights
      .listQuestions()
      .then(items => active && setListed({ status: 'loaded', items }))
      .catch(
        (error: unknown) =>
          active &&
          setListed({ status: 'failed', message: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [client, t, attempt]);

  const ask = (item: QuestionItem) => {
    setAnswered({ status: 'working', item });
    client.insights
      .answerQuestion({ questionKey: item.questionKey, query })
      .then(answer => setAnswered({ status: 'answered', item, answer }))
      .catch((error: unknown) =>
        setAnswered({
          status: 'failed',
          item,
          message: apiErrorMessage(error, t),
        })
      );
  };

  const items =
    listed.status === 'loaded' ? sortQuestions(listed.items, i18n) : [];
  const pages = Math.max(1, Math.ceil(items.length / QUESTION_PAGE_SIZE));
  const shown = items.slice(
    (page - 1) * QUESTION_PAGE_SIZE,
    page * QUESTION_PAGE_SIZE
  );
  let state: TableState = 'ready';
  if (listed.status === 'loading') state = 'loading';
  else if (listed.status === 'failed') state = 'error';

  const columns: TableColumn<QuestionItem>[] = [
    {
      id: 'question',
      header: t('insights.ask.question'),
      rowHeader: true,
      cell: item => questionText(item, i18n),
    },
    {
      id: 'answer',
      header: t('insights.ask.answer'),
      align: 'end',
      cell: item => (
        <Button
          icon="next"
          iconPosition="end"
          label={t('insights.ask.answer')}
          busy={
            answered.status === 'working' &&
            answered.item.questionKey === item.questionKey
          }
          busyLabel={t('common.table.loading')}
          onClick={() => ask(item)}
        />
      ),
    },
  ];

  return (
    <Card title={t('insights.ask.title')} icon="help">
      <p className="pw-muted">{t('insights.ask.hint')}</p>
      <Table
        caption={t('insights.ask.caption')}
        captionHidden
        columns={columns}
        rows={shown}
        rowKey={item => item.questionKey}
        state={state}
        errorMessage={listed.status === 'failed' ? listed.message : undefined}
        onRetry={() => {
          setListed({ status: 'loading' });
          setAttempt(n => n + 1);
        }}
      />
      {pages > 1 && (
        <div className="pw-insights__pages">
          <Button
            icon="back"
            label={t('insights.ask.previous')}
            disabled={page === 1}
            onClick={() => setPage(n => Math.max(1, n - 1))}
          />
          <p role="status">{t('insights.ask.page', { page, pages })}</p>
          <Button
            icon="next"
            iconPosition="end"
            label={t('insights.ask.next')}
            disabled={page === pages}
            onClick={() => setPage(n => Math.min(pages, n + 1))}
          />
        </div>
      )}
      {answered.status === 'failed' && (
        <Notice tone="danger" role="alert">
          <p>{answered.message}</p>
        </Notice>
      )}
      {answered.status === 'answered' && (
        <AnswerView item={answered.item} answer={answered.answer} />
      )}
    </Card>
  );
}

/** The number, the list by month behind it, and the report it comes from. */
function AnswerView({
  item,
  answer,
}: {
  item: QuestionItem;
  answer: AnswerResult;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const points = [...answer.points].sort((a, b) =>
    a.periodStart.localeCompare(b.periodStart)
  );
  return (
    <section className="pw-insights__answer" aria-live="polite">
      <Heading level={3}>{questionText(item, i18n)}</Heading>
      <p className="pw-insights__answer-value">
        {answer.suppressed || answer.value == null
          ? t('insights.tile.suppressed')
          : formatValue(answer.value, answer.unit, i18n)}
      </p>
      <ul>
        {points.map(point => (
          <li key={`${point.metricKey}-${point.periodStart}`}>
            {t('insights.ask.point', {
              month: formatMonth(point.periodStart, i18n),
              value:
                point.suppressed || point.value == null
                  ? t('insights.trend.hidden')
                  : formatValue(point.value, answer.unit, i18n),
            })}
          </li>
        ))}
      </ul>
      {answer.reportDeveloperName && (
        <a href={reportsLink()} target="_blank" rel="noreferrer">
          {t('insights.ask.report', { name: answer.reportDeveloperName })}
        </a>
      )}
    </section>
  );
}
