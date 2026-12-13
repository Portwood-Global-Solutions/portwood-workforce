import { PwApiError } from '@/api/generated';
import type {
  CourseEnrollmentView,
  CourseResultInput,
  RecordResult,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { StatusTone } from '@/ui';

/** People per page: the roster can hold 2,000. */
export const ROSTER_PAGE_SIZE = 25;
/** enrollInCourse, recordCourseResults, and grantQuizTries take at most 200 at once. */
export const MAX_PICKED = 200;
export const TOO_MANY_KEY: MessageKey = 'shared.error.tooMany';
export const VALIDATION_KEY: MessageKey = 'shared.error.validation';
const UNEXPECTED_KEY: MessageKey = 'shared.error.unexpected';

/** The course page for one course, such as /training/courses/a0P... */
export function coursePath(courseId: string): string {
  return `/training/courses/${courseId}`;
}

type Status = CourseEnrollmentView['status'];

const STATUS: Record<Status, { key: MessageKey; tone: StatusTone }> = {
  Enrolled: { key: 'courses.status.enrolled', tone: 'info' },
  'In Progress': { key: 'courses.status.inProgress', tone: 'info' },
  Passed: { key: 'courses.status.passed', tone: 'success' },
  Failed: { key: 'courses.status.failed', tone: 'warning' },
  Expired: { key: 'courses.status.expired', tone: 'danger' },
};

export function statusOf(status: Status) {
  return STATUS[status] ?? STATUS.Enrolled;
}

/** The catalog key for a failed call or a RecordResult error key. */
export function errorKey(error: unknown): MessageKey {
  const label = error instanceof PwApiError ? error.labelKey : error;
  return (
    (typeof label === 'string' ? keyByCustomLabel[label] : undefined) ??
    UNEXPECTED_KEY
  );
}

export interface Outcome {
  saved: number;
  failed: number;
  /** The catalog key of the first failure, when any failed. */
  reason: MessageKey | null;
}

/** What one bulk call did. */
export function outcomeOf(results: RecordResult[]): Outcome {
  const failures = results.filter(result => !result.success);
  return {
    saved: results.length - failures.length,
    failed: failures.length,
    reason: failures.length ? errorKey(failures[0]?.errorKey) : null,
  };
}

/** Today as YYYY-MM-DD, in the browser's time zone. */
export function today(now: Date = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

export interface ResultAnswer {
  passed: boolean;
  /** Blank, or a whole number 0 to 100. */
  score: string;
}

/** The results to save, or null when a score is not a whole number from 0 to 100. */
export function toResults(
  answers: Map<string, ResultAnswer>,
  completedOn: string
): CourseResultInput[] | null {
  const results: CourseResultInput[] = [];
  for (const [enrollmentId, answer] of answers) {
    const text = answer.score.trim();
    const score = text ? Number(text) : null;
    if (
      score !== null &&
      !(Number.isInteger(score) && score >= 0 && score <= 100)
    ) {
      return null;
    }
    results.push({
      enrollmentId,
      status: answer.passed ? 'Passed' : 'Failed',
      score,
      completedOn,
    });
  }
  return completedOn ? results : null;
}
