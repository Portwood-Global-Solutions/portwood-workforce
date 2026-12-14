// The import wizard (MIG-003): what is in the file, the file, which column is
// which, what to do with matches, a 10-row trial, then Import for the rest.
// The file is staged when the Columns step opens and the trial runs when the
// Try 10 rows step opens, so each step shows the answer it asks about.
import {
  PwApiError,
  type ColumnMapping,
  type ConsoleClient,
  type DuplicateAction,
  type ImportKind,
  type ImportRowIssue,
  type ImportRunResult,
  type MappingInput,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type {
  Answers,
  DraftAdapter,
  ValidationIssue,
  WizardErrorTarget,
} from '@/wizard';

export const IMPORT_WIZARD_ID = 'mig-import-wizard';
export const IMPORT_WIZARD_HELP = 'import-volunteers-from-a-spreadsheet';
export const IMPORT_ROUTE = '/import';

export type SheetKind = Exclude<ImportKind, 'Volunteers for Salesforce'>;
export const KINDS: {
  value: SheetKind;
  key: string;
  icon: 'people' | 'clock' | 'calendar';
}[] = [
  { value: 'Volunteers', key: 'volunteers', icon: 'people' },
  { value: 'Hours', key: 'hours', icon: 'clock' },
  { value: 'Shifts', key: 'shifts', icon: 'calendar' },
];

/** The fields each kind may fill (as the import service names them), with their words. */
export const TARGETS: Record<SheetKind, [string, MessageKey][]> = {
  Volunteers: [
    ['FirstName', 'importWizard.target.firstName'],
    ['LastName', 'importWizard.target.lastName'],
    ['Email', 'importWizard.target.email'],
    ['MobilePhone', 'importWizard.target.mobilePhone'],
    ['Phone', 'importWizard.target.phone'],
    ['MailingStreet', 'importWizard.target.mailingStreet'],
    ['MailingCity', 'importWizard.target.mailingCity'],
    ['MailingState', 'importWizard.target.mailingState'],
    ['MailingPostalCode', 'importWizard.target.mailingPostalCode'],
    ['Birthdate', 'importWizard.target.birthdate'],
  ],
  Hours: [
    ['Email', 'importWizard.target.email'],
    ['PW_Date__c', 'importWizard.target.date'],
    ['PW_Hours__c', 'importWizard.target.hours'],
    ['PW_Program__c', 'importWizard.target.program'],
    ['PW_Description__c', 'importWizard.target.description'],
  ],
  Shifts: [
    ['Name', 'importWizard.target.shiftName'],
    ['PW_Role__c', 'importWizard.target.role'],
    ['PW_Start__c', 'importWizard.target.start'],
    ['PW_End__c', 'importWizard.target.end'],
    ['PW_Capacity__c', 'importWizard.target.capacity'],
    ['PW_Notes__c', 'importWizard.target.notes'],
  ],
};

export const DUPLICATE_ACTIONS: { value: DuplicateAction; key: string }[] = [
  { value: 'Update Existing', key: 'update' },
  { value: 'Skip', key: 'skip' },
  { value: 'Create New', key: 'createNew' },
];

/** Every answer is text, so a draft can keep it; lists are saved as JSON. */
export type ImportAnswers = Answers & {
  kind?: string;
  file?: File[];
  fileName?: string;
  /** The file the staged batch was made from. */
  stagedFile?: string;
  batchId?: string;
  /** ColumnMapping[] with the chosen targets, as JSON. */
  columns?: string;
  rowCount?: string;
  likelyDuplicates?: string;
  /** ImportRowIssue[], as JSON. */
  issues?: string;
  stageError?: string;
  duplicateAction?: string;
  /** The mapping the trial ran with. */
  trialFor?: string;
  /** ImportRunResult, as JSON. */
  trial?: string;
  trialError?: string;
};

export function sheetKind(a: ImportAnswers): SheetKind {
  return KINDS.find(k => k.value === a.kind)?.value ?? 'Volunteers';
}

function parse<T>(json: string | undefined, fallback: T): T {
  if (!json) return fallback;
  try {
    return JSON.parse(json) as T;
  } catch {
    return fallback;
  }
}

export const columnsOf = (a: ImportAnswers): ColumnMapping[] =>
  parse<ColumnMapping[]>(a.columns, []);
export const issuesOf = (a: ImportAnswers): ImportRowIssue[] =>
  parse<ImportRowIssue[]>(a.issues, []);
export const trialOf = (a: ImportAnswers): ImportRunResult | null =>
  parse<ImportRunResult | null>(a.trial, null);

/** The file someone picked, when it is a real file (a resumed draft has none). */
export function pickedFile(a: ImportAnswers): File | null {
  const file = a.file?.[0];
  return typeof File !== 'undefined' && file instanceof File ? file : null;
}

export function fingerprint(file: File): string {
  return `${file.name}|${file.size}|${file.lastModified}`;
}

/** The file as base64, without the data: prefix. */
export function readBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const text = String(reader.result ?? '');
      resolve(text.slice(text.indexOf(',') + 1));
    };
    reader.onerror = () => reject(reader.error ?? new Error('read'));
    reader.readAsDataURL(file);
  });
}

/** The label of a refused call, or null when it is not a service answer. */
export function labelOf(error: unknown): string | null {
  return error instanceof PwApiError ? error.labelKey : null;
}

/** A label from the service (an error or a row problem) in plain words. */
export function wordsFor(labelKey: string | null | undefined): MessageKey {
  return (labelKey && keyByCustomLabel[labelKey]) || 'common.error.generic';
}

/** Stages the picked file and answers what the Columns step shows. */
export async function stage(
  client: ConsoleClient,
  a: ImportAnswers
): Promise<Partial<ImportAnswers>> {
  const file = pickedFile(a);
  if (!file) return {};
  const cleared: Partial<ImportAnswers> = {
    stagedFile: fingerprint(file),
    fileName: file.name,
    batchId: undefined,
    columns: undefined,
    issues: undefined,
    rowCount: undefined,
    likelyDuplicates: undefined,
    stageError: undefined,
    trialFor: undefined,
    trial: undefined,
    trialError: undefined,
  };
  try {
    const preview = await client.import.stageFile({
      upload: {
        kind: sheetKind(a),
        file: { fileName: file.name, fileBase64: await readBase64(file) },
      },
    });
    return {
      ...cleared,
      batchId: preview.batchId,
      columns: JSON.stringify(preview.columns),
      issues: JSON.stringify(preview.issues),
      rowCount: String(preview.rowCount),
      likelyDuplicates: String(preview.likelyDuplicates),
    };
  } catch (error) {
    return { ...cleared, stageError: labelOf(error) ?? 'unknown' };
  }
}

export function toMapping(a: ImportAnswers): MappingInput {
  return {
    batchId: a.batchId ?? '',
    columns: columnsOf(a).map(c => ({
      column: c.column,
      targetField: c.targetField || null,
      sampleValues: c.sampleValues,
    })),
    duplicateAction:
      DUPLICATE_ACTIONS.find(d => d.value === a.duplicateAction)?.value ??
      'Update Existing',
  };
}

/** The mapping a trial ran with, so a changed match runs a new trial. */
export function mappingKey(a: ImportAnswers): string {
  return JSON.stringify(toMapping(a));
}

/** Saves the matches and runs the 10-row trial. */
export async function runTrial(
  client: ConsoleClient,
  a: ImportAnswers
): Promise<Partial<ImportAnswers>> {
  const trialFor = mappingKey(a);
  try {
    await client.import.saveMapping({ mapping: toMapping(a) });
    const result = await client.import.runTrial({ batchId: a.batchId ?? '' });
    return { trialFor, trial: JSON.stringify(result), trialError: undefined };
  } catch (error) {
    return {
      trialFor,
      trial: undefined,
      trialError: labelOf(error) ?? 'unknown',
    };
  }
}

const SHIFT_COLUMNS = ['PW_Role__c', 'PW_Start__c', 'PW_End__c'];

/** The Columns step's checks: the file was read, and the columns the kind needs are matched once. */
export function checkMatch(a: ImportAnswers): ValidationIssue[] {
  if (a.stageError) return [{ key: wordsFor(a.stageError) }];
  if (!a.batchId) return [{ key: 'importWizard.match.reading' }];
  const targets = columnsOf(a)
    .map(c => c.targetField)
    .filter((t): t is string => Boolean(t));
  if (new Set(targets).size !== targets.length)
    return [{ key: 'importWizard.match.twice' }];
  if (sheetKind(a) === 'Shifts')
    return SHIFT_COLUMNS.every(t => targets.includes(t))
      ? []
      : [{ key: 'importWizard.match.needsShiftColumns' }];
  return targets.includes('Email')
    ? []
    : [{ key: 'import.error.noEmailColumn' }];
}

export function checkTrial(a: ImportAnswers): ValidationIssue[] {
  if (a.trialError) return [{ key: wordsFor(a.trialError) }];
  return a.trial ? [] : [{ key: 'importWizard.trial.working' }];
}

/** A refused Import in plain words, on the step that fixes it. */
export function importError(
  error: unknown
): WizardErrorTarget<ImportAnswers> | null {
  const labelKey = labelOf(error);
  if (!labelKey) return null;
  if (labelKey === 'PW_Error_Mig_Trial_First')
    return {
      key: wordsFor(labelKey),
      stepId: 'trial',
      answers: { trialFor: undefined, trial: undefined },
    };
  if (labelKey === 'PW_Error_Not_Found')
    return {
      key: wordsFor(labelKey),
      stepId: 'file',
      answers: { stagedFile: undefined, batchId: undefined },
    };
  return { key: wordsFor(labelKey) };
}

/** Stop keeps the staged batch but not the file itself, which a draft cannot hold. */
export function importDraftAdapter(base: DraftAdapter): DraftAdapter {
  return {
    ...base,
    saveDraft(draft) {
      const answers: Answers = { ...draft.answers };
      delete answers.file;
      return base.saveDraft({ ...draft, answers });
    },
  };
}
