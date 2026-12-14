import type {
  AnswerInput,
  ApplicationSubmission,
  FormQuestionView,
} from '@/api/generated';
import { PwApiError } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';

/** What the visitor typed: name and email, and one entry per form question. */
export interface ApplyAnswers {
  firstName: string;
  lastName: string;
  email: string;
  phone: string;
  /** By question id: text, picked choices, a yes/no, or files. */
  answers: Record<string, string | string[] | boolean | File[]>;
}

export const EMPTY_ANSWERS: ApplyAnswers = {
  firstName: '',
  lastName: '',
  email: '',
  phone: '',
  answers: {},
};

/** Problems, by field name ('firstName', or a question id), as catalog keys. */
export type Problems = Record<string, MessageKey>;

export const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/** The form's own questions in order; the email question is the Email field above them. */
export function askedQuestions(
  questions: FormQuestionView[]
): FormQuestionView[] {
  return [...questions]
    .sort((a, b) => a.sortOrder - b.sortOrder)
    .filter(question => question.mapsToField !== 'Email');
}

export const questionKey = (question: FormQuestionView) =>
  question.questionId ?? `q${question.sortOrder}`;

function isBlank(value: ApplyAnswers['answers'][string] | undefined): boolean {
  if (value === undefined) return true;
  if (typeof value === 'boolean') return false;
  if (typeof value === 'string') return value.trim() === '';
  return value.length === 0;
}

/** Every problem on the page, so all of them show at once. */
export function findProblems(
  values: ApplyAnswers,
  questions: FormQuestionView[]
): Problems {
  const problems: Problems = {};
  const required: MessageKey = 'intake.error.requiredAnswer';
  if (!values.firstName.trim()) problems.firstName = required;
  if (!values.lastName.trim()) problems.lastName = required;
  if (!values.email.trim()) problems.email = required;
  else if (!EMAIL_PATTERN.test(values.email.trim()))
    problems.email = 'apply.badEmail';
  for (const question of askedQuestions(questions)) {
    const key = questionKey(question);
    const value = values.answers[key];
    const unticked = question.questionType === 'Checkbox' && value !== true;
    if (question.required && (isBlank(value) || unticked))
      problems[key] = required;
  }
  return problems;
}

function readBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(',').pop() ?? '');
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(file);
  });
}

async function answerFor(
  question: FormQuestionView,
  values: ApplyAnswers
): Promise<AnswerInput> {
  const questionId = question.questionId ?? '';
  if (question.mapsToField === 'Email')
    return { questionId, value: values.email.trim() };
  const value = values.answers[questionKey(question)];
  if (typeof value === 'boolean') return { questionId, value: String(value) };
  if (Array.isArray(value) && value.length > 0 && value[0] instanceof File) {
    const file = value[0];
    return {
      questionId,
      file: { fileName: file.name, fileBase64: await readBase64(file) },
    };
  }
  if (Array.isArray(value)) {
    return { questionId, value: (value as string[]).join(';') || null };
  }
  return { questionId, value: (value ?? '').trim() || null };
}

/**
 * The submission Intake.submitApplication takes. No session: this is a public operation. A41
 * (RT-38): formStamp is sent back exactly as getPublicForm gave it, and the server times Fastest
 * Human Form from it; startedAt is still sent for the contract but no longer used.
 */
export async function submissionFrom(
  slug: string,
  values: ApplyAnswers,
  questions: FormQuestionView[],
  startedAt: Date,
  formStamp: string | null | undefined
): Promise<ApplicationSubmission> {
  const ordered = [...questions].sort((a, b) => a.sortOrder - b.sortOrder);
  return {
    formSlug: slug,
    firstName: values.firstName.trim(),
    lastName: values.lastName.trim(),
    email: values.email.trim(),
    phone: values.phone.trim() || null,
    answers: await Promise.all(
      ordered.map(question => answerFor(question, values))
    ),
    honeypot: null,
    startedAt: startedAt.toISOString(),
    formStamp: formStamp ?? null,
  };
}

/** The catalog key for a failed call: the service's label, else the plain unexpected-error words. */
export function errorKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? 'shared.error.unexpected';
  }
  return 'shared.error.unexpected';
}
