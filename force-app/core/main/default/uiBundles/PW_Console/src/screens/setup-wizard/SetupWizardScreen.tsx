import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type {
  ConsoleClient,
  SetupStatus,
  StaffUserView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Icon, Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { setupErrorKey } from './setupAnswers';
import { createSetupWizard } from './setupWizard';
import './setup.css';

interface Loaded {
  status: SetupStatus;
  users: StaffUserView[];
  draft: WizardDraft | null;
}

type State =
  { request: string; loaded: Loaded } | { request: string; failed: MessageKey };

/** Set up Portwood (#/setup): the wizard, resumed from ?draft= when given. */
export function SetupWizardScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const { drafts } = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft') ?? '';
  const [state, setState] = useState<State | null>(null);

  useEffect(() => {
    let active = true;
    Promise.all([
      client.setup.getSetupStatus(),
      client.setup.listStaffUsers(),
      draftId ? drafts.loadDraft(draftId) : Promise.resolve(null),
    ])
      .then(
        ([status, users, draft]) =>
          active &&
          setState({ request: draftId, loaded: { status, users, draft } })
      )
      .catch(
        error =>
          active && setState({ request: draftId, failed: setupErrorKey(error) })
      );
    return () => {
      active = false;
    };
  }, [client, drafts, draftId]);

  const current = state?.request === draftId ? state : null;
  const loaded = current && 'loaded' in current ? current.loaded : null;

  const definition = useMemo(
    () =>
      loaded &&
      createSetupWizard({
        client,
        status: loaded.status,
        users: loaded.users,
      }),
    [client, loaded]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('setupScreen.stopped') });
    navigate('/');
  }, [navigate, t, toast]);

  let body;
  if (current && 'failed' in current) {
    body = <Notice tone="danger" role="alert" title={t(current.failed)} />;
  } else if (!loaded || !definition) {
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
      title={t('setupScreen.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="check"
      intro={t('setupScreen.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
