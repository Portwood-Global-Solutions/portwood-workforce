import { cx } from '../cx';
import { FieldError, useFieldIds, type FieldBaseProps } from './Field';

export interface CheckboxFieldProps extends FieldBaseProps {
  checked: boolean;
  onChange: (checked: boolean) => void;
}

export function CheckboxField({
  checked,
  onChange,
  ...field
}: CheckboxFieldProps) {
  const ids = useFieldIds(field);
  return (
    <div
      className={cx(
        'pw-field',
        'pw-checkbox',
        ids.invalid && 'pw-field--invalid'
      )}
    >
      <FieldError id={ids.errorId} message={field.error} />
      <div className="pw-checkbox__row">
        <input
          id={ids.inputId}
          name={field.name}
          type="checkbox"
          className="pw-checkbox__input"
          checked={checked}
          required={field.required}
          aria-invalid={ids.invalid || undefined}
          aria-describedby={ids.describedBy}
          onChange={event => onChange(event.target.checked)}
        />
        <label htmlFor={ids.inputId} className="pw-checkbox__label">
          {field.label}
        </label>
      </div>
      {field.hint && (
        <p id={ids.hintId} className="pw-field__hint pw-checkbox__hint">
          {field.hint}
        </p>
      )}
    </div>
  );
}
