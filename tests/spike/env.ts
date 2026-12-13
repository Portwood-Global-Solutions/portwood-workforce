import { fileURLToPath } from 'node:url';

export function required(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Set ${name} before running the spike tests.`);
  }
  return value;
}

export function optional(name: string): string | undefined {
  return process.env[name] || undefined;
}

/** The site home without a trailing slash, for example https://host/volunteer. */
export const siteUrl = (): string => required('PW_SPIKE_SITE_URL').replace(/\/+$/, '');

/** The site origin, for example https://host. */
export const siteOrigin = (): string => new URL(siteUrl()).origin;

/** The site's API proxy path, for example https://host/volunteer/sf/api. */
export const apiBase = (): string => `${siteUrl()}/sf/api`;

/** Where evidence screenshots go: docs/decisions/0001/ at the repo root. */
export const evidence = (file: string): string =>
  fileURLToPath(new URL(`../../docs/decisions/0001/${file}`, import.meta.url));

export const API_VERSION = 'v67.0';
