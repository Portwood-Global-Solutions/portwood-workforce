// The New chapter wizard (CHP-002): name, area, chapter lead, and programs.
// Publish saves the chapter through Chapters.saveChapter, then moves the
// picked programs in through Chapters.assignToChapter, which shares them with
// the chapter's group.
import {
  PwApiError,
  type ChapterDraft,
  type ConsoleClient,
  type ProgramView,
  type StaffUserView,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey, MessageRef } from '@/i18n';
import type {
  Answers,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';
import { createElement } from 'react';
import { Notice } from '@/ui';

export const CHAPTER_WIZARD_ID = 'chapter-wizard';
export const CHAPTERS_HELP = 'set-up-chapters';
export const CHAPTERS_ROUTE = '/chapters';
export const NEW_CHAPTER_ROUTE = '/chapters/new';
const PROGRAM_PREFIX = 'program.';

export type ChapterAnswers = Answers & {
  name?: string;
  region?: string;
  coordinatorUserId?: string;
  /** Set once Publish saved the chapter, so a retry changes it, not a copy. */
  chapterId?: string;
};

/** The chapter was saved, but moving its programs in failed. */
export class ChapterSavedError extends Error {
  constructor(
    readonly chapterId: string,
    readonly reason: unknown
  ) {
    super('The chapter was saved, but its programs did not move.');
    this.name = 'ChapterSavedError';
  }
}

/** A service error's catalog key, so it shows in plain words. */
export function chaptersErrorKey(error: unknown): MessageKey {
  return error instanceof PwApiError
    ? (keyByCustomLabel[error.labelKey] ?? 'common.error.generic')
    : 'common.error.generic';
}

const STEP_BY_ERROR: Record<string, { stepId: string; field?: string }> = {
  PW_Error_Validation: { stepId: 'name', field: 'name' },
  PW_Error_Chp_Not_Coordinator_User: {
    stepId: 'lead',
    field: 'coordinatorUserId',
  },
  PW_Error_Too_Many: { stepId: 'programs' },
  PW_Error_Chp_Wrong_Object: { stepId: 'programs' },
};

/** A refused Publish in plain words, on the step that fixes it. */
export function chapterPublishError(
  error: unknown
): WizardErrorTarget<ChapterAnswers> | null {
  const saved = error instanceof ChapterSavedError ? error.chapterId : '';
  const cause = error instanceof ChapterSavedError ? error.reason : error;
  const answers = saved ? { answers: { chapterId: saved } } : {};
  if (!(cause instanceof PwApiError)) {
    return saved ? { key: 'common.error.generic', ...answers } : null;
  }
  return {
    key: chaptersErrorKey(cause),
    ...STEP_BY_ERROR[cause.labelKey],
    ...answers,
  };
}

const programField = (program: ProgramView) =>
  PROGRAM_PREFIX + program.programId;

/** The programs picked on the Programs step, in list order. */
export function pickedPrograms(
  a: ChapterAnswers,
  programs: ProgramView[]
): ProgramView[] {
  return programs.filter(p => a[programField(p)] === true);
}

export function toChapterDraft(a: ChapterAnswers): ChapterDraft {
  return {
    chapterId: a.chapterId || null,
    name: (a.name ?? '').trim(),
    region: a.region?.trim() || null,
    coordinatorUserId: a.coordinatorUserId || null,
  };
}

function doneMessage(name: string, moved: number, failed: number): MessageRef {
  if (failed) {
    return {
      pluralKey: 'chapters.done.failed',
      count: failed,
      params: { name },
    };
  }
  return moved
    ? { pluralKey: 'chapters.done.programs', count: moved, params: { name } }
    : { key: 'chapters.done', params: { name } };
}

export interface ChapterWizardOptions {
  client: ConsoleClient;
  /** Open programs, by name. */
  programs: ProgramView[];
  /** Staff who can lead a chapter, by name. */
  staff: StaffUserView[];
}

export function createChapterWizard({
  client,
  programs,
  staff,
}: ChapterWizardOptions): WizardDefinition<ChapterAnswers> {
  const help = { helpSlug: CHAPTERS_HELP };
  const leadName = (id?: string) => staff.find(s => s.userId === id)?.name;
  return {
    id: CHAPTER_WIZARD_ID,
    titleKey: 'chapters.wizard.title',
    steps: [
      {
        id: 'name',
        nameKey: 'chapters.name.name',
        questionKey: 'chapters.name.question',
        hintKey: 'chapters.name.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'name',
            labelKey: 'chapters.name.field',
            required: true,
            maxLength: 80,
          },
        ],
      },
      {
        id: 'region',
        nameKey: 'chapters.region.name',
        questionKey: 'chapters.region.question',
        hintKey: 'chapters.region.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'text',
            name: 'region',
            labelKey: 'chapters.region.field',
            maxLength: 80,
          },
        ],
      },
      {
        id: 'lead',
        nameKey: 'chapters.lead.name',
        questionKey: 'chapters.lead.question',
        hintKey: 'chapters.lead.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'select',
            name: 'coordinatorUserId',
            labelKey: 'chapters.lead.field',
            options: [
              { value: '', labelKey: 'chapters.lead.none' },
              ...staff.map(s => ({ value: s.userId, label: s.name })),
            ],
          },
        ],
      },
      {
        id: 'programs',
        nameKey: 'chapters.programs.name',
        questionKey: 'chapters.programs.question',
        hintKey: 'chapters.programs.hint',
        ...help,
        helpStep: 3,
        fields: programs.map(p => ({
          kind: 'checkbox' as const,
          name: programField(p),
          label: p.name,
        })),
        content: programs.length
          ? undefined
          : ({ i18n }) =>
              createElement(Notice, {
                tone: 'info',
                title: i18n.t('chapters.programs.empty'),
              }),
      },
    ],
    review: {
      ...help,
      helpStep: 3,
      sentences: (a, i18n): ReviewSentence[] => {
        const region = a.region?.trim();
        const lead = leadName(a.coordinatorUserId);
        const picked = pickedPrograms(a, programs);
        return [
          {
            key: 'chapters.review.name',
            params: { name: (a.name ?? '').trim() },
            stepId: 'name',
          },
          region
            ? {
                key: 'chapters.review.region',
                params: { region },
                stepId: 'region',
              }
            : { key: 'chapters.review.noRegion', stepId: 'region' },
          lead
            ? { key: 'chapters.review.lead', params: { lead }, stepId: 'lead' }
            : { key: 'chapters.review.noLead', stepId: 'lead' },
          picked.length
            ? {
                pluralKey: 'chapters.review.programs',
                count: picked.length,
                params: { programs: i18n.formatList(picked.map(p => p.name)) },
                stepId: 'programs',
              }
            : { key: 'chapters.review.noPrograms', stepId: 'programs' },
        ];
      },
    },
    draftTitle: (a, i18n) =>
      a.name?.trim()
        ? i18n.t('chapters.wizard.draftTitle', { name: a.name.trim() })
        : i18n.t('chapters.wizard.draftUntitled'),
    async publish(a) {
      const chapter = await client.chapters.saveChapter({
        draft: toChapterDraft(a),
      });
      const recordIds = pickedPrograms(a, programs).map(p => p.programId);
      let failed = 0;
      if (recordIds.length) {
        try {
          const results = await client.chapters.assignToChapter({
            request: { chapterId: chapter.chapterId, recordIds },
          });
          failed = results.filter(r => !r.success).length;
        } catch (error) {
          throw new ChapterSavedError(chapter.chapterId, error);
        }
      }
      return {
        message: doneMessage(chapter.name, recordIds.length - failed, failed),
        recordId: chapter.chapterId,
      };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? chapterPublishError(error) : null,
    whatsNext: () => [
      {
        id: 'list',
        labelKey: 'chapters.next.list',
        icon: 'list',
        to: CHAPTERS_ROUTE,
      },
      {
        id: 'another',
        labelKey: 'chapters.next.another',
        icon: 'add',
        to: NEW_CHAPTER_ROUTE,
      },
    ],
  };
}
