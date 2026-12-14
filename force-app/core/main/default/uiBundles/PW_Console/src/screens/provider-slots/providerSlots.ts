// Providers (PRV-005): the slot list's helpers and the Add a provider
// wizard. A slot never calls out: a test request is a platform event the
// provider answers, and saving a slot deploys its Provider Adapter record.
import {
  PwApiError,
  type AdapterKind,
  type ConsoleClient,
  type ProviderSlot,
  type SlotStatus,
} from '@/api/generated';
import type { MessageKey, Translator } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { IconName } from '@/ui';
import type {
  Answers,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';

export const SLOTS_ROUTE = '/provider-slots';
export const SETUP_ROUTE = '/provider-slots/setup';
export const SLOTS_HELP = 'connect-a-background-check-or-payment-provider';
export const SETUP_WIZARD_ID = 'prv-slot-setup-wizard';
/** Rows per page. */
export const PAGE_SIZE = 25;
/** SlotConfigInput.adapterName and giveUrl limits. */
export const NAME_MAX = 80;
export const URL_MAX = 255;

/** The slots in the order the screen lists them. */
export const SLOT_ORDER: ProviderSlot[] = [
  'Background Check',
  'Payment',
  'Donation',
  'Stipend',
];

const SLOT_KEYS: Record<ProviderSlot, MessageKey> = {
  'Background Check': 'slotsScreen.slot.backgroundCheck',
  Payment: 'slotsScreen.slot.payment',
  Donation: 'slotsScreen.slot.donation',
  Stipend: 'slotsScreen.slot.stipend',
};

interface KindChoice {
  value: AdapterKind;
  key: string;
  icon: IconName;
}

const KINDS: KindChoice[] = [
  { value: 'Manual', key: 'manual', icon: 'people' },
  { value: 'Demo', key: 'demo', icon: 'celebrate' },
  { value: 'Flow', key: 'flow', icon: 'repeat' },
  { value: 'Apex', key: 'apex', icon: 'list' },
  { value: 'Event Only', key: 'eventOnly', icon: 'share' },
];

const API_NAME = /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)?$/;

export function slotKey(slot: ProviderSlot): MessageKey {
  return SLOT_KEYS[slot] ?? 'slotsScreen.slot.backgroundCheck';
}

export function kindKey(kind: AdapterKind): MessageKey {
  const key = KINDS.find(k => k.value === kind)?.key ?? 'manual';
  return `slotsScreen.kind.${key}` as MessageKey;
}

export function needsName(kind: string | undefined): boolean {
  return kind === 'Flow' || kind === 'Apex';
}

function isSlot(value: string | null | undefined): value is ProviderSlot {
  return SLOT_ORDER.includes(value as ProviderSlot);
}

/** Slots in screen order, then by adapter name, so the list reads the same each time. */
export function sortSlots(rows: SlotStatus[]): SlotStatus[] {
  const rank = (row: SlotStatus) => {
    const at = SLOT_ORDER.indexOf(row.slot);
    return at < 0 ? SLOT_ORDER.length : at;
  };
  return [...rows].sort(
    (a, b) =>
      rank(a) - rank(b) ||
      (a.adapterName ?? '').localeCompare(b.adapterName ?? '')
  );
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

export function pageOf<T>(rows: T[], page: number): T[] {
  return rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
}

/** The setup wizard's link for one slot. */
export function setupLink(slot: ProviderSlot): string {
  return `${SETUP_ROUTE}?slot=${encodeURIComponent(slot)}`;
}

/** The catalog key for a service error, or the general message. */
export function errorMessageKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? 'common.error.generic';
  }
  return 'common.error.generic';
}

export type SetupAnswers = Answers & {
  slot?: string;
  adapterKind?: string;
  adapterName?: string;
  giveUrl?: string;
};

/**
 * A refused Publish on the step that fixes it: a Flow or class Portwood can't
 * find goes back to the name step. Other service errors stay on review.
 */
export function setupPublishError(
  error: unknown
): WizardErrorTarget<SetupAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  const key = errorMessageKey(error);
  return error.labelKey === 'PW_Error_Prv_Bad_Adapter'
    ? { key, stepId: 'name', field: 'adapterName' }
    : { key };
}

export interface SetupWizardOptions {
  client: ConsoleClient;
  /** The slot from ?slot=, the likeliest answer to the first step. */
  slot: string | null;
  /** The slots as they are now, to start from each slot's adapter. */
  statuses: SlotStatus[];
}

export function createSetupWizard({
  client,
  slot,
  statuses,
}: SetupWizardOptions): WizardDefinition<SetupAnswers> {
  /** The article's step for each wizard step (step 1 opens Providers, step 7 sends a test). */
  const help = (helpStep: number) => ({ helpSlug: SLOTS_HELP, helpStep });
  const slotWords = (a: SetupAnswers, i18n: Translator) =>
    isSlot(a.slot) ? i18n.t(slotKey(a.slot)) : '';
  return {
    id: SETUP_WIZARD_ID,
    titleKey: 'slotsScreen.setup.title',
    steps: [
      {
        id: 'slot',
        nameKey: 'slotsScreen.setup.slot.name',
        questionKey: 'slotsScreen.setup.slot.question',
        hintKey: 'slotsScreen.setup.slot.hint',
        ...help(2),
        fields: [
          {
            kind: 'radioCards',
            name: 'slot',
            labelKey: 'slotsScreen.setup.slot.field',
            labelHidden: true,
            required: true,
            options: SLOT_ORDER.map(value => ({
              value,
              labelKey: slotKey(value),
              icon: 'link',
            })),
          },
        ],
        defaults: () => (isSlot(slot) ? { slot } : {}),
      },
      {
        id: 'kind',
        nameKey: 'slotsScreen.setup.kind.name',
        questionKey: 'slotsScreen.setup.kind.question',
        hintKey: 'slotsScreen.setup.kind.hint',
        ...help(3),
        fields: [
          {
            kind: 'radioCards',
            name: 'adapterKind',
            labelKey: 'slotsScreen.setup.kind.field',
            labelHidden: true,
            required: true,
            options: KINDS.map(k => ({
              value: k.value,
              labelKey: `slotsScreen.kind.${k.key}` as MessageKey,
              hintKey: `slotsScreen.kind.${k.key}Hint` as MessageKey,
              icon: k.icon,
            })),
          },
        ],
        defaults: ({ answers }) => ({
          adapterKind:
            statuses.find(s => s.slot === answers.slot)?.adapterKind ??
            'Manual',
        }),
      },
      {
        id: 'name',
        nameKey: 'slotsScreen.setup.name.name',
        questionKey: 'slotsScreen.setup.name.question',
        hintKey: 'slotsScreen.setup.name.hint',
        ...help(4),
        fields: [
          {
            kind: 'text',
            name: 'adapterName',
            labelKey: 'slotsScreen.setup.name.field',
            required: true,
            maxLength: NAME_MAX,
          },
        ],
        skip: a => !needsName(a.adapterKind),
        defaults: ({ answers }) => {
          const now = statuses.find(s => s.slot === answers.slot);
          return now?.adapterKind === answers.adapterKind && now?.adapterName
            ? { adapterName: now.adapterName }
            : {};
        },
        validate: a =>
          API_NAME.test((a.adapterName ?? '').trim())
            ? []
            : [
                {
                  field: 'adapterName',
                  key: 'slotsScreen.setup.name.badShape',
                },
              ],
      },
      {
        id: 'giveUrl',
        nameKey: 'slotsScreen.setup.giveUrl.name',
        questionKey: 'slotsScreen.setup.giveUrl.question',
        hintKey: 'slotsScreen.setup.giveUrl.hint',
        ...help(5),
        fields: [
          {
            kind: 'text',
            name: 'giveUrl',
            labelKey: 'slotsScreen.setup.giveUrl.field',
            maxLength: URL_MAX,
          },
        ],
        skip: a => a.slot !== 'Donation',
        validate: a => {
          const url = (a.giveUrl ?? '').trim();
          return !url || /^https:\/\/\S+$/i.test(url)
            ? []
            : [
                {
                  field: 'giveUrl',
                  key: 'slotsScreen.setup.giveUrl.notSecure',
                },
              ];
        },
      },
    ],
    review: {
      ...help(6),
      sentences: (a, i18n): ReviewSentence[] => {
        const sentences: ReviewSentence[] = [
          {
            key: 'slotsScreen.setup.review.slot',
            params: { slot: slotWords(a, i18n) },
            stepId: 'slot',
          },
          {
            key: 'slotsScreen.setup.review.kind',
            params: { kind: i18n.t(kindKey(a.adapterKind as AdapterKind)) },
            stepId: 'kind',
          },
        ];
        if (needsName(a.adapterKind)) {
          sentences.push({
            key: 'slotsScreen.setup.review.name',
            params: { name: (a.adapterName ?? '').trim() },
            stepId: 'name',
          });
        }
        if (a.slot === 'Donation') {
          const url = (a.giveUrl ?? '').trim();
          sentences.push(
            url
              ? {
                  key: 'slotsScreen.setup.review.giveUrl',
                  params: { url },
                  stepId: 'giveUrl',
                }
              : { key: 'slotsScreen.setup.review.noGiveUrl', stepId: 'giveUrl' }
          );
        }
        return sentences;
      },
    },
    draftTitle: (a, i18n) =>
      slotWords(a, i18n) || i18n.t('slotsScreen.setup.title'),
    async publish(a) {
      const chosen = a.slot as ProviderSlot;
      const adapterKind = a.adapterKind as AdapterKind;
      await client.providerSlots.configureSlot({
        input: {
          slot: chosen,
          adapterKind,
          adapterName: needsName(adapterKind)
            ? (a.adapterName ?? '').trim()
            : null,
          giveUrl:
            chosen === 'Donation' ? (a.giveUrl ?? '').trim() || null : null,
        },
      });
      return { message: { key: 'slotsScreen.setup.done' } };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? setupPublishError(error) : null,
    whatsNext: () => [
      {
        id: 'slots',
        labelKey: 'slotsScreen.setup.next.list',
        icon: 'list',
        to: SLOTS_ROUTE,
      },
    ],
  };
}
