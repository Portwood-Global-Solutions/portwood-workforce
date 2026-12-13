import { renderHook, act } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  clearLinkKey,
  createTabSessionStore,
  SESSION_STORAGE_KEY,
  takeLinkKey,
  useSession,
} from './session';

function memoryStorage() {
  const values = new Map<string, string>();
  return {
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, value: string) => void values.set(key, value),
    removeItem: (key: string) => void values.delete(key),
    values,
  };
}

function addressBar(hash: string) {
  const location = { hash, pathname: '/volunteer/sign-in', search: '' };
  const replaceState = vi.fn((_: unknown, __: string, url: string) => {
    location.hash = url.slice(url.indexOf('#'));
  });
  return { location, history: { replaceState } };
}

afterEach(() => {
  clearLinkKey();
  window.sessionStorage.clear();
});

describe('the tab session store', () => {
  it('keeps the session in the given storage and tells listeners', () => {
    const storage = memoryStorage();
    const store = createTabSessionStore(storage);
    const listener = vi.fn();
    const stop = store.subscribe(listener);
    expect(store.get()).toBeNull();
    store.set('key-1');
    expect(storage.values.get(SESSION_STORAGE_KEY)).toBe('key-1');
    expect(store.get()).toBe('key-1');
    store.clear();
    expect(store.get()).toBeNull();
    expect(listener).toHaveBeenCalledTimes(2);
    stop();
    store.set('key-2');
    expect(listener).toHaveBeenCalledTimes(2);
  });

  it('treats a blank stored value as no session', () => {
    const storage = memoryStorage();
    storage.setItem(SESSION_STORAGE_KEY, '');
    expect(createTabSessionStore(storage).get()).toBeNull();
  });

  it("uses this tab's sessionStorage by default", () => {
    createTabSessionStore().set('tab-key');
    expect(window.sessionStorage.getItem(SESSION_STORAGE_KEY)).toBe('tab-key');
  });

  it('useSession follows sign-in and sign-out', () => {
    const store = createTabSessionStore(memoryStorage());
    const { result } = renderHook(() => useSession(store));
    expect(result.current).toBeNull();
    act(() => store.set('key-3'));
    expect(result.current).toBe('key-3');
    act(() => store.clear());
    expect(result.current).toBeNull();
  });
});

describe('takeLinkKey', () => {
  it('takes the key from the hash and sends the address bar to Sign in', () => {
    const bar = addressBar('#link=abc123');
    expect(takeLinkKey(bar)).toBe('abc123');
    expect(bar.history.replaceState).toHaveBeenCalledWith(
      null,
      '',
      '/volunteer/sign-in#/sign-in'
    );
    expect(bar.location.hash).toBe('#/sign-in');
    expect(bar.location.hash).not.toContain('abc123');
  });

  it('returns the same key on later calls until it is cleared', () => {
    takeLinkKey(addressBar('#link=abc123'));
    const later = addressBar('#/sign-in');
    expect(takeLinkKey(later)).toBe('abc123');
    expect(later.history.replaceState).not.toHaveBeenCalled();
    clearLinkKey();
    expect(takeLinkKey(later)).toBeNull();
  });

  it('finds nothing in an ordinary address', () => {
    const bar = addressBar('#/opportunities');
    expect(takeLinkKey(bar)).toBeNull();
    expect(bar.history.replaceState).not.toHaveBeenCalled();
  });

  it('removes an empty link key from the address bar too', () => {
    const bar = addressBar('#link=');
    expect(takeLinkKey(bar)).toBeNull();
    expect(bar.location.hash).toBe('#/sign-in');
  });

  it('reads the real address bar by default', () => {
    window.history.replaceState(null, '', '/sign-in#link=from-window');
    expect(takeLinkKey()).toBe('from-window');
    expect(window.location.hash).toBe('#/sign-in');
  });
});
