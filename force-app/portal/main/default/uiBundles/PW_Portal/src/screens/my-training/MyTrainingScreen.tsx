import { useEffect, useState } from 'react';
import { usePortalClient } from '@/api/ApiProvider';
import type { CredentialView, MyCourse, PortalClient } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  Heading,
  Notice,
  Page,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import {
  canTakeQuiz,
  courseStatus,
  credentialStatus,
  errorKey,
  pageCount,
  pageOf,
  sortCourses,
} from './myTraining';
import { QuizPanel } from './QuizPanel';
import { UploadDialog } from './UploadDialog';
import './my-training.css';

type Lists =
  | { state: 'loading' }
  | { state: 'ready'; courses: MyCourse[]; credentials: CredentialView[] }
  | { state: 'failed'; key: MessageKey };

/** {{site}}/#/training in the portal, on the portal's client. */
export function MyTrainingScreen({ client }: { client?: PortalClient }) {
  const portalClient = usePortalClient();
  return <MyTraining client={client ?? portalClient} />;
}

/** My training: courses to take, their quizzes, and cards sent in for a check. */
export function MyTraining({ client }: { client: PortalClient }) {
  const { t, formatDate } = useI18n();
  const [lists, setLists] = useState<Lists>({ state: 'loading' });
  const [reload, setReload] = useState(0);
  const [page, setPage] = useState(0);
  const [quiz, setQuiz] = useState<MyCourse | null>(null);
  const [uploading, setUploading] = useState(false);
  const [sent, setSent] = useState<string | null>(null);

  useEffect(() => {
    let live = true;
    Promise.all([
      client.training.listMyCourses(),
      client.training.listMyCredentials(),
    ]).then(
      ([courses, credentials]) =>
        live &&
        setLists({
          state: 'ready',
          courses: sortCourses(courses),
          credentials,
        }),
      (error: unknown) =>
        live && setLists({ state: 'failed', key: errorKey(error) })
    );
    return () => {
      live = false;
    };
  }, [client, reload]);

  const again = () => {
    setLists({ state: 'loading' });
    setReload(n => n + 1);
  };

  if (quiz) {
    return (
      <Page title={t('myTraining.title')}>
        <QuizPanel
          client={client}
          course={quiz}
          onBack={changed => {
            setQuiz(null);
            if (changed) again();
          }}
        />
      </Page>
    );
  }

  const dateOf = (value?: string | null) =>
    value ? formatDate(value) : t('myTraining.courses.none');

  const courseColumns: TableColumn<MyCourse>[] = [
    {
      id: 'name',
      header: t('myTraining.courses.name'),
      cell: c => c.name,
      rowHeader: true,
    },
    {
      id: 'status',
      header: t('myTraining.courses.status'),
      cell: c => {
        const status = courseStatus(c.status);
        return <StatusBadge tone={status.tone} label={t(status.key)} />;
      },
    },
    {
      id: 'expires',
      header: t('myTraining.courses.expires'),
      cell: c => dateOf(c.expiresOn),
    },
    {
      id: 'next',
      header: t('myTraining.courses.next'),
      cell: c => (
        <div className="pw-my-training__actions">
          {c.contentUrl && canTakeQuiz(c) && (
            <a href={c.contentUrl} target="_blank" rel="noopener noreferrer">
              {t('myTraining.courses.watch', { name: c.name })}
            </a>
          )}
          {canTakeQuiz(c) ? (
            <Button
              variant="go"
              icon="next"
              iconPosition="end"
              label={t('myTraining.courses.takeQuiz', { name: c.name })}
              onClick={() => setQuiz(c)}
            />
          ) : (
            t('myTraining.courses.done')
          )}
        </div>
      ),
    },
  ];

  const credentialColumns: TableColumn<CredentialView>[] = [
    {
      id: 'name',
      header: t('myTraining.credentials.name'),
      cell: c => c.name,
      rowHeader: true,
    },
    {
      id: 'status',
      header: t('myTraining.credentials.status'),
      cell: c => {
        const status = credentialStatus(c.status);
        return <StatusBadge tone={status.tone} label={t(status.key)} />;
      },
    },
    {
      id: 'expires',
      header: t('myTraining.credentials.expires'),
      cell: c => dateOf(c.expiresOn),
    },
  ];

  const ready = lists.state === 'ready' ? lists : null;
  const tableState = lists.state === 'failed' ? 'error' : lists.state;
  const courses = ready?.courses ?? [];
  const pages = pageCount(courses.length);
  const upload = (
    <Button
      icon="upload"
      label={t('myTraining.upload.open')}
      onClick={() => setUploading(true)}
    />
  );

  return (
    <Page
      title={t('myTraining.title')}
      intro={t('myTraining.intro')}
      actions={upload}
    >
      {sent && (
        <Notice tone="success" role="status">
          {sent}
        </Notice>
      )}
      <section
        className="pw-my-training__section"
        aria-labelledby="pw-my-courses"
      >
        <Heading level={2} id="pw-my-courses">
          {t('myTraining.courses.heading')}
        </Heading>
        <Table
          caption={t('myTraining.courses.caption')}
          captionHidden
          columns={courseColumns}
          rows={pageOf(courses, page)}
          rowKey={c => c.enrollmentId}
          state={tableState}
          emptyMessage={t('myTraining.courses.empty')}
          errorMessage={lists.state === 'failed' ? t(lists.key) : undefined}
          onRetry={again}
        />
        {pages > 1 && (
          <nav
            className="pw-my-training__pager"
            aria-label={t('myTraining.pager')}
          >
            <Button
              icon="back"
              label={t('myTraining.previous')}
              disabled={page === 0}
              onClick={() => setPage(page - 1)}
            />
            <span role="status">
              {t('myTraining.page', { page: page + 1, pages })}
            </span>
            <Button
              icon="next"
              iconPosition="end"
              label={t('myTraining.nextPage')}
              disabled={page >= pages - 1}
              onClick={() => setPage(page + 1)}
            />
          </nav>
        )}
      </section>
      <section
        className="pw-my-training__section"
        aria-labelledby="pw-my-credentials"
      >
        <Heading level={2} id="pw-my-credentials">
          {t('myTraining.credentials.heading')}
        </Heading>
        <Table
          caption={t('myTraining.credentials.caption')}
          captionHidden
          columns={credentialColumns}
          rows={ready?.credentials ?? []}
          rowKey={c => c.credentialId}
          state={tableState}
          emptyMessage={t('myTraining.credentials.empty')}
        />
      </section>
      <UploadDialog
        client={client}
        open={uploading}
        onClose={() => setUploading(false)}
        onSent={credential => {
          setUploading(false);
          setSent(t('myTraining.upload.sent', { name: credential.name ?? '' }));
          setLists(now =>
            now.state === 'ready'
              ? { ...now, credentials: [credential, ...now.credentials] }
              : now
          );
        }}
      />
    </Page>
  );
}
