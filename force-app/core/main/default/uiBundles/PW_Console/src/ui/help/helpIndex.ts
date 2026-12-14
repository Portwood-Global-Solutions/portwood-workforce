import type {
  HelpAdapter,
  HelpArticle,
  HelpIndex,
  ResolvedHelpLink,
  HelpTarget,
} from './types';

export const HELP_INDEX_RESOURCE = 'PW_Help';

/** Where the Console lives, relative to the org (see src/console/consoleUrls.ts). */
const APP_PATH = /^\/app\//;

export function getArticle(index: HelpIndex, slug: string): HelpArticle | null {
  const entry = index.articles[slug];
  return entry ? { ...entry, slug } : null;
}

/** The first article step that explains any of the given screen keys. */
export function findScreenHelp(
  index: HelpIndex,
  keys: string[]
): HelpTarget | null {
  for (const key of keys) {
    const ref = index.screens[key]?.[0];
    if (ref) return { slug: ref.slug, step: ref.step };
  }
  return null;
}

export interface HelpLinkOptions {
  /** The org's Lightning origin, such as https://example.lightning.force.com. Empty keeps links relative. */
  orgUrl?: string;
}

/**
 * Turns an article step link into a URL the panel can open. Console routes
 * (/app/...) stay on this host; org paths ({{org}}/... or /lightning/...) go
 * to the org's Lightning host in a new tab; outside links open in a new tab.
 */
export function resolveHelpLink(
  link: string,
  options: HelpLinkOptions = {}
): ResolvedHelpLink {
  const orgUrl = (options.orgUrl ?? '').replace(/\/+$/, '');
  if (/^https?:\/\//i.test(link)) return { href: link, newTab: true };
  const path = link.startsWith('{{org}}') ? link.slice('{{org}}'.length) : link;
  if (APP_PATH.test(path)) return { href: path, newTab: false };
  if (path.startsWith('/')) return { href: `${orgUrl}${path}`, newTab: true };
  return { href: path, newTab: true };
}

export interface BundledHelpOptions extends HelpLinkOptions {
  /** Where static resources are served from; defaults to /resource on this host. */
  resourceBase?: string;
  /** The app's help routes, such as "/help". Left out: links go to the static resource pages. */
  helpRoute?: string;
}

/**
 * Help whose index is built into the bundle (imported from the PW_Help static
 * resource source at build time). Pictures and article pages still load from
 * the PW_Help_<slug> static resources, which the org serves to img tags and
 * links on any of its hosts. Nothing loads from outside the org.
 */
export function createBundledHelpAdapter(
  index: HelpIndex,
  options: BundledHelpOptions = {}
): HelpAdapter {
  const base = (options.resourceBase ?? '/resource').replace(/\/+$/, '');
  return {
    async loadIndex() {
      return index;
    },
    resourceUrl(resource, path) {
      return `${base}/${resource}/${path.replace(/^\/+/, '')}`;
    },
    link(link) {
      return resolveHelpLink(link, options);
    },
    ...(options.helpRoute
      ? {
          articlePath: (slug: string) => `${options.helpRoute}/${slug}`,
          indexPath: () => options.helpRoute as string,
        }
      : {}),
  };
}

/** An in-memory help adapter for tests. */
export function createMockHelpAdapter(
  index: HelpIndex = { version: 1, articles: {}, screens: {} }
): HelpAdapter {
  return createBundledHelpAdapter(index, { orgUrl: 'https://org.example' });
}
