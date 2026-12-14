// My profile (IDN-005): the rules behind the page, apart from React so they
// are easy to test.
import { PwApiError, type OutputOf, type InputOf } from '@/api/generated';
import { labeledErrorKey } from '@/wizard';
import type { MessageKey } from '@/i18n';

export type MyProfile = OutputOf<'PortalIdentity.getMyProfile'>;
export type Language = MyProfile['preferredLanguage'];
export type DeviceSession = OutputOf<'PortalIdentity.listMySessions'>[number];
export type Referral = InputOf<'PortalIdentity.referFriend'>['referral'];

export const MY_PROFILE_PATH = 'profile';
export const DEVICES_PAGE_SIZE = 25;
export const EMAIL_TAKEN = 'PW_Error_Idn_Email_Taken';
/** saveMyProfile's messageKey when the save started an email change. */
export const EMAIL_CHECK_CURRENT = 'myProfile.email.checkCurrent';

/** The languages the portal speaks, as Preferred Language values. */
export const LANGUAGES: { value: Language; key: MessageKey }[] = [
  { value: 'en_US', key: 'myProfile.language.en' },
  { value: 'es', key: 'myProfile.language.es' },
];

/** A language the list knows; "en" and anything unknown read as English. */
export function knownLanguage(value: string | null | undefined): Language {
  return LANGUAGES.find(language => language.value === value)?.value ?? 'en_US';
}

export type ProfileField = Exclude<keyof MyProfile, 'preferredLanguage'>;

/** The profile boxes in page order, with the longest answer each takes. */
export const PROFILE_FIELDS: {
  field: ProfileField;
  key: MessageKey;
  max: number;
  required?: boolean;
  type?: 'email' | 'tel';
  autoComplete: string;
}[] = [
  {
    field: 'firstName',
    key: 'myProfile.field.firstName',
    max: 40,
    required: true,
    autoComplete: 'given-name',
  },
  {
    field: 'lastName',
    key: 'myProfile.field.lastName',
    max: 80,
    required: true,
    autoComplete: 'family-name',
  },
  {
    field: 'email',
    key: 'myProfile.field.email',
    max: 80,
    required: true,
    type: 'email',
    autoComplete: 'email',
  },
  {
    field: 'phone',
    key: 'myProfile.field.phone',
    max: 40,
    type: 'tel',
    autoComplete: 'tel',
  },
  {
    field: 'mailingCity',
    key: 'myProfile.field.city',
    max: 40,
    autoComplete: 'address-level2',
  },
  {
    field: 'mailingPostalCode',
    key: 'myProfile.field.postalCode',
    max: 20,
    autoComplete: 'postal-code',
  },
  {
    field: 'emergencyContactName',
    key: 'myProfile.field.emergencyName',
    max: 120,
    autoComplete: 'off',
  },
  {
    field: 'emergencyContactPhone',
    key: 'myProfile.field.emergencyPhone',
    max: 40,
    type: 'tel',
    autoComplete: 'off',
  },
];

/** The required boxes left blank. */
export function blankRequired(profile: MyProfile): ProfileField[] {
  return PROFILE_FIELDS.filter(
    box => box.required && !(profile[box.field] ?? '').trim()
  ).map(box => box.field);
}

/** The profile as the service takes it: trimmed, with blank optional answers as null. */
export function toSave(profile: MyProfile): MyProfile {
  const clean = { ...profile };
  for (const box of PROFILE_FIELDS) {
    const value = (profile[box.field] ?? '').trim();
    (clean as Record<string, string | null>)[box.field] =
      value || (box.required ? '' : null);
  }
  clean.preferredLanguage = knownLanguage(profile.preferredLanguage);
  return clean;
}

/** This device first, then the most recently used. */
export function sortDevices(devices: DeviceSession[]): DeviceSession[] {
  return [...devices].sort(
    (a, b) =>
      Number(b.current) - Number(a.current) ||
      (b.lastUsedAt ?? '').localeCompare(a.lastUsedAt ?? '') ||
      a.deviceLabel.localeCompare(b.deviceLabel)
  );
}

/** The label key of a failed call, or none. */
export function labelKeyOf(error: unknown): string | undefined {
  return error instanceof PwApiError ? error.labelKey : undefined;
}

/**
 * The catalog key for a failed call, so it shows in plain words: the
 * service's own label, or the part's own "we couldn't" words when the page
 * cannot name the problem.
 */
export function messageKeyFor(
  error: unknown,
  fallback: MessageKey
): MessageKey {
  return labeledErrorKey(error) ?? fallback;
}
