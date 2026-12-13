import { useState } from 'react';
import { Link } from 'react-router';
import type {
  AssignmentView,
  CalendarFeedLink,
  PortalClient,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Dialog, Heading, Notice, TextAreaField } from '@/ui';
import {
  messageFor,
  safeFeedUrl,
  sessionEnded,
  whenText,
  type Todo,
} from './schedule';

/** Longest reason the service takes. */
const REASON_LIMIT = 255;

type Load<Value> =
  | { state: 'loading' }
  | { state: 'ready'; value: Value }
  | { state: 'failed'; key: MessageKey };

export type { Load };

/** The to-dos box: what the person must still do, with a link to do it. */
export function Todos({ todos }: { todos: Load<Todo[]> }) {
  const { t, formatDate } = useI18n();
  let body;
  if (todos.state === 'loading') {
    body = <p role="status">{t('mySchedule.todo.loading')}</p>;
  } else if (todos.state === 'failed') {
    body = <Notice tone="danger">{t(todos.key)}</Notice>;
  } else if (todos.value.length === 0) {
    body = <p>{t('mySchedule.todo.none')}</p>;
  } else {
    body = (
      <ul className="pw-schedule__todos">
        {todos.value.map(todo => (
          <li key={todo.item.requirementId}>
            <span>
              {t(todo.key, {
                name: todo.item.name,
                date: todo.item.expiresOn
                  ? formatDate(todo.item.expiresOn)
                  : '',
              })}
            </span>{' '}
            {todo.fixPath && todo.fixKey ? (
              <Link to={todo.fixPath}>{t(todo.fixKey)}</Link>
            ) : (
              <span>{t('mySchedule.todo.askCoordinator')}</span>
            )}
          </li>
        ))}
      </ul>
    );
  }
  return (
    <section
      className="pw-schedule__section"
      aria-labelledby="pw-schedule-todos"
    >
      <Heading level={2} id="pw-schedule-todos">
        {t('mySchedule.todo.title')}
      </Heading>
      {body}
    </section>
  );
}

export interface CancelBoxProps {
  client: PortalClient;
  /** The booking to cancel; null keeps the box closed. */
  row: AssignmentView | null;
  onClose: () => void;
  onCancelled: (row: AssignmentView) => void;
  onSignedOut: () => void;
}

/** Asks before cancelling, with an optional reason, and shows any refusal on the box. */
export function CancelBox({
  client,
  row,
  onClose,
  onCancelled,
  onSignedOut,
}: CancelBoxProps) {
  const { t, locale } = useI18n();
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [failure, setFailure] = useState<MessageKey | null>(null);

  const close = () => {
    setReason('');
    setFailure(null);
    onClose();
  };

  const confirm = async (booking: AssignmentView) => {
    setBusy(true);
    setFailure(null);
    try {
      await client.assignment.cancelMyAssignment({
        assignmentId: booking.assignmentId,
        reason: reason.trim() || null,
      });
      setReason('');
      onCancelled(booking);
    } catch (caught) {
      if (sessionEnded(caught)) onSignedOut();
      setFailure(messageFor(caught));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open={row !== null}
      onOpenChange={open => {
        if (!open) close();
      }}
      title={t('mySchedule.cancel.title')}
      description={
        row
          ? t('mySchedule.cancel.body', {
              shift: row.roleName,
              when: whenText(row, locale),
            })
          : undefined
      }
      actions={
        row && (
          <>
            <Button
              icon="back"
              label={t('mySchedule.cancel.keep')}
              onClick={close}
            />
            <Button
              variant="stop"
              icon="close"
              label={t('mySchedule.cancel.confirm')}
              busy={busy}
              busyLabel={t('mySchedule.cancel.working')}
              onClick={() => void confirm(row)}
            />
          </>
        )
      }
    >
      {failure && (
        <Notice tone="danger" role="alert">
          {t(failure)}
        </Notice>
      )}
      <TextAreaField
        name="reason"
        label={t('mySchedule.cancel.reason')}
        hint={t('mySchedule.cancel.reasonHint')}
        value={reason}
        maxLength={REASON_LIMIT}
        rows={3}
        onChange={setReason}
      />
    </Dialog>
  );
}

/** Add to my calendar: asks for the private link and shows it to open or copy. */
export function CalendarBox({
  client,
  onSignedOut,
}: {
  client: PortalClient;
  onSignedOut: () => void;
}) {
  const { t } = useI18n();
  const [feed, setFeed] = useState<Load<CalendarFeedLink> | null>(null);
  const [copied, setCopied] = useState(false);

  const ask = async () => {
    setFeed({ state: 'loading' });
    try {
      setFeed({
        state: 'ready',
        value: await client.messaging.getMyCalendarFeed(),
      });
    } catch (caught) {
      if (sessionEnded(caught)) onSignedOut();
      setFeed({ state: 'failed', key: messageFor(caught) });
    }
  };

  const url = feed?.state === 'ready' ? safeFeedUrl(feed.value.feedUrl) : null;

  return (
    <section
      className="pw-schedule__section"
      aria-labelledby="pw-schedule-calendar"
    >
      <Heading level={2} id="pw-schedule-calendar">
        {t('mySchedule.calendar.title')}
      </Heading>
      <Button
        icon="calendar"
        label={t('mySchedule.calendar.action')}
        busy={feed?.state === 'loading'}
        busyLabel={t('mySchedule.calendar.working')}
        onClick={() => void ask()}
      />
      {feed?.state === 'failed' && (
        <Notice tone="danger" role="alert">
          {t(feed.key)}
        </Notice>
      )}
      {feed?.state === 'ready' && !url && (
        <Notice tone="danger" role="alert">
          {t('shared.error.unexpected')}
        </Notice>
      )}
      {url && (
        <div className="pw-schedule__feed">
          <p>{t('mySchedule.calendar.hint')}</p>
          <p>
            <span className="pw-schedule__feed-label">
              {t('mySchedule.calendar.link')}
            </span>{' '}
            <code className="pw-schedule__feed-url">{url}</code>
          </p>
          <a className="pw-button pw-button--plain" href={url}>
            {t('mySchedule.calendar.open')}
          </a>{' '}
          <Button
            icon="link"
            label={t('mySchedule.calendar.copy')}
            onClick={() =>
              void navigator.clipboard
                ?.writeText(url)
                .then(() => setCopied(true))
            }
          />
          {copied && <p role="status">{t('mySchedule.calendar.copied')}</p>}
        </div>
      )}
    </section>
  );
}
