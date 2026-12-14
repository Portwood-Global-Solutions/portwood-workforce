// What the Set up Portwood wizard (SET-004) keeps, shared by its steps.
import { PwApiError, type PortwoodGroup } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type { Answers } from '@/wizard';

/** Each person's job is kept as an answer named job.<userId>. */
export const JOB_PREFIX = 'job.';

export type SetupAnswers = Answers & {
  organizationName?: string;
  timeZone?: string;
  identityMode?: string;
  sampleSize?: string;
};

export const GROUPS: { value: PortwoodGroup; key: MessageKey }[] = [
  { value: 'PW_Admin', key: 'setupScreen.group.admin' },
  { value: 'PW_Coordinator', key: 'setupScreen.group.coordinator' },
  { value: 'PW_Shift_Lead', key: 'setupScreen.group.shiftLead' },
  { value: 'PW_Event_Staff', key: 'setupScreen.group.eventStaff' },
  {
    value: 'PW_Chapter_Coordinator',
    key: 'setupScreen.group.chapterCoordinator',
  },
  { value: 'PW_Safety_Officer', key: 'setupScreen.group.safetyOfficer' },
];

/** A service error's catalog key, so the step shows it in plain words. */
export function setupErrorKey(error: unknown): MessageKey {
  return error instanceof PwApiError
    ? (keyByCustomLabel[error.labelKey] ?? 'common.error.generic')
    : 'common.error.generic';
}
