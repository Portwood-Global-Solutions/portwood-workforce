import { useI18n } from '@/i18n';
import { Field, useFieldIds, type FieldBaseProps } from './Field';

export interface FileFieldProps extends FieldBaseProps {
  files: File[];
  onChange: (files: File[]) => void;
  accept?: string;
  multiple?: boolean;
}

export function FileField({
  files,
  onChange,
  accept,
  multiple = false,
  ...field
}: FileFieldProps) {
  const { t, formatList } = useI18n();
  const ids = useFieldIds(field);
  const statusId = `${ids.inputId}-status`;
  const describedBy = [ids.describedBy, statusId].filter(Boolean).join(' ');
  return (
    <Field ids={ids} {...field}>
      <input
        id={ids.inputId}
        name={field.name}
        type="file"
        className="pw-input pw-input--file"
        accept={accept}
        multiple={multiple}
        required={field.required}
        aria-invalid={ids.invalid || undefined}
        aria-describedby={describedBy}
        onChange={event => onChange(Array.from(event.target.files ?? []))}
      />
      <p id={statusId} className="pw-field__hint" aria-live="polite">
        {files.length
          ? t('common.field.fileChosen', {
              names: formatList(files.map(file => file.name)),
            })
          : t('common.field.fileNone')}
      </p>
    </Field>
  );
}
