import { useId, type ReactNode } from 'react';
import { useI18n } from '@/i18n';
import { cx } from '../cx';
import { Icon } from '../Icon';

export interface FieldIds {
  inputId: string;
  hintId: string | undefined;
  errorId: string | undefined;
  /** Hint and error ids, for aria-describedby. */
  describedBy: string | undefined;
  invalid: boolean;
}

/** Props every Portwood field takes. */
export interface FieldBaseProps {
  /** Form field name; also how the wizard test harness finds the control. */
  name: string;
  label: string;
  hint?: string;
  error?: string;
  required?: boolean;
  /** Hide the label visually when the step question already says it. */
  labelHidden?: boolean;
  id?: string;
}

export function useFieldIds({
  id,
  name,
  hint,
  error,
}: Pick<FieldBaseProps, 'id' | 'name' | 'hint' | 'error'>): FieldIds {
  const auto = useId();
  const inputId = id ?? `pw-${name}-${auto}`;
  const hintId = hint ? `${inputId}-hint` : undefined;
  const errorId = error ? `${inputId}-error` : undefined;
  const describedBy = [errorId, hintId].filter(Boolean).join(' ') || undefined;
  return { inputId, hintId, errorId, describedBy, invalid: Boolean(error) };
}

export function FieldError({
  id,
  message,
}: {
  id: string | undefined;
  message: string | undefined;
}) {
  if (!message || !id) return null;
  return (
    <p id={id} className="pw-field__error">
      <Icon name="danger" size="sm" />
      <span>{message}</span>
    </p>
  );
}

export function OptionalTag({ required }: { required?: boolean }) {
  const { t } = useI18n();
  if (required) return null;
  return (
    <span className="pw-field__optional">{t('common.field.optional')}</span>
  );
}

interface FieldProps extends Omit<FieldBaseProps, 'name'> {
  ids: FieldIds;
  children: ReactNode;
  className?: string;
  /** Search boxes are always optional, so they do not say so. */
  hideOptional?: boolean;
}

/** Label, hint, and error around one control. The error sits above the control. */
export function Field({
  ids,
  label,
  hint,
  error,
  required,
  labelHidden,
  className,
  hideOptional,
  children,
}: FieldProps) {
  return (
    <div
      className={cx('pw-field', ids.invalid && 'pw-field--invalid', className)}
    >
      <label
        htmlFor={ids.inputId}
        className={cx('pw-field__label', labelHidden && 'pw-visually-hidden')}
      >
        {label}
        <OptionalTag required={required || hideOptional} />
      </label>
      {hint && (
        <p id={ids.hintId} className="pw-field__hint">
          {hint}
        </p>
      )}
      <FieldError id={ids.errorId} message={error} />
      {children}
    </div>
  );
}
