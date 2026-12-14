import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient, SlotStatus } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createSetupWizard, SLOTS_ROUTE } from './providerSlots';

interface Loaded {
  statuses: SlotStatus[];
  draft: WizardDraft | null;
}

/** Add a provider (#/provider-slots/setup?slot=): the wizard, resumed from ?draft= when given. */
export function SlotSetupScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const { drafts } = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const slot = params.get('slot');
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    Promise.all([
      client.providerSlots.getSlotStatuses(),
      draftId ? drafts.loadDraft(draftId) : Promise.resolve(null),
    ])
      .then(([statuses, draft]) => active && setLoaded({ statuses, draft }))
      .catch(() => active && setFailed(true));
    return () => {
      active = false;
    };
  }, [client, drafts, draftId]);

  const definition = useMemo(
    () => createSetupWizard({ client, slot, statuses: loaded?.statuses ?? [] }),
    [client, slot, loaded]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('slotsScreen.setup.stopped') });
    navigate(SLOTS_ROUTE);
  }, [navigate, t, toast]);

  let body;
  if (failed) {
    body = (
      <Notice tone="danger" role="alert" title={t('common.error.generic')} />
    );
  } else if (!loaded) {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.wizard.loading')}
      </p>
    );
  } else {
    body = (
      <Wizard
        definition={definition}
        initialDraft={loaded.draft}
        onExit={onExit}
      />
    );
  }

  return (
    <Page
      title={t('slotsScreen.setup.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="link"
      intro={t('slotsScreen.setup.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
