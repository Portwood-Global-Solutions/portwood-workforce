import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface NumberFieldProps extends FieldBaseProps {
  /** The text as typed; the wizard turns it into a number when it checks the step. */
  value: string;
  onChange: (value: string) => void;
  /** Allow a decimal point, for example for hours. */
  decimals?: boolean;
}

/**
 * A number box. It is a text input with a numeric keyboard, so a scroll wheel
 * or arrow key never changes the value by surprise.
 */
export function NumberField({
  value,
  onChange,
  decimals = false,
  ...field
}: NumberFieldProps) {
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field}>
      <input
        id={ids.inputId}
        name={field.name}
        type="text"
        inputMode={decimals ? 'decimal' : 'numeric'}
        autoComplete="off"
        className="pw-input pw-input--number"
        value={value}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      />
    </Field>
  );
}
