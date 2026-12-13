import { PwApiError } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';

/** SelfCheckInRequest.shiftCode holds at most 64 characters. */
const CODE_SHAPE = /^[A-Za-z0-9_-]{1,64}$/;

/** Where the code waits while the person signs in: this tab only, never a log or a URL. */
export const CODE_KEY = 'pw.checkIn.code';

export const SIGNED_OUT = 'PW_Error_Not_Authorized';
export const TOO_FAR = 'PW_Error_Hrs_Too_Far';
export const ALREADY_IN = 'PW_Error_Hrs_Already_Checked_In';

/** A code as typed or scanned, trimmed and upper case; null when it cannot be a code. */
export function cleanCode(value: string | null | undefined): string | null {
  const code = (value ?? '').trim().toUpperCase();
  return CODE_SHAPE.test(code) ? code : null;
}

export interface Place {
  latitude: number;
  longitude: number;
}

/** Where the device is, asked only when the shift checks it. */
export type Locate = () => Promise<Place>;

export const locateWithBrowser: Locate = () =>
  new Promise((resolve, reject) => {
    if (!globalThis.navigator?.geolocation) {
      reject(new Error('no geolocation'));
      return;
    }
    globalThis.navigator.geolocation.getCurrentPosition(
      position =>
        resolve({
          latitude: position.coords.latitude,
          longitude: position.coords.longitude,
        }),
      reject,
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 60000 }
    );
  });

/** The label key a failed call answered with. */
export function labelOf(error: unknown): string {
  return error instanceof PwApiError ? error.labelKey : 'PW_Error_Unexpected';
}

/** The plain words for a label key. */
export function messageFor(labelKey: string): MessageKey {
  return keyByCustomLabel[labelKey] ?? 'shared.error.unexpected';
}

/** "HH:MM" in the person's own time, from an ISO date and time. */
export function localTime(iso: string): string {
  const at = new Date(iso);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(at.getHours())}:${pad(at.getMinutes())}`;
}

/** sessionStorage, when the browser allows it. */
export function tabStore(): Storage | null {
  try {
    return globalThis.sessionStorage ?? null;
  } catch {
    return null;
  }
}
