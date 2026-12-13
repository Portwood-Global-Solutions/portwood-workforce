import { forwardRef, type ButtonHTMLAttributes, type MouseEvent } from 'react';
import { Link, type LinkProps } from 'react-router';
import { cx } from './cx';
import { Icon, type IconName } from './Icon';

/**
 * go: the one blue button that moves forward (Next, Publish).
 * stop: the red button that stops and saves a draft.
 * plain: everything else.
 */
export type ButtonVariant = 'go' | 'stop' | 'plain';

interface WordsAndIcon {
  /** Every button shows words; color is never the only signal. */
  label: string;
  /** Every button shows an icon too. */
  icon: IconName;
  iconPosition?: 'start' | 'end';
}

export interface ButtonProps
  extends
    Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'children'>,
    WordsAndIcon {
  variant?: ButtonVariant;
  /** Shows a spinner and blocks clicks while work runs; the button keeps focus. */
  busy?: boolean;
  busyLabel?: string;
}

function ButtonInner({ label, icon, iconPosition = 'start' }: WordsAndIcon) {
  return (
    <>
      {iconPosition === 'start' && <Icon name={icon} />}
      <span className="pw-button__label">{label}</span>
      {iconPosition === 'end' && <Icon name={icon} />}
    </>
  );
}

export const Button = forwardRef<HTMLButtonElement, ButtonProps>(
  function Button(
    {
      variant = 'plain',
      label,
      icon,
      iconPosition,
      busy = false,
      busyLabel,
      className,
      type = 'button',
      onClick,
      ...rest
    },
    ref
  ) {
    const handleClick = (event: MouseEvent<HTMLButtonElement>) => {
      if (busy) {
        event.preventDefault();
        return;
      }
      onClick?.(event);
    };
    return (
      <button
        ref={ref}
        type={type}
        className={cx('pw-button', `pw-button--${variant}`, className)}
        data-pw-action={variant}
        aria-busy={busy || undefined}
        aria-disabled={busy || rest.disabled || undefined}
        onClick={handleClick}
        {...rest}
      >
        <ButtonInner
          label={busy && busyLabel ? busyLabel : label}
          icon={busy ? 'loading' : icon}
          iconPosition={iconPosition}
        />
      </button>
    );
  }
);

export interface LinkButtonProps
  extends
    Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'children'>,
    WordsAndIcon {
  /** Marks the button for the wizard test harness, for example "back". */
  action?: string;
}

/** A button that looks like a plain link, such as Back. */
export const LinkButton = forwardRef<HTMLButtonElement, LinkButtonProps>(
  function LinkButton(
    {
      label,
      icon,
      iconPosition,
      className,
      type = 'button',
      action = 'link',
      ...rest
    },
    ref
  ) {
    return (
      <button
        ref={ref}
        type={type}
        className={cx('pw-link-button', className)}
        data-pw-action={action}
        {...rest}
      >
        <ButtonInner label={label} icon={icon} iconPosition={iconPosition} />
      </button>
    );
  }
);

export interface ButtonLinkProps
  extends Omit<LinkProps, 'children'>, WordsAndIcon {
  variant?: ButtonVariant;
}

/** A link to another screen that looks like a button. */
export function ButtonLink({
  variant = 'plain',
  label,
  icon,
  iconPosition,
  className,
  ...rest
}: ButtonLinkProps) {
  return (
    <Link
      className={cx('pw-button', `pw-button--${variant}`, className)}
      data-pw-action={variant}
      {...rest}
    >
      <ButtonInner label={label} icon={icon} iconPosition={iconPosition} />
    </Link>
  );
}
