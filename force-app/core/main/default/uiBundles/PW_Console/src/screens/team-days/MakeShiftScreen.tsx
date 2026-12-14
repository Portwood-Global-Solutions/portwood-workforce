import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type {
  ConsoleClient,
  ProgramView,
  TeamDayStatus,
  TeamDayView,
} from '@/api/generated';
import { readSfdcEnv } from '@/host/sfdcEnv';
import { useI18n } from '@/i18n';
import {
  ButtonLink,
  Icon,
  LinkButton,
  Notice,
  Page,
  usePageHelp,
  useToast,
} from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  createMakeShiftWizard,
  eventLink,
  isOpen,
  TEAM_DAYS_HELP,
  TEAM_DAYS_ROUTE,
} from './teamDays';

const EVERY_STATUS: TeamDayStatus[] = [
  'New',
  'In Review',
  'Scheduled',
  'Declined',
  'Completed',
];

type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed' }
  | { kind: 'gone' }
  | { kind: 'planned'; request: TeamDayView }
  | {
      kind: 'ready';
      request: TeamDayView;
      programs: ProgramView[];
      draft: WizardDraft | null;
    };

/**
 * Make shift (#/groups/team-days/make-shift?request=<id>): the wizard for one
 * request, or resumed from ?draft=<id>, whose answers name the request.
 */
export function MakeShiftScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const requestParam = params.get('request');
  const draftId = params.get('draft');
  const [loaded, setLoaded] = useState<Loaded>({ kind: 'loading' });
  usePageHelp(TEAM_DAYS_HELP);

  useEffect(() => {
    let active = true;
    const load = async (): Promise<Loaded> => {
      const draft = draftId ? await adapters.drafts.loadDraft(draftId) : null;
      const requestId =
        requestParam ??
        (typeof draft?.answers.requestId === 'string'
          ? draft.answers.requestId
          : null);
      const [requests, programs] = await Promise.all([
        client.groups.listTeamDayRequests({ statuses: EVERY_STATUS }),
        client.shiftGeneration.listPrograms({}),
      ]);
      const request = requests.find(r => r.requestId === requestId);
      if (!request) return { kind: 'gone' };
      if (!isOpen(request)) return { kind: 'planned', request };
      return { kind: 'ready', request, programs, draft };
    };
    load().then(
      found => active && setLoaded(found),
      () => active && setLoaded({ kind: 'failed' })
    );
    return () => {
      active = false;
    };
  }, [adapters.drafts, client, draftId, requestParam]);

  const definition = useMemo(
    () =>
      loaded.kind === 'ready'
        ? createMakeShiftWizard({
            client,
            request: loaded.request,
            programs: loaded.programs,
            defaultEventName: t('teamDays.wizard.defaultName', {
              company: loaded.request.companyName,
            }),
          })
        : null,
    [client, loaded, t]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('teamDays.wizard.stopped') });
    navigate(TEAM_DAYS_ROUTE);
  }, [navigate, t, toast]);

  const back = (
    <LinkButton
      icon="back"
      label={t('teamDays.wizard.back')}
      onClick={() => navigate(TEAM_DAYS_ROUTE)}
    />
  );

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
        {back}
      </>
    );
  } else if (loaded.kind === 'gone') {
    body = (
      <>
        <Notice tone="warning" title={t('teamDays.wizard.gone')} />
        {back}
      </>
    );
  } else if (loaded.kind === 'planned') {
    const eventId = loaded.request.eventId;
    body = (
      <>
        <Notice tone="info" title={t('teamDays.wizard.planned')} />
        {eventId ? (
          <a
            className="pw-button pw-button--plain"
            data-pw-action="plain"
            href={eventLink(eventId, readSfdcEnv().orgUrl)}
            target="_blank"
            rel="noopener noreferrer"
          >
            <Icon name="link" />
            {t('teamDays.list.openEvent')}
          </a>
        ) : (
          <ButtonLink
            to={TEAM_DAYS_ROUTE}
            icon="back"
            label={t('teamDays.wizard.back')}
          />
        )}
      </>
    );
  } else if (definition) {
    body = (
      <>
        <p className="pw-team-days__for">
          {t('teamDays.wizard.for', {
            company: loaded.request.companyName,
            people: formatNumber(loaded.request.headcount),
          })}
        </p>
        <Wizard
          definition={definition}
          adapters={adapters}
          initialDraft={loaded.draft}
          onExit={onExit}
        />
      </>
    );
  }

  return (
    <Page
      title={t('teamDays.wizard.title')}
      eyebrow={t('console.menu.section.events')}
      intro={t('teamDays.wizard.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
