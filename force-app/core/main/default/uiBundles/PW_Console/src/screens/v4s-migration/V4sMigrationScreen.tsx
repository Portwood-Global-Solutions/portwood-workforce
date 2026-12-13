import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient, V4sDetection } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createV4sWizard } from './v4sMigration';
import './v4s-migration.css';

interface Loaded {
  found: V4sDetection;
  draft: WizardDraft | null;
}

/**
 * Move from Volunteers for Salesforce (#/v4s-migration). It looks for V4S
 * first: without it there is nothing to move and no wizard, so no Start.
 */
export function V4sMigrationScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    Promise.all([
      client.import.detectV4s(),
      draftId ? adapters.drafts.loadDraft(draftId) : Promise.resolve(null),
    ]).then(
      ([found, draft]) => active && setLoaded({ found, draft }),
      () => active && setFailed(true)
    );
    return () => {
      active = false;
    };
  }, [client, adapters.drafts, draftId]);

  const definition = useMemo(
    () => (loaded ? createV4sWizard({ client, found: loaded.found }) : null),
    [client, loaded]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('v4sMigration.stopped') });
    navigate('/');
  }, [navigate, t, toast]);

  let body;
  if (failed) {
    body = (
      <Notice tone="danger" role="alert" title={t('common.error.generic')} />
    );
  } else if (!loaded || !definition) {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('v4sMigration.checking')}
      </p>
    );
  } else if (!loaded.found.installed) {
    body = (
      <Notice tone="info" title={t('v4sMigration.none.title')}>
        {t('import.error.noV4s')}
      </Notice>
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
    <Page title={t('v4sMigration.menu.title')} width="measure">
      {body}
    </Page>
  );
}
