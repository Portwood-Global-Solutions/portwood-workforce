import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Notice, Page, usePageHelp, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import {
  COURSE_WIZARD_HELP,
  COURSES_ROUTE,
  createCourseWizard,
} from './courseWizard';

/** New course (#/training/new): the wizard, resumed from ?draft= when given. */
export function CourseWizardScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );
  const [failed, setFailed] = useState(false);
  usePageHelp(COURSE_WIZARD_HELP);

  useEffect(() => {
    if (!draftId) return;
    let active = true;
    adapters.drafts.loadDraft(draftId).then(
      found => active && setDraft(found),
      () => active && setFailed(true)
    );
    return () => {
      active = false;
    };
  }, [adapters.drafts, draftId]);

  const definition = useMemo(() => createCourseWizard({ client }), [client]);

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('courses.wizard.stopped') });
    navigate(COURSES_ROUTE);
  }, [navigate, t, toast]);

  let body;
  if (failed) {
    body = <Notice tone="danger" title={t('common.error.generic')} />;
  } else if (draft === undefined) {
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
        initialDraft={draft}
        onExit={onExit}
      />
    );
  }

  return (
    <Page title={t('courses.wizard.title')} width="measure">
      {body}
    </Page>
  );
}
