import { useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import {
  PwApiError,
  type ConsoleClient,
  type EventView,
  type ProgramView,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { useI18n, type MessageKey } from '@/i18n';
import { ButtonLink, Icon, Notice, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  createScheduleWizard,
  listUpcomingEvents,
  SCHEDULE_WIZARD_ID,
  type ScheduleAnswers,
} from './scheduleWizard';

/** Where each publishPattern error is fixed. */
const FIX_ON: Record<string, string> = {
  PW_Error_Shf_Bad_Rule: 'days',
  PW_Error_Shf_Too_Many_Shifts: 'dates',
  PW_Error_Validation: 'people',
};

interface Setup {
  programs: ProgramView[];
  events: EventView[];
  draft: WizardDraft | null;
}

/** After a refused Publish: the plain words, and the step to reopen on. */
interface Refused {
  run: number;
  messageKey: MessageKey;
  resume: WizardDraft;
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
  const [refused, setRefused] = useState<Refused | null>(null);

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
    const wizard = createScheduleWizard({
      client,
      programs: setup.programs,
      events: setup.events,
      programId,
      i18n,
      today,
    });
    return {
      ...wizard,
      publish: async (
        answers: ScheduleAnswers,
        context: { draftId?: string }
      ) => {
        try {
          return await wizard.publish(answers, context);
        } catch (error) {
          const label = error instanceof PwApiError ? error.labelKey : '';
          setRefused(prior => ({
            run: (prior?.run ?? 0) + 1,
            messageKey: keyByCustomLabel[label] ?? 'common.error.generic',
            resume: {
              draftId: context.draftId,
              wizardId: SCHEDULE_WIZARD_ID,
              stepId: FIX_ON[label] ?? 'review',
              stepNumber: 1,
              title: '',
              answers,
            },
          }));
          throw error;
        }
      },
    };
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
      <>
        <div role="alert">
          {refused && <Notice tone="danger" title={t(refused.messageKey)} />}
        </div>
        <Wizard
          key={refused?.run ?? 0}
          definition={definition}
          initialDraft={refused?.resume ?? setup.draft}
          onExit={() => {
            toast.show({
              tone: 'success',
              message: t('schedules.wizard.stopped'),
            });
            navigate('/');
          }}
        />
      </>
    );
  }

  return (
    <Page title={t('schedules.wizard.title')} width="measure">
      {content}
    </Page>
  );
}
