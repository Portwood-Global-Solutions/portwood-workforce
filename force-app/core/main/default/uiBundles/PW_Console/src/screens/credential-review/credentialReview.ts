import type { CredentialView, RecordResult } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';

export const CREDENTIALS_ROUTE = '/training/credentials';
export const CREDENTIALS_HELP = 'check-uploaded-credentials';
/** Rows per page: short enough to scan, long enough to clear a morning's uploads. */
export const PAGE_SIZE = 25;
/** decideCredentials takes at most 200 credentials at once (CredentialDecision.credentialIds). */
export const MAX_PICKED = 200;
/** The reason holds at most 1000 characters (CredentialDecision.note). */
export const NOTE_MAX = 1000;

export const TOO_MANY_KEY: MessageKey = 'shared.error.tooMany';
export const VALIDATION_KEY: MessageKey = 'shared.error.validation';
const UNEXPECTED_KEY: MessageKey = 'shared.error.unexpected';

const TYPE_KEYS: Record<CredentialView['credentialType'], MessageKey> = {
  Training: 'credentials.type.training',
  Certification: 'credentials.type.certification',
  'Background Check': 'credentials.type.backgroundCheck',
  License: 'credentials.type.license',
  Other: 'credentials.type.other',
};

export function typeKey(type: CredentialView['credentialType']): MessageKey {
  return TYPE_KEYS[type] ?? 'credentials.type.other';
}

/**
 * The words that name a credential in buttons and messages: its name, or its
 * type when the person sent it without one ("Check Training from Maya Greer").
 */
export function credentialWords(
  credential: CredentialView,
  t: (key: MessageKey) => string
): { name: string; person: string } {
  const name = credential.name?.trim();
  return {
    name: name || t(typeKey(credential.credentialType)),
    person: credential.contactName,
  };
}

const IMAGE = /\.(png|jpe?g|gif|webp|bmp)$/i;

/** True when the file can be shown as a picture; other files open in a new tab. */
export function isImage(fileName: string | null | undefined): boolean {
  return IMAGE.test(fileName ?? '');
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The rows on one page, counting pages from 0. */
export function pageOf<T>(rows: T[], page: number): T[] {
  return rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
}

/** The catalog key of a RecordResult's error label, else "something went wrong". */
export function resultErrorKey(
  errorKey: string | null | undefined
): MessageKey {
  return (errorKey ? keyByCustomLabel[errorKey] : undefined) ?? UNEXPECTED_KEY;
}

export interface DecisionSummary {
  saved: Set<string>;
  /** The catalog key of the first failure, when any failed. */
  firstFailure: MessageKey | null;
  failedCount: number;
}

/** What one decideCredentials call did, credential by credential. */
export function summarize(results: RecordResult[]): DecisionSummary {
  const saved = new Set<string>();
  let firstFailure: MessageKey | null = null;
  let failedCount = 0;
  for (const result of results) {
    if (result.success && result.recordId) {
      saved.add(result.recordId);
      continue;
    }
    failedCount += 1;
    firstFailure ??= resultErrorKey(result.errorKey);
  }
  return { saved, firstFailure, failedCount };
}

/** A date check for the Approve box: Expires On may not come before Issued On. */
export function expiryProblem(
  credential: CredentialView,
  expiresOn: string
): boolean {
  return Boolean(
    expiresOn && credential.issuedOn && expiresOn < credential.issuedOn
  );
}
