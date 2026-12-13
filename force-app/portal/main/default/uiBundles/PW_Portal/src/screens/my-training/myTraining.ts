import {
  PwApiError,
  type CredentialView,
  type MyCourse,
  type UploadType,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';
import { keyByCustomLabel } from '@/i18n/generated/catalog';

/** Courses per page: easy to scroll on a phone. */
export const PAGE_SIZE = 25;
/** FileInput.fileBase64 holds a file up to 2 MB (A21). */
export const MAX_FILE_BYTES = 2 * 1024 * 1024;
/** CredentialUpload.name holds at most 80 characters. */
export const NAME_MAX = 80;

export const ANSWERS_MISSING_KEY: MessageKey = 'training.error.answersMissing';
export const FILE_TOO_BIG_KEY: MessageKey = 'training.error.fileTooBig';
export const VALIDATION_KEY: MessageKey = 'shared.error.validation';

/** The catalog key for a failed call: the error's label, else "something went wrong". */
export function errorKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    const key = keyByCustomLabel[error.labelKey];
    if (key) return key;
  }
  return 'shared.error.unexpected';
}

type CourseStatus = MyCourse['status'];

const COURSE_STATUS: Record<
  CourseStatus,
  { key: MessageKey; tone: StatusTone; rank: number }
> = {
  Failed: { key: 'myTraining.status.failed', tone: 'warning', rank: 0 },
  'In Progress': { key: 'myTraining.status.inProgress', tone: 'info', rank: 1 },
  Enrolled: { key: 'myTraining.status.enrolled', tone: 'info', rank: 2 },
  Expired: { key: 'myTraining.status.expired', tone: 'danger', rank: 3 },
  Passed: { key: 'myTraining.status.passed', tone: 'success', rank: 4 },
};

export function courseStatus(status: CourseStatus) {
  return COURSE_STATUS[status] ?? COURSE_STATUS.Enrolled;
}

/** Courses to take first, then by name; ties keep the enrollment order stable. */
export function sortCourses(courses: MyCourse[]): MyCourse[] {
  return [...courses].sort(
    (a, b) =>
      courseStatus(a.status).rank - courseStatus(b.status).rank ||
      a.name.localeCompare(b.name, undefined, { sensitivity: 'base' }) ||
      a.enrollmentId.localeCompare(b.enrollmentId)
  );
}

/** A quiz can be taken while the course is not passed and not expired. */
export function canTakeQuiz(course: MyCourse): boolean {
  return course.status !== 'Passed' && course.status !== 'Expired';
}

const CREDENTIAL_STATUS: Record<
  CredentialView['status'],
  { key: MessageKey; tone: StatusTone }
> = {
  Pending: { key: 'myTraining.credentials.pending', tone: 'info' },
  Valid: { key: 'myTraining.credentials.valid', tone: 'success' },
  Expired: { key: 'myTraining.credentials.expired', tone: 'danger' },
  Failed: { key: 'myTraining.credentials.failed', tone: 'warning' },
};

export function credentialStatus(status: CredentialView['status']) {
  return CREDENTIAL_STATUS[status] ?? CREDENTIAL_STATUS.Pending;
}

export const UPLOAD_TYPES: { value: UploadType; key: MessageKey }[] = [
  { value: 'Certification', key: 'myTraining.upload.certification' },
  { value: 'License', key: 'myTraining.upload.license' },
  { value: 'Other', key: 'myTraining.upload.other' },
];

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The rows on one page, counting pages from 0. */
export function pageOf<T>(rows: T[], page: number): T[] {
  return rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
}

export interface UploadAnswers {
  credentialType: string;
  name: string;
  issuedOn: string;
  expiresOn: string;
  file: File | null;
}

export type UploadProblems = Partial<Record<keyof UploadAnswers, MessageKey>>;

/** The checks the service makes, done first so a person fixes them on the step. */
export function checkUpload(answers: UploadAnswers): UploadProblems {
  const problems: UploadProblems = {};
  const name = answers.name.trim();
  if (!name || name.length > NAME_MAX) problems.name = VALIDATION_KEY;
  if (!UPLOAD_TYPES.some(type => type.value === answers.credentialType)) {
    problems.credentialType = VALIDATION_KEY;
  }
  if (!answers.issuedOn) problems.issuedOn = VALIDATION_KEY;
  if (answers.expiresOn && answers.expiresOn < answers.issuedOn) {
    problems.expiresOn = VALIDATION_KEY;
  }
  if (!answers.file) problems.file = VALIDATION_KEY;
  else if (answers.file.size > MAX_FILE_BYTES) problems.file = FILE_TOO_BIG_KEY;
  return problems;
}

/** The file's content as Base64, without the data URL prefix. */
export function readBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const url = String(reader.result ?? '');
      resolve(url.slice(url.indexOf(',') + 1));
    };
    reader.onerror = () => reject(reader.error ?? new Error('read failed'));
    reader.readAsDataURL(file);
  });
}
