import type { HTMLInputAutoCompleteAttribute } from 'react';
import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface TextFieldProps extends FieldBaseProps {
  value: string;
  onChange: (value: string) => void;
  maxLength?: number;
  autoComplete?: HTMLInputAutoCompleteAttribute;
  /** A search box never says "(optional)". */
  type?: 'text' | 'email' | 'tel' | 'url' | 'search';
}

export function TextField({
  value,
  onChange,
  maxLength,
  autoComplete,
  type = 'text',
  ...field
}: TextFieldProps) {
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field} hideOptional={type === 'search'}>
      <input
        id={ids.inputId}
        name={field.name}
        type={type}
        className="pw-input"
        value={value}
        maxLength={maxLength}
        autoComplete={autoComplete}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      />
    </Field>
  );
}
