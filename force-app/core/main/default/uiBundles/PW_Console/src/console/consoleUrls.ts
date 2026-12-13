/**
 * How the Console is addressed. Salesforce serves the bundle on its own host,
 * https://<MyDomain>--c.<kind>.my.salesforce.app/app/c__PW_Console, and the
 * org's Lightning host redirects /app/c__PW_Console there with the hash kept.
 * Routes live in the hash, so every screen has a deep link that works from a
 * record page, an email, or a help article: {{org}}/app/c__PW_Console#/<route>.
 */
export const CONSOLE_ORG_PATH = '/app/c__PW_Console';

/** A link that opens a Console route from anywhere in the org. */
export function consoleDeepLink(route: string): string {
  const path = route.startsWith('/') ? route : `/${route}`;
  return `${CONSOLE_ORG_PATH}#${path}`;
}

/** Keys the help index may use for a Console route (see PW_Help index.json "screens"). */
export function consoleScreenKeys(pathname: string): string[] {
  return [
    consoleDeepLink(pathname),
    `{{org}}${consoleDeepLink(pathname)}`,
    `#${pathname}`,
  ];
}

export const CONSOLE_ROUTES = {
  home: '/',
  newShiftScheduleDemo: '/demo/new-shift-schedule',
} as const;
