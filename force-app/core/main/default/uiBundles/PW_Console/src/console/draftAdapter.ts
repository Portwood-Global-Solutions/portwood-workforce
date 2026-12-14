import {
  PwApiError,
  type SetupClient,
  type WizardDraftView,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { Answers, AnswerValue, DraftAdapter, WizardDraft } from '@/wizard';

/** The three Setup operations the drafts adapter calls. */
export type SetupDraftOperations = Pick<
  SetupClient,
  'saveWizardDraft' | 'listWizardDrafts' | 'discardWizardDraft'
>;

/** The label a service answers with when a draft was finished or deleted. */
export const DRAFT_GONE_LABEL = 'PW_Error_Set_Draft_Gone';
const VALIDATION_LABEL = 'PW_Error_Validation';

/** Field limits from WizardDraftInput (score/contracts/setup.yaml). */
const MAX_KEY = 60;
const MAX_TITLE = 120;
const MAX_PAYLOAD = 131072;

/** What payloadJson holds: the answers and the step number Home shows. */
interface DraftPayload {
  stepNumber: number;
  answers: Answers;
}

/**
 * Answers that can travel as JSON. Files cannot, so a picked file is left out
 * and the person picks it again when they come back.
 */
function savableAnswers(answers: Answers): Answers {
  const kept: Answers = {};
  for (const [name, value] of Object.entries(answers)) {
    if (
      typeof value === 'string' ||
      typeof value === 'boolean' ||
      value === undefined
    ) {
      kept[name] = value;
    }
  }
  return kept;
}

function isAnswerValue(value: unknown): value is AnswerValue {
  return typeof value === 'string' || typeof value === 'boolean';
}

/** Reads payloadJson back. A payload it cannot read gives step 1 and no answers. */
export function readDraftPayload(payloadJson: string): DraftPayload {
  let parsed: unknown;
  try {
    parsed = JSON.parse(payloadJson);
  } catch {
    return { stepNumber: 1, answers: {} };
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return { stepNumber: 1, answers: {} };
  }
  const { stepNumber, answers } = parsed as Record<string, unknown>;
  const kept: Answers = {};
  if (answers && typeof answers === 'object' && !Array.isArray(answers)) {
    for (const [name, value] of Object.entries(answers)) {
      if (isAnswerValue(value)) kept[name] = value;
    }
  }
  return {
    stepNumber:
      typeof stepNumber === 'number' &&
      Number.isInteger(stepNumber) &&
      stepNumber > 0
        ? stepNumber
        : 1,
    answers: kept,
  };
}

/** Writes the answers and step number as payloadJson. */
export function writeDraftPayload(draft: WizardDraft): string {
  const payload: DraftPayload = {
    stepNumber: draft.stepNumber,
    answers: savableAnswers(draft.answers),
  };
  return JSON.stringify(payload);
}

/** One saved draft as the wizard engine sees it. */
export function toWizardDraft(view: WizardDraftView): WizardDraft {
  const { stepNumber, answers } = readDraftPayload(view.payloadJson);
  return {
    draftId: view.draftId,
    wizardId: view.wizardKey,
    stepId: view.stepKey,
    stepNumber,
    title: view.title,
    answers,
    savedAt: view.updatedAt,
  };
}

/** True when a service said someone finished or deleted the draft. */
export function isDraftGone(error: unknown): boolean {
  return error instanceof PwApiError && error.labelKey === DRAFT_GONE_LABEL;
}

/** The plain message for a failed draft call, from the message catalog. */
export function draftErrorKey(error: unknown): MessageKey {
  return isDraftGone(error)
    ? 'setup.error.draftGone'
    : 'common.wizard.draftFailed';
}

/**
 * Drafts saved as Wizard Draft records through the Setup service (SET-003).
 * One draft loads by filtering the list, so the adapter needs no extra
 * operation; the step number travels in payloadJson.
 */
export function createSetupDraftAdapter(
  setup: SetupDraftOperations
): DraftAdapter {
  async function listAll(): Promise<WizardDraft[]> {
    const views = await setup.listWizardDrafts();
    return views.map(toWizardDraft);
  }

  return {
    async saveDraft(draft) {
      const payloadJson = writeDraftPayload(draft);
      if (
        payloadJson.length > MAX_PAYLOAD ||
        draft.wizardId.length > MAX_KEY ||
        draft.stepId.length > MAX_KEY
      ) {
        throw new PwApiError(VALIDATION_LABEL, 'Setup.saveWizardDraft');
      }
      const view = await setup.saveWizardDraft({
        input: {
          draftId: draft.draftId,
          wizardKey: draft.wizardId,
          title: draft.title.slice(0, MAX_TITLE),
          stepKey: draft.stepId,
          payloadJson,
        },
      });
      return { draftId: view.draftId, savedAt: view.updatedAt };
    },

    async loadDraft(draftId) {
      const drafts = await listAll();
      return drafts.find(draft => draft.draftId === draftId) ?? null;
    },

    async listDrafts(wizardId) {
      const drafts = await listAll();
      return wizardId
        ? drafts.filter(draft => draft.wizardId === wizardId)
        : drafts;
    },

    async deleteDraft(draftId) {
      try {
        await setup.discardWizardDraft({ draftId });
      } catch (error) {
        // Someone already finished or threw it away: it is gone, as asked.
        if (!isDraftGone(error)) throw error;
      }
    },
  };
}
