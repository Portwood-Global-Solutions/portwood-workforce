import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, LinkButton, Notice, Page, usePageHelp, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createNewGroupWizard, GROUPS_HELP, GROUPS_ROUTE } from './groups';

type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed' }
  | { kind: 'ready'; draft: WizardDraft | null };

/** New group (#/groups/new): the wizard, or resumed from ?draft=<id>. */
export function NewGroupScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [loaded, setLoaded] = useState<Loaded>(
    draftId ? { kind: 'loading' } : { kind: 'ready', draft: null }
  );
  usePageHelp(GROUPS_HELP);

  useEffect(() => {
    if (!draftId) return;
    let active = true;
    adapters.drafts.loadDraft(draftId).then(
      draft => active && setLoaded({ kind: 'ready', draft }),
      () => active && setLoaded({ kind: 'failed' })
    );
    return () => {
      active = false;
    };
  }, [adapters.drafts, draftId]);

  const definition = useMemo(() => createNewGroupWizard(client), [client]);

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('groups.wizard.stopped') });
    navigate(GROUPS_ROUTE);
  }, [navigate, t, toast]);

  let body;
  if (loaded.kind === 'loading') {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.wizard.loading')}
      </p>
    );
  } else if (loaded.kind === 'failed') {
    body = (
      <>
        <Notice tone="danger" title={t('common.error.generic')} />
        <LinkButton
          icon="back"
          label={t('groups.group.back')}
          onClick={() => navigate(GROUPS_ROUTE)}
        />
      </>
    );
  } else {
    body = (
      <Wizard
        definition={definition}
        adapters={adapters}
        initialDraft={loaded.draft}
        onExit={onExit}
      />
    );
  }

  return (
    <Page
      title={t('groups.wizard.title')}
      eyebrow={t('console.menu.section.people')}
      intro={t('groups.wizard.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
