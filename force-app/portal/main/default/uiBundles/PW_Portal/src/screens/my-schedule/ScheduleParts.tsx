import { useEffect, useState } from 'react';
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

type Asking = 'newLink' | 'turnOff';

/**
 * The calendar link (A47). The page reads getMyCalendarFeed for whether the link is on, and the day
 * it was made; the link itself is shown only in newMyCalendarFeed's answer, once, and is held in
 * this component's state only, never in the browser's storage.
 */
export function CalendarBox({
  client,
  onSignedOut,
}: {
  client: PortalClient;
  onSignedOut: () => void;
}) {
  const { t } = useI18n();
  const [feed, setFeed] = useState<Load<CalendarFeedLink>>({
    state: 'loading',
  });
  const [shown, setShown] = useState<string | null>(null);
  const [asking, setAsking] = useState<Asking | null>(null);
  const [busy, setBusy] = useState(false);
  const [failure, setFailure] = useState<MessageKey | null>(null);

  useEffect(() => {
    let live = true;
    client.messaging
      .getMyCalendarFeed()
      .then(value => live && setFeed({ state: 'ready', value }))
      .catch((caught: unknown) => {
        if (!live) return;
        if (sessionEnded(caught)) onSignedOut();
        setFeed({ state: 'failed', key: messageFor(caught) });
      });
    return () => {
      live = false;
    };
  }, [client, onSignedOut]);

  const change = async (to: Asking | 'add') => {
    setBusy(true);
    setFailure(null);
    try {
      const value =
        to === 'turnOff'
          ? await client.messaging.turnOffMyCalendarFeed()
          : await client.messaging.newMyCalendarFeed();
      const url = to === 'turnOff' ? null : safeFeedUrl(value.feedUrl);
      if (to !== 'turnOff' && !url) setFailure('shared.error.unexpected');
      setShown(url);
      setFeed({ state: 'ready', value: { ...value, feedUrl: null } });
      setAsking(null);
    } catch (caught) {
      if (sessionEnded(caught)) onSignedOut();
      setFailure(messageFor(caught));
    } finally {
      setBusy(false);
    }
  };

  return (
    <section
      className="pw-schedule__section"
      aria-labelledby="pw-schedule-calendar"
    >
      <Heading level={2} id="pw-schedule-calendar">
        {t('mySchedule.calendar.title')}
      </Heading>
      {feed.state === 'loading' && (
        <p role="status">{t('mySchedule.calendar.working')}</p>
      )}
      {feed.state === 'failed' && (
        <Notice tone="danger" role="alert">
          {t(feed.key)}
        </Notice>
      )}
      {failure && asking === null && (
        <Notice tone="danger" role="alert">
          {t(failure)}
        </Notice>
      )}
      {feed.state === 'ready' && (
        <FeedState
          feed={feed.value}
          busy={busy}
          onAdd={() => void change('add')}
          onAsk={setAsking}
        />
      )}
      {shown && <ShownLink url={shown} />}
      <Dialog
        open={asking !== null}
        onOpenChange={open => {
          if (!open) {
            setAsking(null);
            setFailure(null);
          }
        }}
        title={t(
          asking === 'turnOff'
            ? 'mySchedule.calendar.turnOffTitle'
            : 'mySchedule.calendar.newLinkTitle'
        )}
        description={t(
          asking === 'turnOff'
            ? 'mySchedule.calendar.turnOffConfirm'
            : 'mySchedule.calendar.newLinkConfirm'
        )}
        actions={
          asking && (
            <>
              <Button
                icon="back"
                label={t('mySchedule.calendar.back')}
                onClick={() => {
                  setAsking(null);
                  setFailure(null);
                }}
              />
              <Button
                variant={asking === 'turnOff' ? 'stop' : 'go'}
                icon={asking === 'turnOff' ? 'close' : 'calendar'}
                label={t(
                  asking === 'turnOff'
                    ? 'mySchedule.calendar.turnOff'
                    : 'mySchedule.calendar.newLink'
                )}
                busy={busy}
                busyLabel={t('mySchedule.calendar.working')}
                onClick={() => void change(asking)}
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
      </Dialog>
    </section>
  );
}

/** On: the day it was made, Get a new link, and Turn off. Off: Add to my calendar. */
function FeedState({
  feed,
  busy,
  onAdd,
  onAsk,
}: {
  feed: CalendarFeedLink;
  busy: boolean;
  onAdd: () => void;
  onAsk: (asking: Asking) => void;
}) {
  const { t, formatDate } = useI18n();
  if (!feed.feedOn) {
    return (
      <>
        <p>{t('mySchedule.calendar.off')}</p>
        <Button
          icon="calendar"
          label={t('mySchedule.calendar.action')}
          busy={busy}
          busyLabel={t('mySchedule.calendar.working')}
          onClick={onAdd}
        />
      </>
    );
  }
  return (
    <>
      <p>
        {t('mySchedule.calendar.on', {
          date: feed.createdOn ? formatDate(feed.createdOn) : '',
        })}
      </p>
      <div className="pw-schedule__feed-actions">
        <Button
          icon="calendar"
          label={t('mySchedule.calendar.newLink')}
          onClick={() => onAsk('newLink')}
        />
        <Button
          variant="stop"
          icon="close"
          label={t('mySchedule.calendar.turnOff')}
          onClick={() => onAsk('turnOff')}
        />
      </div>
    </>
  );
}

/** The link from newMyCalendarFeed, shown this once to open or copy. */
function ShownLink({ url }: { url: string }) {
  const { t } = useI18n();
  const [copied, setCopied] = useState(false);
  return (
    <div className="pw-schedule__feed">
      <Notice tone="info">{t('mySchedule.calendar.shownOnce')}</Notice>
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
          void navigator.clipboard?.writeText(url).then(() => setCopied(true))
        }
      />
      {copied && <p role="status">{t('mySchedule.calendar.copied')}</p>}
    </div>
  );
}
