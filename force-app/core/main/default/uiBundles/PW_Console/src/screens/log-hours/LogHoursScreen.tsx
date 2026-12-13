import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import { useI18n } from '@/i18n';
import { Icon, Notice, Page, usePageHelp, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  createLogHoursWizard,
  LOG_HOURS_HELP,
  type PersonChoice,
} from './logHoursWizard';
import { findPeopleNotBuilt, type FindPeople } from './people';

export interface LogHoursScreenProps {
  findPeople?: FindPeople;
  /** For tests; defaults to now. */
  today?: () => Date;
}

type Loaded =
  | { status: 'loading' }
  | { status: 'failed'; message: string }
  | { status: 'ready'; people: PersonChoice[]; draft: WizardDraft | null };

/** Staff log the same off-schedule hours for one or more people. */
export function LogHoursScreen({
  findPeople = findPeopleNotBuilt,
  today,
}: LogHoursScreenProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  const toast = useToast();
  const navigate = useNavigate();
  const { drafts } = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [loaded, setLoaded] = useState<Loaded>({ status: 'loading' });
  usePageHelp(LOG_HOURS_HELP);

  useEffect(() => {
    let active = true;
    const draft = draftId
      ? drafts.loadDraft(draftId).catch(() => null)
      : Promise.resolve(null);
    Promise.all([findPeople(), draft])
      .then(([people, found]) => {
        if (active) setLoaded({ status: 'ready', people, draft: found });
      })
      .catch((error: unknown) => {
        if (active) {
          setLoaded({ status: 'failed', message: apiErrorMessage(error, t) });
        }
      });
    return () => {
      active = false;
    };
  }, [drafts, draftId, findPeople, t]);

  const people = loaded.status === 'ready' ? loaded.people : null;
  const definition = useMemo(
    () =>
      people ? createLogHoursWizard({ client, people, i18n, today }) : null,
    [client, people, i18n, today]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('common.wizard.draftSaved') });
    navigate('/');
  }, [navigate, t, toast]);

  return (
    <Page title={t('hours.log.title')} width="measure">
      {loaded.status === 'loading' && (
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('hours.log.loading')}
        </p>
      )}
      {loaded.status === 'failed' && (
        <Notice tone="danger" role="alert">
          {loaded.message}
        </Notice>
      )}
      {loaded.status === 'ready' && definition && (
        <Wizard
          definition={definition}
          initialDraft={loaded.draft}
          onExit={onExit}
        />
      )}
    </Page>
  );
}
