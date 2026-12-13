import { render, renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it } from 'vitest';
import { createMockTransport } from '@/api/mocks';
import { PwApiError } from '@/api/generated';
import { memorySessionStore } from '../test/portal';
import { tabSession } from '../portal/session';
import {
  ApiProvider,
  createAppTransport,
  NOT_AUTHORIZED,
  usePortalClient,
  useSessionStore,
  withSessionExpiry,
} from './ApiProvider';

describe('the portal transport', () => {
  it('answers from the fixtures in Vitest, with the tab session', async () => {
    const store = memorySessionStore();
    const transport = createAppTransport(store);
    await expect(
      transport.invoke('PortalIdentity.whoAmI', {})
    ).rejects.toMatchObject({ labelKey: NOT_AUTHORIZED });
    store.set('key');
    await expect(
      transport.invoke('PortalIdentity.whoAmI', {})
    ).resolves.toHaveProperty('firstName');
  });

  it('clears the session when the org refuses a signed-in call', async () => {
    const store = memorySessionStore('revoked-key');
    const transport = withSessionExpiry(
      createMockTransport({
        failures: { 'PortalIdentity.whoAmI': NOT_AUTHORIZED },
      }),
      store
    );
    await expect(
      transport.invoke('PortalIdentity.whoAmI', {})
    ).rejects.toBeInstanceOf(PwApiError);
    expect(store.get()).toBeNull();
  });

  it('keeps the session for other errors and for public calls', async () => {
    const store = memorySessionStore('good-key');
    const transport = withSessionExpiry(
      createMockTransport({
        failures: {
          'PortalIdentity.whoAmI': 'PW_Error_Unexpected',
          'Setup.getPortalBranding': NOT_AUTHORIZED,
        },
      }),
      store
    );
    await expect(
      transport.invoke('PortalIdentity.whoAmI', {})
    ).rejects.toThrow();
    await expect(
      transport.invoke('Setup.getPortalBranding', {})
    ).rejects.toThrow();
    expect(store.get()).toBe('good-key');
  });

  it('passes through errors that are not org answers', async () => {
    const store = memorySessionStore('good-key');
    const transport = withSessionExpiry(
      {
        invoke: () => Promise.reject(new TypeError('offline')),
      },
      store
    );
    await expect(
      transport.invoke('PortalIdentity.whoAmI', {})
    ).rejects.toBeInstanceOf(TypeError);
    expect(store.get()).toBe('good-key');
  });
});

describe('ApiProvider', () => {
  it('hands every page the same client and session store', () => {
    const store = memorySessionStore();
    const transport = createMockTransport();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <ApiProvider transport={transport} session={store}>
        {children}
      </ApiProvider>
    );
    const { result, rerender } = renderHook(
      () => ({ client: usePortalClient(), store: useSessionStore() }),
      { wrapper }
    );
    const first = result.current.client;
    rerender();
    expect(result.current.client).toBe(first);
    expect(result.current.store).toBe(store);
    expect(typeof first.setup.getPortalBranding).toBe('function');
  });

  it("uses the app transport and this tab's store when given none", () => {
    const wrapper = ({ children }: { children: ReactNode }) => (
      <ApiProvider>{children}</ApiProvider>
    );
    const { result } = renderHook(() => useSessionStore(), { wrapper });
    expect(result.current).toBe(tabSession);
  });

  it('refuses usePortalClient without a provider', () => {
    function Probe() {
      usePortalClient();
      return null;
    }
    expect(() => render(<Probe />)).toThrow(/ApiProvider/);
  });
});
