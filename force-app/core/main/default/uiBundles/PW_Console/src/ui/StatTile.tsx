import { useId } from 'react';
import { cx } from './cx';
import { Icon, type IconName } from './Icon';
import { StatusBadge, type StatusTone } from './StatusBadge';

export interface StatTileProps {
  label: string;
  /** Already formatted for the locale, such as "1,240". */
  value: string;
  icon?: IconName;
  /** One short line under the number, such as "2 more than last week". */
  detail?: string;
  status?: StatusTone;
  statusLabel?: string;
  className?: string;
}

/** One number that matters, with its name above it. */
export function StatTile({
  label,
  value,
  icon,
  detail,
  status,
  statusLabel,
  className,
}: StatTileProps) {
  const labelId = useId();
  return (
    <div
      className={cx('pw-stat', status && `pw-stat--${status}`, className)}
      role="group"
      aria-labelledby={labelId}
    >
      <p id={labelId} className="pw-stat__label">
        {icon && <Icon name={icon} size="sm" />}
        {label}
      </p>
      <p className="pw-stat__value">{value}</p>
      {status && <StatusBadge tone={status} label={statusLabel} />}
      {detail && <p className="pw-stat__detail">{detail}</p>}
    </div>
  );
}
