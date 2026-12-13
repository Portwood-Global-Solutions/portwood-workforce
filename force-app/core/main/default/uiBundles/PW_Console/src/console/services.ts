import { readSfdcEnv } from '@/host/sfdcEnv';
import { helpIndex } from './generated/helpIndex';
import { createBundledHelpAdapter, type HelpAdapter } from '@/ui';
import {
  createMemoryDraftAdapter,
  createStaticCustomFieldsAdapter,
  type WizardAdapters,
} from '@/wizard';
import { mockRequiredShiftFields } from '@/demo/shiftScheduleMock';

/**
 * The Console's adapters. Movement 0 runs on mocks: drafts stay in memory and
 * one sample required field shows the "More details" step. The live draft
 * and custom-field services replace these when their contracts land.
 */
export function createConsoleWizardAdapters(): WizardAdapters {
  return {
    drafts: createMemoryDraftAdapter(),
    customFields: createStaticCustomFieldsAdapter({
      PW_Shift__c: mockRequiredShiftFields,
    }),
  };
}

/**
 * Help for the Console. The bundle runs on its own host (…my.salesforce.app),
 * where a script cannot read /resource files, so the PW_Help index is built
 * into the bundle. Pictures and article pages load from the org's static
 * resources; org links open on the org's Lightning host. No outside calls.
 */
export function createConsoleHelpAdapter(): HelpAdapter {
  return createBundledHelpAdapter(helpIndex, {
    orgUrl: readSfdcEnv().orgUrl,
  });
}
