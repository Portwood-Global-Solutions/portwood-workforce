import { useCallback, useEffect, useMemo, useState } from 'react';
import type {
  AssignmentRating,
  AssignmentView,
  ConsoleClient,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Notice,
  Page,
  SelectField,
  StatusBadge,
  Table,
  VisuallyHidden,
  type SelectOption,
  type TableColumn,
} from '@/ui';
import {
  CANCELLABLE,
  clock,
  errorKey,
  RATEABLE,
  ROSTER_PAGE_SIZE,
  sortRoster,
  STATUS_TONES,
  STATUS_WORDS,
} from './roster';
import { AddPeopleDialog, CancelPeopleDialog } from './RosterDialogs';
import './shift-roster.css';

/** The answer for one request; a request with no answer yet shows as loading. */
type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed'; request: string; messageKey: MessageKey }
  | { kind: 'ready'; request: string; rows: AssignmentView[] };

type Open = 'add' | 'cancel' | null;

export interface ShiftRosterScreenProps {
  client: ConsoleClient;
  /** The shift to show, from the address (#/shifts/roster?shift=<Id>). */
  shiftId: string | null;
}

/** Who is on one shift (listShiftRoster), with add, cancel, and rate. */
export function ShiftRosterScreen({ client, shiftId }: ShiftRosterScreenProps) {
  const i18n = useI18n();
  const { t } = i18n;
  if (!shiftId) {
    return (
      <Page title={t('shiftRoster.title')} intro={t('shiftRoster.intro')}>
        <Notice tone="info">
          <p>{t('shiftRoster.noShift')}</p>
        </Notice>
        <ButtonLink
          to="/calendar"
          icon="calendar"
          label={t('shiftRoster.toCalendar')}
        />
      </Page>
    );
  }
  return <Roster client={client} shiftId={shiftId} />;
}

function Roster({
  client,
  shiftId,
}: {
  client: ConsoleClient;
  shiftId: string;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const [answer, setAnswer] = useState<Loaded>({ kind: 'loading' });
  const [version, setVersion] = useState(0);
  const [page, setPage] = useState(0);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [ratings, setRatings] = useState<Map<string, number>>(new Map());
  const [open, setOpen] = useState<Open>(null);
  const [done, setDone] = useState<string | null>(null);
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [saving, setSaving] = useState(false);

  const request = `${shiftId}#${version}`;
  useEffect(() => {
    let active = true;
    client.assignment
      .listShiftRoster({ shiftId })
      .then(rows => {
        if (active)
          setAnswer({ kind: 'ready', request, rows: sortRoster(rows) });
      })
      .catch((error: unknown) => {
        if (active) {
          setAnswer({ kind: 'failed', request, messageKey: errorKey(error) });
        }
      });
    return () => {
      active = false;
    };
  }, [client, shiftId, request]);
  const loaded: Loaded =
    answer.kind !== 'loading' && answer.request === request
      ? answer
      : { kind: 'loading' };

  const finished = useCallback((message: string) => {
    setOpen(null);
    setPicked(new Set());
    setFailure(null);
    setDone(message);
    setVersion(v => v + 1);
  }, []);

  const saveRatings = async () => {
    if (saving) return;
    const lines: AssignmentRating[] = [...ratings].map(
      ([assignmentId, rating]) => ({ assignmentId, rating })
    );
    setSaving(true);
    setFailure(null);
    try {
      const results = await client.assignment.rateAssignments({
        ratings: lines,
      });
      const saved = results.filter(result => result.success).length;
      const missed = results.length - saved;
      setRatings(new Map());
      finished(
        missed > 0
          ? `${i18n.plural('shiftRoster.rate.done', saved)} ${i18n.plural('shiftRoster.rate.failed', missed)}`
          : i18n.plural('shiftRoster.rate.done', saved)
      );
    } catch (error) {
      setFailure(errorKey(error));
    } finally {
      setSaving(false);
    }
  };

  const rows = loaded.kind === 'ready' ? loaded.rows : [];
  const pages = Math.max(1, Math.ceil(rows.length / ROSTER_PAGE_SIZE));
  const shown = rows.slice(
    page * ROSTER_PAGE_SIZE,
    (page + 1) * ROSTER_PAGE_SIZE
  );
  const first = rows[0];
  const waiting = rows.filter(row => row.status === 'Waitlisted').length;

  const stars = useMemo<SelectOption[]>(
    () => [
      { value: '', label: t('shiftRoster.rating.none') },
      ...[1, 2, 3, 4, 5].map(count => ({
        value: String(count),
        label: i18n.plural('shiftRoster.rating.stars', count),
      })),
    ],
    [i18n, t]
  );

  const columns = useMemo<TableColumn<AssignmentView>[]>(
    () => [
      {
        id: 'pick',
        header: t('shiftRoster.column.pick'),
        cell: row =>
          CANCELLABLE.includes(row.status) ? (
            <label>
              <input
                type="checkbox"
                checked={picked.has(row.assignmentId)}
                onChange={event =>
                  setPicked(current => {
                    const next = new Set(current);
                    if (event.target.checked) next.add(row.assignmentId);
                    else next.delete(row.assignmentId);
                    return next;
                  })
                }
              />
              <VisuallyHidden>
                {t('shiftRoster.row.pick', { person: row.contactName })}
              </VisuallyHidden>
            </label>
          ) : null,
      },
      {
        id: 'person',
        header: t('shiftRoster.column.person'),
        rowHeader: true,
        cell: row => (
          <span className="pw-roster__person">
            {row.contactName}
            {row.firstShift && (
              <StatusBadge
                tone="info"
                label={t('shiftRoster.row.firstShift')}
              />
            )}
          </span>
        ),
      },
      {
        id: 'status',
        header: t('shiftRoster.column.status'),
        cell: row => (
          <StatusBadge
            tone={STATUS_TONES[row.status]}
            label={t(STATUS_WORDS[row.status])}
          />
        ),
      },
      {
        id: 'rating',
        header: t('shiftRoster.column.rating'),
        cell: row =>
          RATEABLE.includes(row.status) ? (
            <SelectField
              name={`rating-${row.assignmentId}`}
              label={t('shiftRoster.row.rate', { person: row.contactName })}
              labelHidden
              value={String(ratings.get(row.assignmentId) ?? '')}
              options={stars}
              onChange={value =>
                setRatings(current => {
                  const next = new Map(current);
                  if (value) next.set(row.assignmentId, Number(value));
                  else next.delete(row.assignmentId);
                  return next;
                })
              }
            />
          ) : null,
      },
    ],
    [t, picked, ratings, stars]
  );

  return (
    <Page
      title={t('shiftRoster.title')}
      intro={t('shiftRoster.intro')}
      actions={
        <Button
          variant="go"
          icon="add"
          label={t('shiftRoster.action.add')}
          onClick={() => setOpen('add')}
        />
      }
    >
      {first && (
        <p>
          {t('shiftRoster.shift.when', {
            shift: first.shiftName,
            day: i18n.formatDate(new Date(first.startsAt), 'full'),
            time: i18n.formatTimeRange(
              clock(first.startsAt),
              clock(first.endsAt)
            ),
          })}
          {first.locationName && (
            <>
              <br />
              {t('shiftRoster.shift.where', { place: first.locationName })}
            </>
          )}
        </p>
      )}
      {waiting > 0 && (
        <ButtonLink
          to={`/shifts/waitlist?shift=${encodeURIComponent(shiftId)}`}
          icon="next"
          iconPosition="end"
          label={i18n.plural('shiftRoster.toWaitlist', waiting)}
        />
      )}
      {done && (
        <Notice tone="success" role="status">
          <p>{done}</p>
        </Notice>
      )}
      {failure && (
        <Notice tone="danger" role="alert">
          <p>{t(failure)}</p>
        </Notice>
      )}
      {(picked.size > 0 || ratings.size > 0) && (
        <div className="pw-roster__bar" role="group">
          {picked.size > 0 && (
            <>
              <span>{i18n.plural('shiftRoster.picked', picked.size)}</span>
              <Button
                variant="stop"
                icon="stop"
                label={t('shiftRoster.action.cancel')}
                onClick={() => setOpen('cancel')}
              />
            </>
          )}
          {ratings.size > 0 && (
            <Button
              icon="check"
              label={t('shiftRoster.action.saveRatings')}
              busy={saving}
              onClick={() => void saveRatings()}
            />
          )}
        </div>
      )}
      <Table
        caption={t('shiftRoster.caption')}
        columns={columns}
        rows={shown}
        rowKey={row => row.assignmentId}
        state={
          loaded.kind === 'loading'
            ? 'loading'
            : loaded.kind === 'failed'
              ? 'error'
              : 'ready'
        }
        errorMessage={
          loaded.kind === 'failed' ? t(loaded.messageKey) : undefined
        }
        onRetry={() => setVersion(v => v + 1)}
        emptyMessage={t('shiftRoster.empty')}
      />
      {pages > 1 && (
        <nav
          className="pw-roster__bar"
          aria-label={t('shiftRoster.page', { page: page + 1, pages })}
        >
          <Button
            icon="back"
            label={t('shiftRoster.page.previous')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span>{t('shiftRoster.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('shiftRoster.page.next')}
            disabled={page + 1 >= pages}
            onClick={() => setPage(p => p + 1)}
          />
        </nav>
      )}
      {open === 'add' && (
        <AddPeopleDialog
          client={client}
          shiftId={shiftId}
          onClose={() => setOpen(null)}
          onDone={finished}
        />
      )}
      {open === 'cancel' && (
        <CancelPeopleDialog
          client={client}
          assignmentIds={[...picked]}
          onClose={() => setOpen(null)}
          onDone={finished}
        />
      )}
    </Page>
  );
}
