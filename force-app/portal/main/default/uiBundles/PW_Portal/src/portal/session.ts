import { useSyncExternalStore } from 'react';

/**
 * The small org mode session key, kept for this browser tab only
 * (sessionStorage), never in a URL, a cookie, or a log line. The generated
 * fetch transport sends it in the POST body of signed-in calls.
 */
export interface SessionStore {
  get(): string | null;
  set(session: string): void;
  clear(): void;
  subscribe(listener: () => void): () => void;
}

export const SESSION_STORAGE_KEY = 'pw.portal.session';

/** A session store on the given storage (the tab's sessionStorage by default). */
export function createTabSessionStore(
  storage: Pick<
    Storage,
    'getItem' | 'setItem' | 'removeItem'
  > = window.sessionStorage
): SessionStore {
  const listeners = new Set<() => void>();
  const notify = () => listeners.forEach(listener => listener());
  return {
    get: () => storage.getItem(SESSION_STORAGE_KEY) || null,
    set(session) {
      storage.setItem(SESSION_STORAGE_KEY, session);
      notify();
    },
    clear() {
      storage.removeItem(SESSION_STORAGE_KEY);
      notify();
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
  };
}

/** The tab's session store. Pages save a session here after sign-in. */
export const tabSession: SessionStore = createTabSessionStore();

/** The session key, kept up to date as pages sign in and out. */
export function useSession(store: SessionStore = tabSession): string | null {
  return useSyncExternalStore(store.subscribe, store.get, store.get);
}

/** The hash route Sign in lives at. */
export const SIGN_IN_PATH = '/sign-in';

let linkKey: string | null = null;

interface AddressBar {
  location: Pick<Location, 'hash' | 'pathname' | 'search'>;
  history: Pick<History, 'replaceState'>;
}

/**
 * The sign-in link key from an emailed link ({{site}}/sign-in#link=<key>).
 * The first call reads it from the address bar and removes it at once, so it
 * never stays in the address bar or history, and sends the page to Sign in.
 * Call it before the hash router starts (routes.tsx does). Later calls
 * return the same key until clearLinkKey().
 */
export function takeLinkKey(
  bar: AddressBar = window as unknown as AddressBar
): string | null {
  const params = new URLSearchParams(bar.location.hash.replace(/^#/, ''));
  const fromLink = params.get('link');
  if (fromLink !== null) {
    bar.history.replaceState(
      null,
      '',
      `${bar.location.pathname}${bar.location.search}#${SIGN_IN_PATH}`
    );
    linkKey = fromLink || null;
  }
  return linkKey;
}

/** Forgets the link key once Sign in has used it. */
export function clearLinkKey(): void {
  linkKey = null;
}
