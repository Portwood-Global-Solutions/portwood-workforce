import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { ConsoleClient } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Dialog, HowItWorks, Icon, Notice, Page, useToast } from '@/ui';
import {
  useWizardAdapters,
  Wizard,
  type WizardAdapters,
  type WizardDraft,
} from '@/wizard';
import { createImportWizard } from './importDefinition';
import { importDraftAdapter, labelOf, wordsFor } from './importWizard';

/** Import from a spreadsheet (#/import): the wizard, resumed from ?draft= when given. */
export function ImportWizardScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const base = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );
  const [undoBatch, setUndoBatch] = useState<string | null>(null);
  const [undoing, setUndoing] = useState(false);
  const [undoProblem, setUndoProblem] = useState<string | null>(null);

  useEffect(() => {
    if (!draftId) return;
    let active = true;
    base.drafts.loadDraft(draftId).then(
      found => active && setDraft(found),
      () => active && setDraft(null)
    );
    return () => {
      active = false;
    };
  }, [base.drafts, draftId]);

  const adapters = useMemo<WizardAdapters>(
    () => ({ ...base, drafts: importDraftAdapter(base.drafts) }),
    [base]
  );
  const definition = useMemo(
    () =>
      createImportWizard({
        client,
        onUndo: batchId => {
          setUndoProblem(null);
          setUndoBatch(batchId);
        },
      }),
    [client]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('importWizard.stopped') });
    navigate('/');
  }, [navigate, t, toast]);

  const undo = async () => {
    if (!undoBatch) return;
    setUndoing(true);
    try {
      const result = await client.import.undoImport({ batchId: undoBatch });
      setUndoBatch(null);
      toast.show({
        tone: 'success',
        message: t('importWizard.undo.done', {
          created: formatNumber(result.created),
          updated: formatNumber(result.updated),
        }),
      });
    } catch (error) {
      setUndoProblem(labelOf(error) ?? 'unknown');
    } finally {
      setUndoing(false);
    }
  };

  return (
    <Page
      title={t('importWizard.menu.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="upload"
      intro={t('importWizard.intro')}
      width="measure"
    >
      <HowItWorks
        title={t('importWizard.how.title')}
        steps={[
          t('importWizard.how.file'),
          t('importWizard.how.match'),
          t('importWizard.how.try'),
          t('importWizard.how.undo'),
        ]}
      />
      {draft === undefined ? (
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('common.wizard.loading')}
        </p>
      ) : (
        <Wizard
          definition={definition}
          adapters={adapters}
          initialDraft={draft}
          onExit={onExit}
        />
      )}
      <Dialog
        open={undoBatch !== null}
        onOpenChange={open => !open && setUndoBatch(null)}
        title={t('importWizard.undo.title')}
        description={t('importWizard.undo.body')}
        actions={
          <Button
            variant="stop"
            icon="retry"
            label={t('importWizard.undo.confirm')}
            busy={undoing}
            busyLabel={t('importWizard.undo.working')}
            onClick={() => void undo()}
          />
        }
      >
        {undoProblem && (
          <Notice tone="danger" role="alert" title={t(wordsFor(undoProblem))} />
        )}
      </Dialog>
    </Page>
  );
}
