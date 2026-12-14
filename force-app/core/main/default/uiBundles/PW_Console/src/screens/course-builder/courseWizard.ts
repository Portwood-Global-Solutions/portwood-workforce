// The New course wizard (TRN-003): name, content, quiz questions, passing
// score, and how long a pass counts, then Publish through Training.saveCourse.
import type { ConsoleClient, CourseDraft, CourseView } from '@/api/generated';
import type { MessageKey, Translator } from '@/i18n';
import type {
  Answers,
  ReviewSentence,
  ValidationIssue,
  WizardDefinition,
  WizardStep,
} from '@/wizard';

export const COURSE_WIZARD_ID = 'trn-course-wizard';
export const COURSE_WIZARD_HELP = 'build-a-training-course';
export const COURSES_ROUTE = '/training';
export const NEW_COURSE_ROUTE = '/training/new';
/** The most questions the wizard asks for, one step each. */
export const MAX_QUESTIONS = 10;

type Delivery = CourseView['delivery'];

export const DELIVERIES: { value: Delivery; key: MessageKey }[] = [
  { value: 'Video', key: 'courses.delivery.video' },
  { value: 'Reading', key: 'courses.delivery.reading' },
  { value: 'In Person', key: 'courses.delivery.inPerson' },
  { value: 'Quiz Only', key: 'courses.delivery.quizOnly' },
];

export type CourseAnswers = Answers & {
  name?: string;
  delivery?: string;
  contentUrl?: string;
  hasQuiz?: string;
  passingScore?: string;
  validForMonths?: string;
};

const WEB_LINK = /^https?:\/\/\S+$/i;
const NAME_MAX = 80;
const PROMPT_MAX = 255;

/** The answers typed one a line, trimmed, blank lines left out. */
export function optionLines(text: AnswerText): string[] {
  return (typeof text === 'string' ? text : '')
    .split(/\r?\n/)
    .map(line => line.trim())
    .filter(line => line.length > 0);
}

type AnswerText = Answers[string];

function hasQuiz(a: CourseAnswers): boolean {
  return a.hasQuiz === 'yes';
}

/** Whether question n (from 1) is part of the quiz. */
export function asksQuestion(a: CourseAnswers, n: number): boolean {
  if (!hasQuiz(a)) return false;
  return n === 1 || (asksQuestion(a, n - 1) && a[`more${n - 1}`] === true);
}

function wholeNumber(text: string | undefined): number | undefined {
  const value = (text ?? '').trim();
  return value === '' ? undefined : Number(value);
}

/** The wizard's answers as the service's CourseDraft. */
export function toCourseDraft(a: CourseAnswers): CourseDraft {
  const questions: CourseDraft['questions'] = [];
  for (let n = 1; n <= MAX_QUESTIONS && asksQuestion(a, n); n++) {
    questions.push({
      prompt: String(a[`prompt${n}`] ?? '').trim(),
      options: optionLines(a[`options${n}`]),
      correctIndex: Number(a[`right${n}`] ?? 0),
    });
  }
  const contentUrl = (a.contentUrl ?? '').trim();
  return {
    name: (a.name ?? '').trim(),
    delivery: DELIVERIES.find(d => d.value === a.delivery)?.value ?? 'Video',
    contentUrl: contentUrl === '' ? undefined : contentUrl,
    passingScore: hasQuiz(a) ? wholeNumber(a.passingScore) : undefined,
    validForMonths: wholeNumber(a.validForMonths),
    questions,
  };
}

function answerStep(n: number): WizardStep<CourseAnswers> {
  return {
    id: `a${n}`,
    nameKey: 'courses.wizard.right.name',
    questionKey: 'courses.wizard.right.question',
    hintKey: 'courses.wizard.right.hint',
    helpSlug: COURSE_WIZARD_HELP,
    helpStep: 3,
    skip: a => !asksQuestion(a, n),
    fields: [
      {
        kind: 'radioCards',
        name: `right${n}`,
        labelKey: 'courses.wizard.question.right',
        labelHidden: true,
        required: true,
        options: a =>
          optionLines(a[`options${n}`]).map((label, index) => ({
            value: String(index),
            label,
          })),
      },
      ...(n < MAX_QUESTIONS
        ? [
            {
              kind: 'checkbox' as const,
              name: `more${n}`,
              labelKey: 'courses.wizard.question.more' as MessageKey,
            },
          ]
        : []),
    ],
  };
}

function questionStep(n: number): WizardStep<CourseAnswers> {
  return {
    id: `q${n}`,
    nameKey: 'courses.wizard.question.name',
    questionKey: 'courses.wizard.question.question',
    hintKey: 'courses.wizard.question.hint',
    helpSlug: COURSE_WIZARD_HELP,
    helpStep: 3,
    skip: a => !asksQuestion(a, n),
    fields: [
      {
        kind: 'text',
        name: `prompt${n}`,
        labelKey: 'courses.wizard.question.prompt',
        required: true,
        maxLength: PROMPT_MAX,
      },
      {
        kind: 'textarea',
        name: `options${n}`,
        labelKey: 'courses.wizard.question.options',
        required: true,
        rows: 4,
      },
    ],
    validate: a => {
      const count = optionLines(a[`options${n}`]).length;
      return count < 2 || count > 10
        ? [{ field: `options${n}`, key: 'courses.wizard.question.fewOptions' }]
        : [];
    },
  };
}

function reviewSentences(a: CourseAnswers, i18n: Translator): ReviewSentence[] {
  const draft = toCourseDraft(a);
  const delivery = DELIVERIES.find(d => d.value === draft.delivery);
  const sentences: ReviewSentence[] = [
    {
      key: 'courses.wizard.review.name',
      params: { name: draft.name },
      stepId: 'name',
    },
    {
      key: 'courses.wizard.review.delivery',
      params: { delivery: delivery ? i18n.t(delivery.key) : '' },
      stepId: 'content',
    },
  ];
  if (draft.questions.length === 0) {
    sentences.push({ key: 'courses.wizard.review.noQuiz', stepId: 'quiz' });
  } else {
    sentences.push(
      {
        pluralKey: 'courses.wizard.review.questions',
        count: draft.questions.length,
        stepId: 'quiz',
      },
      {
        key: 'courses.wizard.review.score',
        params: { score: draft.passingScore ?? '' },
        stepId: 'score',
      }
    );
  }
  sentences.push(
    draft.validForMonths
      ? {
          pluralKey: 'courses.wizard.review.months',
          count: draft.validForMonths,
          stepId: 'valid',
        }
      : { key: 'courses.wizard.review.forever', stepId: 'valid' }
  );
  return sentences;
}

function contentProblems(a: CourseAnswers): ValidationIssue[] {
  const link = (a.contentUrl ?? '').trim();
  return link !== '' && !WEB_LINK.test(link)
    ? [{ field: 'contentUrl', key: 'courses.wizard.content.badLink' }]
    : [];
}

/** The New course wizard. Publish saves and publishes the course. */
export function createCourseWizard({
  client,
}: {
  client: ConsoleClient;
}): WizardDefinition<CourseAnswers> {
  const questionSteps = Array.from({ length: MAX_QUESTIONS }, (_, i) => [
    questionStep(i + 1),
    answerStep(i + 1),
  ]).flat();
  return {
    id: COURSE_WIZARD_ID,
    titleKey: 'courses.wizard.title',
    steps: [
      {
        id: 'name',
        nameKey: 'courses.wizard.name.name',
        questionKey: 'courses.wizard.name.question',
        hintKey: 'courses.wizard.name.hint',
        helpSlug: COURSE_WIZARD_HELP,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'name',
            labelKey: 'courses.wizard.name.field',
            required: true,
            maxLength: NAME_MAX,
          },
        ],
      },
      {
        id: 'content',
        nameKey: 'courses.wizard.content.name',
        questionKey: 'courses.wizard.content.question',
        hintKey: 'courses.wizard.content.hint',
        helpSlug: COURSE_WIZARD_HELP,
        helpStep: 2,
        defaults: () => ({ delivery: 'Video' }),
        fields: [
          {
            kind: 'radioCards',
            name: 'delivery',
            labelKey: 'courses.wizard.content.delivery',
            required: true,
            options: DELIVERIES.map(d => ({ value: d.value, labelKey: d.key })),
          },
          {
            kind: 'text',
            name: 'contentUrl',
            labelKey: 'courses.wizard.content.link',
            maxLength: 255,
          },
        ],
        validate: contentProblems,
      },
      {
        id: 'quiz',
        nameKey: 'courses.wizard.quiz.name',
        questionKey: 'courses.wizard.quiz.question',
        hintKey: 'courses.wizard.quiz.hint',
        helpSlug: COURSE_WIZARD_HELP,
        helpStep: 3,
        defaults: ({ answers }) => ({
          hasQuiz: answers.delivery === 'Quiz Only' ? 'yes' : 'no',
        }),
        fields: [
          {
            kind: 'radioCards',
            name: 'hasQuiz',
            labelKey: 'courses.wizard.quiz.field',
            labelHidden: true,
            required: true,
            options: [
              {
                value: 'yes',
                labelKey: 'courses.wizard.quiz.yes',
                icon: 'list',
              },
              {
                value: 'no',
                labelKey: 'courses.wizard.quiz.no',
                icon: 'close',
              },
            ],
          },
        ],
        validate: a =>
          a.delivery === 'Quiz Only' && !hasQuiz(a)
            ? [{ field: 'hasQuiz', key: 'training.error.noQuestions' }]
            : [],
      },
      ...questionSteps,
      {
        id: 'score',
        nameKey: 'courses.wizard.score.name',
        questionKey: 'courses.wizard.score.question',
        hintKey: 'courses.wizard.score.hint',
        helpSlug: COURSE_WIZARD_HELP,
        helpStep: 3,
        skip: a => !hasQuiz(a),
        fields: [
          {
            kind: 'number',
            name: 'passingScore',
            labelKey: 'courses.wizard.score.field',
            min: 0,
            max: 100,
          },
        ],
        validate: a =>
          (a.passingScore ?? '').trim() === ''
            ? [{ field: 'passingScore', key: 'training.error.noMinScore' }]
            : [],
      },
      {
        id: 'valid',
        nameKey: 'courses.wizard.valid.name',
        questionKey: 'courses.wizard.valid.question',
        hintKey: 'courses.wizard.valid.hint',
        helpSlug: COURSE_WIZARD_HELP,
        helpStep: 3,
        fields: [
          {
            kind: 'number',
            name: 'validForMonths',
            labelKey: 'courses.wizard.valid.field',
            min: 1,
            max: 999,
          },
        ],
      },
    ],
    review: {
      helpSlug: COURSE_WIZARD_HELP,
      helpStep: 4,
      sentences: reviewSentences,
    },
    draftTitle: a => (a.name ?? '').trim(),
    publish: async a => {
      const saved = await client.training.saveCourse({
        draft: toCourseDraft(a),
      });
      return {
        message: { key: 'courses.wizard.done', params: { name: saved.name } },
        recordId: saved.courseId,
      };
    },
    whatsNext: () => [
      {
        id: 'list',
        labelKey: 'courses.wizard.next.list',
        icon: 'list',
        to: COURSES_ROUTE,
      },
      {
        id: 'another',
        labelKey: 'courses.wizard.next.another',
        icon: 'add',
        to: NEW_COURSE_ROUTE,
      },
    ],
  };
}
