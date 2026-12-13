import type {
  ContactField,
  FormQuestionView,
  IntakeFormDraft,
  IntakeFormView,
  QuestionType,
} from '@/api/generated';
import type { MessageKey, Translator } from '@/i18n';
import type { Answers, ChoiceOption } from '@/wizard';

/** The most questions the builder takes; short forms get more answers. */
export const MAX_QUESTIONS = 20;

/** Rows per page in the forms list. */
export const FORMS_PAGE_SIZE = 25;

/** Small letters and numbers, with single dashes between them (the service checks the same). */
export const SLUG_PATTERN = /^[a-z0-9]+(-[a-z0-9]+)*$/;
export const MAX_SLUG = 60;

export const QUESTION_TYPES: Record<QuestionType, MessageKey> = {
  Text: 'forms.type.text',
  'Long Text': 'forms.type.longText',
  Picklist: 'forms.type.picklist',
  'Multi-Select': 'forms.type.multiSelect',
  Date: 'forms.type.date',
  Checkbox: 'forms.type.checkbox',
  Number: 'forms.type.number',
  Email: 'forms.type.email',
  Phone: 'forms.type.phone',
  File: 'forms.type.file',
};

export const CONTACT_FIELDS: Record<ContactField, MessageKey> = {
  Email: 'forms.field.email',
  Phone: 'forms.field.phone',
  MobilePhone: 'forms.field.mobilePhone',
  Birthdate: 'forms.field.birthdate',
  MailingStreet: 'forms.field.mailingStreet',
  MailingCity: 'forms.field.mailingCity',
  MailingState: 'forms.field.mailingState',
  MailingPostalCode: 'forms.field.mailingPostalCode',
  MailingCountry: 'forms.field.mailingCountry',
  PW_Emergency_Contact_Name__c: 'forms.field.emergencyContactName',
  PW_Emergency_Contact_Phone__c: 'forms.field.emergencyContactPhone',
  PW_Emergency_Contact_Relation__c: 'forms.field.emergencyContactRelation',
  PW_Preferred_Language__c: 'forms.field.preferredLanguage',
  PW_Email_Opt_In__c: 'forms.field.emailOptIn',
  PW_Age_Range__c: 'forms.field.ageRange',
  PW_Gender__c: 'forms.field.gender',
  PW_Race_Ethnicity__c: 'forms.field.raceEthnicity',
  PW_Veteran_Status__c: 'forms.field.veteranStatus',
  PW_Disability_Status__c: 'forms.field.disabilityStatus',
};

/** Answer types that need a list of choices. */
export const CHOICE_TYPES: QuestionType[] = ['Picklist', 'Multi-Select'];

export interface FormAnswers extends Answers {
  name?: string;
  slug?: string;
}

/** The answer names for question slot n (1-based). */
export const slot = (n: number) => ({
  label: `q${n}Label`,
  type: `q${n}Type`,
  mapsTo: `q${n}MapsTo`,
  required: `q${n}Required`,
  another: `q${n}Another`,
  choices: `q${n}Choices`,
});

const text = (answers: Answers, name: string) => {
  const value = answers[name];
  return typeof value === 'string' ? value.trim() : '';
};

/** Slot 1 always shows; each later slot shows when the one before asked for another. */
export function slotShown(n: number, answers: Answers): boolean {
  for (let before = 1; before < n; before++) {
    if (answers[slot(before).another] !== true) return false;
  }
  return n >= 1 && n <= MAX_QUESTIONS;
}

/** How many questions the answers hold. */
export function questionCount(answers: Answers): number {
  let count = 1;
  while (count < MAX_QUESTIONS && answers[slot(count).another] === true) {
    count++;
  }
  return count;
}

/** A suggested web address from a form name: "Spring Helpers!" becomes "spring-helpers". */
export function slugFrom(name: string): string {
  return name
    .toLowerCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, MAX_SLUG)
    .replace(/-+$/, '');
}

/** One question from its slot's answers. */
export function questionFrom(answers: Answers, n: number): FormQuestionView {
  const names = slot(n);
  const type = (text(answers, names.type) || 'Text') as QuestionType;
  const mapsTo = text(answers, names.mapsTo);
  return {
    questionId: null,
    label: text(answers, names.label),
    hintText: null,
    questionType: type,
    required: answers[names.required] === true,
    sortOrder: n,
    options: CHOICE_TYPES.includes(type)
      ? text(answers, names.choices)
          .split('\n')
          .map(line => line.trim())
          .filter(Boolean)
      : [],
    mapsToField: mapsTo ? (mapsTo as ContactField) : null,
  };
}

/** The wizard's answers as the draft Intake.saveFormDraft takes. */
export function draftFrom(answers: FormAnswers): IntakeFormDraft {
  const count = questionCount(answers);
  return {
    formId: null,
    name: (answers.name ?? '').trim(),
    slug: (answers.slug ?? '').trim(),
    programId: null,
    autoApprove: false,
    questions: Array.from({ length: count }, (_, i) =>
      questionFrom(answers, i + 1)
    ),
  };
}

/** Whether any question shown fills in the Contact's email. */
export function mapsEmail(answers: Answers): boolean {
  const count = questionCount(answers);
  return Array.from({ length: count }, (_, i) => i + 1).some(
    n => text(answers, slot(n).mapsTo) === 'Email'
  );
}

export function typeOptions(): ChoiceOption[] {
  return (Object.keys(QUESTION_TYPES) as QuestionType[]).map(value => ({
    value,
    labelKey: QUESTION_TYPES[value],
  }));
}

export function fieldOptions(): ChoiceOption[] {
  return [
    { value: '', labelKey: 'forms.builder.question.mapsToNone' },
    ...(Object.keys(CONTACT_FIELDS) as ContactField[]).map(value => ({
      value,
      labelKey: CONTACT_FIELDS[value],
    })),
  ];
}

/** Forms in a steady order: by name, then by web address. */
export function sortForms(
  forms: IntakeFormView[],
  i18n: Translator
): IntakeFormView[] {
  return [...forms].sort(
    (a, b) =>
      a.name.localeCompare(b.name, i18n.locale) || a.slug.localeCompare(b.slug)
  );
}
