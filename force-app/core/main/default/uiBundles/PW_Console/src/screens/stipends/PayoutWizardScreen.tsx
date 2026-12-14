import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createPayoutWizard, STIPENDS_ROUTE } from './stipends';

/** Build a payout (#/stipends/payout): the wizard, resumed from ?draft= when given. */
export function PayoutWizardScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const { drafts } = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    if (!draftId) return;
    let active = true;
    drafts.loadDraft(draftId).then(
      found => active && setDraft(found),
      () => active && setFailed(true)
    );
    return () => {
      active = false;
    };
  }, [drafts, draftId]);

  const definition = useMemo(() => createPayoutWizard(client), [client]);

  const onExit = useCallback(() => {
    toast.show({
      tone: 'success',
      message: t('stipendsScreen.payout.stopped'),
    });
    navigate(STIPENDS_ROUTE);
  }, [navigate, t, toast]);

  let body;
  if (failed) {
    body = (
      <Notice tone="danger" role="alert" title={t('common.error.generic')} />
    );
  } else if (draft === undefined) {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.wizard.loading')}
      </p>
    );
  } else {
    body = (
      <Wizard definition={definition} initialDraft={draft} onExit={onExit} />
    );
  }

  return (
    <Page
      title={t('stipendsScreen.payout.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="check"
      intro={t('stipendsScreen.payout.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
