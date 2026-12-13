/**
 * What Salesforce tells a UI bundle about where it runs (window.SFDC_ENV).
 * Seen on a CustomApplication bundle: namespace, appName, basePath
 * (/app/c__PW_Console), apiPath, and orgUrl (the org's Lightning origin).
 */
export interface SfdcEnv {
  namespace?: string;
  appName?: string;
  basePath?: string;
  apiPath?: string;
  orgUrl?: string;
  language?: string;
  locale?: string;
}

export function readSfdcEnv(
  host: { SFDC_ENV?: SfdcEnv } = globalThis as { SFDC_ENV?: SfdcEnv }
): SfdcEnv {
  return host.SFDC_ENV ?? {};
}
