import { readSfdcEnv } from '@/host/sfdcEnv';
import { helpIndex } from './generated/helpIndex';
import { createBundledHelpAdapter, type HelpAdapter } from '@/ui';
import { createStaticCustomFieldsAdapter, type WizardAdapters } from '@/wizard';
import type { ConsoleClient } from '@/api/generated';
import { createAppConsoleClient } from '@/api/ApiProvider';
import { createSetupDraftAdapter } from './draftAdapter';

/**
 * The Console's wizard adapters. Drafts are Wizard Draft records saved through
 * the Setup service, on the same client every screen gets (createAppConsoleClient
 * in ApiProvider.tsx: the org's REST resources, or the fixtures in Vitest and
 * local dev). No wizard asks for extra fields until a contract describes an
 * org's required fields; the demo route keeps its own sample field.
 */
export function createConsoleWizardAdapters(
  client: ConsoleClient = createAppConsoleClient()
): WizardAdapters {
  return {
    drafts: createSetupDraftAdapter(client.setup),
    customFields: createStaticCustomFieldsAdapter(),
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
