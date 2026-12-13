import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import {
  PwApiError,
  type ConsoleClient,
  type ProgramView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Icon, Notice, Page, useToast } from '@/ui';
import {
  useWizardAdapters,
  Wizard,
  type WizardAdapters,
  type WizardDraft,
} from '@/wizard';
import {
  createProgramWizard,
  errorMessageKey,
  programDraftAdapter,
  PROGRAM_WIZARD_ID,
  PROGRAMS_ROUTE,
  stepForError,
  type ProgramAnswers,
} from './programWizard';

interface Loaded {
  programs: ProgramView[];
  draft: WizardDraft | null;
}

/** A failed Publish: the words to show, and where the wizard picks up again. */
interface Retry {
  messageKey: MessageKey;
  draft: WizardDraft;
  attempt: number;
}

/** New program (#/programs/new): the wizard, resumed from ?draft= when given. */
export function ProgramWizardScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const base = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [failed, setFailed] = useState(false);
  const [retry, setRetry] = useState<Retry | null>(null);

  useEffect(() => {
    let active = true;
    Promise.all([
      client.shiftGeneration.listPrograms({}),
      draftId ? base.drafts.loadDraft(draftId) : Promise.resolve(null),
    ])
      .then(([programs, draft]) => active && setLoaded({ programs, draft }))
      .catch(() => active && setFailed(true));
    return () => {
      active = false;
    };
  }, [client, base.drafts, draftId]);

  const adapters = useMemo<WizardAdapters>(
    () => ({ ...base, drafts: programDraftAdapter(base.drafts, client) }),
    [base, client]
  );

  const onPublishError = useCallback(
    (error: unknown, answers: ProgramAnswers, fromDraft?: string) => {
      const labelKey = error instanceof PwApiError ? error.labelKey : '';
      // A program someone deleted cannot be published; a retry makes a new one.
      const kept =
        labelKey === 'PW_Error_Not_Found'
          ? { ...answers, programId: undefined }
          : answers;
      setRetry(current => ({
        messageKey: errorMessageKey(error),
        attempt: (current?.attempt ?? 0) + 1,
        draft: {
          draftId: fromDraft,
          wizardId: PROGRAM_WIZARD_ID,
          stepId: stepForError(labelKey),
          stepNumber: 1,
          title: answers.name ?? '',
          answers: kept,
        },
      }));
    },
    []
  );

  const definition = useMemo(
    () =>
      createProgramWizard({
        client,
        programs: loaded?.programs ?? [],
        onPublishError,
      }),
    [client, loaded, onPublishError]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('programs.wizard.stopped') });
    navigate(PROGRAMS_ROUTE);
  }, [navigate, t, toast]);

  let body;
  if (failed) {
    body = <Notice tone="danger" title={t('common.error.generic')} />;
  } else if (!loaded) {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.wizard.loading')}
      </p>
    );
  } else {
    body = (
      <>
        <div role="alert">
          {retry && <Notice tone="danger" title={t(retry.messageKey)} />}
        </div>
        <Wizard
          key={retry?.attempt ?? 0}
          definition={definition}
          adapters={adapters}
          initialDraft={retry?.draft ?? loaded.draft}
          onExit={onExit}
        />
      </>
    );
  }

  return (
    <Page title={t('programs.wizard.title')} width="measure">
      {body}
    </Page>
  );
}
