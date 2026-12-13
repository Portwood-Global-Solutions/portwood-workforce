import { useI18n } from '@/i18n';
import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface SelectOption {
  value: string;
  label: string;
}

export interface SelectFieldProps extends FieldBaseProps {
  value: string;
  onChange: (value: string) => void;
  options: SelectOption[];
}

/** A native select: it works the same with a mouse, a keyboard, and a screen reader. */
export function SelectField({
  value,
  onChange,
  options,
  ...field
}: SelectFieldProps) {
  const { t } = useI18n();
  const ids = useFieldIds(field);
  return (
    <Field ids={ids} {...field}>
      <select
        id={ids.inputId}
        name={field.name}
        className="pw-input pw-input--select"
        value={value}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={ids.describedBy}
        onChange={event => onChange(event.target.value)}
      >
        <option value="">{t('common.field.selectPlaceholder')}</option>
        {options.map(option => (
          <option key={option.value} value={option.value}>
            {option.label}
          </option>
        ))}
      </select>
    </Field>
  );
}
