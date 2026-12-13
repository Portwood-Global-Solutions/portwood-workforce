import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface TimeFieldProps extends FieldBaseProps {
  /** `HH:MM` in 24-hour time, or empty. */
  value: string;
  onChange: (value: string) => void;
  step?: number;
}

export function TimeField({
  value,
  onChange,
  step = 900,
  ...field
}: TimeFieldProps) {
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field}>
      <input
        id={ids.inputId}
        name={field.name}
        type="time"
        className="pw-input pw-input--time"
        value={value}
        step={step}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      />
    </Field>
  );
}
