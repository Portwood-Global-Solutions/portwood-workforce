import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type {
  ConsoleClient,
  ProgramView,
  StaffUserView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Icon, Notice, Page, usePageHelp, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  CHAPTERS_HELP,
  CHAPTERS_ROUTE,
  chaptersErrorKey,
  createChapterWizard,
} from './chapterWizard';

interface Loaded {
  programs: ProgramView[];
  staff: StaffUserView[];
  draft: WizardDraft | null;
}

type State =
  { request: string; loaded: Loaded } | { request: string; failed: MessageKey };

const byName = (a: { name: string }, b: { name: string }) =>
  a.name.localeCompare(b.name, undefined, { sensitivity: 'base' });

/**
 * New chapter (#/chapters/new): the wizard, resumed from ?draft= when given.
 * Only admins may list staff, so for anyone else the lead list is empty.
 */
export function ChapterWizardScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft') ?? '';
  const [state, setState] = useState<State | null>(null);
  usePageHelp(CHAPTERS_HELP);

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
            programs: programs.filter(p => p.status !== 'Closed').sort(byName),
            staff: [...staff].sort(byName),
            draft,
          },
        });
      })
      .catch(
        error =>
          active &&
          setState({ request: draftId, failed: chaptersErrorKey(error) })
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
      createChapterWizard({
        client,
        programs: loaded.programs,
        staff: loaded.staff,
      }),
    [client, loaded]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('chapters.wizard.stopped') });
    navigate(CHAPTERS_ROUTE);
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
      title={t('chapters.wizard.title')}
      eyebrow={t('console.menu.section.people')}
      icon="place"
      intro={t('chapters.wizard.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}
