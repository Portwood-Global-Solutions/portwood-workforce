import { useCallback, useEffect, useMemo, useState } from 'react';
import type { ConsoleClient, ShiftView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  HowItWorks,
  LinkButton,
  Notice,
  Page,
  StatusBadge,
  Table,
  VisuallyHidden,
  type TableColumn,
} from '@/ui';
import {
  addDays,
  CALENDAR_PAGE_SIZE,
  clock,
  errorKey,
  sortShifts,
  STATUS_TONES,
  STATUS_WORDS,
  weekRange,
  weekStart,
} from './calendarWeek';
import {
  AddShiftDialog,
  CancelShiftsDialog,
  CopyShiftsDialog,
  EditShiftDialog,
} from './ShiftDialogs';
import './calendar.css';

/** The answer for one request; a request with no answer yet shows as loading. */
type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed'; request: string; messageKey: MessageKey }
  | { kind: 'ready'; request: string; shifts: ShiftView[] };

type Open =
  | { kind: 'add' }
  | { kind: 'edit'; shift: ShiftView }
  | { kind: 'copy' }
  | { kind: 'cancel' }
  | null;

export interface CalendarScreenProps {
  client: ConsoleClient;
  /** Today, for the first week shown. Tests pass a fixed day. */
  today?: () => Date;
}

/** One week of shifts (listCalendar), with add, change, copy, and cancel. */
export function CalendarScreen({
  client,
  today = () => new Date(),
}: CalendarScreenProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const [start, setStart] = useState(() => weekStart(today()));
  const [answer, setAnswer] = useState<Loaded>({ kind: 'loading' });
  const [version, setVersion] = useState(0);
  const [page, setPage] = useState(0);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [open, setOpen] = useState<Open>(null);
  const [done, setDone] = useState<string | null>(null);

  const request = `${start.toISOString()}#${version}`;
  useEffect(() => {
    let active = true;
    client.shiftGeneration
      .listCalendar({
        query: { range: weekRange(start), programIds: [], locationIds: [] },
      })
      .then(shifts => {
        if (active) {
          setAnswer({ kind: 'ready', request, shifts: sortShifts(shifts) });
        }
      })
      .catch((error: unknown) => {
        if (active) {
          setAnswer({ kind: 'failed', request, messageKey: errorKey(error) });
        }
      });
    return () => {
      active = false;
    };
  }, [client, start, request]);
  const loaded: Loaded =
    answer.kind !== 'loading' && answer.request === request
      ? answer
      : { kind: 'loading' };

  const showWeek = (next: Date) => {
    setStart(next);
    setPage(0);
    setPicked(new Set());
    setDone(null);
  };

  const finished = useCallback((message: string) => {
    setOpen(null);
    setPicked(new Set());
    setDone(message);
    setVersion(v => v + 1);
  }, []);

  const shifts = loaded.kind === 'ready' ? loaded.shifts : [];
  const pages = Math.max(1, Math.ceil(shifts.length / CALENDAR_PAGE_SIZE));
  const rows = shifts.slice(
    page * CALENDAR_PAGE_SIZE,
    (page + 1) * CALENDAR_PAGE_SIZE
  );
  const when = useCallback(
    (shift: ShiftView) =>
      t('calendar.row.when', {
        day: i18n.formatDate(new Date(shift.startsAt), 'full'),
        time: i18n.formatTimeRange(clock(shift.startsAt), clock(shift.endsAt)),
      }),
    [i18n, t]
  );

  const columns = useMemo<TableColumn<ShiftView>[]>(
    () => [
      {
        id: 'pick',
        header: t('calendar.column.pick'),
        cell: shift => (
          <label>
            <input
              type="checkbox"
              checked={picked.has(shift.shiftId)}
              disabled={shift.status === 'Cancelled'}
              onChange={event =>
                setPicked(current => {
                  const next = new Set(current);
                  if (event.target.checked) next.add(shift.shiftId);
                  else next.delete(shift.shiftId);
                  return next;
                })
              }
            />
            <VisuallyHidden>
              {t('calendar.row.pick', {
                shift: shift.roleName,
                when: when(shift),
              })}
            </VisuallyHidden>
          </label>
        ),
      },
      {
        id: 'shift',
        header: t('calendar.column.shift'),
        rowHeader: true,
        cell: shift =>
          t('calendar.row.shift', {
            role: shift.roleName,
            program: shift.programName,
          }),
      },
      { id: 'when', header: t('calendar.column.when'), cell: when },
      {
        id: 'where',
        header: t('calendar.column.where'),
        cell: shift => shift.locationName ?? '',
      },
      {
        id: 'filled',
        header: t('calendar.column.filled'),
        align: 'end',
        cell: shift =>
          t('calendar.row.filled', {
            filled: shift.filled,
            capacity: shift.capacity,
          }),
      },
      {
        id: 'status',
        header: t('calendar.column.status'),
        cell: shift => (
          <StatusBadge
            tone={STATUS_TONES[shift.status]}
            label={t(STATUS_WORDS[shift.status])}
          />
        ),
      },
      {
        id: 'edit',
        header: t('calendar.row.edit'),
        cell: shift =>
          shift.status === 'Cancelled' ? null : (
            <LinkButton
              icon="next"
              label={t('calendar.row.edit')}
              aria-label={t('calendar.row.editLabel', {
                shift: shift.roleName,
                when: when(shift),
              })}
              onClick={() => setOpen({ kind: 'edit', shift })}
            />
          ),
      },
    ],
    [t, when, picked]
  );

  const pickedIds = [...picked];
  return (
    <Page
      title={t('calendar.title')}
      eyebrow={t('console.menu.section.shifts')}
      icon="calendar"
      intro={t('calendar.intro')}
      actions={
        <Button
          variant="go"
          icon="add"
          label={t('calendar.action.add')}
          onClick={() => setOpen({ kind: 'add' })}
        />
      }
    >
      <HowItWorks
        title={t('calendar.how.title')}
        steps={[
          t('calendar.how.week'),
          t('calendar.how.change'),
          t('calendar.how.pick'),
        ]}
      />
      <div
        className="pw-calendar__bar"
        role="group"
        aria-label={t('calendar.week.caption', {
          start: i18n.formatDate(start),
          end: i18n.formatDate(addDays(start, 6)),
        })}
      >
        <Button
          icon="back"
          label={t('calendar.week.previous')}
          onClick={() => showWeek(addDays(start, -7))}
        />
        <Button
          icon="calendar"
          label={t('calendar.week.today')}
          onClick={() => showWeek(weekStart(today()))}
        />
        <Button
          icon="next"
          iconPosition="end"
          label={t('calendar.week.next')}
          onClick={() => showWeek(addDays(start, 7))}
        />
      </div>
      {done && (
        <Notice tone="success" role="status">
          <p>{done}</p>
        </Notice>
      )}
      {pickedIds.length > 0 && (
        <div
          className="pw-calendar__bar"
          role="group"
          aria-label={i18n.plural('calendar.picked', pickedIds.length)}
        >
          <span>{i18n.plural('calendar.picked', pickedIds.length)}</span>
          <Button
            icon="share"
            label={t('calendar.action.copy')}
            onClick={() => setOpen({ kind: 'copy' })}
          />
          <Button
            variant="stop"
            icon="stop"
            label={t('calendar.action.cancel')}
            onClick={() => setOpen({ kind: 'cancel' })}
          />
        </div>
      )}
      <Table
        caption={t('calendar.week.caption', {
          start: i18n.formatDate(start),
          end: i18n.formatDate(addDays(start, 6)),
        })}
        columns={columns}
        rows={rows}
        rowKey={shift => shift.shiftId}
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
        emptyMessage={t('calendar.empty')}
        emptyAction={
          <div className="pw-calendar__empty">
            <p>{t('calendar.empty.next')}</p>
            <div className="pw-calendar__bar">
              <Button
                icon="add"
                label={t('calendar.action.add')}
                onClick={() => setOpen({ kind: 'add' })}
              />
              <ButtonLink
                to="/schedules/new"
                icon="repeat"
                label={t('calendar.empty.schedule')}
              />
            </div>
          </div>
        }
      />
      {pages > 1 && (
        <nav
          className="pw-calendar__bar"
          aria-label={t('calendar.page', { page: page + 1, pages })}
        >
          <Button
            icon="back"
            label={t('calendar.page.previous')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span>{t('calendar.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('calendar.page.next')}
            disabled={page + 1 >= pages}
            onClick={() => setPage(p => p + 1)}
          />
        </nav>
      )}
      {open?.kind === 'add' && (
        <AddShiftDialog
          client={client}
          day={start}
          onClose={() => setOpen(null)}
          onDone={finished}
        />
      )}
      {open?.kind === 'edit' && (
        <EditShiftDialog
          client={client}
          shift={open.shift}
          onClose={() => setOpen(null)}
          onDone={finished}
        />
      )}
      {open?.kind === 'copy' && (
        <CopyShiftsDialog
          client={client}
          shiftIds={pickedIds}
          onClose={() => setOpen(null)}
          onDone={finished}
        />
      )}
      {open?.kind === 'cancel' && (
        <CancelShiftsDialog
          client={client}
          shiftIds={pickedIds}
          onClose={() => setOpen(null)}
          onDone={finished}
        />
      )}
    </Page>
  );
}
