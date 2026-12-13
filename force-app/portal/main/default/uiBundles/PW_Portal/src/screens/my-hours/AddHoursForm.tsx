import { useState, type FormEvent } from 'react';
import type { PortalClient, TimeEntryView } from '@/api/generated';
import { toIsoDate, useI18n } from '@/i18n';
import {
  Button,
  DateField,
  Heading,
  LinkButton,
  Notice,
  NumberField,
  TextAreaField,
} from '@/ui';
import {
  checkAnswers,
  isSignedOut,
  MAX_WHAT,
  problemsFor,
  type AddAnswers,
  type AddProblems,
} from './myHours';

export interface AddHoursFormProps {
  client: PortalClient;
  today: Date;
  onSent: (line: TimeEntryView) => void;
  onCancel: () => void;
  onSignedOut: () => void;
}

/** Off-site hours the person sends for approval. */
export function AddHoursForm({
  client,
  today,
  onSent,
  onCancel,
  onSignedOut,
}: AddHoursFormProps) {
  const { t } = useI18n();
  const [answers, setAnswers] = useState<AddAnswers>({
    workDate: toIsoDate(today),
    hours: '',
    what: '',
  });
  const [problems, setProblems] = useState<AddProblems>({});
  const [sending, setSending] = useState(false);

  const set = (name: keyof AddAnswers) => (value: string) => {
    setAnswers(current => ({ ...current, [name]: value }));
    setProblems(current => ({
      ...current,
      [name]: undefined,
      form: undefined,
    }));
  };
  const problem = (name: keyof AddProblems) => {
    const key = problems[name];
    return key ? t(key) : undefined;
  };

  const send = async (event: FormEvent) => {
    event.preventDefault();
    const found = checkAnswers(answers, today);
    setProblems(found);
    if (Object.keys(found).length > 0) return;
    setSending(true);
    try {
      const line = await client.hours.submitTimeEntry({
        entry: {
          programId: null,
          placementId: null,
          entryDate: answers.workDate,
          hours: Number(answers.hours),
          description: answers.what.trim(),
        },
      });
      onSent(line);
    } catch (error: unknown) {
      if (isSignedOut(error)) onSignedOut();
      setProblems(problemsFor(error));
      setSending(false);
    }
  };

  return (
    <form
      className="pw-my-hours__form"
      aria-labelledby="pw-my-hours-add"
      noValidate
      onSubmit={send}
    >
      <Heading level={2} id="pw-my-hours-add">
        {t('hours.mine.add.title')}
      </Heading>
      <p className="pw-muted">{t('hours.mine.add.hint')}</p>
      {problems.form && (
        <Notice tone="danger" role="alert">
          {t(problems.form)}
        </Notice>
      )}
      <DateField
        name="workDate"
        label={t('hours.mine.add.date')}
        value={answers.workDate}
        max={toIsoDate(today)}
        onChange={set('workDate')}
        error={problem('workDate')}
        required
      />
      <NumberField
        name="hours"
        label={t('hours.mine.add.hours')}
        hint={t('hours.mine.add.hoursHint')}
        value={answers.hours}
        decimals
        onChange={set('hours')}
        error={problem('hours')}
        required
      />
      <TextAreaField
        name="what"
        label={t('hours.mine.add.what')}
        value={answers.what}
        maxLength={MAX_WHAT}
        rows={3}
        onChange={set('what')}
        error={problem('what')}
        required
      />
      <div className="pw-my-hours__actions">
        <Button
          type="submit"
          variant="go"
          icon="publish"
          label={t('hours.mine.add.send')}
          busy={sending}
          busyLabel={t('hours.mine.add.sending')}
        />
        <LinkButton
          icon="back"
          label={t('hours.mine.add.cancel')}
          onClick={onCancel}
        />
      </div>
    </form>
  );
}
