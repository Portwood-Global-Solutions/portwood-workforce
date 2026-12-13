// The portal Events pages' rules (card EVT-006): sorting, words for a
// refusal, and the bookings they send.
import {
  PwApiError,
  type PublicEventView,
  type RegistrationRequest,
  type RegistrationStatus,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';

export const EVENTS_PATH = '/events';
export const TICKETS_PATH = '/events/tickets';
export const EVENTS_PAGE_SIZE = 25;
/** What registerPublic answers for every email, known or not. */
export const CHECK_EMAIL_KEY: MessageKey = 'events.register.checkEmail';
const NOT_AUTHORIZED = 'PW_Error_Not_Authorized';

/** The page of one event. */
export function eventPath(eventId: string): string {
  return `${EVENTS_PATH}/${encodeURIComponent(eventId)}`;
}

/** The time of day of an ISO date-time, as HH:mm in the browser's time zone. */
export function clock(iso: string): string {
  const at = new Date(iso);
  const hours = String(at.getHours()).padStart(2, '0');
  const minutes = String(at.getMinutes()).padStart(2, '0');
  return `${hours}:${minutes}`;
}

/** Events by start time, soonest first unless latestFirst. */
export function sortEvents(
  events: PublicEventView[],
  latestFirst: boolean
): PublicEventView[] {
  return [...events].sort((a, b) => {
    const order = a.startsAt.localeCompare(b.startsAt);
    return latestFirst ? -order : order;
  });
}

/** True when the org refused because the session is missing or expired. */
export function isSignedOut(error: unknown): boolean {
  return error instanceof PwApiError && error.labelKey === NOT_AUTHORIZED;
}

/** The catalog key for a failed call: the error's label, else "something went wrong". */
export function refusalKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? 'shared.error.unexpected';
  }
  return 'shared.error.unexpected';
}

/** The words and tone of each registration status. Every badge has an icon too. */
export const STATUS: Record<
  RegistrationStatus,
  { key: MessageKey; tone: StatusTone }
> = {
  Registered: { key: 'portalEvents.status.registered', tone: 'success' },
  Waitlisted: { key: 'portalEvents.status.waitlisted', tone: 'warning' },
  Cancelled: { key: 'portalEvents.status.cancelled', tone: 'danger' },
  Attended: { key: 'portalEvents.status.attended', tone: 'info' },
  'No Show': { key: 'portalEvents.status.noShow', tone: 'info' },
};

/** Whether a ticket can still be cancelled. */
export function canCancel(status: RegistrationStatus): boolean {
  return status === 'Registered' || status === 'Waitlisted';
}

/** The answers on the sign-up form. */
export interface SignUpAnswers {
  firstName: string;
  lastName: string;
  email: string;
  ticketTypeId: string;
}

export type SignUpField = keyof SignUpAnswers;

/** The answers still blank. A signed-in person is asked only for a ticket. */
export function missingAnswers(
  answers: SignUpAnswers,
  signedIn: boolean
): SignUpField[] {
  const required: SignUpField[] = signedIn
    ? ['ticketTypeId']
    : ['firstName', 'lastName', 'email', 'ticketTypeId'];
  return required.filter(field => !answers[field].trim());
}

/** The ticket picked for you: the only one, else none. */
export function defaultTicket(event: PublicEventView): string {
  return event.ticketTypes.length === 1
    ? (event.ticketTypes[0]?.ticketTypeId ?? '')
    : '';
}

/** One booking for one adult. Signed-in bookings send no email; the org knows the person. */
export function signUpRequest(
  event: PublicEventView,
  answers: SignUpAnswers,
  signedIn: boolean
): RegistrationRequest {
  const firstName = answers.firstName.trim();
  const lastName = answers.lastName.trim();
  return {
    eventId: event.eventId,
    attendees: [
      {
        firstName,
        lastName,
        ticketTypeId: answers.ticketTypeId,
        minor: false,
        sessionIds: [],
      },
    ],
    answers: [],
    email: signedIn ? null : answers.email.trim(),
    firstName: signedIn ? null : firstName,
    lastName: signedIn ? null : lastName,
    joinWaitlist: event.spotsLeft === 0,
  };
}
