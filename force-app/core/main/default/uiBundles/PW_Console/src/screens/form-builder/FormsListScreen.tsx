import { useCallback, useEffect, useState } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { IntakeFormView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import { FORM_BUILDER_HELP } from './formBuilderWizard';
import { FORMS_PAGE_SIZE, sortForms } from './formModel';
import './formBuilder.css';

type Listed =
  | { status: 'loading' }
  | { status: 'loaded'; forms: IntakeFormView[] }
  | { status: 'failed'; message: string };

/** The sign-up forms, at #/forms, with New form to start the builder. */
export function FormsListScreen() {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  usePageHelp(FORM_BUILDER_HELP);
  const [listed, setListed] = useState<Listed>({ status: 'loading' });
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(1);
  const retry = useCallback(() => {
    setListed({ status: 'loading' });
    setAttempt(n => n + 1);
  }, []);

  useEffect(() => {
    let active = true;
    client.intake
      .listForms()
      .then(forms => active && setListed({ status: 'loaded', forms }))
      .catch(
        (error: unknown) =>
          active &&
          setListed({ status: 'failed', message: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [client, t, attempt]);

  const forms = listed.status === 'loaded' ? sortForms(listed.forms, i18n) : [];
  const pages = Math.max(1, Math.ceil(forms.length / FORMS_PAGE_SIZE));
  const shown = forms.slice(
    (page - 1) * FORMS_PAGE_SIZE,
    page * FORMS_PAGE_SIZE
  );
  let state: TableState = 'ready';
  if (listed.status === 'loading') state = 'loading';
  else if (listed.status === 'failed') state = 'error';

  const columns: TableColumn<IntakeFormView>[] = [
    {
      id: 'name',
      header: t('forms.list.name'),
      rowHeader: true,
      cell: f => f.name,
    },
    { id: 'address', header: t('forms.list.address'), cell: f => f.slug },
    {
      id: 'questions',
      header: t('forms.list.questions'),
      align: 'end',
      cell: f => i18n.formatNumber(f.questions.length),
    },
    {
      id: 'status',
      header: t('forms.list.status'),
      cell: f => (
        <StatusBadge
          tone={f.active ? 'success' : 'info'}
          label={t(f.active ? 'forms.list.live' : 'forms.list.notLive')}
        />
      ),
    },
  ];

  const newForm = (
    <ButtonLink
      variant="go"
      to="/forms/new"
      icon="add"
      label={t('forms.list.new')}
    />
  );

  return (
    <Page
      title={t('forms.list.title')}
      intro={t('forms.list.intro')}
      actions={forms.length > 0 ? newForm : undefined}
    >
      <Table
        caption={t('forms.list.caption')}
        captionHidden
        columns={columns}
        rows={shown}
        rowKey={f => f.formId}
        state={state}
        emptyMessage={t('forms.list.empty')}
        emptyAction={newForm}
        errorMessage={listed.status === 'failed' ? listed.message : undefined}
        onRetry={retry}
      />
      {pages > 1 && (
        <div className="pw-forms__pages">
          <Button
            icon="back"
            label={t('forms.list.previous')}
            disabled={page === 1}
            onClick={() => setPage(n => Math.max(1, n - 1))}
          />
          <p role="status">{t('forms.list.page', { page, pages })}</p>
          <Button
            icon="next"
            iconPosition="end"
            label={t('forms.list.next')}
            disabled={page === pages}
            onClick={() => setPage(n => Math.min(pages, n + 1))}
          />
        </div>
      )}
    </Page>
  );
}
