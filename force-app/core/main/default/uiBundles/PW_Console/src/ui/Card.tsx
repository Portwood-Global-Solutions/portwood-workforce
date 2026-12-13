import { useId, type ReactNode } from 'react';
import { cx } from './cx';
import { Heading, type HeadingLevel } from './Heading';
import { Icon, type IconName } from './Icon';

export interface CardProps {
  title?: string;
  /** Heading level for the title; default 2. */
  level?: HeadingLevel;
  icon?: IconName;
  /** Buttons along the bottom of the card. */
  actions?: ReactNode;
  className?: string;
  children?: ReactNode;
}

/** A white panel. With a title it is a labelled region. */
export function Card({
  title,
  level = 2,
  icon,
  actions,
  className,
  children,
}: CardProps) {
  const titleId = useId();
  return (
    <section
      className={cx('pw-card', className)}
      aria-labelledby={title ? titleId : undefined}
    >
      {title && (
        <Heading level={level} id={titleId} className="pw-card__title">
          {icon && <Icon name={icon} />}
          {title}
        </Heading>
      )}
      {children !== undefined && (
        <div className="pw-card__body">{children}</div>
      )}
      {actions && <div className="pw-card__actions">{actions}</div>}
    </section>
  );
}
