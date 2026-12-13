import { useId } from 'react';
import { useI18n, type MessageKey } from '@/i18n';

const STEPS: MessageKey[] = [
  'dayOfRoster.guide.pick',
  'dayOfRoster.guide.checkIn',
  'dayOfRoster.guide.closeOut',
];

/** In-app help on the page: the three things you do on Today, in order. */
export function TodayGuide() {
  const { t } = useI18n();
  const headingId = useId();
  return (
    <section className="pw-roster__guide" aria-labelledby={headingId}>
      <h2 id={headingId} className="pw-roster__guide-title">
        {t('dayOfRoster.guide.title')}
      </h2>
      <ol className="pw-roster__guide-steps">
        {STEPS.map(key => (
          <li key={key}>{t(key)}</li>
        ))}
      </ol>
    </section>
  );
}
