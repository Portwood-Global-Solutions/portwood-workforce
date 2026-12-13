import { useI18n, type MessageKey } from '@/i18n';
import type { RosterCounts } from './dayOfRoster';

const ITEMS: { id: keyof RosterCounts; key: MessageKey }[] = [
  { id: 'expected', key: 'dayOfRoster.summary.expected' },
  { id: 'here', key: 'dayOfRoster.summary.here' },
  { id: 'done', key: 'dayOfRoster.summary.done' },
  { id: 'missed', key: 'dayOfRoster.summary.missed' },
];

/** The shift at a glance: how many are expected, here, done, and missed. */
export function RosterSummary({ counts }: { counts: RosterCounts }) {
  const { t, formatNumber } = useI18n();
  return (
    <ul
      className="pw-roster__summary"
      aria-label={t('dayOfRoster.summary.label')}
    >
      {ITEMS.map(item => (
        <li
          key={item.id}
          className={`pw-roster__count pw-roster__count--${item.id}`}
        >
          <span className="pw-roster__count-value">
            {formatNumber(counts[item.id])}
          </span>
          <span className="pw-roster__count-label">{t(item.key)}</span>
        </li>
      ))}
    </ul>
  );
}
