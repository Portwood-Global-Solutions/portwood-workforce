import { useEffect, useState } from 'react';
import { useParams } from 'react-router';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { ApplicationDetail, DuplicateCandidate } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  ButtonLink,
  Card,
  Icon,
  Notice,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type TableColumn,
} from '@/ui';
import { REVIEW_HELP } from './ReviewQueueScreen';
import {
  decideLink,
  OUTCOME_ACTIONS,
  OUTCOMES,
  STATUS_LABELS,
  STATUS_TONES,
  WAITING,
} from './reviewModel';

interface Loaded {
  id: string;
  detail?: ApplicationDetail;
  error?: string;
}

/** One application at #/applications/:id: its answers, possible duplicates, and the decisions. */
export function ApplicationDetailScreen() {
  const { t } = useI18n();
  const client = useConsoleClient();
  const { applicationId = '' } = useParams();
  usePageHelp(REVIEW_HELP);
  const [loaded, setLoaded] = useState<Loaded>({ id: '' });

  useEffect(() => {
    let active = true;
    client.intake
      .getApplicationDetail({ applicationId })
      .then(detail => active && setLoaded({ id: applicationId, detail }))
      .catch(
        (error: unknown) =>
          active &&
          setLoaded({ id: applicationId, error: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [client, applicationId, t]);

  const back = (
    <ButtonLink
      to="/applications"
      icon="back"
      label={t('review.detail.back')}
    />
  );
  if (loaded.id !== applicationId) {
    return (
      <Page title={t('review.queue.title')}>
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('common.table.loading')}
        </p>
      </Page>
    );
  }
  if (!loaded.detail) {
    return (
      <Page title={t('review.queue.title')} actions={back}>
        <Notice tone="danger" role="alert">
          <p>{loaded.error}</p>
        </Notice>
      </Page>
    );
  }

  const { summary, answers, duplicates } = loaded.detail;
  const columns: TableColumn<DuplicateCandidate>[] = [
    {
      id: 'name',
      header: t('review.detail.dupName'),
      rowHeader: true,
      cell: d => d.name,
    },
    {
      id: 'email',
      header: t('review.detail.dupEmail'),
      cell: d => d.email ?? '',
    },
    {
      id: 'reason',
      header: t('review.detail.dupReason'),
      cell: d => d.matchReason,
    },
  ];
  const waiting = WAITING.includes(summary.status);

  return (
    <Page
      title={t('review.detail.title', { name: summary.contactName })}
      intro={summary.formName}
      actions={back}
    >
      <StatusBadge
        tone={STATUS_TONES[summary.status]}
        label={t(STATUS_LABELS[summary.status])}
      />
      {waiting && (
        <div className="pw-review__bar">
          {OUTCOMES.map(outcome => (
            <ButtonLink
              key={outcome}
              variant={outcome === 'Approved' ? 'go' : 'plain'}
              to={decideLink([summary.applicationId], outcome)}
              icon={
                outcome === 'Approved'
                  ? 'check'
                  : outcome === 'Declined'
                    ? 'close'
                    : 'clock'
              }
              label={t(OUTCOME_ACTIONS[outcome])}
            />
          ))}
        </div>
      )}
      <Card title={t('review.detail.answers')} icon="list">
        <dl className="pw-review__answers">
          {answers.map((answer, index) => (
            <div key={`${index}-${answer.questionLabel}`}>
              <dt>{answer.questionLabel}</dt>
              <dd>
                {answer.file ? (
                  <a
                    href={answer.file.downloadUrl}
                    target="_blank"
                    rel="noreferrer"
                  >
                    {t('review.detail.openFile', {
                      name: answer.file.fileName,
                    })}
                  </a>
                ) : (
                  answer.value || t('review.detail.noAnswer')
                )}
              </dd>
            </div>
          ))}
        </dl>
      </Card>
      <Card title={t('review.detail.duplicates')} icon="people">
        <Table
          caption={t('review.detail.duplicates')}
          captionHidden
          columns={columns}
          rows={duplicates}
          rowKey={d => d.contactId}
          emptyMessage={t('review.detail.noDuplicates')}
        />
      </Card>
    </Page>
  );
}
