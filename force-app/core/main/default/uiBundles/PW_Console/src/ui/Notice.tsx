import type { ReactNode } from 'react';
import { cx } from './cx';
import { Icon } from './Icon';
import type { StatusTone } from './StatusBadge';

export interface NoticeProps {
  tone: StatusTone;
  title?: string;
  children?: ReactNode;
  /** alert interrupts a screen reader; status waits its turn. Leave empty for static text. */
  role?: 'alert' | 'status';
  className?: string;
}

/** A short message in a colored box, with an icon and words. */
export function Notice({
  tone,
  title,
  children,
  role,
  className,
}: NoticeProps) {
  return (
    <div
      className={cx('pw-notice', `pw-notice--${tone}`, className)}
      role={role}
    >
      <Icon name={tone} />
      <div className="pw-notice__body">
        {title && <p className="pw-notice__title">{title}</p>}
        {children}
      </div>
    </div>
  );
}
