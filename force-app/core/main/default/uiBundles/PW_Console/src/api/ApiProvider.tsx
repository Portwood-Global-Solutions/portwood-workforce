import { createContext, useContext, useState, type ReactNode } from 'react';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey, Translator } from '@/i18n';
import { createMockTransport } from '@/api/mocks';
import {
  createConsoleClient,
  createRestTransport,
  PwApiError,
  type ConsoleClient,
  type PwTransport,
} from '@/api/generated';

/** Where the Console's calls go: the org's Apex REST resources, or the fixtures. */
export type ConsoleTransportKind = 'rest' | 'mock';

/**
 * Picks the transport. A production build runs only in the org, so it calls
 * the live PW_Console*Resource classes (decision 0002). Vitest and `vite` dev
 * answer from the generated fixtures. No screen chooses its own transport.
 */
export function consoleTransportKind(
  isProductionBuild: boolean = import.meta.env.PROD
): ConsoleTransportKind {
  return isProductionBuild ? 'rest' : 'mock';
}

/**
 * The one function that builds the Console client. ApiProvider uses it, and so
 * do the wizard adapters (CON-002), so every call shares one transport.
 */
export function createAppConsoleClient(
  kind: ConsoleTransportKind = consoleTransportKind()
): ConsoleClient {
  // import.meta.env.PROD is replaced at build time, so a production bundle
  // drops the mock transport and its fixtures.
  if (import.meta.env.PROD || kind === 'rest') {
    return createConsoleClient(createRestTransport());
  }
  return createConsoleClient(createMockTransport());
}

const ConsoleClientContext = createContext<ConsoleClient | null>(null);

export interface ApiProviderProps {
  /** A client to hand to screens. Left out: the one above, or the app's own. */
  client?: ConsoleClient;
  /** A transport to build the client on (tests). Ignored when client is given. */
  transport?: PwTransport;
  children: ReactNode;
}

/** Hands every screen below it the same Console client. */
export function ApiProvider({ client, transport, children }: ApiProviderProps) {
  const parent = useContext(ConsoleClientContext);
  const [own] = useState<ConsoleClient | null>(() => {
    if (client) return null;
    if (transport) return createConsoleClient(transport);
    return parent ? null : createAppConsoleClient();
  });
  const value = client ?? own ?? parent;
  return (
    <ConsoleClientContext.Provider value={value}>
      {children}
    </ConsoleClientContext.Provider>
  );
}

/** The Console client the provider holds. Screens call services only through it. */
export function useConsoleClient(): ConsoleClient {
  const client = useContext(ConsoleClientContext);
  if (!client) {
    throw new Error('useConsoleClient needs an ApiProvider above it.');
  }
  return client;
}

const UNEXPECTED: MessageKey = 'shared.error.unexpected';

/** The catalog key for a failed call: the error's label, else "something went wrong". */
export function apiErrorKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return keyByCustomLabel[error.labelKey] ?? UNEXPECTED;
  }
  return UNEXPECTED;
}

/** Plain words for a failed call, in the user's language. Never raw JSON. */
export function apiErrorMessage(error: unknown, t: Translator['t']): string {
  return t(apiErrorKey(error));
}
