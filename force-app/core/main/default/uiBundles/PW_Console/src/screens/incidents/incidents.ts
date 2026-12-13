import type {
  IncidentKind,
  IncidentOutcome,
  IncidentSeverity,
  IncidentStatus,
  IncidentView,
  YesNoUnsure,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';

export const INCIDENTS_ROUTE = '/incidents';
export const REPORT_ROUTE = '/incidents/new';
export const INCIDENTS_HELP = 'report-and-follow-up-an-incident';
/** Incidents per page: one screen of rows. */
export const PAGE_SIZE = 25;
/** Notes and descriptions hold at most 32768 characters (IncidentDraft, IncidentUpdate). */
export const TEXT_MAX = 32768;

export const KINDS: IncidentKind[] = [
  'Injury',
  'Near Miss',
  'Property Damage',
  'Behavior',
  'Illness',
  'Other',
];
/** Most serious first, the order the list sorts by. */
export const SEVERITIES: IncidentSeverity[] = [
  'Critical',
  'High',
  'Medium',
  'Low',
];
export const STATUSES: IncidentStatus[] = ['Open', 'Investigating', 'Closed'];
export const OUTCOMES: IncidentOutcome[] = [
  'Resolved',
  'Hazard Fixed',
  'Coaching Given',
  'Reported to Authorities',
  'No Action Needed',
];
export const HURT_ANSWERS: YesNoUnsure[] = ['Yes', 'No', 'Unsure'];

/** A picklist value as a catalog key word: "Near Miss" becomes "nearMiss". */
function word(value: string): string {
  const [first = '', ...rest] = value.split(' ');
  return (
    first.toLowerCase() +
    rest.map(part => part.charAt(0).toUpperCase() + part.slice(1)).join('')
  );
}

export const kindKey = (kind: IncidentKind) =>
  `incidents.kind.${word(kind)}` as MessageKey;
export const severityKey = (severity: IncidentSeverity) =>
  `incidents.severity.${word(severity)}` as MessageKey;
export const statusKey = (status: IncidentStatus) =>
  `incidents.status.${word(status)}` as MessageKey;
export const outcomeKey = (outcome: IncidentOutcome) =>
  `incidents.outcome.${word(outcome)}` as MessageKey;
export const hurtKey = (answer: YesNoUnsure) =>
  `incidents.hurt.${word(answer)}` as MessageKey;

export function severityTone(severity: IncidentSeverity): StatusTone {
  if (severity === 'Critical' || severity === 'High') return 'danger';
  return severity === 'Medium' ? 'warning' : 'info';
}

export function statusTone(status: IncidentStatus): StatusTone {
  if (status === 'Closed') return 'success';
  return status === 'Investigating' ? 'warning' : 'danger';
}

/** Critical first, then the newest within each severity. */
export function bySeverity(rows: IncidentView[]): IncidentView[] {
  const rank = (row: IncidentView) => SEVERITIES.indexOf(row.severity);
  return [...rows].sort(
    (a, b) =>
      rank(a) - rank(b) ||
      b.occurredAt.localeCompare(a.occurredAt) ||
      b.name.localeCompare(a.name)
  );
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The rows on one page, counting pages from 0. */
export function pageOf<T>(rows: T[], page: number): T[] {
  return rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
}

/** The list after a save: the saved incident replaces its old row, or joins the list. */
export function withSaved(
  rows: IncidentView[],
  saved: IncidentView
): IncidentView[] {
  return bySeverity([
    saved,
    ...rows.filter(row => row.incidentId !== saved.incidentId),
  ]);
}

/** Only the safety officer (and admins) get the private details, so only they follow up. */
export function seesPrivateDetails(incident: IncidentView): boolean {
  return incident.whatHappened != null;
}

/** Follow-up notes, newest first: the service adds each above the earlier ones, a blank line apart. */
export function notesOf(text?: string | null): string[] {
  return (text ?? '')
    .split(/\n\s*\n/)
    .map(note => note.trim())
    .filter(Boolean);
}
