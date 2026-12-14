// Pure helpers for the Signed waivers page (WVR-004): row status in words,
// which rows can get a request, and the roster query from the filters.
import type {
  ConsoleClient,
  RecordResult,
  WaiverRosterQuery,
  WaiverRosterRow,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { IconName, StatusTone } from '@/ui';

export const SIGNED_ROUTE = '/waivers/signed';
export const SIGNED_HELP = 'see-who-signed-a-waiver';
export const SIGNED_PAGE_SIZE = 25;

export type RowState =
  'signed' | 'expiresSoon' | 'expired' | 'revoked' | 'notSigned';

export const ROW_STATE: Record<
  RowState,
  { tone: StatusTone; key: MessageKey; icon: IconName }
> = {
  signed: {
    tone: 'success',
    key: 'signedWaivers.state.signed',
    icon: 'success',
  },
  expiresSoon: {
    tone: 'warning',
    key: 'signedWaivers.state.expiresSoon',
    icon: 'clock',
  },
  expired: {
    tone: 'danger',
    key: 'signedWaivers.state.expired',
    icon: 'danger',
  },
  revoked: {
    tone: 'danger',
    key: 'signedWaivers.state.revoked',
    icon: 'danger',
  },
  notSigned: {
    tone: 'warning',
    key: 'signedWaivers.state.notSigned',
    icon: 'warning',
  },
};

export function rowState(row: WaiverRosterRow): RowState {
  if (row.status === 'Expired') return 'expired';
  if (row.status === 'Revoked') return 'revoked';
  if (!row.signed) return 'notSigned';
  return row.expiresSoon ? 'expiresSoon' : 'signed';
}

/** A request makes sense for anyone without a good signature, or one about to run out. */
export function needsRequest(row: WaiverRosterRow): boolean {
  return rowState(row) !== 'signed';
}

export function rowKey(
  row: Pick<WaiverRosterRow, 'contactId' | 'templateId'>
): string {
  return `${row.contactId}:${row.templateId}`;
}

export interface Filters {
  /** A waiver's Id, or 'all'. */
  templateId: string;
  /** 'all' or 'notSigned'. */
  show: string;
  /** `YYYY-MM-DD` of the shifts to look at, or empty for every upcoming shift. */
  day: string;
}

export function toQuery(filters: Filters): WaiverRosterQuery {
  return {
    templateId:
      filters.templateId === 'all' ? null : filters.templateId || null,
    range: filters.day
      ? { startDate: filters.day, endDate: filters.day }
      : null,
    notSignedOnly: filters.show === 'notSigned',
  };
}

/**
 * Sends one request call per waiver for the picked rows, in order, and adds
 * up the answers. A refused call stops the rest and throws its error.
 */
export async function sendRequests(
  client: ConsoleClient,
  rows: WaiverRosterRow[]
): Promise<{ sent: number; failed: number }> {
  const byTemplate = new Map<string, string[]>();
  for (const row of rows) {
    const ids = byTemplate.get(row.templateId) ?? [];
    if (!ids.includes(row.contactId)) ids.push(row.contactId);
    byTemplate.set(row.templateId, ids);
  }
  const results: RecordResult[] = [];
  for (const [templateId, contactIds] of byTemplate) {
    results.push(
      ...(await client.waiver.sendWaiverRequests({ templateId, contactIds }))
    );
  }
  const sent = results.filter(r => r.success).length;
  return { sent, failed: results.length - sent };
}
