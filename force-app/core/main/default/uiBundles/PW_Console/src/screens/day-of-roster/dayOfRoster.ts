import {
  PwApiError,
  type AssignmentStatus,
  type AssignmentView,
  type CloseOutRequest,
  type RosterActionType,
  type ShiftView,
} from '@/api/generated';
import { apiErrorKey } from '@/api/ApiProvider';
import type { MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';

export const TODAY_ROUTE = '/today';
export const CLOSE_OUT_WIZARD_ID = 'hrs-close-out';
export const ROSTER_PAGE_SIZE = 25;
export const HELP_SLUG = 'check-people-in-on-the-day';
/** The look Today tries on (DES-002 option B): see themes in score/design/tokens.json. */
export const TODAY_THEME = 'portwood';

/** The words and color of each status on the roster. */
export const STATUS: Record<
  AssignmentStatus,
  { key: MessageKey; tone: StatusTone }
> = {
  Requested: { key: 'dayOfRoster.status.requested', tone: 'info' },
  Confirmed: { key: 'dayOfRoster.status.confirmed', tone: 'info' },
  Waitlisted: { key: 'dayOfRoster.status.waitlisted', tone: 'info' },
  Cancelled: { key: 'dayOfRoster.status.cancelled', tone: 'warning' },
  'Checked In': { key: 'dayOfRoster.status.checkedIn', tone: 'success' },
  Completed: { key: 'dayOfRoster.status.completed', tone: 'success' },
  'No Show': { key: 'dayOfRoster.status.noShow', tone: 'danger' },
};

/** Who belongs on the day's roster: people expected, here, done, or missed. */
const ON_ROSTER = new Set<AssignmentStatus>([
  'Requested',
  'Confirmed',
  'Checked In',
  'Completed',
  'No Show',
]);

/** People expected who have not been checked in yet. */
const EXPECTED = new Set<AssignmentStatus>(['Requested', 'Confirmed']);
/** People who came. */
const CAME = new Set<AssignmentStatus>(['Checked In', 'Completed']);

/** The buttons a row shows, in order, by its status. */
const ACTIONS: Record<AssignmentStatus, RosterActionType[]> = {
  Requested: ['CheckIn', 'NoShow'],
  Confirmed: ['CheckIn', 'NoShow'],
  Waitlisted: [],
  Cancelled: [],
  'Checked In': ['CheckOut', 'Undo'],
  Completed: ['Undo'],
  'No Show': ['Undo'],
};

export function actionsFor(status: AssignmentStatus): RosterActionType[] {
  return ACTIONS[status];
}

const ACTION_KEYS: Record<RosterActionType, MessageKey> = {
  CheckIn: 'dayOfRoster.action.checkIn',
  CheckOut: 'dayOfRoster.action.checkOut',
  NoShow: 'dayOfRoster.action.noShow',
  Undo: 'dayOfRoster.action.undo',
};

const SHORT_ACTION_KEYS: Record<RosterActionType, MessageKey> = {
  CheckIn: 'dayOfRoster.action.short.checkIn',
  CheckOut: 'dayOfRoster.action.short.checkOut',
  NoShow: 'dayOfRoster.action.short.noShow',
  Undo: 'dayOfRoster.action.short.undo',
};

/** The few words a row button shows; actionKey is its full, read-aloud name. */
export function shortActionKey(action: RosterActionType): MessageKey {
  return SHORT_ACTION_KEYS[action];
}

/** How many people on the roster are expected, here, done, and missed. */
export interface RosterCounts {
  expected: number;
  here: number;
  done: number;
  missed: number;
}

export function rosterCounts(rows: readonly AssignmentView[]): RosterCounts {
  const counts: RosterCounts = { expected: 0, here: 0, done: 0, missed: 0 };
  for (const row of rows) {
    if (EXPECTED.has(row.status)) counts.expected += 1;
    else if (row.status === 'Checked In') counts.here += 1;
    else if (row.status === 'Completed') counts.done += 1;
    else if (row.status === 'No Show') counts.missed += 1;
  }
  return counts;
}

export function actionKey(action: RosterActionType): MessageKey {
  return ACTION_KEYS[action];
}

const pad = (n: number) => String(n).padStart(2, '0');

/** A date as `YYYY-MM-DD` in the browser's time zone. */
export function localDay(date: Date = new Date()): string {
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

/** An ISO date-time as `HH:MM` in the browser's time zone. */
export function localTime(iso: string): string {
  const date = new Date(iso);
  return `${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

/** The day's roster, sorted by name, without cancelled or waitlisted people. */
export function rosterRows(rows: AssignmentView[]): AssignmentView[] {
  return rows
    .filter(row => ON_ROSTER.has(row.status))
    .sort((a, b) =>
      a.contactName.localeCompare(b.contactName, undefined, {
        sensitivity: 'base',
      })
    );
}

/** The day's shifts, earliest first. */
export function sortShifts(shifts: ShiftView[]): ShiftView[] {
  return [...shifts].sort((a, b) => a.startsAt.localeCompare(b.startsAt));
}

/** People still expected, who the close-out asks about. */
export function notCheckedIn(rows: AssignmentView[]): AssignmentView[] {
  return rows.filter(row => EXPECTED.has(row.status));
}

/** The close-out answer for one person who came without a check-in. */
export function cameField(assignmentId: string): string {
  return `came_${assignmentId}`;
}

export interface CloseOutAnswers extends Record<
  string,
  string | boolean | File[] | undefined
> {
  shiftId?: string;
  day?: string;
  note?: string;
}

/** Who came and who did not, from the roster and the close-out answers. */
export function closeOutRequest(
  shiftId: string,
  rows: AssignmentView[],
  answers: CloseOutAnswers
): CloseOutRequest {
  const attended = rows.filter(row => CAME.has(row.status));
  const extra: string[] = [];
  const missed: string[] = [];
  for (const row of notCheckedIn(rows)) {
    (answers[cameField(row.assignmentId)] === true ? extra : missed).push(
      row.assignmentId
    );
  }
  const note = answers.note?.trim();
  return {
    shiftId,
    attendedAssignmentIds: [...attended.map(row => row.assignmentId), ...extra],
    noShowAssignmentIds: missed,
    leftEarly: [],
    thankYouNote: note ? note : null,
  };
}

/** The catalog key for a row's error label, such as PW_Error_Hrs_Not_Checked_In. */
export function rowErrorKey(labelKey: string, operation: string): MessageKey {
  return apiErrorKey(new PwApiError(labelKey, operation));
}
