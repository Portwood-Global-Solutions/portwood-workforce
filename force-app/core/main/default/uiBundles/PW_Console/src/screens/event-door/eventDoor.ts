// The Door screen's rules (card EVT-005): which events show, what a scan
// answer says, and the walk-up booking it sends.
import type {
  EventView,
  RegistrationRequest,
  ScanResult,
} from '@/api/generated';
import type { MessageKey, Translator } from '@/i18n';
import type { StatusTone } from '@/ui';

/** The Door screen's hash route; `?event=<id>` opens one event's door. */
export const DOOR_ROUTE = '/events/door';
export const DOOR_PAGE_SIZE = 25;
/** The longest ticket code the service takes. */
export const TICKET_CODE_MAX = 64;

/** A ticket a walk-up can get. */
export interface TicketChoice {
  ticketTypeId: string;
  name: string;
}

/**
 * Finds the tickets of an event. The contract gives staff no read of an
 * event's Ticket Types yet, so the route's loader finds none and the walk-up
 * box says so; tests and a later contract hand in a real one.
 */
export type TicketLoader = (eventId: string) => Promise<TicketChoice[]>;

export const noTickets: TicketLoader = () => Promise.resolve([]);

/** A day as YYYY-MM-DD in the browser's time zone. */
export function isoDay(day: Date): string {
  const month = String(day.getMonth() + 1).padStart(2, '0');
  const date = String(day.getDate()).padStart(2, '0');
  return `${day.getFullYear()}-${month}-${date}`;
}

/** The time of day of an ISO date-time, as HH:mm in the browser's time zone. */
export function clock(iso: string): string {
  const at = new Date(iso);
  const hours = String(at.getHours()).padStart(2, '0');
  const minutes = String(at.getMinutes()).padStart(2, '0');
  return `${hours}:${minutes}`;
}

/** Events sorted by start time, soonest first unless latestFirst. */
export function sortEvents(
  events: EventView[],
  latestFirst: boolean
): EventView[] {
  return [...events].sort((a, b) => {
    const order = a.startsAt.localeCompare(b.startsAt);
    return latestFirst ? -order : order;
  });
}

/** What the scan box shows for an answer. */
export interface ScanMessage {
  tone: StatusTone;
  text: string;
}

const OTHER_OUTCOMES: Record<
  Exclude<ScanResult['outcome'], 'Admitted' | 'AlreadyAdmitted'>,
  MessageKey
> = {
  WrongEvent: 'eventDoor.scan.wrongEvent',
  Cancelled: 'eventDoor.scan.cancelled',
  NotFound: 'eventDoor.scan.notFound',
};

/** The words and tone for a scan answer. Every tone has an icon, so color is never the only sign. */
export function scanMessage(
  result: ScanResult,
  i18n: Pick<Translator, 't' | 'plural'>
): ScanMessage {
  const name = result.partyName ?? '';
  if (result.outcome === 'Admitted') {
    return {
      tone: 'success',
      text: i18n.plural('eventDoor.scan.admitted', result.partySize ?? 1, {
        name,
      }),
    };
  }
  if (result.outcome === 'AlreadyAdmitted') {
    return {
      tone: 'warning',
      text: name
        ? i18n.t('eventDoor.scan.alreadyAdmitted', { name })
        : i18n.t('eventDoor.scan.alreadyAdmittedNoName'),
    };
  }
  return { tone: 'danger', text: i18n.t(OTHER_OUTCOMES[result.outcome]) };
}

/** The walk-up form's answers. */
export interface WalkUpAnswers {
  firstName: string;
  lastName: string;
  email: string;
  ticketTypeId: string;
}

export type WalkUpField = keyof WalkUpAnswers;

/** The answers the form still needs. Email may be blank. */
export function missingWalkUpAnswers(answers: WalkUpAnswers): WalkUpField[] {
  const required: WalkUpField[] = ['firstName', 'lastName', 'ticketTypeId'];
  return required.filter(field => !answers[field].trim());
}

/** One walk-up booking for one adult. A full ticket answers Sold Out, not the waitlist. */
export function walkUpRequest(
  eventId: string,
  answers: WalkUpAnswers
): RegistrationRequest {
  const firstName = answers.firstName.trim();
  const lastName = answers.lastName.trim();
  const email = answers.email.trim();
  return {
    eventId,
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
    email: email || null,
    firstName,
    lastName,
    joinWaitlist: false,
  };
}
