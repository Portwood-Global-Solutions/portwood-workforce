/**
 * SPIKE ONLY: keeps the small org mode session key for this tab. The key arrives in the URL
 * fragment (#token=...), which browsers never send to a server, and is removed from the
 * address bar at once. The real storage choice belongs to PW_MagicLinkService's contract.
 */
const STORAGE_KEY = 'pw.spike.session';

export function takeSessionKey(): string {
  const params = new URLSearchParams(window.location.hash.replace(/^#/, ''));
  const fromLink = params.get('token');
  if (fromLink) {
    window.sessionStorage.setItem(STORAGE_KEY, fromLink);
    window.history.replaceState(null, '', window.location.pathname + window.location.search);
    return fromLink;
  }
  return window.sessionStorage.getItem(STORAGE_KEY) ?? '';
}
