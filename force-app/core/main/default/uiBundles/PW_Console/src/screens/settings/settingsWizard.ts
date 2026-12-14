// The Settings wizard (SET-005): which parts of Portwood are on, who approves
// hours, small groups, reminders, and the website sign-up code. Save sends
// the changes through Setup.setFeatures and Setup.saveSettings.
import {
  PwApiError,
  type ConsoleClient,
  type FeatureToggle,
  type HoursApprovalMode,
  type SettingChange,
  type SettingsView,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type {
  Answers,
  ReviewSentence,
  WizardDefinition,
  WizardErrorTarget,
} from '@/wizard';
import { createElement } from 'react';
import { EmbedStep } from './EmbedStep';

export const SETTINGS_WIZARD_ID = 'settings';
export const SETTINGS_HELP = 'change-portwood-settings';
const FEATURE_PREFIX = 'feature.';

export const FEATURES = [
  'chapters',
  'events',
  'screening',
  'training',
  'stipends',
  'kiosk',
  'leaderboard',
  'waitlist',
  'autoFill',
] as const;

const HOURS: { value: HoursApprovalMode; key: MessageKey }[] = [
  { value: 'Automatic', key: 'settingsScreen.hours.automatic' },
  { value: 'Coordinator', key: 'settingsScreen.hours.coordinator' },
  { value: 'Shift Lead', key: 'settingsScreen.hours.shiftLead' },
];

export type SettingsAnswers = Answers & {
  hoursApprovalMode?: string;
  smallGroupThreshold?: string;
  firstReminderHours?: string;
  secondReminderHours?: string;
};

const featureName = (key: string) => FEATURE_PREFIX + key;
const featureLabel = (key: string) =>
  `settingsScreen.feature.${key}` as MessageKey;

/** Whether each part is on now, from getSettings. */
export function featuresNow(settings: SettingsView): Record<string, boolean> {
  const now: Record<string, boolean> = { waitlist: settings.waitlistEnabled };
  for (const toggle of settings.features) {
    now[toggle.featureKey] = toggle.enabled;
  }
  return now;
}

/** The parts switched on or off since the screen opened. */
export function changedFeatures(
  a: SettingsAnswers,
  settings: SettingsView
): FeatureToggle[] {
  const now = featuresNow(settings);
  return FEATURES.flatMap(key => {
    const enabled = a[featureName(key)] === true;
    return enabled === (now[key] ?? false)
      ? []
      : [{ featureKey: key, enabled }];
  });
}

/** The settings the steps ask about, as saveSettings changes. */
export function settingChanges(a: SettingsAnswers): SettingChange[] {
  return (
    [
      'hoursApprovalMode',
      'smallGroupThreshold',
      'firstReminderHours',
      'secondReminderHours',
    ] as const
  ).map(settingKey => ({ settingKey, value: String(a[settingKey] ?? '') }));
}

/** A service error's catalog key, so the step shows it in plain words. */
export function settingsErrorKey(error: unknown): MessageKey {
  return error instanceof PwApiError
    ? (keyByCustomLabel[error.labelKey] ?? 'common.error.generic')
    : 'common.error.generic';
}

/** A refused Save in plain words, on the review step. */
export function settingsPublishError(
  error: unknown
): WizardErrorTarget<SettingsAnswers> | null {
  return error instanceof PwApiError ? { key: settingsErrorKey(error) } : null;
}

function hoursSentence(a: SettingsAnswers, t: (k: MessageKey) => string) {
  const hours = HOURS.find(h => h.value === a.hoursApprovalMode);
  return !hours || hours.value === 'Automatic'
    ? { key: 'settingsScreen.review.hoursAutomatic' as const }
    : {
        key: 'settingsScreen.review.hours' as const,
        params: { who: t(hours.key) },
      };
}

export interface SettingsWizardOptions {
  client: ConsoleClient;
  settings: SettingsView;
}

export function createSettingsWizard({
  client,
  settings,
}: SettingsWizardOptions): WizardDefinition<SettingsAnswers> {
  const help = { helpSlug: SETTINGS_HELP };
  const now = featuresNow(settings);
  return {
    id: SETTINGS_WIZARD_ID,
    titleKey: 'settingsScreen.title',
    steps: [
      {
        id: 'features',
        nameKey: 'settingsScreen.features.name',
        questionKey: 'settingsScreen.features.question',
        hintKey: 'settingsScreen.features.hint',
        ...help,
        helpStep: 1,
        fields: FEATURES.map(key => ({
          kind: 'checkbox' as const,
          name: featureName(key),
          labelKey: featureLabel(key),
        })),
        defaults: () =>
          Object.fromEntries(
            FEATURES.map(key => [featureName(key), now[key] ?? false])
          ),
      },
      {
        id: 'hours',
        nameKey: 'settingsScreen.hours.name',
        questionKey: 'settingsScreen.hours.question',
        hintKey: 'settingsScreen.hours.hint',
        ...help,
        helpStep: 2,
        fields: [
          {
            kind: 'radioCards',
            name: 'hoursApprovalMode',
            labelKey: 'settingsScreen.hours.question',
            labelHidden: true,
            required: true,
            options: HOURS.map(h => ({
              value: h.value,
              labelKey: h.key,
              icon: h.value === 'Automatic' ? 'check' : 'people',
            })),
          },
        ],
        defaults: () => ({ hoursApprovalMode: settings.hoursApprovalMode }),
      },
      {
        id: 'groups',
        nameKey: 'settingsScreen.groups.name',
        questionKey: 'settingsScreen.groups.question',
        hintKey: 'settingsScreen.groups.hint',
        ...help,
        fields: [
          {
            kind: 'number',
            name: 'smallGroupThreshold',
            labelKey: 'settingsScreen.groups.field',
            required: true,
            min: 1,
            max: 500,
          },
        ],
        defaults: () => ({
          smallGroupThreshold: String(settings.smallGroupThreshold),
        }),
      },
      {
        id: 'reminders',
        nameKey: 'settingsScreen.reminders.name',
        questionKey: 'settingsScreen.reminders.question',
        hintKey: 'settingsScreen.reminders.hint',
        ...help,
        fields: [
          {
            kind: 'number',
            name: 'firstReminderHours',
            labelKey: 'settingsScreen.reminders.first',
            required: true,
            min: 1,
            max: 336,
          },
          {
            kind: 'number',
            name: 'secondReminderHours',
            labelKey: 'settingsScreen.reminders.second',
            hintKey: 'settingsScreen.reminders.secondHint',
            required: true,
            min: 0,
            max: 336,
          },
        ],
        defaults: () => ({
          firstReminderHours: String(settings.firstReminderHours),
          secondReminderHours: String(settings.secondReminderHours),
        }),
      },
      {
        id: 'website',
        nameKey: 'settingsScreen.website.name',
        questionKey: 'settingsScreen.website.question',
        hintKey: 'settingsScreen.website.hint',
        ...help,
        fields: [],
        content: () => createElement(EmbedStep, { client }),
      },
    ],
    review: {
      ...help,
      helpStep: 3,
      sentences: (a, i18n): ReviewSentence[] => [
        ...FEATURES.map(key => ({
          key: 'settingsScreen.review.feature' as const,
          params: {
            name: i18n.t(featureLabel(key)),
            state: i18n.t(
              a[featureName(key)] === true
                ? 'settingsScreen.on'
                : 'settingsScreen.off'
            ),
          },
          stepId: 'features',
        })),
        { ...hoursSentence(a, i18n.t), stepId: 'hours' },
        {
          key: 'settingsScreen.review.groups',
          params: { count: a.smallGroupThreshold ?? '' },
          stepId: 'groups',
        },
        {
          key:
            a.secondReminderHours === '0'
              ? 'settingsScreen.review.oneReminder'
              : 'settingsScreen.review.reminders',
          params: {
            first: a.firstReminderHours ?? '',
            second: a.secondReminderHours ?? '',
          },
          stepId: 'reminders',
        },
      ],
    },
    draftTitle: (_a, i18n) => i18n.t('settingsScreen.draftTitle'),
    async publish(a) {
      const toggles = changedFeatures(a, settings);
      if (toggles.length) await client.setup.setFeatures({ toggles });
      await client.setup.saveSettings({ changes: settingChanges(a) });
      return { message: { key: 'settingsScreen.done' } };
    },
    errorKey: (error, { phase }) =>
      phase === 'publish' ? settingsPublishError(error) : null,
    whatsNext: () => [
      {
        id: 'home',
        labelKey: 'settingsScreen.next.home',
        icon: 'home',
        to: '/',
      },
    ],
  };
}
