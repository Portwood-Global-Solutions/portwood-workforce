import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { createTranslator } from '@/i18n';
import { createMockTransport } from '@/api/mocks';
import { createConsoleClient, PwApiError } from '@/api/generated';
import type { ConsoleClient } from '@/api/generated';
import {
  ApiProvider,
  apiErrorKey,
  apiErrorMessage,
  consoleTransportKind,
  createAppConsoleClient,
  useConsoleClient,
} from './ApiProvider';

const sdkSend = vi.hoisted(() => vi.fn());
vi.mock('@salesforce/platform-sdk', () => ({
  createDataSDK: () => Promise.resolve({ fetch: sdkSend }),
}));

const { t } = createTranslator('en', { strict: true });

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

describe('ApiProvider', () => {
  it('uses the Apex REST transport in the org and the mocks in Vitest and dev', () => {
    expect(consoleTransportKind(true)).toBe('rest');
    expect(consoleTransportKind(false)).toBe('mock');
    expect(consoleTransportKind()).toBe('mock');
  });

  it('answers from the fixtures on the mock transport', async () => {
    const client = createAppConsoleClient();
    const drafts = await client.setup.listWizardDrafts();
    expect(Array.isArray(drafts)).toBe(true);
    expect(sdkSend).not.toHaveBeenCalled();
  });

  it('posts to the Console resource through sdk.fetch on the REST transport', async () => {
    sdkSend.mockResolvedValueOnce(json(200, []));
    await createAppConsoleClient('rest').setup.listWizardDrafts();
    expect(sdkSend).toHaveBeenCalledWith(
      '/services/apexrest/portwood/v1/console/setup/listWizardDrafts',
      expect.objectContaining({ method: 'POST' })
    );
  });

  it('turns an unknown operation answer into plain words, not JSON', async () => {
    sdkSend.mockResolvedValueOnce(
      json(404, { labelKey: 'PW_Error_Not_Found', message: 'Not found.' })
    );
    const failure: unknown = await createAppConsoleClient('rest')
      .setup.listWizardDrafts()
      .catch((error: unknown) => error);
    expect(failure).toBeInstanceOf(PwApiError);
    expect(apiErrorKey(failure)).toBe('shared.error.notFound');
    expect(apiErrorMessage(failure, t)).not.toMatch(/[{}]/);
  });

  it('reads a sign-in page or a refusal as plain words', async () => {
    sdkSend.mockResolvedValueOnce(
      new Response('<html>Sign in</html>', {
        status: 401,
        headers: { 'Content-Type': 'text/html' },
      })
    );
    const failure: unknown = await createAppConsoleClient('rest')
      .setup.listWizardDrafts()
      .catch((error: unknown) => error);
    expect(apiErrorKey(failure)).toBe('shared.error.notAuthorized');
    expect(apiErrorMessage(failure, t)).not.toMatch(/html/i);
  });

  it('falls back to "something went wrong" for anything else', () => {
    expect(apiErrorKey(new Error('boom'))).toBe('shared.error.unexpected');
    expect(apiErrorKey(new PwApiError('PW_No_Such_Label', 'Setup.x'))).toBe(
      'shared.error.unexpected'
    );
  });

  it('hands every screen the same client', () => {
    const seen: ConsoleClient[] = [];
    function Screen({ name }: { name: string }) {
      seen.push(useConsoleClient());
      return <p>{name}</p>;
    }
    render(
      <ApiProvider>
        <Screen name="first" />
        <ApiProvider>
          <Screen name="second" />
        </ApiProvider>
      </ApiProvider>
    );
    expect(screen.getByText('second')).toBeInTheDocument();
    expect(seen.length).toBeGreaterThanOrEqual(2);
    expect(new Set(seen).size).toBe(1);
  });

  it('takes a client or a transport from a test', async () => {
    const client = createConsoleClient(createMockTransport());
    let got: ConsoleClient | undefined;
    function Probe() {
      got = useConsoleClient();
      return null;
    }
    const { unmount } = render(
      <ApiProvider client={client}>
        <Probe />
      </ApiProvider>
    );
    expect(got).toBe(client);
    unmount();

    const transport = createMockTransport();
    render(
      <ApiProvider transport={transport}>
        <Probe />
      </ApiProvider>
    );
    await got?.setup.listWizardDrafts();
    expect(transport.calls.map(call => call.key)).toEqual([
      'Setup.listWizardDrafts',
    ]);
  });

  it('refuses a screen with no provider above it', () => {
    function Probe() {
      useConsoleClient();
      return null;
    }
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    expect(() => render(<Probe />)).toThrow(/ApiProvider/);
  });
});
