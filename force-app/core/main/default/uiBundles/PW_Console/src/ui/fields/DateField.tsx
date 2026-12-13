import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface DateFieldProps extends FieldBaseProps {
  /** `YYYY-MM-DD`, or empty. */
  value: string;
  onChange: (value: string) => void;
  min?: string;
  max?: string;
}

export function DateField({
  value,
  onChange,
  min,
  max,
  ...field
}: DateFieldProps) {
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field}>
      <input
        id={ids.inputId}
        name={field.name}
        type="date"
        className="pw-input pw-input--date"
        value={value}
        min={min}
        max={max}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      />
    </Field>
  );
}
