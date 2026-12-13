import type {
  AnswerInput,
  ApplicationDetail,
  ConsoleClient,
  FormQuestionView,
  IntakeFormView,
} from '@/api/generated';
import type {
  AnswerValue,
  Answers,
  FieldSpec,
  ReviewSentence,
  WizardDefinition,
  WizardStep,
} from '@/wizard';
import { EMAIL_PATTERN } from './reviewModel';
import { REVIEW_HELP } from './ReviewQueueScreen';

export const PAPER_WIZARD_ID = 'intake-paper-application';

export interface PaperAnswers extends Answers {
  formId?: string;
  firstName?: string;
  lastName?: string;
  email?: string;
  phone?: string;
}

/** The answer name for one form question. */
export const answerName = (question: FormQuestionView) =>
  `a_${question.questionId ?? question.sortOrder}`;

/** Questions that get their own step: the email question is answered on the email step. */
const asked = (form: IntakeFormView) =>
  [...form.questions]
    .sort((a, b) => a.sortOrder - b.sortOrder)
    .filter(q => q.mapsToField !== 'Email');

function fieldFor(question: FormQuestionView): FieldSpec<PaperAnswers> {
  const common = {
    name: answerName(question),
    label: question.label,
    hint: question.hintText ?? undefined,
    required: question.required,
  };
  switch (question.questionType) {
    case 'Long Text':
      return { ...common, kind: 'textarea' };
    case 'Picklist':
      return {
        ...common,
        kind: 'select',
        options: question.options.map(value => ({ value, label: value })),
      };
    case 'Multi-Select':
      return {
        ...common,
        kind: 'textarea',
        hintKey: 'review.paper.answer.many',
      };
    case 'Date':
      return { ...common, kind: 'date' };
    case 'Number':
      return { ...common, kind: 'number', decimals: true };
    case 'Checkbox':
      return { ...common, kind: 'checkbox', required: false };
    case 'File':
      return { ...common, kind: 'file' };
    default:
      return { ...common, kind: 'text', maxLength: 255 };
  }
}

/** One step per question of every form; each shows only for its own form. */
function answerSteps(forms: IntakeFormView[]): WizardStep<PaperAnswers>[] {
  return forms.flatMap(form =>
    asked(form).map(question => ({
      id: `answer-${answerName(question)}`,
      nameKey: 'review.paper.answer.name' as const,
      questionKey: 'review.paper.answer.question' as const,
      hintKey: 'review.paper.answer.hint' as const,
      helpSlug: REVIEW_HELP,
      helpStep: 4,
      skip: (answers: PaperAnswers) => answers.formId !== form.formId,
      fields: [fieldFor(question)],
    }))
  );
}

function readBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(',').pop() ?? '');
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(file);
  });
}

/** One answer as the service takes it; a list answer joins its lines with semicolons. */
async function answerInput(
  question: FormQuestionView,
  value: AnswerValue,
  email: string
): Promise<AnswerInput> {
  const questionId = question.questionId ?? '';
  if (question.mapsToField === 'Email') return { questionId, value: email };
  if (Array.isArray(value)) {
    const [file] = value;
    return file
      ? {
          questionId,
          file: { fileName: file.name, fileBase64: await readBase64(file) },
        }
      : { questionId, value: null };
  }
  if (typeof value === 'boolean') return { questionId, value: String(value) };
  const text = (value ?? '').trim();
  const joined =
    question.questionType === 'Multi-Select'
      ? text
          .split('\n')
          .map(line => line.trim())
          .filter(Boolean)
          .join(';')
      : text;
  return { questionId, value: joined || null };
}

/** Did the application land on someone already in Salesforce? */
export function matchedExisting(detail: ApplicationDetail): boolean {
  return detail.duplicates.some(d => d.contactId === detail.summary.contactId);
}

/** Enter a paper application: the form, the name, the email, then each answer. */
export function createPaperWizard(
  client: ConsoleClient,
  forms: IntakeFormView[],
  startedAt: Date
): WizardDefinition<PaperAnswers> {
  const formOf = (answers: PaperAnswers) =>
    forms.find(form => form.formId === answers.formId);
  return {
    id: PAPER_WIZARD_ID,
    titleKey: 'review.paper.title',
    steps: [
      {
        id: 'form',
        nameKey: 'review.paper.form.name',
        questionKey: 'review.paper.form.question',
        hintKey: 'review.paper.form.hint',
        helpSlug: REVIEW_HELP,
        helpStep: 4,
        fields: [
          {
            kind: 'select',
            name: 'formId',
            labelKey: 'review.paper.form.field',
            required: true,
            options: forms.map(form => ({
              value: form.formId,
              label: form.name,
            })),
          },
        ],
        defaults: () =>
          forms.length === 1 ? { formId: forms[0]?.formId } : {},
      },
      {
        id: 'person',
        nameKey: 'review.paper.person.name',
        questionKey: 'review.paper.person.question',
        hintKey: 'review.paper.person.hint',
        helpSlug: REVIEW_HELP,
        helpStep: 4,
        fields: [
          {
            kind: 'text',
            name: 'firstName',
            labelKey: 'review.paper.person.first',
            required: true,
            maxLength: 40,
          },
          {
            kind: 'text',
            name: 'lastName',
            labelKey: 'review.paper.person.last',
            required: true,
            maxLength: 80,
          },
        ],
      },
      {
        id: 'contact',
        nameKey: 'review.paper.contact.name',
        questionKey: 'review.paper.contact.question',
        hintKey: 'review.paper.contact.hint',
        helpSlug: REVIEW_HELP,
        helpStep: 4,
        fields: [
          {
            kind: 'text',
            name: 'email',
            labelKey: 'review.paper.contact.email',
            required: true,
            maxLength: 80,
          },
          {
            kind: 'text',
            name: 'phone',
            labelKey: 'review.paper.contact.phone',
            maxLength: 40,
          },
        ],
        validate: answers =>
          EMAIL_PATTERN.test((answers.email ?? '').trim())
            ? []
            : [{ field: 'email', key: 'review.paper.contact.badEmail' }],
      },
      ...answerSteps(forms),
    ],
    review: {
      helpSlug: REVIEW_HELP,
      helpStep: 4,
      sentences: answers => {
        const form = formOf(answers);
        const lines: ReviewSentence[] = [
          {
            key: 'review.paper.review.person',
            params: {
              name: `${answers.firstName ?? ''} ${answers.lastName ?? ''}`.trim(),
              email: (answers.email ?? '').trim(),
              form: form?.name ?? '',
            },
            stepId: 'person',
          },
        ];
        for (const question of form ? asked(form) : []) {
          const value = answers[answerName(question)];
          const shown = Array.isArray(value)
            ? value.map(file => file.name).join(', ')
            : String(value ?? '');
          if (shown) {
            lines.push({
              key: 'review.paper.review.answer',
              params: { question: question.label, answer: shown },
              stepId: `answer-${answerName(question)}`,
            });
          }
        }
        return lines;
      },
    },
    draftTitle: answers =>
      `${answers.firstName ?? ''} ${answers.lastName ?? ''}`.trim(),
    publish: async answers => {
      const form = formOf(answers);
      const email = (answers.email ?? '').trim();
      const ordered = [...(form?.questions ?? [])].sort(
        (a, b) => a.sortOrder - b.sortOrder
      );
      const inputs = await Promise.all(
        ordered.map(question =>
          answerInput(question, answers[answerName(question)], email)
        )
      );
      const detail = await client.intake.submitPaperApplication({
        submission: {
          formSlug: form?.slug ?? '',
          firstName: (answers.firstName ?? '').trim(),
          lastName: (answers.lastName ?? '').trim(),
          email,
          phone: (answers.phone ?? '').trim() || null,
          answers: inputs,
          honeypot: null,
          startedAt: startedAt.toISOString(),
        },
      });
      const name = detail.summary.contactName;
      return {
        message: matchedExisting(detail)
          ? { key: 'review.paper.done.matched', params: { name } }
          : { key: 'review.paper.done.new', params: { name } },
        recordId: detail.summary.applicationId,
      };
    },
    whatsNext: () => [
      {
        id: 'queue',
        labelKey: 'review.decide.next.queue',
        icon: 'list',
        to: '/applications',
      },
    ],
  };
}
