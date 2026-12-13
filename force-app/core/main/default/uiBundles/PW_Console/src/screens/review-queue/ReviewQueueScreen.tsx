import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { ApplicationSummary, ReviewOutcome } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  CheckboxField,
  Notice,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  decideLink,
  OUTCOME_ACTIONS,
  OUTCOMES,
  QUEUE_PAGE_SIZE,
  sortQueue,
  STATUS_LABELS,
  STATUS_TONES,
  WAITING,
} from './reviewModel';
import './reviewQueue.css';

export const REVIEW_HELP = 'review-new-applications';

interface Loaded {
  attempt: number;
  items?: ApplicationSummary[];
  error?: string;
}

/** The review queue at #/applications: pick applications, then decide on them together. */
export function ReviewQueueScreen() {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  const navigate = useNavigate();
  usePageHelp(REVIEW_HELP);
  const [attempt, setAttempt] = useState(0);
  const [loaded, setLoaded] = useState<Loaded>({ attempt: -1 });
  const [page, setPage] = useState(1);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [pickError, setPickError] = useState(false);

  useEffect(() => {
    let active = true;
    client.intake
      .listReviewQueue({
        filter: {
          statuses: WAITING,
          formId: null,
          programId: null,
          chapterId: null,
        },
      })
      .then(items => active && setLoaded({ attempt, items: sortQueue(items) }))
      .catch(
        (error: unknown) =>
          active && setLoaded({ attempt, error: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [client, t, attempt]);

  const items = loaded.items ?? [];
  const pages = Math.max(1, Math.ceil(items.length / QUEUE_PAGE_SIZE));
  const shown = items.slice(
    (page - 1) * QUEUE_PAGE_SIZE,
    page * QUEUE_PAGE_SIZE
  );
  let state: TableState = 'ready';
  if (loaded.attempt !== attempt) state = 'loading';
  else if (loaded.error) state = 'error';

  const toggle = (id: string, on: boolean) => {
    setPickError(false);
    setPicked(current => {
      const next = new Set(current);
      if (on) next.add(id);
      else next.delete(id);
      return next;
    });
  };
  const pageIds = shown.map(item => item.applicationId);
  const allPicked = pageIds.length > 0 && pageIds.every(id => picked.has(id));

  const decide = (outcome: ReviewOutcome) => {
    if (picked.size === 0) {
      setPickError(true);
      return;
    }
    navigate(decideLink([...picked], outcome));
  };

  const columns: TableColumn<ApplicationSummary>[] = [
    {
      id: 'pick',
      header: t('review.queue.pick'),
      cell: item => (
        <CheckboxField
          name={`pick-${item.applicationId}`}
          label={t('review.queue.pickOne', { name: item.contactName })}
          labelHidden
          checked={picked.has(item.applicationId)}
          onChange={on => toggle(item.applicationId, on)}
        />
      ),
    },
    {
      id: 'person',
      header: t('review.queue.person'),
      rowHeader: true,
      cell: item => (
        <ButtonLink
          to={`/applications/${item.applicationId}`}
          icon="next"
          iconPosition="end"
          label={item.contactName}
        />
      ),
    },
    { id: 'form', header: t('review.queue.form'), cell: item => item.formName },
    {
      id: 'submitted',
      header: t('review.queue.submitted'),
      cell: item => i18n.formatDate(item.submittedOn.slice(0, 10)),
    },
    {
      id: 'duplicates',
      header: t('review.queue.duplicates'),
      align: 'end',
      cell: item => i18n.formatNumber(item.possibleDuplicates),
    },
    {
      id: 'status',
      header: t('review.queue.status'),
      cell: item => (
        <StatusBadge
          tone={STATUS_TONES[item.status]}
          label={t(STATUS_LABELS[item.status])}
        />
      ),
    },
  ];

  return (
    <Page
      title={t('review.queue.title')}
      intro={t('review.queue.intro')}
      actions={
        <ButtonLink
          to="/applications/paper"
          icon="add"
          label={t('review.queue.paper')}
        />
      }
    >
      <div className="pw-review__bar">
        <CheckboxField
          name="pick-page"
          label={t('review.queue.pickPage')}
          checked={allPicked}
          onChange={on => pageIds.forEach(id => toggle(id, on))}
        />
        <p role="status">{t('review.queue.picked', { count: picked.size })}</p>
        {OUTCOMES.map(outcome => (
          <Button
            key={outcome}
            variant={outcome === 'Approved' ? 'go' : 'plain'}
            icon={
              outcome === 'Approved'
                ? 'check'
                : outcome === 'Declined'
                  ? 'close'
                  : 'clock'
            }
            label={t(OUTCOME_ACTIONS[outcome])}
            onClick={() => decide(outcome)}
          />
        ))}
      </div>
      {pickError && (
        <Notice tone="warning" role="alert">
          <p>{t('review.queue.pickFirst')}</p>
        </Notice>
      )}
      <Table
        caption={t('review.queue.caption')}
        captionHidden
        columns={columns}
        rows={shown}
        rowKey={item => item.applicationId}
        state={state}
        emptyMessage={t('review.queue.empty')}
        errorMessage={loaded.error}
        onRetry={() => setAttempt(n => n + 1)}
      />
      {pages > 1 && (
        <div className="pw-review__bar">
          <Button
            icon="back"
            label={t('review.queue.previous')}
            disabled={page === 1}
            onClick={() => setPage(n => Math.max(1, n - 1))}
          />
          <p role="status">{t('review.queue.page', { page, pages })}</p>
          <Button
            icon="next"
            iconPosition="end"
            label={t('review.queue.next')}
            disabled={page === pages}
            onClick={() => setPage(n => Math.min(pages, n + 1))}
          />
        </div>
      )}
    </Page>
  );
}
