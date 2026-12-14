import { useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient, EventView, ProgramView } from '@/api/generated';
import { useI18n } from '@/i18n';
import { ButtonLink, Icon, Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createScheduleWizard, listUpcomingEvents } from './scheduleWizard';

interface Setup {
  programs: ProgramView[];
  events: EventView[];
  draft: WizardDraft | null;
}

/** New schedule (#/schedules/new): ?program= picks the program; ?draft= resumes a draft. */
export function ScheduleWizardScreen({
  client,
  today,
}: {
  client: ConsoleClient;
  today?: () => Date;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const toast = useToast();
  const navigate = useNavigate();
  const { drafts } = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const programId = params.get('program');
  const [setup, setSetup] = useState<Setup | 'failed' | null>(null);

  useEffect(() => {
    let active = true;
    const now = (today ?? (() => new Date()))();
    Promise.all([
      client.shiftGeneration.listPrograms({}),
      listUpcomingEvents(client, now),
      draftId ? drafts.loadDraft(draftId) : null,
    ]).then(
      ([programs, events, draft]) => {
        if (active)
          setSetup({
            programs: programs.filter(
              p => p.status !== 'Closed' && p.roles.length > 0
            ),
            events,
            draft,
          });
      },
      () => active && setSetup('failed')
    );
    return () => {
      active = false;
    };
  }, [client, drafts, draftId, today]);

  const definition = useMemo(() => {
    if (!setup || setup === 'failed') return null;
    return createScheduleWizard({
      client,
      programs: setup.programs,
      events: setup.events,
      programId,
      i18n,
      today,
    });
  }, [client, setup, programId, i18n, today]);

  let content;
  if (setup === 'failed') {
    content = <Notice tone="danger" title={t('common.error.generic')} />;
  } else if (!setup || !definition) {
    content = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.wizard.loading')}
      </p>
    );
  } else if (setup.programs.length === 0) {
    content = (
      <Notice tone="info" title={t('schedules.wizard.noPrograms')}>
        <ButtonLink
          variant="go"
          to="/programs/new"
          icon="add"
          label={t('schedules.wizard.newProgram')}
        />
      </Notice>
    );
  } else {
    content = (
      <Wizard
        definition={definition}
        initialDraft={setup.draft}
        onExit={() => {
          toast.show({
            tone: 'success',
            message: t('schedules.wizard.stopped'),
          });
          navigate('/');
        }}
      />
    );
  }

  return (
    <Page title={t('schedules.wizard.title')} width="measure">
      {content}
    </Page>
  );
}
