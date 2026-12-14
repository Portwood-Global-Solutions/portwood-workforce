import { useEffect, useRef, useState } from 'react';
import type {
  ColumnMapping,
  ConsoleClient,
  ImportRowIssue,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Notice, SelectField, Table, type TableColumn } from '@/ui';
import type { StepContentContext } from '@/wizard';
import {
  TARGETS,
  columnsOf,
  fingerprint,
  issuesOf,
  mappingKey,
  pickedFile,
  runTrial,
  sheetKind,
  stage,
  trialOf,
  wordsFor,
  type ImportAnswers,
} from './importWizard';

type Context = StepContentContext<ImportAnswers>;

function apply(context: Context, patch: Partial<ImportAnswers>) {
  for (const [name, value] of Object.entries(patch))
    context.setAnswer(name, value);
}

function Working({ label }: { label: string }) {
  return (
    <p role="status" className="pw-muted">
      <Icon name="loading" size="sm" />
      {label}
    </p>
  );
}

/**
 * Which column is which. The file was staged when the step opened; a new file
 * picked after Back is staged here, so the matches always fit the file.
 */
export function MatchColumns({
  client,
  context,
}: {
  client: ConsoleClient;
  context: Context;
}) {
  const { t, formatNumber } = useI18n();
  const { answers } = context;
  const file = pickedFile(answers);
  const stale = file !== null && fingerprint(file) !== answers.stagedFile;
  const [reading, setReading] = useState(false);
  const latest = useRef(context);
  useEffect(() => {
    latest.current = context;
  });

  useEffect(() => {
    if (!stale) return;
    let active = true;
    void Promise.resolve()
      .then(() => active && setReading(true))
      .then(() => stage(client, latest.current.answers))
      .then(patch => {
        if (!active) return;
        apply(latest.current, patch);
        setReading(false);
      });
    return () => {
      active = false;
    };
  }, [client, stale]);

  if (reading || stale)
    return <Working label={t('importWizard.match.reading')} />;
  if (!answers.batchId) return null;

  const kind = sheetKind(answers);
  const columns = columnsOf(answers);
  const options = TARGETS[kind].map(([value, key]) => ({
    value,
    label: t(key),
  }));
  const choose = (column: string, targetField: string) =>
    context.setAnswer(
      'columns',
      JSON.stringify(
        columns.map(c =>
          c.column === column ? { ...c, targetField: targetField || null } : c
        )
      )
    );
  const table: TableColumn<ColumnMapping>[] = [
    {
      id: 'column',
      header: t('importWizard.match.column'),
      cell: c => c.column,
      rowHeader: true,
    },
    {
      id: 'samples',
      header: t('importWizard.match.samples'),
      cell: c => c.sampleValues.join(', '),
    },
    {
      id: 'target',
      header: t('importWizard.match.target'),
      cell: c => (
        <SelectField
          name={`target-${c.column}`}
          label={t('importWizard.match.targetFor', { column: c.column })}
          labelHidden
          options={options}
          value={c.targetField ?? ''}
          onChange={value => choose(c.column, value)}
        />
      ),
    },
  ];

  return (
    <>
      <p>
        {t('importWizard.match.rows', {
          fileName: answers.fileName ?? '',
          count: formatNumber(Number(answers.rowCount ?? 0)),
        })}
      </p>
      <Table
        caption={t('importWizard.match.caption')}
        columns={table}
        rows={columns}
        rowKey={c => c.column}
      />
    </>
  );
}

/** What the 10-row trial did, and the rows that will be skipped. */
export function TrialResult({
  client,
  context,
}: {
  client: ConsoleClient;
  context: Context;
}) {
  const { t, formatNumber } = useI18n();
  const { answers } = context;
  const stale =
    Boolean(answers.trialFor) && answers.trialFor !== mappingKey(answers);
  const latest = useRef(context);
  useEffect(() => {
    latest.current = context;
  });

  useEffect(() => {
    if (!stale) return;
    let active = true;
    void runTrial(client, latest.current.answers).then(
      patch => active && apply(latest.current, patch)
    );
    return () => {
      active = false;
    };
  }, [client, stale]);

  const trial = trialOf(answers);
  if (stale || (!trial && !answers.trialError))
    return <Working label={t('importWizard.trial.working')} />;
  const issues = issuesOf(answers);
  const table: TableColumn<ImportRowIssue>[] = [
    {
      id: 'row',
      header: t('importWizard.trial.row'),
      cell: i => formatNumber(i.rowNumber),
      rowHeader: true,
    },
    {
      id: 'column',
      header: t('importWizard.match.column'),
      cell: i => i.column ?? '',
    },
    {
      id: 'problem',
      header: t('importWizard.trial.problem'),
      cell: i => t(wordsFor(i.messageKey)),
    },
  ];

  return (
    <>
      {trial && (
        <Notice
          tone="success"
          role="status"
          title={t('importWizard.trial.result', {
            created: formatNumber(trial.created),
            updated: formatNumber(trial.updated),
            skipped: formatNumber(trial.skipped),
            failed: formatNumber(trial.failed),
          })}
        >
          {t('importWizard.trial.check')}
        </Notice>
      )}
      {issues.length > 0 && (
        <Table
          caption={t('importWizard.trial.problems')}
          columns={table}
          rows={issues}
          rowKey={i => `${i.rowNumber}|${i.column ?? ''}`}
        />
      )}
    </>
  );
}
