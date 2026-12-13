// The New event wizard (EVT-004): program, name, date and time, who comes,
// parts, and the ticket, then Publish. Stop saves the event as a Draft
// through saveEventDraft once it has a program, a name, and a time.
import {
  PwApiError,
  type ConsoleClient,
  type EventDraft,
  type EventType,
  type ProgramView,
  type SlotStatus,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type {
  Answers,
  DraftAdapter,
  ReviewSentence,
  WizardDefinition,
  WizardDraft,
} from '@/wizard';

export const EVENT_WIZARD_ID = 'evt-event-wizard';
export const EVENT_WIZARD_HELP = 'create-an-event';
export const EVENTS_ROUTE = '/events';
export const NEW_EVENT_ROUTE = '/events/new';

export type EventAnswers = Answers & {
  /** Set once the event is saved (Stop or Publish), so it is never made twice. */
  eventId?: string;
  programId?: string;
  name?: string;
  date?: string;
  start?: string;
  end?: string;
  eventType?: string;
  sessions?: string;
  ticketName?: string;
  price?: string;
  spots?: string;
};

const WHO: { value: EventType; key: string; icon: 'people' | 'celebrate' }[] = [
  { value: 'Attendee', key: 'attendee', icon: 'celebrate' },
  { value: 'Volunteer', key: 'volunteer', icon: 'people' },
  { value: 'Both', key: 'both', icon: 'people' },
];

const SESSION_NAME_MAX = 80;

/** The part names typed one per line, trimmed, blank lines and repeats left out. */
export function sessionNames(text: string | undefined): string[] {
  const seen = new Set<string>();
  const names: string[] = [];
  for (const line of (text ?? '').split(/\r?\n/)) {
    const name = line.trim();
    const folded = name.toLocaleLowerCase();
    if (name && !seen.has(folded)) {
      seen.add(folded);
      names.push(name);
    }
  }
  return names;
}

/** The programs an event can belong to: only the ones that are running. */
export function activePrograms(programs: ProgramView[]): ProgramView[] {
  return programs
    .filter(p => p.status === 'Active')
    .sort((a, b) =>
      a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
    );
}

/** A day and a time of day, in the browser's time zone, as an ISO date-time. */
export function toIsoDateTime(date: string, time: string): string {
  return new Date(`${date}T${time}:00`).toISOString();
}

function eventType(a: EventAnswers): EventType {
  return WHO.find(w => w.value === a.eventType)?.value ?? 'Attendee';
}

/** The typed price as a number; blank or not a number is free. */
export function priceOf(a: EventAnswers): number {
  const price = Number(a.price ?? '');
  return Number.isFinite(price) && price > 0 ? price : 0;
}

function spotsOf(a: EventAnswers): number | null {
  const spots = Number(a.spots ?? '');
  return a.spots && Number.isInteger(spots) && spots > 0 ? spots : null;
}

/** Whether the end time comes after the start time. */
export function endsAfterStart(a: EventAnswers): boolean {
  return Boolean(a.start && a.end && a.end > a.start);
}

/** The wizard's answers as the service's EventDraft. */
export function toEventDraft(a: EventAnswers): EventDraft {
  const startsAt = toIsoDateTime(a.date ?? '', a.start ?? '');
  const endsAt = toIsoDateTime(a.date ?? '', a.end ?? '');
  const spots = spotsOf(a);
  return {
    eventId: a.eventId || undefined,
    programId: a.programId ?? '',
    name: (a.name ?? '').trim(),
    eventType: eventType(a),
    startsAt,
    endsAt,
    capacity: spots,
    sessions: sessionNames(a.sessions).map(name => ({
      name,
      startsAt,
      endsAt,
    })),
    ticketTypes: [
      {
        name: (a.ticketName ?? '').trim(),
        price: priceOf(a),
        capacity: spots,
        requiresWaiver: false,
      },
    ],
  };
}

/** Whether there is enough to save the event itself as a Draft. */
export function canSaveEvent(a: EventAnswers): boolean {
  return Boolean(
    a.programId &&
    a.name?.trim() &&
    a.date &&
    endsAfterStart(a) &&
    a.ticketName?.trim()
  );
}

/** The catalog key for a service error, so the step shows it in plain words. */
export function errorMessageKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? 'common.error.generic';
  }
  return 'common.error.generic';
}

/** The step a service error belongs on. */
export function stepForError(labelKey: string): string {
  switch (labelKey) {
    case 'PW_Error_Validation':
      return 'name';
    case 'PW_Error_Shf_Ends_Before_Start':
      return 'when';
    case 'PW_Error_Evt_No_Tickets':
    case 'PW_Error_Prv_Slot_Not_Ready':
      return 'tickets';
    default:
      return 'review';
  }
}

/**
 * Stop saves the event itself as a Draft once it has a program, a name, a
 * time, and a ticket, then keeps the wizard draft with the event's id, so
 * opening it again picks up the same event.
 */
export function eventDraftAdapter(
  base: DraftAdapter,
  client: ConsoleClient
): DraftAdapter {
  return {
    ...base,
    async saveDraft(draft: WizardDraft) {
      const answers = draft.answers as EventAnswers;
      if (!canSaveEvent(answers)) return base.saveDraft(draft);
      const saved = await client.eventRegistration.saveEventDraft({
        draft: toEventDraft(answers),
      });
      return base.saveDraft({
        ...draft,
        answers: { ...answers, eventId: saved.eventId },
      });
    },
  };
}

export interface EventWizardOptions {
  client: ConsoleClient;
  /** The org's programs; the wizard offers the active ones. */
  programs: ProgramView[];
  /** The provider slots, to catch a paid ticket before Publish. Empty when unknown. */
  slots: SlotStatus[];
  /** The ticket name the wizard fills in first, in the reader's language. */
  defaultTicketName: string;
  /** Called with the answers when Publish fails, before the engine sees it. */
  onPublishError?: (
    error: unknown,
    answers: EventAnswers,
    draftId?: string
  ) => void;
}

/** False only when the slot list says the payment slot is not ready. */
function paymentsReady(slots: SlotStatus[]): boolean {
  const payment = slots.find(s => s.slot === 'Payment');
  return slots.length === 0 || Boolean(payment?.ready);
}

export function createEventWizard({
  client,
  programs,
  slots,
  defaultTicketName,
  onPublishError,
}: EventWizardOptions): WizardDefinition<EventAnswers> {
  const help = { helpSlug: EVENT_WIZARD_HELP };
  const offered = activePrograms(programs);
  let publicUrl: string | null | undefined;
  return {
    id: EVENT_WIZARD_ID,
    titleKey: 'events.wizard.title',
    steps: [
      {
        id: 'program',
        nameKey: 'events.wizard.program.name',
        questionKey: 'events.wizard.program.question',
        hintKey: 'events.wizard.program.hint',
        ...help,
        helpStep: 1,
        fields: [
          {
            kind: 'radioCards',
            name: 'programId',
            labelKey: 'events.wizard.program.field',
            labelHidden: true,
            // With nothing to pick, the step says to start a program instead.
            required: offered.length > 0,
            options: offered.map(p => ({
              value: p.programId,
              label: p.name,
              icon: 'list',
            })),
          },
        ],
        defaults: () =>
          offered.length === 1 ? { programId: offered[0]?.programId } : {},
        validate: () =>
          offered.length === 0
            ? [{ field: 'programId', key: 'events.wizard.program.none' }]
            : [],
      },
      {
        id: 'name',
        nameKey: 'events.wizard.about.name',
        questionKey: 'events.wizard.about.question',
        hintKey: 'events.wizard.about.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'name',
            labelKey: 'events.wizard.about.field',
            labelHidden: true,
            required: true,
            maxLength: 80,
          },
        ],
      },
      {
        id: 'when',
        nameKey: 'events.wizard.when.name',
        questionKey: 'events.wizard.when.question',
        hintKey: 'events.wizard.when.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'date',
            name: 'date',
            labelKey: 'events.wizard.when.date',
            required: true,
          },
          {
            kind: 'time',
            name: 'start',
            labelKey: 'events.wizard.when.start',
            required: true,
          },
          {
            kind: 'time',
            name: 'end',
            labelKey: 'events.wizard.when.end',
            required: true,
          },
        ],
        defaults: () => ({ start: '10:00', end: '12:00' }),
        validate: a =>
          endsAfterStart(a)
            ? []
            : [{ field: 'end', key: 'shiftGeneration.error.endsBeforeStart' }],
      },
      {
        id: 'who',
        nameKey: 'events.wizard.who.name',
        questionKey: 'events.wizard.who.question',
        hintKey: 'events.wizard.who.hint',
        ...help,
        helpStep: 4,
        fields: [
          {
            kind: 'radioCards',
            name: 'eventType',
            labelKey: 'events.wizard.who.field',
            labelHidden: true,
            required: true,
            options: WHO.map(w => ({
              value: w.value,
              labelKey: `events.wizard.who.${w.key}` as MessageKey,
              hintKey: `events.wizard.who.${w.key}Hint` as MessageKey,
              icon: w.icon,
            })),
          },
        ],
        defaults: () => ({ eventType: 'Attendee' }),
      },
      {
        id: 'sessions',
        nameKey: 'events.wizard.sessions.name',
        questionKey: 'events.wizard.sessions.question',
        hintKey: 'events.wizard.sessions.hint',
        ...help,
        helpStep: 5,
        fields: [
          {
            kind: 'textarea',
            name: 'sessions',
            labelKey: 'events.wizard.sessions.field',
            rows: 4,
          },
        ],
        validate: a =>
          sessionNames(a.sessions).some(n => n.length > SESSION_NAME_MAX)
            ? [{ field: 'sessions', key: 'events.wizard.sessions.tooLong' }]
            : [],
      },
      {
        id: 'tickets',
        nameKey: 'events.wizard.tickets.name',
        questionKey: 'events.wizard.tickets.question',
        hintKey: 'events.wizard.tickets.hint',
        ...help,
        helpStep: 6,
        fields: [
          {
            kind: 'text',
            name: 'ticketName',
            labelKey: 'events.wizard.tickets.ticketName',
            required: true,
            maxLength: 80,
          },
          {
            kind: 'number',
            name: 'price',
            labelKey: 'events.wizard.tickets.price',
            required: true,
            min: 0,
            decimals: true,
          },
          {
            kind: 'number',
            name: 'spots',
            labelKey: 'events.wizard.tickets.spots',
            min: 1,
          },
        ],
        defaults: () => ({ ticketName: defaultTicketName, price: '0' }),
        validate: a =>
          priceOf(a) > 0 && !paymentsReady(slots)
            ? [{ field: 'price', key: 'providerSlots.error.slotNotReady' }]
            : [],
      },
    ],
    review: {
      ...help,
      helpStep: 7,
      sentences: (a, i18n): ReviewSentence[] => {
        const names = sessionNames(a.sessions);
        const who = WHO.find(w => w.value === eventType(a));
        const spots = spotsOf(a);
        const program = offered.find(p => p.programId === a.programId);
        const price = priceOf(a);
        const ticket = (a.ticketName ?? '').trim();
        return [
          {
            key: 'events.wizard.review.program',
            params: { program: program?.name ?? '' },
            stepId: 'program',
          },
          {
            key: 'events.wizard.review.name',
            params: { name: (a.name ?? '').trim() },
            stepId: 'name',
          },
          {
            key: 'events.wizard.review.when',
            params: {
              date: i18n.formatDate(a.date ?? '', 'full'),
              time: i18n.formatTimeRange(a.start ?? '', a.end ?? ''),
            },
            stepId: 'when',
          },
          {
            key: 'events.wizard.review.who',
            params: {
              who: i18n.t(
                `events.wizard.who.${who?.key ?? 'attendee'}` as MessageKey
              ),
            },
            stepId: 'who',
          },
          names.length > 0
            ? {
                pluralKey: 'events.wizard.review.sessions',
                count: names.length,
                params: { sessions: i18n.formatList(names) },
                stepId: 'sessions',
              }
            : { key: 'events.wizard.review.noSessions', stepId: 'sessions' },
          price > 0
            ? {
                key: 'events.wizard.review.ticketPaid',
                params: { ticket, price: i18n.formatNumber(price) },
                stepId: 'tickets',
              }
            : {
                key: 'events.wizard.review.ticketFree',
                params: { ticket },
                stepId: 'tickets',
              },
          spots === null
            ? { key: 'events.wizard.review.noLimit', stepId: 'tickets' }
            : {
                key: 'events.wizard.review.spots',
                params: { spots: i18n.formatNumber(spots) },
                stepId: 'tickets',
              },
        ];
      },
    },
    draftTitle: (a, i18n) => a.name?.trim() || i18n.t('events.wizard.title'),
    async publish(a, context) {
      try {
        const saved = await client.eventRegistration.saveEventDraft({
          draft: toEventDraft(a),
        });
        const published = await client.eventRegistration.publishEvent({
          eventId: saved.eventId,
        });
        publicUrl = published.publicUrl;
        return {
          message: {
            key: 'events.wizard.done',
            params: { name: published.name },
          },
          recordId: published.eventId,
        };
      } catch (error) {
        onPublishError?.(error, a, context.draftId);
        throw error;
      }
    },
    whatsNext: () => [
      ...(publicUrl
        ? [
            {
              id: 'page',
              labelKey: 'events.wizard.next.page' as MessageKey,
              icon: 'link' as const,
              onSelect: () => {
                window.open(publicUrl ?? '', '_blank', 'noopener');
              },
            },
          ]
        : []),
      {
        id: 'events',
        labelKey: 'events.wizard.next.list',
        icon: 'list',
        to: EVENTS_ROUTE,
      },
    ],
  };
}
