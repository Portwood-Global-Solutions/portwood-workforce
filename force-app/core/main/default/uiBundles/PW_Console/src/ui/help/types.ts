/**
 * The in-app help index, as tools/generators/help writes it into the static
 * resource PW_Help (index.json). Articles ship inside the package, so help
 * never needs an outside connection.
 */
export interface HelpStep {
  number: number;
  title: string;
  instruction: string;
  /** Path inside the article's static resource, such as images/<slug>/step-01.png. */
  image?: string;
  alt?: string;
  /** Where the step happens: an org path such as /lightning/setup/..., a Console route (/app/c__PW_Console#/...), or an outside page. */
  link?: string;
  linkLabel?: string;
}

export interface HelpArticleEntry {
  title: string;
  /** Static resource that holds the article page and its pictures, such as PW_Help_new_shift_schedule. */
  resource: string;
  /** The article page inside the resource, usually article.html. */
  page: string;
  /** Slug of the article to read next, or "index" for the list of articles. */
  next?: string;
  steps: HelpStep[];
}

export interface HelpArticle extends HelpArticleEntry {
  slug: string;
}

/** Which article step explains a screen. */
export interface HelpScreenRef {
  slug: string;
  step: number;
}

export interface HelpIndex {
  version: number;
  articles: Record<string, HelpArticleEntry>;
  /** Org path or Console route (with its #/ hash) to the article steps that show it. */
  screens: Record<string, HelpScreenRef[]>;
}

/** What to show in the help panel: an article, and the step to point at. */
export interface HelpTarget {
  slug: string;
  step?: number;
}

/** A step link, ready to open. */
export interface ResolvedHelpLink {
  href: string;
  /** Org pages and outside sites open in a new tab so the Console stays open. */
  newTab: boolean;
}

/** Where help comes from. The Console builds the PW_Help index into its bundle. */
export interface HelpAdapter {
  loadIndex(): Promise<HelpIndex>;
  /** URL of a file inside a static resource, such as an article page or a step picture. */
  resourceUrl(resource: string, path: string): string;
  /** Where a step link goes: a Console route, an org page, or an outside site. */
  link(link: string): ResolvedHelpLink;
  /**
   * The app's own page for one article (such as /help/<slug>), when the app
   * has help routes. Without one, the panel links to the static resource page.
   */
  articlePath?(slug: string): string;
  /** The app's own list of every article (such as /help). */
  indexPath?(): string;
}
