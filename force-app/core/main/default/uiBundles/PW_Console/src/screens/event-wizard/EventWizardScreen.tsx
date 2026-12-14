import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import {
  PwApiError,
  type ConsoleClient,
  type ProgramView,
  type SlotStatus,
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
  createEventWizard,
  errorMessageKey,
  eventDraftAdapter,
  EVENT_WIZARD_ID,
  EVENTS_ROUTE,
  stepForError,
  type EventAnswers,
} from './eventWizard';

interface Loaded {
  programs: ProgramView[];
  slots: SlotStatus[];
  draft: WizardDraft | null;
}

/** A failed Publish: the words to show, and where the wizard picks up again. */
interface Retry {
  messageKey: MessageKey;
  draft: WizardDraft;
  attempt: number;
}

/** New event (#/events/new): the wizard, resumed from ?draft= when given. */
export function EventWizardScreen({ client }: { client: ConsoleClient }) {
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
      // Without the slot list the service still refuses a paid ticket on Publish.
      client.providerSlots.getSlotStatuses().catch(() => []),
      draftId ? base.drafts.loadDraft(draftId) : Promise.resolve(null),
    ])
      .then(
        ([programs, slots, draft]) =>
          active && setLoaded({ programs, slots, draft })
      )
      .catch(() => active && setFailed(true));
    return () => {
      active = false;
    };
  }, [client, base.drafts, draftId]);

  const adapters = useMemo<WizardAdapters>(
    () => ({ ...base, drafts: eventDraftAdapter(base.drafts, client) }),
    [base, client]
  );

  const onPublishError = useCallback(
    (error: unknown, answers: EventAnswers, fromDraft?: string) => {
      const labelKey = error instanceof PwApiError ? error.labelKey : '';
      // An event someone deleted cannot be published; a retry makes a new one.
      const kept =
        labelKey === 'PW_Error_Not_Found'
          ? { ...answers, eventId: undefined }
          : answers;
      setRetry(current => ({
        messageKey: errorMessageKey(error),
        attempt: (current?.attempt ?? 0) + 1,
        draft: {
          draftId: fromDraft,
          wizardId: EVENT_WIZARD_ID,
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
      createEventWizard({
        client,
        programs: loaded?.programs ?? [],
        slots: loaded?.slots ?? [],
        defaultTicketName: t('events.wizard.tickets.defaultName'),
        onPublishError,
      }),
    [client, loaded, onPublishError, t]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('events.wizard.stopped') });
    navigate(EVENTS_ROUTE);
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
    <Page title={t('events.wizard.title')} width="measure">
      {body}
    </Page>
  );
}
