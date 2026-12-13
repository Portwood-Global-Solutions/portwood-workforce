import { useCallback, useEffect, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { usePortalClient, useSessionStore } from '@/api/ApiProvider';
import type { PortalClient, ShiftView } from '@/api/generated';
import { SIGN_IN_PATH, useSession } from '@/portal/session';
import { useI18n } from '@/i18n';
import { Button, Heading, Notice, Page } from '@/ui';
import { DAYS_AHEAD, cleanId, isoDay, labelOf, messageFor } from './leadDayOf';
import { ShiftDay } from './ShiftDay';
import './leadDayOf.css';

export interface LeadDayOfProps {
  /** The generated portal client, on the mock or the fetch transport. */
  client: PortalClient;
  /** True when the portal holds a session for this tab. */
  signedIn: boolean;
  /** The shift from {{site}}/#/lead/today?shift=<id>, if any. */
  shiftId?: string | null;
  /** Today, in the person's own time. Left out: now. */
  today?: Date;
  /** Goes to the Sign in page. */
  onSignIn: () => void;
  /** Opens a shift's roster, or the list again with null. */
  onPickShift: (shiftId: string | null) => void;
}

/** The page's own props; each one left out comes from the portal around it. */
export type LeadDayOfScreenProps = Partial<LeadDayOfProps>;

/** {{site}}/#/lead/today in the portal: its client, this tab's session, and ?shift=. */
export function LeadDayOfScreen(overrides: LeadDayOfScreenProps) {
  const portalClient = usePortalClient();
  const session = useSession(useSessionStore());
  const navigate = useNavigate();
  const [search] = useSearchParams();
  const goToSignIn = useCallback(
    () => void navigate(SIGN_IN_PATH, { replace: true }),
    [navigate]
  );
  const pickShift = useCallback(
    (shiftId: string | null) =>
      void navigate(
        shiftId
          ? `/lead/today?shift=${encodeURIComponent(shiftId)}`
          : '/lead/today'
      ),
    [navigate]
  );
  return (
    <LeadDayOf
      {...overrides}
      client={overrides.client ?? portalClient}
      signedIn={overrides.signedIn ?? session !== null}
      shiftId={overrides.shiftId ?? search.get('shift')}
      onSignIn={overrides.onSignIn ?? goToSignIn}
      onPickShift={overrides.onPickShift ?? pickShift}
    />
  );
}

/** The lead's day: the shifts they lead, then one shift's roster and tools. */
export function LeadDayOf({
  client,
  signedIn,
  shiftId,
  today,
  onSignIn,
  onPickShift,
}: LeadDayOfProps) {
  const { t } = useI18n();
  const shift = cleanId(shiftId);

  // With no session, go to Sign in and call nothing.
  useEffect(() => {
    if (!signedIn) onSignIn();
  }, [signedIn, onSignIn]);
  if (!signedIn) return null;

  return (
    <Page title={t('leadDayOf.title')} intro={t('leadDayOf.intro')}>
      <div className="pw-lead-day">
        {shift ? (
          <>
            <Button
              label={t('leadDayOf.back')}
              icon="back"
              variant="plain"
              onClick={() => onPickShift(null)}
            />
            <ShiftDay
              client={client}
              shiftId={shift}
              today={today ?? new Date()}
            />
          </>
        ) : (
          <LedShifts
            client={client}
            today={today ?? new Date()}
            onPickShift={onPickShift}
          />
        )}
      </div>
    </Page>
  );
}

/** The shifts the lead leads in the next 7 days, soonest first. */
function LedShifts({
  client,
  today,
  onPickShift,
}: {
  client: PortalClient;
  today: Date;
  onPickShift: (shiftId: string) => void;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const fromDate = isoDay(today);
  const toDate = isoDay(today, DAYS_AHEAD - 1);
  const [shifts, setShifts] = useState<ShiftView[] | null>(null);
  const [failed, setFailed] = useState<string | null>(null);

  useEffect(() => {
    let live = true;
    client.assignment.listMyLedShifts({ fromDate, toDate }).then(
      answer => {
        if (live)
          setShifts(
            [...answer].sort((a, b) => a.startsAt.localeCompare(b.startsAt))
          );
      },
      (error: unknown) => {
        if (live) setFailed(labelOf(error));
      }
    );
    return () => {
      live = false;
    };
  }, [client, fromDate, toDate]);

  if (failed) {
    return (
      <Notice tone="danger" role="alert">
        {t(messageFor(failed))}
      </Notice>
    );
  }
  if (!shifts) {
    return (
      <Notice tone="info" role="status">
        {t('leadDayOf.loading')}
      </Notice>
    );
  }
  return (
    <section aria-labelledby="pw-lead-shifts">
      <Heading level={2} id="pw-lead-shifts">
        {t('leadDayOf.shifts.caption')}
      </Heading>
      {shifts.length === 0 ? (
        <p>{t('leadDayOf.shifts.none')}</p>
      ) : (
        <ul className="pw-lead-day__shifts">
          {shifts.map(shift => (
            <li key={shift.shiftId}>
              <Button
                label={t('leadDayOf.shifts.open', { shift: shift.roleName })}
                icon="next"
                iconPosition="end"
                variant="plain"
                onClick={() => onPickShift(shift.shiftId)}
              />
              <span>
                {t('leadDayOf.shifts.when', {
                  day: i18n.formatDate(shift.startsAt),
                  time: i18n.formatTimeRange(shift.startsAt, shift.endsAt),
                })}
              </span>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
