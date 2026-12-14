import { useEffect, useState } from 'react';
import {
  PwApiError,
  type ConsoleClient,
  type ShiftPatternDraft,
  type ShiftPreview,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Icon, Notice } from '@/ui';
import './schedule.css';

export const PREVIEW_PAGE_SIZE = 10;

/** A date-time as HH:MM on this computer's clock. */
function clock(value: string): string {
  const at = new Date(value);
  const two = (n: number) => String(n).padStart(2, '0');
  return `${two(at.getHours())}:${two(at.getMinutes())}`;
}

type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed'; messageKey: MessageKey }
  | { kind: 'ready'; shifts: ShiftPreview[] };

/** The shifts a schedule would make, in date order, ten at a time; skipped dates say why. */
export function SchedulePreview({
  client,
  draft,
}: {
  client: ConsoleClient;
  draft: ShiftPatternDraft;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const [loaded, setLoaded] = useState<Loaded>({ kind: 'loading' });
  const [page, setPage] = useState(0);
  const key = JSON.stringify(draft);

  useEffect(() => {
    let active = true;
    client.shiftGeneration
      .previewPattern({ draft: JSON.parse(key) as ShiftPatternDraft })
      .then(shifts => {
        if (!active) return;
        const sorted = [...shifts].sort((a, b) =>
          a.startsAt.localeCompare(b.startsAt)
        );
        setLoaded({ kind: 'ready', shifts: sorted });
      })
      .catch((error: unknown) => {
        if (!active) return;
        const messageKey =
          (error instanceof PwApiError && keyByCustomLabel[error.labelKey]) ||
          'common.error.generic';
        setLoaded({ kind: 'failed', messageKey });
      });
    return () => {
      active = false;
    };
  }, [client, key]);

  if (loaded.kind === 'loading') {
    return (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('schedules.preview.loading')}
      </p>
    );
  }
  if (loaded.kind === 'failed') {
    return (
      <div role="alert">
        <Notice tone="danger" title={t(loaded.messageKey)} />
      </div>
    );
  }

  const { shifts } = loaded;
  const made = shifts.filter(s => !s.skipped).length;
  const pages = Math.max(1, Math.ceil(shifts.length / PREVIEW_PAGE_SIZE));
  const shown = shifts.slice(
    page * PREVIEW_PAGE_SIZE,
    (page + 1) * PREVIEW_PAGE_SIZE
  );
  return (
    <div className="pw-schedule-preview">
      <p>{i18n.plural('schedules.preview.count', made)}</p>
      <ul
        aria-label={t('schedules.preview.title')}
        className="pw-schedule-preview__list"
      >
        {shown.map(shift => (
          <li key={shift.startsAt} data-skipped={shift.skipped || undefined}>
            <Icon name={shift.skipped ? 'warning' : 'calendar'} size="sm" />
            <span>
              {t('schedules.preview.when', {
                date: i18n.formatDate(new Date(shift.startsAt), 'full'),
                time: i18n.formatTimeRange(
                  clock(shift.startsAt),
                  clock(shift.endsAt)
                ),
              })}
            </span>
            {shift.skipped && (
              <strong>
                {shift.skipReason
                  ? t('schedules.preview.skipped', { reason: shift.skipReason })
                  : t('schedules.preview.skippedNoReason')}
              </strong>
            )}
          </li>
        ))}
      </ul>
      {pages > 1 && (
        <div className="pw-schedule-preview__pages">
          <Button
            icon="back"
            label={t('schedules.preview.earlier')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span role="status">
            {t('schedules.preview.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('schedules.preview.later')}
            disabled={page >= pages - 1}
            onClick={() => setPage(p => p + 1)}
          />
        </div>
      )}
    </div>
  );
}
