import type { ReactNode } from 'react';
import type { MessageKey, MessageParams, MessageRef, Translator } from '@/i18n';
import type { IconName } from '@/ui';

/** What a field holds: text (also numbers as typed, dates, times), a yes/no, or files. */
export type AnswerValue = string | boolean | File[] | undefined;

export type Answers = Record<string, AnswerValue>;

/** One choice in a select or a set of radio cards. */
export interface ChoiceOption {
  value: string;
  /** A catalog key for fixed choices ... */
  labelKey?: MessageKey;
  /** ... or text from the org's data, such as a program name. */
  label?: string;
  hintKey?: MessageKey;
  hint?: string;
  icon?: IconName;
}

/** Choices, fixed or worked out from earlier answers (may load from a service). */
export type OptionsSource<A extends Answers = Answers> =
  | ChoiceOption[]
  | ((
      answers: A,
      i18n: Translator
    ) => ChoiceOption[] | Promise<ChoiceOption[]>);

interface FieldCommon {
  /** The answer's key, and the control's name attribute. */
  name: string;
  /** A catalog key for Portwood's own fields ... */
  labelKey?: MessageKey;
  /** ... or the org's own label, for fields an org adds. */
  label?: string;
  hintKey?: MessageKey;
  hint?: string;
  /**
   * True when the step cannot go on without an answer. A function decides from the answers so far,
   * for a field that is needed only some of the time; the label and the check both follow it.
   */
  required?: boolean | ((answers: Answers) => boolean);
  /** Hide the label when the step question already says it (still read aloud). */
  labelHidden?: boolean;
}

export type FieldSpec<A extends Answers = Answers> =
  | (FieldCommon & { kind: 'text'; maxLength?: number })
  | (FieldCommon & { kind: 'textarea'; maxLength?: number; rows?: number })
  | (FieldCommon & {
      kind: 'number';
      min?: number;
      max?: number;
      decimals?: boolean;
    })
  | (FieldCommon & { kind: 'date'; min?: string; max?: string })
  | (FieldCommon & { kind: 'time' })
  | (FieldCommon & { kind: 'select'; options: OptionsSource<A> })
  | (FieldCommon & { kind: 'radioCards'; options: OptionsSource<A> })
  | (FieldCommon & { kind: 'checkbox' })
  | (FieldCommon & { kind: 'file'; accept?: string; multiple?: boolean });

export type FieldKind = FieldSpec['kind'];

/** A problem with an answer, in plain words from the catalog. */
export interface ValidationIssue {
  /** The field it belongs to; leave empty for a problem with the whole step. */
  field?: string;
  key: MessageKey;
  params?: MessageParams;
}

export interface DefaultsContext<A extends Answers = Answers> {
  answers: A;
  i18n: Translator;
}

/** What a step's own content can read and change. */
export interface StepContentContext<A extends Answers = Answers> {
  answers: A;
  /** Sets one answer, as a field would; it clears that answer's problem. */
  setAnswer: (name: string, value: AnswerValue) => void;
  /** The problems the last check found on this step. */
  issues: ValidationIssue[];
  i18n: Translator;
}

/** One question. The engine shows one step at a time. */
export interface WizardStep<A extends Answers = Answers> {
  id: string;
  /** Short name for the progress list, such as "When". */
  nameKey: MessageKey;
  /**
   * The one question, such as "When does it start?". A step with `content` (a preview, a count, a
   * read-back) may leave it out and ask nothing; its name is the heading then.
   */
  questionKey?: MessageKey;
  /** One line under the question that says why it matters. */
  hintKey?: MessageKey;
  /** Usually one field; a few only when they answer one question together (day, start, end). */
  fields: FieldSpec<A>[];
  /**
   * Content of the step's own, shown above its fields, such as a preview of
   * the shifts the answers make. Use only Portwood UI parts in it, so it works
   * by keyboard and passes axe. A step may have content and no fields.
   */
  content?: (context: StepContentContext<A>) => ReactNode;
  /** Fills in the likeliest answers. Never overwrites an answer someone gave. */
  defaults?: (context: DefaultsContext<A>) => Partial<A> | Promise<Partial<A>>;
  /** Checks beyond "required" and number limits, which the engine does itself. */
  validate?: (answers: A, i18n: Translator) => ValidationIssue[];
  /** Leave the step out when it does not apply. */
  skip?: (answers: A) => boolean;
  /** The how-to article for this step, by its slug in docs/how-to. */
  helpSlug: string;
  /** The article step that shows this wizard step, if the article has one per step. */
  helpStep?: number;
}

/** One plain sentence on the review step. */
export type ReviewSentence = MessageRef & {
  /** Adds a Change link that goes back to this step. */
  stepId?: string;
};

export interface PublishContext {
  /** The draft this wizard was resumed from, if any. */
  draftId?: string;
}

export interface PublishResult {
  /** What happened, in plain words, such as "12 shifts are ready for sign-ups." */
  message: MessageRef;
  recordId?: string;
}

/** Which call failed: Publish, or Stop saving the draft. */
export type WizardErrorPhase = 'publish' | 'save';

export interface WizardErrorContext<A extends Answers = Answers> {
  phase: WizardErrorPhase;
  answers: A;
}

/** Where a failed Publish or Stop shows its message, in plain words. */
export interface WizardErrorTarget<A extends Answers = Answers> {
  key: MessageKey;
  params?: MessageParams;
  /** Reopens this step and shows the message there, so the person can fix it. */
  stepId?: string;
  /** The field on that step the message belongs to. */
  field?: string;
  /** Answers to change before the next try, such as an Id of a record someone deleted. */
  answers?: Partial<A>;
  /** The saved draft is gone, so the next Stop saves a new one. */
  forgetDraft?: boolean;
}

/**
 * Turns a failed call into a message: a catalog key, or a target with the step
 * to reopen. Returns nothing for errors it does not know; the next mapper, and
 * then the engine's generic message, take over.
 */
export type WizardErrorMapper<A extends Answers = Answers> = (
  error: unknown,
  context: WizardErrorContext<A>
) => WizardErrorTarget<A> | MessageKey | null | undefined;

/** A follow-up shown as a blue button after Publish. */
export interface WhatsNextAction {
  id: string;
  labelKey: MessageKey;
  icon: IconName;
  /** A Console route ... */
  to?: string;
  /** ... or an action. */
  onSelect?: () => void;
}

export interface WizardDefinition<A extends Answers = Answers> {
  /** Stable id, saved with drafts. */
  id: string;
  titleKey: MessageKey;
  steps: WizardStep<A>[];
  /** Adds a step for the required fields an org added to this object, if any. */
  customFields?: {
    objectApiName: string;
    fieldSetName?: string;
    helpSlug: string;
    helpStep?: number;
  };
  review: {
    helpSlug: string;
    helpStep?: number;
    /** Reads back what will happen, in plain sentences. */
    sentences: (answers: A, i18n: Translator) => ReviewSentence[];
    /** A preview of what volunteers will see. */
    preview?: (answers: A, i18n: Translator) => ReactNode;
  };
  /** Name for the draft on Home, such as "Spring Food Drive". */
  draftTitle?: (answers: A, i18n: Translator) => string;
  publish: (answers: A, context: PublishContext) => Promise<PublishResult>;
  /** Plain messages for the service errors this wizard knows, and the step that fixes each. */
  errorKey?: WizardErrorMapper<A>;
  whatsNext?: (result: PublishResult, answers: A) => WhatsNextAction[];
}

/** A wizard someone stopped part way. */
export interface WizardDraft {
  draftId?: string;
  wizardId: string;
  stepId: string;
  /** Step number when it stopped, for "saved at step 3". */
  stepNumber: number;
  title: string;
  answers: Answers;
  savedAt?: string;
}

/** Why the wizard handed control back to the page. */
export interface WizardExit {
  reason: 'stopped';
  draftId: string;
}
