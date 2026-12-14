import { useEffect, useRef, useState } from 'react';
import type {
  AssignmentResult,
  EligibilityReason,
  EligibilityResult,
  MyWaitlistPlace,
  OpenShiftView,
  PortalClient,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Card, CheckboxField, Heading, Notice } from '@/ui';
import {
  errorKey,
  formatShiftTime,
  isFull,
  isSignedOut,
  reasonActionKey,
  reasonKey,
  safeActionUrl,
} from './shiftList';

/** A person a group leader or household manager may sign up. */
export interface GroupMember {
  contactId: string;
  name: string;
}

export interface ShiftDetailsProps {
  client: PortalClient;
  shift: OpenShiftView;
  members: readonly GroupMember[];
  /** Called when an operation answers that the session is gone. */
  onSignedOut: () => void;
  /** Moves focus to Sign up once it shows (a shift opened from an email link). */
  focusSignUp?: boolean;
}

type Check =
  | { state: 'checking' }
  | { state: 'ready'; result: EligibilityResult | undefined }
  | { state: 'failed'; key: MessageKey };

type Outcome =
  | { state: 'none' }
  | { state: 'confirmed' }
  | { state: 'waitlisted'; place: MyWaitlistPlace | null; position: number }
  | { state: 'requested'; reasons: EligibilityReason[] };

function ReasonList({ reasons }: { reasons: readonly EligibilityReason[] }) {
  const { t } = useI18n();
  return (
    <ul className="pw-signup__reasons">
      {reasons.map((reason, index) => {
        const url = safeActionUrl(reason.actionUrl);
        return (
          <li key={`${reason.code}-${index}`}>
            {t(reasonKey(reason))}{' '}
            {url && <a href={url}>{t(reasonActionKey(reason))}</a>}
          </li>
        );
      })}
    </ul>
  );
}

/**
 * What happened to one member. A member who could not go comes back with no
 * booking and the reasons; one already booked keeps that booking's status.
 */
function groupResultKey(result: AssignmentResult): MessageKey {
  if (result.assignmentId == null || result.status === 'Cancelled') {
    return 'signUp.group.notDone';
  }
  if (result.status === 'Waitlisted') return 'signUp.group.waitlisted';
  if (result.status === 'Requested') return 'signUp.group.requested';
  return 'signUp.group.confirmed';
}

/** One open shift: its details, whether the person may take it, and the sign-up buttons. */
export function ShiftDetails({
  client,
  shift,
  members,
  onSignedOut,
  focusSignUp = false,
}: ShiftDetailsProps) {
  const { t, plural, locale } = useI18n();
  const [check, setCheck] = useState<Check>({ state: 'checking' });
  const [outcome, setOutcome] = useState<Outcome>({ state: 'none' });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<MessageKey | null>(null);
  const [picked, setPicked] = useState<ReadonlySet<string>>(new Set());
  const [groupError, setGroupError] = useState<MessageKey | null>(null);
  const [groupBusy, setGroupBusy] = useState(false);
  const [groupResults, setGroupResults] = useState<AssignmentResult[]>([]);
  const go = useRef<HTMLDivElement>(null);
  const focused = useRef(false);

  const fail = (caught: unknown): MessageKey => {
    if (isSignedOut(caught)) onSignedOut();
    return errorKey(caught);
  };

  useEffect(() => {
    let live = true;
    client.eligibility
      .checkMyEligibility({ shiftIds: [shift.shiftId] })
      .then(results => {
        if (!live) return;
        setCheck({
          state: 'ready',
          result:
            results.find(result => result.shiftId === shift.shiftId) ??
            results[0],
        });
      })
      .catch((caught: unknown) => {
        if (!live) return;
        if (isSignedOut(caught)) onSignedOut();
        setCheck({ state: 'failed', key: errorKey(caught) });
      });
    return () => {
      live = false;
    };
  }, [client, shift.shiftId, onSignedOut]);

  const signUp = async () => {
    setBusy(true);
    setError(null);
    try {
      const result = await client.assignment.claimShift({
        shiftId: shift.shiftId,
      });
      if (result.status === 'Waitlisted') {
        const place = await client.waitlist
          .getMyWaitlistPlace({ shiftId: shift.shiftId })
          .catch(() => null);
        setOutcome({
          state: 'waitlisted',
          place,
          position: place?.position ?? result.waitlistPosition ?? 0,
        });
      } else if (result.status === 'Requested') {
        setOutcome({ state: 'requested', reasons: result.reasons });
      } else {
        setOutcome({ state: 'confirmed' });
      }
    } catch (caught) {
      setError(fail(caught));
    } finally {
      setBusy(false);
    }
  };

  const signUpGroup = async () => {
    if (picked.size === 0) {
      setGroupError('signUp.group.pickOne');
      return;
    }
    setGroupBusy(true);
    setGroupError(null);
    try {
      setGroupResults(
        await client.assignment.claimShiftForMembers({
          shiftId: shift.shiftId,
          contactIds: [...picked],
        })
      );
    } catch (caught) {
      setGroupError(fail(caught));
    } finally {
      setGroupBusy(false);
    }
  };

  const toggle = (contactId: string, on: boolean) => {
    const next = new Set(picked);
    if (on) next.add(contactId);
    else next.delete(contactId);
    setPicked(next);
  };

  const when = formatShiftTime(shift.startsAt, shift.endsAt, locale);
  const where = shift.locationName ?? t('signUp.place.none');
  const reasons = check.state === 'ready' ? (check.result?.reasons ?? []) : [];
  const blocking = reasons.filter(
    reason => reason.blocking && reason.code !== 'CapacityFull'
  );
  const full = isFull(shift, reasons);
  const eligible = check.state === 'ready' && check.result?.eligible === true;
  const canAct =
    check.state === 'ready' &&
    outcome.state === 'none' &&
    blocking.length === 0 &&
    (eligible || full);
  const nameOf = (contactId: string) =>
    members.find(member => member.contactId === contactId)?.name ?? '';

  useEffect(() => {
    if (!focusSignUp || !canAct || focused.current) return;
    const button = go.current?.querySelector<HTMLElement>('button');
    if (!button) return;
    focused.current = true;
    button.focus();
    button.scrollIntoView?.({ block: 'center' });
  }, [focusSignUp, canAct]);

  return (
    <Card title={t('signUp.details.heading')} level={2} icon="calendar">
      <dl className="pw-signup__facts">
        <dt>{t('signUp.column.when')}</dt>
        <dd>{when}</dd>
        <dt>{t('signUp.column.where')}</dt>
        <dd>{where}</dd>
        <dt>{t('signUp.details.program')}</dt>
        <dd>{shift.programName}</dd>
        {shift.eventName && (
          <>
            <dt>{t('signUp.details.event')}</dt>
            <dd>{shift.eventName}</dd>
          </>
        )}
        <dt>{t('signUp.column.spots')}</dt>
        <dd>
          {shift.spotsLeft == null
            ? t('signUp.spots.noLimit')
            : plural('signUp.spotsLeft', shift.spotsLeft)}
        </dd>
      </dl>

      {check.state === 'checking' && (
        <Notice tone="info" role="status">
          {t('signUp.details.checking')}
        </Notice>
      )}
      {check.state === 'failed' && (
        <Notice tone="danger" role="alert">
          {t(check.key)}
        </Notice>
      )}
      {check.state === 'ready' &&
        outcome.state === 'none' &&
        blocking.length > 0 && (
          <Notice tone="warning" title={t('signUp.details.blocked')}>
            <ReasonList reasons={blocking} />
          </Notice>
        )}
      {canAct && full && (
        <Notice tone="info">{t('signUp.details.full')}</Notice>
      )}

      {error && (
        <Notice tone="danger" role="alert">
          {t(error)}
        </Notice>
      )}

      {outcome.state === 'confirmed' && (
        <Notice tone="success" role="status" title={t('signUp.done.title')}>
          <p>{when}</p>
          <p>{where}</p>
          <p>{t('signUp.done.email')}</p>
        </Notice>
      )}
      {outcome.state === 'waitlisted' && (
        <Notice tone="info" role="status" title={t('signUp.waitlist.title')}>
          <p>{t('signUp.waitlist.place', { position: outcome.position })}</p>
          {outcome.place && (
            <p>{plural('signUp.waitlist.ahead', outcome.place.aheadOfYou)}</p>
          )}
        </Notice>
      )}
      {outcome.state === 'requested' && (
        <Notice tone="info" role="status" title={t('signUp.requested')}>
          {outcome.reasons.length > 0 && (
            <ReasonList reasons={outcome.reasons} />
          )}
        </Notice>
      )}

      {canAct && (
        <div ref={go} className="pw-signup__go">
          <Button
            variant="go"
            icon={full ? 'people' : 'check'}
            label={t(
              full ? 'signUp.action.joinWaitlist' : 'signUp.action.signUp'
            )}
            busy={busy}
            busyLabel={t(
              full ? 'signUp.action.joining' : 'signUp.action.signingUp'
            )}
            onClick={() => void signUp()}
          />
        </div>
      )}

      {canAct && members.length > 0 && (
        <section className="pw-signup__group">
          <Heading level={3}>{t('signUp.group.title')}</Heading>
          <p>{t('signUp.group.hint')}</p>
          {members.map(member => (
            <CheckboxField
              key={member.contactId}
              name={`member-${member.contactId}`}
              label={member.name}
              checked={picked.has(member.contactId)}
              onChange={on => toggle(member.contactId, on)}
            />
          ))}
          {groupError && (
            <Notice tone="danger" role="alert">
              {t(groupError)}
            </Notice>
          )}
          <Button
            icon="people"
            label={t('signUp.group.action')}
            busy={groupBusy}
            busyLabel={t('signUp.group.working')}
            onClick={() => void signUpGroup()}
          />
        </section>
      )}
      {groupResults.length > 0 && (
        <Notice tone="info" role="status" title={t('signUp.group.results')}>
          <ul>
            {groupResults.map(result => (
              <li key={result.contactId}>
                {t(groupResultKey(result), { name: nameOf(result.contactId) })}
                {result.assignmentId == null && result.reasons.length > 0 && (
                  <ReasonList reasons={result.reasons} />
                )}
              </li>
            ))}
          </ul>
        </Notice>
      )}
    </Card>
  );
}
