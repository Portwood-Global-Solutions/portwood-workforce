import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient, StaffUserView } from '@/api/generated';
import { toIsoDate, useI18n, type MessageKey } from '@/i18n';
import { Icon, Notice, Page, usePageHelp, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  createPlacementWizard,
  PLACEMENTS_HELP,
  PLACEMENTS_ROUTE,
  placementsErrorKey,
  roleChoices,
  type RoleChoice,
} from './placementWizard';

interface Loaded {
  roles: RoleChoice[];
  staff: StaffUserView[];
  draft: WizardDraft | null;
}

type State =
  { request: string; loaded: Loaded } | { request: string; failed: MessageKey };

const byText = (a: string, b: string) =>
  a.localeCompare(b, undefined, { sensitivity: 'base' });

/**
 * New placement (#/placements/new): the wizard, resumed from ?draft= when
 * given. Only admins may list staff, so for anyone else the supervisor list
 * offers only "No one yet".
 */
export function PlacementWizardScreen({
  client,
  today = () => new Date(),
}: {
  client: ConsoleClient;
  today?: () => Date;
}) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft') ?? '';
  const [state, setState] = useState<State | null>(null);
  const [day] = useState(() => toIsoDate(today()));
  usePageHelp(PLACEMENTS_HELP);

  useEffect(() => {
    let active = true;
    Promise.all([
      client.shiftGeneration.listPrograms({}),
      client.setup.listStaffUsers().catch(() => []),
      draftId ? adapters.drafts.loadDraft(draftId) : Promise.resolve(null),
    ])
      .then(([programs, staff, draft]) => {
        if (!active) return;
        setState({
          request: draftId,
          loaded: {
            roles: roleChoices(programs).sort(
              (a, b) =>
                byText(a.programName, b.programName) ||
                byText(a.roleName, b.roleName)
            ),
            staff: [...staff].sort((a, b) => byText(a.name, b.name)),
            draft,
          },
        });
      })
      .catch(
        error =>
          active &&
          setState({ request: draftId, failed: placementsErrorKey(error) })
      );
    return () => {
      active = false;
    };
  }, [client, adapters.drafts, draftId]);

  const current = state?.request === draftId ? state : null;
  const loaded = current && 'loaded' in current ? current.loaded : null;

  const definition = useMemo(
    () =>
      loaded &&
      createPlacementWizard({
        client,
        roles: loaded.roles,
        staff: loaded.staff,
        today: day,
      }),
    [client, loaded, day]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('placements.wizard.stopped') });
    navigate(PLACEMENTS_ROUTE);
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
        adapters={adapters}
        initialDraft={loaded.draft}
        onExit={onExit}
      />
    );
  }

  return (
    <Page
      title={t('placements.wizard.title')}
      eyebrow={t('console.menu.section.people')}
      icon="repeat"
      intro={t('placements.wizard.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
