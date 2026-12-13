import { createContext, useContext, useMemo, type ReactNode } from 'react';
import { createMockTransport } from '@/api/mocks';
import {
  createFetchTransport,
  createPortalClient,
  OPERATIONS,
  PwApiError,
  type PortalClient,
  type PwTransport,
} from '@/api/generated';
import { tabSession, type SessionStore } from '@/portal/session';

/** The label key the org answers when a session is missing, expired, or revoked. */
export const NOT_AUTHORIZED = 'PW_Error_Not_Authorized';

/**
 * The transport the app uses. A production build runs only on the site, so it
 * calls the portal's Apex REST resources with the tab's session in the POST
 * body. Vitest and `vite` dev answer from the generated fixtures.
 */
export function createAppTransport(
  session: SessionStore = tabSession
): PwTransport {
  // import.meta.env.PROD is replaced at build time, so a production bundle
  // drops the mock transport and its fixtures.
  if (import.meta.env.PROD) {
    return createFetchTransport({ session: session.get });
  }
  return createMockTransport({ session: session.get });
}

/**
 * Clears the stored session when the org refuses a signed-in call with
 * PW_Error_Not_Authorized (an expired or revoked session), so the portal
 * shows Sign in. Public calls never clear it.
 */
export function withSessionExpiry(
  transport: PwTransport,
  session: SessionStore = tabSession
): PwTransport {
  return {
    async invoke(key, input) {
      try {
        return await transport.invoke(key, input);
      } catch (error) {
        if (
          error instanceof PwApiError &&
          error.labelKey === NOT_AUTHORIZED &&
          OPERATIONS[key].audience === 'portal'
        ) {
          session.clear();
        }
        throw error;
      }
    },
  };
}

const PortalClientContext = createContext<PortalClient | null>(null);
const SessionStoreContext = createContext<SessionStore>(tabSession);

export interface ApiProviderProps {
  /** Where calls go. Left out: the app transport (fixtures in Vitest and dev, the org on the site). */
  transport?: PwTransport;
  /** The session store. Left out: this tab's. */
  session?: SessionStore;
  children: ReactNode;
}

/** Hands every page below it the same generated Portal client. */
export function ApiProvider({
  transport,
  session,
  children,
}: ApiProviderProps) {
  const store = session ?? tabSession;
  const client = useMemo(() => {
    const base = transport ?? createAppTransport(store);
    return createPortalClient(withSessionExpiry(base, store));
  }, [transport, store]);
  return (
    <SessionStoreContext.Provider value={store}>
      <PortalClientContext.Provider value={client}>
        {children}
      </PortalClientContext.Provider>
    </SessionStoreContext.Provider>
  );
}

/** The session store the ApiProvider above uses (this tab's by default). */
export function useSessionStore(): SessionStore {
  return useContext(SessionStoreContext);
}

/** The generated Portal client from the ApiProvider above. */
export function usePortalClient(): PortalClient {
  const client = useContext(PortalClientContext);
  if (!client)
    throw new Error(
      'usePortalClient needs PortalProviders (or an ApiProvider) above it.'
    );
  return client;
}
