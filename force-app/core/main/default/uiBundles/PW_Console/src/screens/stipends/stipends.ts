// Stipends and expenses (PRV-007): the claims list's helpers and the Build a
// payout wizard. The CSV is made in the org and downloaded from it; nothing
// goes to an outside host.
import {
  PwApiError,
  type ClaimKind,
  type PayoutBatchStatus,
  type ConsoleClient,
  type ExpenseClaimView,
  type RecordResult,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { StatusTone } from '@/ui';
import type { Answers, WizardDefinition, WizardErrorTarget } from '@/wizard';

export const STIPENDS_ROUTE = '/stipends';
export const PAYOUT_ROUTE = '/stipends/payout';
export const BATCHES_ROUTE = '/stipends/batches';
export const STIPENDS_HELP = 'pay-stipends-and-expenses';
export const APPROVE_HELP = 'approve-a-payout-batch';
export const PAYOUT_WIZARD_ID = 'prv-payout-wizard';
/** Rows per page. */
export const PAGE_SIZE = 25;
/** decideExpenseClaims takes at most 200 claims at once. */
export const MAX_PICKED = 200;
/** The decision note holds at most 255 characters. */
export const NOTE_MAX = 255;

export const TOO_MANY_KEY: MessageKey = 'shared.error.tooMany';
const GENERIC_KEY: MessageKey = 'common.error.generic';

const KIND_KEYS: Record<ClaimKind, MessageKey> = {
  Mileage: 'stipendsScreen.kind.mileage',
  Supplies: 'stipendsScreen.kind.supplies',
  Meals: 'stipendsScreen.kind.meals',
  Other: 'stipendsScreen.kind.other',
};

/** A45/PRV-018: each batch status in words, with the tone of its icon. */
export const BATCH_STATUS: Record<
  PayoutBatchStatus,
  { key: MessageKey; tone: StatusTone }
> = {
  Draft: { key: 'stipendsScreen.batchStatus.draft', tone: 'warning' },
  Approved: { key: 'stipendsScreen.batchStatus.approved', tone: 'info' },
  Sent: { key: 'stipendsScreen.batchStatus.sent', tone: 'info' },
  Completed: { key: 'stipendsScreen.batchStatus.completed', tone: 'success' },
  Failed: { key: 'stipendsScreen.batchStatus.failed', tone: 'danger' },
};

export type SortChoice = 'date' | 'person' | 'amount';

export const SORT_KEYS: Record<SortChoice, MessageKey> = {
  date: 'stipendsScreen.list.sortDate',
  person: 'stipendsScreen.list.sortPerson',
  amount: 'stipendsScreen.list.sortAmount',
};

/** The batch page; `over` says how many payouts go over the yearly limit, so the page can warn. */
export function batchRoute(batchId: string, over = 0): string {
  const path = `/stipends/batch/${encodeURIComponent(batchId)}`;
  return over > 0 ? `${path}?over=${over}` : path;
}

export function kindKey(kind: ClaimKind): MessageKey {
  return KIND_KEYS[kind] ?? 'stipendsScreen.kind.other';
}

export function isSortChoice(value: string): value is SortChoice {
  return value === 'date' || value === 'person' || value === 'amount';
}

/** Claims in the chosen order; ties fall back to date, then Id, so the order never jumps. */
export function sortClaims(
  rows: ExpenseClaimView[],
  by: SortChoice
): ExpenseClaimView[] {
  const byDate = (a: ExpenseClaimView, b: ExpenseClaimView): number =>
    a.claimDate.localeCompare(b.claimDate) ||
    a.claimId.localeCompare(b.claimId);
  const compare: Record<
    SortChoice,
    (a: ExpenseClaimView, b: ExpenseClaimView) => number
  > = {
    date: byDate,
    person: (a, b) =>
      (a.contactName ?? '').localeCompare(b.contactName ?? '') || byDate(a, b),
    amount: (a, b) => b.amount - a.amount || byDate(a, b),
  };
  return [...rows].sort(compare[by]);
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

export function pageOf<T>(rows: T[], page: number): T[] {
  return rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
}

/** The catalog key for a service error or a RecordResult's error label. */
export function errorMessageKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? GENERIC_KEY;
  }
  return GENERIC_KEY;
}

/** The catalog key for an error label such as PW_Error_Prv_Needs_Note. */
export function resultKey(errorKey: string | null | undefined): MessageKey {
  return (errorKey ? keyByCustomLabel[errorKey] : undefined) ?? GENERIC_KEY;
}

export interface DecisionSummary {
  saved: Set<string>;
  firstFailure: MessageKey | null;
  failedCount: number;
}

/** What one decideExpenseClaims call did, claim by claim. */
export function summarize(results: RecordResult[]): DecisionSummary {
  const isSaved = (result: RecordResult): boolean =>
    result.success && Boolean(result.recordId);
  const failed = results.filter(result => !isSaved(result));
  return {
    saved: new Set(
      results.filter(isSaved).map(result => result.recordId ?? '')
    ),
    firstFailure: failed.length > 0 ? resultKey(failed[0]?.errorKey) : null,
    failedCount: failed.length,
  };
}

function isoDate(day: Date): string {
  const month = String(day.getMonth() + 1).padStart(2, '0');
  const date = String(day.getDate()).padStart(2, '0');
  return `${day.getFullYear()}-${month}-${date}`;
}

/** The first and last day of the month before `today`. */
export function lastMonth(today: Date = new Date()): {
  startDate: string;
  endDate: string;
} {
  const start = new Date(today.getFullYear(), today.getMonth() - 1, 1);
  const end = new Date(today.getFullYear(), today.getMonth(), 0);
  return { startDate: isoDate(start), endDate: isoDate(end) };
}

/** Two decimals, the way the CSV shows money. */
export function money(amount: number): string {
  return amount.toFixed(2);
}

export type PayoutAnswers = Answers & {
  startDate?: string;
  endDate?: string;
};

/** A refused Publish on the step that fixes it: bad dates go back to the dates. */
export function payoutPublishError(
  error: unknown
): WizardErrorTarget<PayoutAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  const key = errorMessageKey(error);
  return error.labelKey === 'PW_Error_Validation'
    ? { key, stepId: 'range', field: 'startDate' }
    : { key };
}

export function createPayoutWizard(
  client: ConsoleClient,
  today: Date = new Date()
): WizardDefinition<PayoutAnswers> {
  let overLimit = 0;
  return {
    id: PAYOUT_WIZARD_ID,
    titleKey: 'stipendsScreen.payout.title',
    steps: [
      {
        id: 'range',
        nameKey: 'stipendsScreen.payout.range.name',
        questionKey: 'stipendsScreen.payout.range.question',
        hintKey: 'stipendsScreen.payout.range.hint',
        helpSlug: STIPENDS_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'date',
            name: 'startDate',
            labelKey: 'stipendsScreen.payout.range.start',
            required: true,
          },
          {
            kind: 'date',
            name: 'endDate',
            labelKey: 'stipendsScreen.payout.range.end',
            required: true,
          },
        ],
        defaults: () => lastMonth(today),
        validate: a =>
          a.startDate && a.endDate && a.endDate < a.startDate
            ? [
                {
                  field: 'endDate',
                  key: 'stipendsScreen.payout.range.endBeforeStart',
                },
              ]
            : [],
      },
    ],
    review: {
      helpSlug: STIPENDS_HELP,
      helpStep: 4,
      sentences: (a, i18n) => [
        {
          key: 'stipendsScreen.payout.review.range',
          params: {
            start: i18n.formatDate(a.startDate ?? ''),
            end: i18n.formatDate(a.endDate ?? ''),
          },
          stepId: 'range',
        },
      ],
    },
    draftTitle: (a, i18n) =>
      a.startDate && a.endDate
        ? i18n.t('stipendsScreen.payout.review.range', {
            start: i18n.formatDate(a.startDate),
            end: i18n.formatDate(a.endDate),
          })
        : i18n.t('stipendsScreen.payout.title'),
    async publish(a) {
      const batch = await client.providerSlots.buildPayoutBatch({
        range: { startDate: a.startDate ?? '', endDate: a.endDate ?? '' },
      });
      overLimit = batch.overYearLimit;
      return {
        message: {
          pluralKey: 'stipendsScreen.payout.done',
          count: batch.payouts,
          params: { total: money(batch.total) },
        },
        recordId: batch.batchId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? payoutPublishError(error) : null,
    whatsNext: result => [
      ...(result.recordId
        ? [
            {
              id: 'batch',
              labelKey: 'stipendsScreen.payout.next.batch' as const,
              icon: 'upload' as const,
              to: batchRoute(result.recordId, overLimit),
            },
          ]
        : []),
      {
        id: 'claims',
        labelKey: 'stipendsScreen.payout.next.list',
        icon: 'list',
        to: STIPENDS_ROUTE,
      },
    ],
  };
}
