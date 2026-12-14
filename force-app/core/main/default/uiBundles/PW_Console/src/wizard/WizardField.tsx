import { useI18n, type Translator } from '@/i18n';
import {
  CheckboxField,
  DateField,
  FileField,
  NumberField,
  RadioCards,
  SelectField,
  TextAreaField,
  TextField,
  TimeField,
} from '@/ui';
import { isRequired } from './engine';
import type { Answers, AnswerValue, ChoiceOption, FieldSpec } from './types';

export interface WizardFieldProps<A extends Answers> {
  field: FieldSpec<A>;
  value: AnswerValue;
  /** The answers so far, for a field whose need for an answer depends on them. */
  answers?: Answers;
  options: ChoiceOption[] | undefined;
  error: string | undefined;
  onChange: (value: AnswerValue) => void;
}

function choiceLabel(option: ChoiceOption, i18n: Translator): string {
  return (
    option.label ?? (option.labelKey ? i18n.t(option.labelKey) : option.value)
  );
}

function choiceHint(
  option: ChoiceOption,
  i18n: Translator
): string | undefined {
  return option.hint ?? (option.hintKey ? i18n.t(option.hintKey) : undefined);
}

/** Shows one field from a wizard step with the right Portwood control. */
export function WizardField<A extends Answers>({
  field,
  value,
  options,
  answers = {},
  error,
  onChange,
}: WizardFieldProps<A>) {
  const i18n = useI18n();
  const common = {
    name: field.name,
    label:
      field.label ?? (field.labelKey ? i18n.t(field.labelKey) : field.name),
    hint: field.hint ?? (field.hintKey ? i18n.t(field.hintKey) : undefined),
    error,
    required: isRequired(field, answers),
    labelHidden: field.labelHidden,
  };
  const text = typeof value === 'string' ? value : '';

  switch (field.kind) {
    case 'text':
      return (
        <TextField
          {...common}
          value={text}
          maxLength={field.maxLength}
          onChange={onChange}
        />
      );
    case 'textarea':
      return (
        <TextAreaField
          {...common}
          value={text}
          maxLength={field.maxLength}
          rows={field.rows}
          onChange={onChange}
        />
      );
    case 'number':
      return (
        <NumberField
          {...common}
          value={text}
          decimals={field.decimals}
          onChange={onChange}
        />
      );
    case 'date':
      return (
        <DateField
          {...common}
          value={text}
          min={field.min}
          max={field.max}
          onChange={onChange}
        />
      );
    case 'time':
      return <TimeField {...common} value={text} onChange={onChange} />;
    case 'select':
      return (
        <SelectField
          {...common}
          value={text}
          options={(options ?? []).map(option => ({
            value: option.value,
            label: choiceLabel(option, i18n),
          }))}
          onChange={onChange}
        />
      );
    case 'radioCards':
      return (
        <RadioCards
          {...common}
          value={text}
          options={(options ?? []).map(option => ({
            value: option.value,
            label: choiceLabel(option, i18n),
            hint: choiceHint(option, i18n),
            icon: option.icon,
          }))}
          onChange={onChange}
        />
      );
    case 'checkbox':
      return (
        <CheckboxField
          {...common}
          checked={value === true}
          onChange={onChange}
        />
      );
    case 'file':
      return (
        <FileField
          {...common}
          files={Array.isArray(value) ? value : []}
          accept={field.accept}
          multiple={field.multiple}
          onChange={onChange}
        />
      );
  }
}
