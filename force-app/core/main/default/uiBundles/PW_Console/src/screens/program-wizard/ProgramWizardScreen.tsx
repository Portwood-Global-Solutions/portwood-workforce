import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient, ProgramView } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Notice, Page, useToast } from '@/ui';
import {
  useWizardAdapters,
  Wizard,
  type WizardAdapters,
  type WizardDraft,
} from '@/wizard';
import {
  createProgramWizard,
  programDraftAdapter,
  PROGRAMS_ROUTE,
} from './programWizard';

interface Loaded {
  programs: ProgramView[];
  draft: WizardDraft | null;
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

  const definition = useMemo(
    () =>
      createProgramWizard({
        client,
        programs: loaded?.programs ?? [],
      }),
    [client, loaded]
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
      <Wizard
        definition={definition}
        adapters={adapters}
        initialDraft={loaded.draft}
        onExit={onExit}
      />
    );
  }

  return (
    <Page title={t('programs.wizard.title')} width="measure">
      {body}
    </Page>
  );
}
