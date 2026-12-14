import { createContext, useContext } from 'react';
import type {
  Answers,
  FieldSpec,
  WizardDraft,
  WizardErrorMapper,
} from './types';

/** Saves and finds wizard drafts. The live one calls a Portwood Apex service. */
export interface DraftAdapter {
  saveDraft(draft: WizardDraft): Promise<{ draftId: string; savedAt: string }>;
  loadDraft(draftId: string): Promise<WizardDraft | null>;
  listDrafts(wizardId?: string): Promise<WizardDraft[]>;
  deleteDraft(draftId: string): Promise<void>;
}

/** Finds the required fields an org added to a Portwood object, plus any field set fields. */
export interface CustomFieldsAdapter {
  getRequiredFields(request: {
    objectApiName: string;
    fieldSetName?: string;
  }): Promise<FieldSpec<Answers>[]>;
}

export interface WizardAdapters {
  drafts: DraftAdapter;
  customFields: CustomFieldsAdapter;
  /** Messages for errors every wizard in the app can meet, such as a draft someone deleted. */
  errorKey?: WizardErrorMapper;
}

/** Keeps drafts in memory. For tests and the Movement 0 demo only. */
export function createMemoryDraftAdapter(
  options: { seed?: WizardDraft[]; now?: () => Date } = {}
): DraftAdapter {
  const now = options.now ?? (() => new Date());
  const drafts = new Map<string, WizardDraft>();
  let counter = 0;
  for (const draft of options.seed ?? []) {
    const draftId = draft.draftId ?? `draft-${++counter}`;
    drafts.set(draftId, { ...draft, draftId });
  }
  return {
    async saveDraft(draft) {
      const draftId = draft.draftId ?? `draft-${++counter}`;
      const savedAt = now().toISOString();
      drafts.set(draftId, { ...draft, draftId, savedAt });
      return { draftId, savedAt };
    },
    async loadDraft(draftId) {
      return drafts.get(draftId) ?? null;
    },
    async listDrafts(wizardId) {
      return [...drafts.values()].filter(
        draft => !wizardId || draft.wizardId === wizardId
      );
    },
    async deleteDraft(draftId) {
      drafts.delete(draftId);
    },
  };
}

/** Returns fixed custom fields per object. For tests and the demo only. */
export function createStaticCustomFieldsAdapter(
  fieldsByObject: Record<string, FieldSpec<Answers>[]> = {}
): CustomFieldsAdapter {
  return {
    async getRequiredFields({ objectApiName }) {
      return fieldsByObject[objectApiName] ?? [];
    },
  };
}

export function createMockWizardAdapters(
  partial: Partial<WizardAdapters> = {}
): WizardAdapters {
  return {
    drafts: partial.drafts ?? createMemoryDraftAdapter(),
    customFields: partial.customFields ?? createStaticCustomFieldsAdapter(),
    ...(partial.errorKey ? { errorKey: partial.errorKey } : {}),
  };
}

export const WizardAdaptersContext = createContext<WizardAdapters | null>(null);

/** The adapters the app put in context (mocks now, live services later). */
export function useWizardAdapters(): WizardAdapters {
  const adapters = useContext(WizardAdaptersContext);
  if (!adapters)
    throw new Error(
      'useWizardAdapters needs a WizardAdaptersContext provider above it.'
    );
  return adapters;
}
