import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { useI18n } from '@/i18n';
import { Icon, Page, useToast } from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createNewShiftScheduleWizard } from '@/demo/newShiftSchedule';
import { shiftScheduleMock } from '@/demo/shiftScheduleMock';
import { CONSOLE_ROUTES } from '@/console/consoleUrls';

/** The demo "New shift schedule" wizard, on mock data. */
export function ShiftScheduleDemoPage() {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );

  useEffect(() => {
    if (!draftId) return;
    let active = true;
    adapters.drafts
      .loadDraft(draftId)
      .then(found => active && setDraft(found))
      .catch(() => active && setDraft(null));
    return () => {
      active = false;
    };
  }, [adapters.drafts, draftId]);

  const definition = useMemo(
    () =>
      createNewShiftScheduleWizard({
        data: shiftScheduleMock,
        onPractice: () =>
          toast.show({
            tone: 'info',
            message: t('common.demo.shift.next.practice'),
          }),
      }),
    [toast, t]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('common.wizard.draftSaved') });
    navigate(CONSOLE_ROUTES.home);
  }, [navigate, t, toast]);

  return (
    <Page title={t('common.demo.shift.title')} width="measure">
      {draft === undefined ? (
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('common.wizard.loading')}
        </p>
      ) : (
        <Wizard definition={definition} initialDraft={draft} onExit={onExit} />
      )}
    </Page>
  );
}
