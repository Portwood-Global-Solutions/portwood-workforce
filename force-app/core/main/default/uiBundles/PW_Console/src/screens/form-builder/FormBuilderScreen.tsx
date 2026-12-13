import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { useConsoleClient } from '@/api/ApiProvider';
import { useI18n } from '@/i18n';
import { Icon, Page, usePageHelp, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  createFormBuilderWizard,
  FORM_BUILDER_HELP,
} from './formBuilderWizard';

/** The form builder wizard, at #/forms/new; resumes a draft from ?draft=. */
export function FormBuilderScreen() {
  const { t } = useI18n();
  const client = useConsoleClient();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  usePageHelp(FORM_BUILDER_HELP);
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );
  const definition = useMemo(() => createFormBuilderWizard(client), [client]);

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

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('common.wizard.draftSaved') });
    navigate('/forms');
  }, [navigate, t, toast]);

  return (
    <Page title={t('forms.builder.title')} width="measure">
      {draft === undefined ? (
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('common.wizard.loading')}
        </p>
      ) : (
        <Wizard definition={definition} initialDraft={draft} onExit={onExit} />
      )}
    </Page>
  );
}
