// The New waiver wizard (WVR-003): name, text, the programs that need it, how
// often people sign again, and whether a parent signs for minors; then a
// review with a preview, and Activate. Stop keeps the answers as a wizard draft.
import {
  PwApiError,
  type ConsoleClient,
  type ProgramView,
  type WaiverDraft,
  type WaiverTemplateView,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type {
  Answers,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';
import { labeledErrorKey } from '@/wizard';

export const WAIVER_WIZARD_ID = 'wvr-waiver-wizard';
export const WAIVER_WIZARD_HELP = 'create-a-waiver';
export const WAIVERS_ROUTE = '/waivers';
export const NEW_WAIVER_ROUTE = '/waivers/new';

/** The most programs one waiver can name (WaiverDraft.programIds). */
export const MAX_PROGRAMS = 50;
const NAME_MAX = 80;
const TEXT_MAX = 100_000;

export type WaiverAnswers = Answers & {
  /** The version this one replaces, when the wizard makes a new version. */
  templateId?: string;
  name?: string;
  text?: string;
  /** The picked program Ids, joined with commas. */
  programs?: string;
  often?: string;
  guardian?: string;
};

/** How often people sign again, as Valid For (Months); blank means once. */
export const HOW_OFTEN: {
  value: string;
  key: string;
  months: number | null;
}[] = [
  { value: '12', key: 'yearly', months: 12 },
  { value: '24', key: 'twoYears', months: 24 },
  { value: 'once', key: 'once', months: null },
];

/** The program Ids in the answer. */
export function pickedPrograms(value: string | undefined): string[] {
  return (value ?? '')
    .split(',')
    .map(id => id.trim())
    .filter(Boolean);
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** The typed text as safe HTML: a paragraph per blank-line block, a line break per line. */
export function textToHtml(text: string | undefined): string {
  return (text ?? '')
    .split(/\n\s*\n/)
    .map(block => block.trim())
    .filter(Boolean)
    .map(block => `<p>${escapeHtml(block).replace(/\n/g, '<br>')}</p>`)
    .join('');
}

/** A version's HTML as the plain text the wizard edits. */
export function htmlToText(html: string | undefined): string {
  return (html ?? '')
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<\/(p|div|li|h[1-6])>/gi, '\n\n')
    .replace(/<[^>]*>/g, '')
    .replace(/&nbsp;/g, ' ')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&amp;/g, '&')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

/** The paragraphs of the typed text, for the preview. */
export function paragraphs(text: string | undefined): string[] {
  return (text ?? '')
    .split(/\n\s*\n/)
    .map(block => block.trim())
    .filter(Boolean);
}

function howOften(a: WaiverAnswers) {
  return HOW_OFTEN.find(h => h.value === a.often) ?? HOW_OFTEN[0]!;
}

/** The wizard's answers as the service's WaiverDraft. */
export function toWaiverDraft(a: WaiverAnswers): WaiverDraft {
  return {
    templateId: a.templateId || undefined,
    name: (a.name ?? '').trim(),
    bodyHtml: textToHtml(a.text),
    validityMonths: howOften(a).months,
    guardianForMinors: a.guardian === 'yes',
    programIds: pickedPrograms(a.programs),
    roleIds: [],
  };
}

/** Answers that start a new version of a live waiver. */
export function answersFrom(version: WaiverTemplateView): WaiverAnswers {
  const months = version.validityMonths ?? null;
  return {
    templateId: version.templateId,
    name: version.name,
    text: htmlToText(version.bodyHtml),
    often: HOW_OFTEN.find(h => h.months === months)?.value ?? 'once',
    guardian: version.guardianForMinors ? 'yes' : 'no',
  };
}

/** The step a service error belongs on. */
export function stepForError(labelKey: string): string | undefined {
  if (labelKey === 'PW_Error_Wvr_Empty_Body') return 'text';
  if (labelKey === 'PW_Error_Validation') return 'name';
  return undefined;
}

/**
 * A refused Activate in plain words, on the step that fixes it. A version
 * someone deleted cannot be replaced, so the next try starts a new waiver.
 */
export function waiverPublishError(
  error: unknown
): WizardErrorTarget<WaiverAnswers> | null {
  if (!(error instanceof PwApiError)) return null;
  const key = labeledErrorKey(error) ?? 'common.error.generic';
  const stepId = stepForError(error.labelKey);
  return {
    key,
    stepId,
    field: stepId,
    answers:
      error.labelKey === 'PW_Error_Not_Found'
        ? { templateId: undefined }
        : undefined,
  };
}

export interface WaiverWizardOptions {
  client: ConsoleClient;
  /** The programs people can pick. */
  programs: ProgramView[];
  /** Every waiver version, to catch a name already in use. */
  versions: WaiverTemplateView[];
  /** The picker step's content, built by the screen from kit parts. */
  programPicker: NonNullable<
    WizardDefinition<WaiverAnswers>['steps'][number]['content']
  >;
  /** The review's preview of the text. */
  preview: NonNullable<WizardDefinition<WaiverAnswers>['review']['preview']>;
}

export function createWaiverWizard({
  client,
  programs,
  versions,
  programPicker,
  preview,
}: WaiverWizardOptions): WizardDefinition<WaiverAnswers> {
  const help = { helpSlug: WAIVER_WIZARD_HELP };
  const programName = (id: string) =>
    programs.find(p => p.programId === id)?.name ?? '';
  return {
    id: WAIVER_WIZARD_ID,
    titleKey: 'waivers.wizard.title',
    steps: [
      {
        id: 'name',
        nameKey: 'waivers.wizard.name.name',
        questionKey: 'waivers.wizard.name.question',
        hintKey: 'waivers.wizard.name.hint',
        ...help,
        helpStep: 1,
        fields: [
          {
            kind: 'text',
            name: 'name',
            labelKey: 'waivers.wizard.name.field',
            labelHidden: true,
            required: true,
            maxLength: NAME_MAX,
          },
        ],
        validate: a => {
          const name = (a.name ?? '').trim().toLocaleLowerCase();
          const replaced = versions.find(v => v.templateId === a.templateId);
          const taken = versions.some(
            v =>
              v.name.trim().toLocaleLowerCase() === name &&
              v.name !== replaced?.name
          );
          return taken
            ? [{ field: 'name', key: 'waivers.wizard.name.taken' }]
            : [];
        },
      },
      {
        id: 'text',
        nameKey: 'waivers.wizard.text.name',
        questionKey: 'waivers.wizard.text.question',
        hintKey: 'waivers.wizard.text.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'textarea',
            name: 'text',
            labelKey: 'waivers.wizard.text.field',
            labelHidden: true,
            required: true,
            rows: 12,
            maxLength: TEXT_MAX,
          },
        ],
        validate: a =>
          paragraphs(a.text).length === 0
            ? [{ field: 'text', key: 'waiver.error.emptyBody' }]
            : [],
      },
      {
        id: 'programs',
        nameKey: 'waivers.wizard.programs.name',
        questionKey: 'waivers.wizard.programs.question',
        hintKey: 'waivers.wizard.programs.hint',
        ...help,
        helpStep: 3,
        fields: [],
        content: programPicker,
        validate: a => {
          const picked = pickedPrograms(a.programs);
          if (picked.length === 0)
            return [{ key: 'waivers.wizard.programs.none' }];
          return picked.length > MAX_PROGRAMS
            ? [
                {
                  key: 'waivers.wizard.programs.tooMany',
                  params: { max: MAX_PROGRAMS },
                },
              ]
            : [];
        },
      },
      {
        id: 'often',
        nameKey: 'waivers.wizard.often.name',
        questionKey: 'waivers.wizard.often.question',
        hintKey: 'waivers.wizard.often.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'radioCards',
            name: 'often',
            labelKey: 'waivers.wizard.often.field',
            labelHidden: true,
            required: true,
            options: HOW_OFTEN.map(h => ({
              value: h.value,
              labelKey: `waivers.wizard.often.${h.key}` as MessageKey,
              icon: h.months ? 'repeat' : 'check',
            })),
          },
        ],
        defaults: () => ({ often: '12' }),
      },
      {
        id: 'guardian',
        nameKey: 'waivers.wizard.guardian.name',
        questionKey: 'waivers.wizard.guardian.question',
        hintKey: 'waivers.wizard.guardian.hint',
        ...help,
        helpStep: 3,
        fields: [
          {
            kind: 'radioCards',
            name: 'guardian',
            labelKey: 'waivers.wizard.guardian.field',
            labelHidden: true,
            required: true,
            options: [
              {
                value: 'yes',
                labelKey: 'waivers.wizard.guardian.yes',
                icon: 'people',
              },
              {
                value: 'no',
                labelKey: 'waivers.wizard.guardian.no',
                icon: 'check',
              },
            ],
          },
        ],
        defaults: () => ({ guardian: 'yes' }),
      },
    ],
    review: {
      ...help,
      helpStep: 4,
      sentences: (a, i18n): ReviewSentence[] => {
        const names = pickedPrograms(a.programs)
          .map(programName)
          .filter(Boolean);
        const often = howOften(a);
        return [
          {
            key: a.templateId
              ? 'waivers.wizard.review.newVersion'
              : 'waivers.wizard.review.name',
            params: { name: (a.name ?? '').trim() },
            stepId: 'name',
          },
          {
            pluralKey: 'waivers.wizard.review.programs',
            count: names.length,
            params: { programs: i18n.formatList(names) },
            stepId: 'programs',
          },
          {
            key: `waivers.wizard.review.${often.key}` as MessageKey,
            stepId: 'often',
          },
          {
            key:
              a.guardian === 'yes'
                ? 'waivers.wizard.review.guardianYes'
                : 'waivers.wizard.review.guardianNo',
            stepId: 'guardian',
          },
        ];
      },
      preview,
    },
    draftTitle: (a, i18n) => a.name?.trim() || i18n.t('waivers.wizard.title'),
    async publish(a) {
      const saved = await client.waiver.saveTemplateDraft({
        draft: toWaiverDraft(a),
      });
      const live = await client.waiver.activateTemplate({
        templateId: saved.templateId,
      });
      return {
        message: {
          key: 'waivers.wizard.done',
          params: { name: live.name, version: live.version },
        },
        recordId: live.templateId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? waiverPublishError(error) : null,
    whatsNext: () => [
      {
        id: 'waivers',
        labelKey: 'waivers.wizard.next.list',
        icon: 'list',
        to: WAIVERS_ROUTE,
      },
    ],
  };
}
