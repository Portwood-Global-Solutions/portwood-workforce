// The wizard's rules, with no React in them, so they are easy to test.
import type { MessageKey, Translator } from '@/i18n';
import { en, keyByCustomLabel } from '@/i18n/generated/catalog';
import type {
  Answers,
  AnswerValue,
  ChoiceOption,
  FieldSpec,
  ReviewSentence,
  ValidationIssue,
  WizardDefinition,
  WizardErrorContext,
  WizardErrorMapper,
  WizardErrorTarget,
  WizardStep,
} from './types';

export const REVIEW_STEP_ID = 'review';
export const CUSTOM_FIELDS_STEP_ID = 'custom-fields';

/** Resolved choices for the select and radio-card fields on a step, by field name. */
export type StepOptions = Record<string, ChoiceOption[]>;

/** The definition's steps, plus a step for the org's required fields when it has any. */
export function buildSteps<A extends Answers>(
  definition: WizardDefinition<A>,
  customFields: FieldSpec<Answers>[]
): WizardStep<A>[] {
  const steps = [...definition.steps];
  if (definition.customFields && customFields.length > 0) {
    steps.push({
      id: CUSTOM_FIELDS_STEP_ID,
      nameKey: 'common.wizard.customFields.name',
      questionKey: 'common.wizard.customFields.question',
      hintKey: 'common.wizard.customFields.hint',
      fields: customFields as FieldSpec<A>[],
      helpSlug: definition.customFields.helpSlug,
      helpStep: definition.customFields.helpStep,
    });
  }
  const ids = new Set<string>();
  for (const step of steps) {
    if (!step.questionKey && !step.content) {
      throw new Error(
        `Wizard ${definition.id} step "${step.id}" needs a question or content of its own.`
      );
    }
    if (step.id === REVIEW_STEP_ID || ids.has(step.id)) {
      throw new Error(
        `Wizard ${definition.id} has a step id "${step.id}" that is used twice or reserved.`
      );
    }
    ids.add(step.id);
  }
  return steps;
}

/** The steps that apply to these answers. */
export function visibleSteps<A extends Answers>(
  steps: WizardStep<A>[],
  answers: A
): WizardStep<A>[] {
  return steps.filter(step => !step.skip?.(answers));
}

export function isEmptyAnswer(value: AnswerValue): boolean {
  if (value === undefined || value === false) return true;
  if (typeof value === 'string') return value.trim() === '';
  if (Array.isArray(value)) return value.length === 0;
  return false;
}

/** Reads a typed number; accepts a decimal comma. Returns null if it is not a number. */
export function parseNumber(text: string, decimals = false): number | null {
  const cleaned = text.trim().replace(/\s/g, '');
  const pattern = decimals ? /^-?\d+([.,]\d+)?$/ : /^-?\d+$/;
  if (!pattern.test(cleaned)) return null;
  return Number(cleaned.replace(',', '.'));
}

/** Resolves every field's choices (fixed lists or functions of earlier answers). */
export async function resolveOptions<A extends Answers>(
  fields: FieldSpec<A>[],
  answers: A,
  i18n: Translator
): Promise<StepOptions> {
  const entries = await Promise.all(
    fields.map(async field => {
      if (field.kind !== 'select' && field.kind !== 'radioCards') return null;
      const source = field.options;
      const options =
        typeof source === 'function' ? await source(answers, i18n) : source;
      return [field.name, options] as const;
    })
  );
  return Object.fromEntries(
    entries.filter(
      (entry): entry is readonly [string, ChoiceOption[]] => entry !== null
    )
  );
}

/** Clears a choice that is no longer on offer, for example a job from another program. */
export function pruneInvalidChoices<A extends Answers>(
  fields: FieldSpec<A>[],
  answers: A,
  options: StepOptions
): A {
  const next: Answers = { ...answers };
  for (const field of fields) {
    const choices = options[field.name];
    const value = next[field.name];
    if (
      choices &&
      typeof value === 'string' &&
      value !== '' &&
      !choices.some(c => c.value === value)
    ) {
      next[field.name] = undefined;
    }
  }
  return next as A;
}

/** Fills in defaults only where nobody has answered yet. */
export function applyDefaults<A extends Answers>(
  answers: A,
  defaults: Partial<A>
): A {
  const next: Answers = { ...answers };
  for (const [name, value] of Object.entries(defaults)) {
    if (next[name] === undefined && value !== undefined)
      next[name] = value as AnswerValue;
  }
  return next as A;
}

/** Whether a field needs an answer, given the answers so far. */
export function isRequired<A extends Answers>(
  field: FieldSpec<A>,
  answers: Answers
): boolean {
  return typeof field.required === 'function'
    ? field.required(answers)
    : Boolean(field.required);
}

/** The engine's own checks for one field: required, numbers, length, and choices. */
export function checkField<A extends Answers>(
  field: FieldSpec<A>,
  value: AnswerValue,
  choices: ChoiceOption[] | undefined,
  answers: Answers = {}
): ValidationIssue | null {
  const isChoice = field.kind === 'select' || field.kind === 'radioCards';
  if (isEmptyAnswer(value)) {
    if (!isRequired(field, answers)) return null;
    return {
      field: field.name,
      key: isChoice ? 'common.error.pickOne' : 'common.error.required',
    };
  }
  if (field.kind === 'number' && typeof value === 'string') {
    const number = parseNumber(value, field.decimals);
    if (number === null)
      return { field: field.name, key: 'common.error.number' };
    if (field.min !== undefined && number < field.min) {
      return {
        field: field.name,
        key: 'common.error.numberMin',
        params: { min: field.min },
      };
    }
    if (field.max !== undefined && number > field.max) {
      return {
        field: field.name,
        key: 'common.error.numberMax',
        params: { max: field.max },
      };
    }
  }
  if (
    (field.kind === 'text' || field.kind === 'textarea') &&
    field.maxLength &&
    typeof value === 'string'
  ) {
    if (value.length > field.maxLength) {
      return {
        field: field.name,
        key: 'common.error.tooLong',
        params: { max: field.maxLength },
      };
    }
  }
  if (
    isChoice &&
    choices &&
    typeof value === 'string' &&
    !choices.some(c => c.value === value)
  ) {
    return { field: field.name, key: 'common.error.pickOne' };
  }
  return null;
}

/**
 * Every problem on a step: the engine's checks first, then the step's own
 * rules. A field shows at most one problem at a time.
 */
export function validateStep<A extends Answers>(
  step: WizardStep<A>,
  answers: A,
  options: StepOptions,
  i18n: Translator
): ValidationIssue[] {
  const issues: ValidationIssue[] = [];
  const flagged = new Set<string>();
  for (const field of step.fields) {
    const issue = checkField(
      field,
      answers[field.name],
      options[field.name],
      answers
    );
    if (issue) {
      issues.push(issue);
      flagged.add(field.name);
    }
  }
  if (issues.length === 0 && step.validate) {
    for (const issue of step.validate(answers, i18n)) {
      if (issue.field && flagged.has(issue.field)) continue;
      issues.push(issue);
      if (issue.field) flagged.add(issue.field);
    }
  }
  return issues;
}

/** An answer in words, for the review step. */
export function describeAnswer<A extends Answers>(
  field: FieldSpec<A>,
  value: AnswerValue,
  i18n: Translator,
  choices?: ChoiceOption[]
): string {
  if (value === undefined) return '';
  if (typeof value === 'boolean')
    return i18n.t(
      value ? 'common.wizard.review.yes' : 'common.wizard.review.no'
    );
  if (Array.isArray(value))
    return i18n.formatList(value.map(file => file.name));
  if (field.kind === 'date') return i18n.formatDate(value);
  if (field.kind === 'time') return i18n.formatTime(value);
  if (field.kind === 'checkbox') return i18n.t('common.wizard.review.yes');
  const choice = choices?.find(c => c.value === value);
  if (choice)
    return choice.label ?? (choice.labelKey ? i18n.t(choice.labelKey) : value);
  return value;
}

/** One review sentence per org field with an answer, after the wizard's own sentences. */
export function customFieldSentences<A extends Answers>(
  steps: WizardStep<A>[],
  answers: A,
  i18n: Translator
): ReviewSentence[] {
  const step = steps.find(s => s.id === CUSTOM_FIELDS_STEP_ID);
  if (!step) return [];
  return step.fields
    .filter(field => !isEmptyAnswer(answers[field.name]))
    .map(field => ({
      key: 'common.wizard.review.extra' as const,
      params: {
        label:
          field.label ?? (field.labelKey ? i18n.t(field.labelKey) : field.name),
        value: describeAnswer(field, answers[field.name], i18n),
      },
      stepId: CUSTOM_FIELDS_STEP_ID,
    }));
}

/**
 * Asks each error mapper in turn (the wizard's, the page's, the app's) for the
 * plain message of a failed Publish or Stop. Null when none knows the error;
 * the engine then shows its generic message. A mapper that throws is skipped.
 */
export function mapWizardError<A extends Answers>(
  error: unknown,
  context: WizardErrorContext<A>,
  mappers: (WizardErrorMapper<A> | undefined)[]
): WizardErrorTarget<A> | null {
  for (const mapper of mappers) {
    if (!mapper) continue;
    let found: ReturnType<WizardErrorMapper<A>>;
    try {
      found = mapper(error, context);
    } catch {
      continue;
    }
    if (typeof found === 'string') return { key: found };
    if (found) return found;
  }
  return null;
}

/**
 * The catalog message for a service error's label key, if the catalog has one.
 * The key may be the custom label name (PW_Error_*) or the catalog key itself.
 * The Console's apiErrorKey uses this too, so a screen and a wizard always show
 * the same words for the same failure.
 */
export function labeledErrorKey(error: unknown): MessageKey | null {
  const labelKey =
    typeof error === 'object' && error !== null && 'labelKey' in error
      ? (error as { labelKey: unknown }).labelKey
      : undefined;
  if (typeof labelKey !== 'string') return null;
  if (labelKey in keyByCustomLabel) return keyByCustomLabel[labelKey] ?? null;
  return labelKey in en ? (labelKey as MessageKey) : null;
}

/** The catalog key a wizard's own draft message would have: wizard.<wizardKey in camel case>.draftFailed. */
export function ownDraftKey(wizardKey: string): string {
  const camel = wizardKey
    .toLowerCase()
    .replace(/[^a-z0-9]+([a-z0-9])/g, (_, letter: string) =>
      letter.toUpperCase()
    )
    .replace(/[^a-zA-Z0-9]/g, '');
  return `wizard.${camel}.draftFailed`;
}

/**
 * The message for a draft that could not be saved: the wizard's own (ownDraftKey) when the
 * catalog has it, else the general one.
 */
export function draftErrorKey(
  wizardKey: string,
  inCatalog: (key: string) => boolean = key => key in en
): MessageKey {
  const own = ownDraftKey(wizardKey);
  return inCatalog(own) ? (own as MessageKey) : 'common.wizard.draftFailed';
}
