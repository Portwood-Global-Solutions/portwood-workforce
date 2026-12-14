import { useEffect, useState } from 'react';
import type {
  ConsoleClient,
  ExportFormat,
  FileLink,
  ImpactReport,
  ImpactReportQuery,
  ProgramView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Card, HowItWorks, Notice, Page, usePageHelp } from '@/ui';
import { ReportFilters } from './ReportFilters';
import { ReportResult } from './ReportResult';
import {
  FILE_BUTTONS,
  IMPACT_REPORT_HELP,
  checkFilters,
  defaultFilters,
  fileHref,
  problemFromError,
  toQuery,
  type Filters,
  type Problem,
} from './impactReport';
import './impact-report.css';

export interface ImpactReportScreenProps {
  client: ConsoleClient;
  /** The org's Lightning origin, where a saved file opens. */
  orgUrl?: string;
}

/**
 * Impact report (#/impact/report): pick the dates, program, and grant, click
 * Show, then download the hours as a CSV or print the report as a PDF or Word.
 */
export function ImpactReportScreen({
  client,
  orgUrl,
}: ImpactReportScreenProps) {
  const { t } = useI18n();
  usePageHelp(IMPACT_REPORT_HELP);
  const [filters, setFilters] = useState<Filters>(() =>
    defaultFilters(new Date())
  );
  const [programs, setPrograms] = useState<ProgramView[]>([]);
  const [problems, setProblems] = useState<Problem[]>([]);
  const [busy, setBusy] = useState(false);
  const [report, setReport] = useState<ImpactReport | null>(null);
  // The query the shown report answers; the file buttons use the same one.
  const [shown, setShown] = useState<ImpactReportQuery | null>(null);
  const [making, setMaking] = useState<ExportFormat | null>(null);
  const [file, setFile] = useState<FileLink | null>(null);
  const [fileProblem, setFileProblem] = useState<Problem | null>(null);

  useEffect(() => {
    let active = true;
    client.shiftGeneration.listPrograms({}).then(
      found => active && setPrograms(found),
      () => active && setPrograms([])
    );
    return () => {
      active = false;
    };
  }, [client]);

  const show = async () => {
    const found = checkFilters(filters);
    setProblems(found);
    setFile(null);
    setFileProblem(null);
    if (found.length > 0) {
      setReport(null);
      return;
    }
    const query = toQuery(filters);
    setBusy(true);
    try {
      setReport(await client.impact.getImpactReport({ query }));
      setShown(query);
    } catch (error) {
      setReport(null);
      setProblems([problemFromError(error)]);
    } finally {
      setBusy(false);
    }
  };

  const make = async (format: ExportFormat) => {
    if (!shown) return;
    setMaking(format);
    setFile(null);
    setFileProblem(null);
    try {
      setFile(
        format === 'Csv'
          ? await client.impact.exportHoursCsv({ query: shown })
          : await client.impact.generateFunderDocument({ query: shown, format })
      );
    } catch (error) {
      setFileProblem(problemFromError(error));
    } finally {
      setMaking(null);
    }
  };

  const formProblem = problems.find(p => !p.field);

  return (
    <Page
      title={t('impactReport.menu.title')}
      eyebrow={t('console.menu.section.reports')}
      icon="article"
      intro={t('impactReport.intro')}
    >
      <HowItWorks
        title={t('impactReport.how.title')}
        steps={[
          t('impactReport.how.pick'),
          t('impactReport.how.show'),
          t('impactReport.how.file'),
        ]}
      />
      <ReportFilters
        filters={filters}
        onChange={setFilters}
        programs={programs}
        problems={problems}
        busy={busy}
        onShow={() => void show()}
      />
      {formProblem && (
        <Notice tone="danger" role="alert" title={t(formProblem.key)} />
      )}
      {report && (
        <>
          <ReportResult report={report} />
          <Card title={t('impactReport.files.title')} level={2}>
            <div className="pw-impact-report__files">
              {FILE_BUTTONS.map(b => (
                <Button
                  key={b.format}
                  icon={b.format === 'Csv' ? 'upload' : 'article'}
                  label={t(b.key)}
                  busy={making === b.format}
                  busyLabel={t('impactReport.files.working')}
                  disabled={making !== null && making !== b.format}
                  onClick={() => void make(b.format)}
                />
              ))}
            </div>
            {file && (
              <Notice
                tone="success"
                role="status"
                title={t('impactReport.files.ready')}
              >
                <a
                  href={fileHref(file.downloadUrl, orgUrl)}
                  target="_blank"
                  rel="noreferrer"
                >
                  {t('impactReport.files.open', { fileName: file.fileName })}
                </a>
              </Notice>
            )}
            {fileProblem && (
              <Notice tone="danger" role="alert" title={t(fileProblem.key)} />
            )}
          </Card>
        </>
      )}
    </Page>
  );
}
