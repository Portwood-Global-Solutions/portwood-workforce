import { useCallback, useMemo, useState } from 'react';
import { useNavigate } from 'react-router';
import { apiErrorKey } from '@/api/ApiProvider';
import type { ConsoleClient } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { INCIDENTS_ROUTE } from './incidents';
import {
  createReportWizard,
  REPORT_WIZARD_ID,
  stepForError,
  type ReportAnswers,
} from './reportWizard';

/** A refused report: the step it opens again on, answers kept. */
interface Retry {
  draft: WizardDraft;
  attempt: number;
}

export interface ReportIncidentScreenProps {
  client: ConsoleClient;
  /** The clock, so tests can fix "now". */
  now?: () => Date;
}

/** Report an incident (#/incidents/new): the wizard, then the safety contacts are told. */
export function ReportIncidentScreen({
  client,
  now = () => new Date(),
}: ReportIncidentScreenProps) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [retry, setRetry] = useState<Retry | null>(null);
  const [problem, setProblem] = useState<MessageKey | null>(null);
  // The clock is read once, when the screen opens.
  const [clock] = useState(() => now);

  const onPublishError = useCallback(
    (error: unknown, answers: ReportAnswers) => {
      setProblem(apiErrorKey(error));
      setRetry(current => ({
        attempt: (current?.attempt ?? 0) + 1,
        draft: {
          wizardId: REPORT_WIZARD_ID,
          stepId: stepForError(error),
          stepNumber: 1,
          title: t('incidents.report.title'),
          answers,
        },
      }));
    },
    [t]
  );

  const onSaved = useCallback(() => setProblem(null), []);

  const definition = useMemo(
    () => createReportWizard({ client, now: clock, onSaved, onPublishError }),
    [client, clock, onSaved, onPublishError]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('incidents.report.stopped') });
    navigate(INCIDENTS_ROUTE);
  }, [navigate, t, toast]);

  return (
    <Page title={t('incidents.report.title')} width="measure">
      <div role="alert">
        {problem && <Notice tone="danger" title={t(problem)} />}
      </div>
      <Wizard
        key={retry?.attempt ?? 0}
        definition={definition}
        adapters={adapters}
        initialDraft={retry?.draft ?? null}
        onExit={onExit}
      />
    </Page>
  );
}
