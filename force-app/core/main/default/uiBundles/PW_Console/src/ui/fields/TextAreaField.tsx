import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface TextAreaFieldProps extends FieldBaseProps {
  value: string;
  onChange: (value: string) => void;
  maxLength?: number;
  rows?: number;
}

export function TextAreaField({
  value,
  onChange,
  maxLength,
  rows = 4,
  ...field
}: TextAreaFieldProps) {
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field}>
      <textarea
        id={ids.inputId}
        name={field.name}
        className="pw-input pw-input--textarea"
        value={value}
        rows={rows}
        maxLength={maxLength}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      />
    </Field>
  );
}
