/**
 * SPIKE ONLY: hand-written client for the spike guest endpoints. The real portal uses the
 * generated typed client in src/api/generated.
 *
 * A React UI bundle reaches Apex REST through the site's API proxy (SFDC_ENV.apiPath).
 * The Data SDK's sdk.fetch cannot be used for guests: it always fetches a CSRF token first
 * from /ui-api/session/csrf, and that endpoint answers 401 to guest users (even with
 * API Enabled). So this client calls the proxy with a plain same-origin fetch, and adds the
 * CSRF header only when the session can get a token (logged-in site users).
 */

export interface Opportunity {
  title: string;
  startsOn: string | null;
  location: string | null;
}

export interface Identity {
  signedIn: boolean;
  mode: 'none' | 'small' | 'large';
  contactId: string | null;
  firstName: string | null;
}

export interface LoginResult {
  ok: boolean;
  redirectUrl: string | null;
}

export class ApiError extends Error {
  readonly status: number;

  constructor(status: number, operation: string) {
    super(`${operation} failed with HTTP ${status}`);
    this.status = status;
  }
}

interface SiteEnvironment {
  apiPath?: string;
}

const API_VERSION = 'v67.0';
const NOT_SIGNED_IN: Identity = { signedIn: false, mode: 'none', contactId: null, firstName: null };

function apiPath(): string {
  const env = (globalThis as { SFDC_ENV?: SiteEnvironment }).SFDC_ENV;
  return (env?.apiPath ?? '').replace(/\/+$/, '');
}

let csrfPromise: Promise<string | null> | undefined;

/** A CSRF token for logged-in sessions; null for guests, who cannot get one. */
function csrfToken(): Promise<string | null> {
  csrfPromise ??= fetch(`${apiPath()}/services/data/${API_VERSION}/ui-api/session/csrf`, {
    credentials: 'same-origin',
    headers: { Accept: 'application/json' },
  })
    .then(async (res) => (res.ok ? ((await res.json()) as { csrfToken?: string }).csrfToken ?? null : null))
    .catch(() => null);
  return csrfPromise;
}

async function apex(path: string, init: { method: 'GET' | 'POST'; body?: unknown }): Promise<Response> {
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (init.body !== undefined) {
    headers['Content-Type'] = 'application/json';
  }
  const token = await csrfToken();
  if (token) {
    headers['X-CSRF-Token'] = token;
  }
  return fetch(`${apiPath()}/services/apexrest${path}`, {
    method: init.method,
    credentials: 'same-origin',
    headers,
    body: init.body === undefined ? undefined : JSON.stringify(init.body),
  });
}

export async function listPublishedOpportunities(): Promise<Opportunity[]> {
  const res = await apex('/pw/spike/opportunities', { method: 'GET' });
  if (!res.ok) {
    throw new ApiError(res.status, 'listPublishedOpportunities');
  }
  return (await res.json()) as Opportunity[];
}

export async function whoAmI(token: string): Promise<Identity> {
  const res = await apex('/pw/spike/whoami', { method: 'POST', body: { token } });
  if (res.status === 401) {
    return NOT_SIGNED_IN;
  }
  if (!res.ok) {
    throw new ApiError(res.status, 'whoAmI');
  }
  return (await res.json()) as Identity;
}

export async function signIn(username: string, password: string): Promise<LoginResult> {
  const res = await apex('/pw/spike/login', { method: 'POST', body: { username, password } });
  if (res.status === 400 || res.status === 401) {
    return { ok: false, redirectUrl: null };
  }
  if (!res.ok) {
    throw new ApiError(res.status, 'signIn');
  }
  return (await res.json()) as LoginResult;
}
