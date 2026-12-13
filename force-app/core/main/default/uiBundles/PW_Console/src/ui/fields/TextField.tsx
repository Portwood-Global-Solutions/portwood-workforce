import type { HTMLAttributes, HTMLInputAutoCompleteAttribute } from 'react';
import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface TextFieldProps extends FieldBaseProps {
  value: string;
  onChange: (value: string) => void;
  maxLength?: number;
  autoComplete?: HTMLInputAutoCompleteAttribute;
  type?: 'text' | 'email' | 'tel' | 'url';
  /** Which on-screen keyboard to show, for example `numeric` for a code. */
  inputMode?: HTMLAttributes<HTMLInputElement>['inputMode'];
}

export function TextField({
  value,
  onChange,
  maxLength,
  autoComplete,
  type = 'text',
  inputMode,
  ...field
}: TextFieldProps) {
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field}>
      <input
        id={ids.inputId}
        name={field.name}
        type={type}
        className="pw-input"
        value={value}
        maxLength={maxLength}
        autoComplete={autoComplete}
        inputMode={inputMode}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      />
    </Field>
  );
}
