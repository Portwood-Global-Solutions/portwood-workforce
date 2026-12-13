import { useId } from 'react';
import { cx } from '../cx';
import { Icon, type IconName } from '../Icon';
import { FieldError, OptionalTag, type FieldBaseProps } from './Field';

export interface RadioCardOption {
  value: string;
  label: string;
  hint?: string;
  icon?: IconName;
}

export interface RadioCardsProps extends FieldBaseProps {
  value: string;
  onChange: (value: string) => void;
  options: RadioCardOption[];
}

/**
 * Big, easy choices. Real radio buttons inside a fieldset, so arrow keys move
 * between them and a screen reader hears the group name.
 */
export function RadioCards({
  name,
  label,
  hint,
  error,
  required,
  labelHidden,
  value,
  onChange,
  options,
  id,
}: RadioCardsProps) {
  const auto = useId();
  const base = id ?? `pw-${name}-${auto}`;
  const hintId = hint ? `${base}-hint` : undefined;
  const errorId = error ? `${base}-error` : undefined;
  const describedBy = [errorId, hintId].filter(Boolean).join(' ') || undefined;
  return (
    <fieldset
      className={cx('pw-field', 'pw-radio-cards', error && 'pw-field--invalid')}
      aria-describedby={describedBy}
      aria-invalid={error ? true : undefined}
    >
      <legend
        className={cx('pw-field__label', labelHidden && 'pw-visually-hidden')}
      >
        {label}
        <OptionalTag required={required} />
      </legend>
      {hint && (
        <p id={hintId} className="pw-field__hint">
          {hint}
        </p>
      )}
      <FieldError id={errorId} message={error} />
      <div className="pw-radio-cards__list">
        {options.map(option => {
          const optionId = `${base}-${option.value}`;
          const optionHintId = option.hint ? `${optionId}-hint` : undefined;
          const optionLabelId = `${optionId}-label`;
          const checked = value === option.value;
          return (
            <label
              key={option.value}
              htmlFor={optionId}
              className={cx(
                'pw-radio-card',
                checked && 'pw-radio-card--checked'
              )}
            >
              <input
                id={optionId}
                type="radio"
                name={name}
                value={option.value}
                checked={checked}
                required={required}
                aria-labelledby={optionLabelId}
                aria-describedby={optionHintId}
                className="pw-radio-card__input"
                onChange={() => onChange(option.value)}
              />
              <span className="pw-radio-card__body">
                <span id={optionLabelId} className="pw-radio-card__title">
                  {option.icon && <Icon name={option.icon} />}
                  {option.label}
                </span>
                {option.hint && (
                  <span id={optionHintId} className="pw-radio-card__hint">
                    {option.hint}
                  </span>
                )}
              </span>
            </label>
          );
        })}
      </div>
    </fieldset>
  );
}
