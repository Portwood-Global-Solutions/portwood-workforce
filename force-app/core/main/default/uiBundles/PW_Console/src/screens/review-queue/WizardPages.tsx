import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { IntakeFormView, ReviewOutcome } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Icon, Notice, Page, usePageHelp, useToast } from '@/ui';
import {
  useWizardAdapters,
  Wizard,
  type Answers,
  type WizardDefinition,
  type WizardDraft,
} from '@/wizard';
import { createDecideWizard } from './decideWizard';
import { createPaperWizard } from './paperWizard';
import { idsFrom, OUTCOMES } from './reviewModel';
import { REVIEW_HELP } from './ReviewQueueScreen';

/** The draft named by ?draft=, or null for a fresh start; undefined while it loads. */
function useDraftFromUrl(): WizardDraft | null | undefined {
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );
  useEffect(() => {
    if (!draftId) return;
    let active = true;
    adapters.drafts
      .loadDraft(draftId)
      .then(found => active && setDraft(found))
      .catch(() => active && setDraft(null));
    return () => {
      active = false;
    };
  }, [adapters.drafts, draftId]);
  return draft;
}

function Loading() {
  const { t } = useI18n();
  return (
    <p role="status" className="pw-muted">
      <Icon name="loading" size="sm" />
      {t('common.wizard.loading')}
    </p>
  );
}

/** A wizard page: Stop saves a draft and goes back to the queue. */
function WizardPage<A extends Answers>({
  titleKey,
  definition,
  draft,
}: {
  titleKey: MessageKey;
  definition: WizardDefinition<A> | null;
  draft: WizardDraft | null | undefined;
}) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  usePageHelp(REVIEW_HELP);
  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('common.wizard.draftSaved') });
    navigate('/applications');
  }, [navigate, t, toast]);
  return (
    <Page title={t(titleKey)} width="measure">
      {draft === undefined || !definition ? (
        <Loading />
      ) : (
        <Wizard definition={definition} initialDraft={draft} onExit={onExit} />
      )}
    </Page>
  );
}

/** #/applications/decide?ids=…&outcome=…: approve, waitlist, or decline the picked applications. */
export function DecideScreen() {
  const client = useConsoleClient();
  const [params] = useSearchParams();
  const draft = useDraftFromUrl();
  const ids = params.get('ids');
  const outcome = params.get('outcome');
  const definition = useMemo(
    () =>
      createDecideWizard(
        client,
        idsFrom(ids),
        OUTCOMES.includes(outcome as ReviewOutcome)
          ? (outcome as ReviewOutcome)
          : null
      ),
    [client, ids, outcome]
  );
  return (
    <WizardPage
      titleKey="review.decide.title"
      definition={definition}
      draft={draft}
    />
  );
}

/** #/applications/paper: type in an application someone wrote on paper. */
export function PaperScreen() {
  const { t } = useI18n();
  const client = useConsoleClient();
  const draft = useDraftFromUrl();
  const [forms, setForms] = useState<IntakeFormView[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [startedAt] = useState(() => new Date());

  useEffect(() => {
    let active = true;
    client.intake
      .listForms()
      .then(list => active && setForms(list.filter(form => form.active)))
      .catch(
        (failure: unknown) => active && setError(apiErrorMessage(failure, t))
      );
    return () => {
      active = false;
    };
  }, [client, t]);

  const definition = useMemo(
    () => (forms ? createPaperWizard(client, forms, startedAt) : null),
    [client, forms, startedAt]
  );
  if (error) {
    return (
      <Page title={t('review.paper.title')} width="measure">
        <Notice tone="danger" role="alert">
          <p>{error}</p>
        </Notice>
      </Page>
    );
  }
  return (
    <WizardPage
      titleKey="review.paper.title"
      definition={definition}
      draft={draft}
    />
  );
}
