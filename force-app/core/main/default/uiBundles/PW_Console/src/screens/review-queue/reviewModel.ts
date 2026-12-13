import type {
  ApplicationStatus,
  ApplicationSummary,
  ReviewOutcome,
} from '@/api/generated';
import type { MessageKey, PluralKey } from '@/i18n';
import type { StatusTone } from '@/ui';

/** Rows per page in the queue. */
export const QUEUE_PAGE_SIZE = 25;

/** The statuses that wait for a decision. */
export const WAITING: ApplicationStatus[] = ['Submitted', 'In Review'];

export const STATUS_LABELS: Record<ApplicationStatus, MessageKey> = {
  Submitted: 'review.status.submitted',
  'In Review': 'review.status.inReview',
  Approved: 'review.status.approved',
  Waitlisted: 'review.status.waitlisted',
  Declined: 'review.status.declined',
};

export const STATUS_TONES: Record<ApplicationStatus, StatusTone> = {
  Submitted: 'info',
  'In Review': 'warning',
  Approved: 'success',
  Waitlisted: 'info',
  Declined: 'danger',
};

export const OUTCOMES: ReviewOutcome[] = ['Approved', 'Waitlisted', 'Declined'];

export const OUTCOME_ACTIONS: Record<ReviewOutcome, MessageKey> = {
  Approved: 'review.action.approve',
  Waitlisted: 'review.action.waitlist',
  Declined: 'review.action.decline',
};

export const OUTCOME_HINTS: Record<ReviewOutcome, MessageKey> = {
  Approved: 'review.decide.approveHint',
  Waitlisted: 'review.decide.waitlistHint',
  Declined: 'review.decide.declineHint',
};

export const OUTCOME_REVIEW: Record<ReviewOutcome, PluralKey> = {
  Approved: 'review.decide.review.approved',
  Waitlisted: 'review.decide.review.waitlisted',
  Declined: 'review.decide.review.declined',
};

/** Oldest first, so the people who waited longest are read first; ties by name, then id. */
export function sortQueue(items: ApplicationSummary[]): ApplicationSummary[] {
  return [...items].sort(
    (a, b) =>
      a.submittedOn.localeCompare(b.submittedOn) ||
      a.contactName.localeCompare(b.contactName) ||
      a.applicationId.localeCompare(b.applicationId)
  );
}

/** The decision route for some applications, with the button's outcome filled in. */
export function decideLink(ids: string[], outcome: ReviewOutcome): string {
  const query = new URLSearchParams({ ids: ids.join(','), outcome });
  return `/applications/decide?${query.toString()}`;
}

/** Ids from the decision route, kept to record-id characters. */
export function idsFrom(value: string | null): string[] {
  return (value ?? '')
    .split(',')
    .map(id => id.trim())
    .filter(id => /^[a-zA-Z0-9]{15,18}$/.test(id));
}

/** A plausible email: something@something.something, with no spaces. */
export const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
