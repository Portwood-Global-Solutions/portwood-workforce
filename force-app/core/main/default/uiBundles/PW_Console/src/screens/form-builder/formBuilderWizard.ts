import type { ConsoleClient } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { ReviewSentence, WizardDefinition, WizardStep } from '@/wizard';
import {
  CHOICE_TYPES,
  draftFrom,
  fieldOptions,
  MAX_QUESTIONS,
  MAX_SLUG,
  mapsEmail,
  questionFrom,
  QUESTION_TYPES,
  slot,
  slotShown,
  slugFrom,
  SLUG_PATTERN,
  typeOptions,
  type FormAnswers,
} from './formModel';

export const FORM_BUILDER_ID = 'intake-form-builder';
export const FORM_BUILDER_HELP = 'build-a-sign-up-form';

/** Steps 3 and on: one question per slot, and its choices when it is a list. */
function questionSteps(n: number): WizardStep<FormAnswers>[] {
  const names = slot(n);
  const last = n === MAX_QUESTIONS;
  return [
    {
      id: `question-${n}`,
      nameKey: `forms.builder.slot.${n}` as MessageKey,
      questionKey: 'forms.builder.question.question',
      hintKey: 'forms.builder.question.hint',
      helpSlug: FORM_BUILDER_HELP,
      helpStep: 2,
      skip: answers => !slotShown(n, answers),
      fields: [
        {
          kind: 'text',
          name: names.label,
          labelKey: 'forms.builder.question.label',
          required: true,
          maxLength: 255,
        },
        {
          kind: 'select',
          name: names.type,
          labelKey: 'forms.builder.question.type',
          required: true,
          options: typeOptions(),
        },
        {
          kind: 'select',
          name: names.mapsTo,
          labelKey: 'forms.builder.question.mapsTo',
          hintKey: 'forms.builder.question.mapsToHint',
          options: fieldOptions(),
        },
        {
          kind: 'checkbox',
          name: names.required,
          labelKey: 'forms.builder.question.required',
        },
        ...(last
          ? []
          : [
              {
                kind: 'checkbox' as const,
                name: names.another,
                labelKey: 'forms.builder.question.another' as MessageKey,
              },
            ]),
      ],
      // The first question asks for the email every form needs; later ones start as short text.
      defaults: ({ i18n }) =>
        n === 1
          ? {
              [names.label]: i18n.t('forms.builder.question.defaultEmail'),
              [names.type]: 'Email',
              [names.mapsTo]: 'Email',
              [names.required]: true,
            }
          : { [names.type]: 'Text', [names.mapsTo]: '' },
      validate: answers => {
        if (
          answers[names.mapsTo] === 'Email' &&
          answers[names.required] !== true
        ) {
          return [
            {
              field: names.required,
              key: 'forms.builder.question.emailRequired',
            },
          ];
        }
        const lastShown = last || answers[names.another] !== true;
        if (lastShown && !mapsEmail(answers)) {
          return [{ field: names.mapsTo, key: 'forms.builder.more.needEmail' }];
        }
        return [];
      },
    },
    {
      id: `choices-${n}`,
      nameKey: 'forms.builder.choices.name',
      questionKey: 'forms.builder.choices.question',
      hintKey: 'forms.builder.choices.hint',
      helpSlug: FORM_BUILDER_HELP,
      helpStep: 2,
      skip: answers =>
        !slotShown(n, answers) ||
        !CHOICE_TYPES.includes(questionFrom(answers, n).questionType),
      fields: [
        {
          kind: 'textarea',
          name: names.choices,
          labelKey: 'forms.builder.choices.field',
          required: true,
          rows: 6,
        },
      ],
    },
  ];
}

/** The form builder: name, web address, the questions one at a time, then Publish. */
export function createFormBuilderWizard(
  client: ConsoleClient
): WizardDefinition<FormAnswers> {
  return {
    id: FORM_BUILDER_ID,
    titleKey: 'forms.builder.title',
    steps: [
      {
        id: 'name',
        nameKey: 'forms.builder.name.name',
        questionKey: 'forms.builder.name.question',
        hintKey: 'forms.builder.name.hint',
        helpSlug: FORM_BUILDER_HELP,
        helpStep: 1,
        fields: [
          {
            kind: 'text',
            name: 'name',
            labelKey: 'forms.builder.name.field',
            required: true,
            maxLength: 80,
          },
        ],
      },
      {
        id: 'address',
        nameKey: 'forms.builder.address.name',
        questionKey: 'forms.builder.address.question',
        hintKey: 'forms.builder.address.hint',
        helpSlug: FORM_BUILDER_HELP,
        helpStep: 1,
        fields: [
          {
            kind: 'text',
            name: 'slug',
            labelKey: 'forms.builder.address.field',
            required: true,
            maxLength: MAX_SLUG,
          },
        ],
        defaults: ({ answers }) => ({ slug: slugFrom(answers.name ?? '') }),
        validate: answers =>
          SLUG_PATTERN.test((answers.slug ?? '').trim())
            ? []
            : [{ field: 'slug', key: 'forms.builder.address.bad' }],
      },
      ...Array.from({ length: MAX_QUESTIONS }, (_, i) =>
        questionSteps(i + 1)
      ).flat(),
    ],
    review: {
      helpSlug: FORM_BUILDER_HELP,
      helpStep: 4,
      sentences: (answers, i18n) => {
        const draft = draftFrom(answers);
        const lines: ReviewSentence[] = [
          {
            key: 'forms.builder.review.form',
            params: { name: draft.name, slug: draft.slug },
            stepId: 'address',
          },
        ];
        draft.questions.forEach((question, index) =>
          lines.push({
            key: 'forms.builder.review.question',
            params: {
              number: index + 1,
              label: question.label,
              type: i18n.t(QUESTION_TYPES[question.questionType]),
              required: question.required
                ? i18n.t('forms.builder.review.required')
                : '',
            },
            stepId: `question-${index + 1}`,
          })
        );
        return lines;
      },
    },
    draftTitle: answers => answers.name ?? '',
    publish: async answers => {
      const saved = await client.intake.saveFormDraft({
        draft: draftFrom(answers),
      });
      const live = await client.intake.publishForm({ formId: saved.formId });
      return {
        message: { key: 'forms.builder.done', params: { name: live.name } },
        recordId: live.formId,
      };
    },
    whatsNext: () => [
      {
        id: 'forms',
        labelKey: 'forms.builder.next.list',
        icon: 'list',
        to: '/forms',
      },
    ],
  };
}
