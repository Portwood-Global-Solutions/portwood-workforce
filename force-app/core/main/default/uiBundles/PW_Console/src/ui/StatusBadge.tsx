import { useI18n } from '@/i18n';
import { cx } from './cx';
import { Icon } from './Icon';

/** success is green, warning amber, danger red. Each always has words and an icon. */
export type StatusTone = 'success' | 'warning' | 'danger' | 'info';

export interface StatusBadgeProps {
  tone: StatusTone;
  /** Words to show; defaults to the plain status word for the tone. */
  label?: string;
  className?: string;
}

export function StatusBadge({ tone, label, className }: StatusBadgeProps) {
  const { t } = useI18n();
  const words = label ?? t(`common.status.${tone}`);
  return (
    <span
      className={cx('pw-badge', `pw-badge--${tone}`, className)}
      data-tone={tone}
    >
      <Icon name={tone} size="sm" />
      <span>{words}</span>
    </span>
  );
}
