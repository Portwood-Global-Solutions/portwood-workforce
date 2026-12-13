import { PwApiError } from '@/api/generated';
import type {
  AudienceKind,
  AudienceQuery,
  ConsoleClient,
  MessageDraft,
} from '@/api/generated';
import type { MessageKey, Translator } from '@/i18n';
import type {
  Answers,
  ChoiceOption,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';

export const SEND_MESSAGE_WIZARD_ID = 'send-message';
export const SEND_MESSAGE_HELP = 'send-a-message-to-volunteers';
export const SEND_MESSAGE_ROUTE = '/send-message';
/** Days ahead the shift list covers. */
export const SHIFT_DAYS_AHEAD = 30;
/** Days ahead the event list covers. */
export const EVENT_DAYS_AHEAD = 180;
export const DEFAULT_DAYS = '90';
export const SUBJECT_MAX = 255;
export const BODY_MAX = 32768;

/** The audiences the wizard offers. Tag waits for MSG-010, which adds the tag model. */
export const AUDIENCE_KINDS = [
  'Shift',
  'Event',
  'Role',
  'Program',
  'NoShiftInDays',
] as const satisfies readonly AudienceKind[];
export type OfferedKind = (typeof AUDIENCE_KINDS)[number];

export interface SendMessageAnswers extends Answers {
  kind?: string;
  recordId?: string;
  days?: string;
  subject?: string;
  body?: string;
  when?: string;
  sendDate?: string;
  sendTime?: string;
}

/** A record someone can pick for an audience, remembered for the review. */
export interface PickedRecord {
  kind: string;
  label: string;
}

const pad = (n: number) => String(n).padStart(2, '0');

/** A local calendar day as YYYY-MM-DD. */
export function isoDay(day: Date): string {
  return `${day.getFullYear()}-${pad(day.getMonth() + 1)}-${pad(day.getDate())}`;
}

export function addDays(day: Date, days: number): Date {
  const next = new Date(day);
  next.setDate(next.getDate() + days);
  return next;
}

/** The send time as an ISO instant, read in the browser's time zone. */
export function sendAtOf(answers: SendMessageAnswers): string | null {
  if (answers.when !== 'later' || !answers.sendDate || !answers.sendTime) {
    return null;
  }
  return new Date(`${answers.sendDate}T${answers.sendTime}`).toISOString();
}

const ESCAPES: Record<string, string> = {
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '&#39;',
};

/** Plain words as safe HTML: a paragraph per blank line, a break per line. */
export function toBodyHtml(text: string): string {
  return text
    .trim()
    .split(/\n\s*\n/)
    .map(
      paragraph =>
        `<p>${paragraph
          .trim()
          .replace(/[&<>"']/g, ch => ESCAPES[ch] ?? ch)
          .replace(/\r?\n/g, '<br>')}</p>`
    )
    .join('');
}

export function audienceOf(answers: SendMessageAnswers): AudienceQuery {
  const kind = (answers.kind ?? 'Shift') as AudienceKind;
  return kind === 'NoShiftInDays'
    ? { kind, days: Number(answers.days ?? DEFAULT_DAYS), contactIds: [] }
    : { kind, recordId: answers.recordId ?? null, contactIds: [] };
}

export function toDraft(answers: SendMessageAnswers): MessageDraft {
  return {
    audience: audienceOf(answers),
    templateKey: null,
    subject: (answers.subject ?? '').trim(),
    bodyHtml: toBodyHtml(answers.body ?? ''),
    sendAt: sendAtOf(answers),
    kind: null,
  };
}

/** The records one audience kind can pick from, with labels a person can read. */
export async function recordOptions(
  client: ConsoleClient,
  kind: string | undefined,
  i18n: Translator,
  today = new Date()
): Promise<ChoiceOption[]> {
  const when = (iso: string) => `${i18n.formatDate(iso)} ${i18n.formatTime(iso)}`;
  if (kind === 'Shift') {
    const shifts = await client.shiftGeneration.listCalendar({
      query: {
        range: {
          startDate: isoDay(today),
          endDate: isoDay(addDays(today, SHIFT_DAYS_AHEAD)),
        },
        programIds: [],
        locationIds: [],
        chapterId: null,
      },
    });
    return shifts.map(shift => ({
      value: shift.shiftId,
      label: i18n.t('sendMessage.which.shift', {
        role: shift.roleName,
        program: shift.programName,
        when: when(shift.startsAt),
      }),
    }));
  }
  if (kind === 'Event') {
    const events = await client.eventRegistration.listEvents({
      query: {
        range: {
          startDate: isoDay(today),
          endDate: isoDay(addDays(today, EVENT_DAYS_AHEAD)),
        },
        programIds: [],
        statuses: ['Published'],
        chapterId: null,
      },
    });
    return events.map(event => ({
      value: event.eventId,
      label: `${event.name}: ${when(event.startsAt)}`,
    }));
  }
  const programs = await client.shiftGeneration.listPrograms({
    chapterId: null,
  });
  if (kind === 'Role') {
    return programs.flatMap(program =>
      program.roles.map(role => ({
        value: role.roleId,
        label: `${role.name}, ${program.name}`,
      }))
    );
  }
  return programs.map(program => ({
    value: program.programId,
    label: program.name,
  }));
}

/** The plain message, and the step that fixes it, for the errors this wizard knows. */
export function sendErrorTarget(
  error: unknown
): WizardErrorTarget<SendMessageAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  if (error.labelKey === 'PW_Error_Msg_No_Recipients') {
    return { key: 'messaging.error.noRecipients', stepId: 'audience' };
  }
  if (error.labelKey === 'PW_Error_Msg_Empty_Message') {
    return {
      key: 'messaging.error.emptyMessage',
      stepId: 'message',
      field: 'subject',
    };
  }
  return null;
}

export function reviewSentences(
  answers: SendMessageAnswers,
  i18n: Translator,
  picked: Map<string, PickedRecord>
): ReviewSentence[] {
  const sentences: ReviewSentence[] = [];
  if (answers.kind === 'NoShiftInDays') {
    sentences.push({
      pluralKey: 'sendMessage.review.kindNoShiftInDays',
      count: Number(answers.days ?? DEFAULT_DAYS),
      stepId: 'days',
    });
  } else {
    sentences.push({
      key: `sendMessage.review.kind${answers.kind ?? 'Shift'}` as MessageKey,
      params: { name: picked.get(answers.recordId ?? '')?.label ?? '' },
      stepId: 'which',
    });
  }
  sentences.push({
    key: 'sendMessage.review.subject',
    params: { subject: (answers.subject ?? '').trim() },
    stepId: 'message',
  });
  const sendAt = sendAtOf(answers);
  sentences.push(
    sendAt
      ? {
          key: 'sendMessage.review.later',
          params: {
            date: i18n.formatDate(sendAt),
            time: i18n.formatTime(sendAt),
          },
          stepId: 'sendAt',
        }
      : { key: 'sendMessage.review.now', stepId: 'when' }
  );
  return sentences;
}

export interface SendMessageWizardOptions {
  client: ConsoleClient;
  /** Shows who the message reaches, on the review step. */
  reach: (answers: SendMessageAnswers) => React.ReactNode;
  /** Called after a send is queued, so the held sends list can refresh. */
  onSent: () => void;
  now?: () => Date;
}

export function createSendMessageWizard({
  client,
  reach,
  onSent,
  now = () => new Date(),
}: SendMessageWizardOptions): WizardDefinition<SendMessageAnswers> {
  const picked = new Map<string, PickedRecord>();
  return {
    id: SEND_MESSAGE_WIZARD_ID,
    titleKey: 'sendMessage.title',
    steps: [
      {
        id: 'audience',
        nameKey: 'sendMessage.audience.name',
        questionKey: 'sendMessage.audience.question',
        hintKey: 'sendMessage.audience.hint',
        helpSlug: SEND_MESSAGE_HELP,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'kind',
            labelKey: 'sendMessage.audience.field',
            required: true,
            options: AUDIENCE_KINDS.map(kind => ({
              value: kind,
              labelKey: `sendMessage.audience.kind${kind}` as MessageKey,
              icon: kind === 'NoShiftInDays' ? 'clock' : 'people',
            })),
          },
        ],
        defaults: () => ({ kind: 'Shift' }),
      },
      {
        id: 'which',
        nameKey: 'sendMessage.which.name',
        questionKey: 'sendMessage.which.question',
        hintKey: 'sendMessage.which.hint',
        helpSlug: SEND_MESSAGE_HELP,
        helpStep: 2,
        skip: a => a.kind === 'NoShiftInDays',
        fields: [
          {
            kind: 'select',
            name: 'recordId',
            labelKey: 'sendMessage.which.field',
            required: true,
            options: async (a, i18n) => {
              const options = await recordOptions(client, a.kind, i18n, now());
              for (const option of options) {
                picked.set(option.value, {
                  kind: a.kind ?? '',
                  label: option.label ?? '',
                });
              }
              return options;
            },
          },
        ],
        validate: a => {
          const record = picked.get(a.recordId ?? '');
          return record && record.kind !== a.kind
            ? [{ field: 'recordId', key: 'sendMessage.which.pick' }]
            : [];
        },
      },
      {
        id: 'days',
        nameKey: 'sendMessage.days.name',
        questionKey: 'sendMessage.days.question',
        hintKey: 'sendMessage.days.hint',
        helpSlug: SEND_MESSAGE_HELP,
        helpStep: 2,
        skip: a => a.kind !== 'NoShiftInDays',
        fields: [
          {
            kind: 'number',
            name: 'days',
            labelKey: 'sendMessage.days.field',
            required: true,
            min: 1,
            max: 3650,
          },
        ],
        defaults: () => ({ days: DEFAULT_DAYS }),
      },
      {
        id: 'message',
        nameKey: 'sendMessage.message.name',
        questionKey: 'sendMessage.message.question',
        hintKey: 'sendMessage.message.hint',
        helpSlug: SEND_MESSAGE_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'text',
            name: 'subject',
            labelKey: 'sendMessage.message.subject',
            required: true,
            maxLength: SUBJECT_MAX,
          },
          {
            kind: 'textarea',
            name: 'body',
            labelKey: 'sendMessage.message.body',
            required: true,
            maxLength: BODY_MAX,
            rows: 8,
          },
        ],
      },
      {
        id: 'when',
        nameKey: 'sendMessage.when.name',
        questionKey: 'sendMessage.when.question',
        hintKey: 'sendMessage.when.hint',
        helpSlug: SEND_MESSAGE_HELP,
        helpStep: 4,
        fields: [
          {
            kind: 'radioCards',
            name: 'when',
            labelKey: 'sendMessage.when.field',
            required: true,
            options: [
              { value: 'now', labelKey: 'sendMessage.when.now', icon: 'share' },
              {
                value: 'later',
                labelKey: 'sendMessage.when.later',
                icon: 'calendar',
              },
            ],
          },
        ],
        defaults: () => ({ when: 'now' }),
      },
      {
        id: 'sendAt',
        nameKey: 'sendMessage.sendAt.name',
        questionKey: 'sendMessage.sendAt.question',
        hintKey: 'sendMessage.sendAt.hint',
        helpSlug: SEND_MESSAGE_HELP,
        helpStep: 4,
        skip: a => a.when !== 'later',
        fields: [
          {
            kind: 'date',
            name: 'sendDate',
            labelKey: 'sendMessage.sendAt.date',
            required: true,
            min: isoDay(now()),
          },
          {
            kind: 'time',
            name: 'sendTime',
            labelKey: 'sendMessage.sendAt.time',
            required: true,
          },
        ],
        validate: a => {
          const sendAt = sendAtOf(a);
          return sendAt && Date.parse(sendAt) <= now().getTime()
            ? [{ field: 'sendTime', key: 'sendMessage.sendAt.past' }]
            : [];
        },
      },
    ],
    review: {
      helpSlug: SEND_MESSAGE_HELP,
      helpStep: 5,
      sentences: (a, i18n) => reviewSentences(a, i18n, picked),
      preview: a => reach(a),
    },
    draftTitle: a => (a.subject ?? '').trim(),
    errorKey: error => sendErrorTarget(error),
    publish: async a => {
      const sent = await client.messaging.sendMessage({ draft: toDraft(a) });
      onSent();
      const sendAt = sendAtOf(a);
      if (sendAt) {
        return {
          recordId: sent.batchId,
          message: {
            pluralKey: 'sendMessage.done.later',
            count: sent.queued,
            params: { date: formatParts(sendAt).date, time: formatParts(sendAt).time },
          },
        };
      }
      const minutes = Math.max(
        1,
        Math.round((Date.parse(sent.stopUntil) - now().getTime()) / 60000)
      );
      return {
        recordId: sent.batchId,
        message: {
          pluralKey: 'sendMessage.done.now',
          count: sent.queued,
          params: { minutes },
        },
      };
    },
  };
}
