import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useParams } from 'react-router';
import { usePortalClient } from '@/api/ApiProvider';
import type { FormQuestionView, IntakeFormView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  CheckboxField,
  DateField,
  FileField,
  Heading,
  Icon,
  Notice,
  NumberField,
  Page,
  SelectField,
  TextAreaField,
  TextField,
  usePageHelp,
} from '@/ui';
import {
  askedQuestions,
  EMPTY_ANSWERS,
  errorKey,
  findProblems,
  questionKey,
  submissionFrom,
  type ApplyAnswers,
  type Problems,
} from './applyModel';
import './apply.css';

export const APPLY_HELP = 'apply-to-volunteer';

type Loaded =
  { slug: string; form: IntakeFormView } | { slug: string; error: string };

type Sent =
  { status: 'idle' | 'sending' } | { status: 'sent'; messageKey: string };

/** One of the form's own questions, drawn with the kit field for its kind of answer. */
function QuestionField({
  question,
  value,
  error,
  onChange,
}: {
  question: FormQuestionView;
  value: ApplyAnswers['answers'][string] | undefined;
  error?: string;
  onChange: (value: ApplyAnswers['answers'][string]) => void;
}) {
  const { t } = useI18n();
  const common = {
    name: questionKey(question),
    label: question.label,
    hint: question.hintText ?? undefined,
    required: question.required,
    error,
  };
  const text = typeof value === 'string' ? value : '';
  switch (question.questionType) {
    case 'Long Text':
      return (
        <TextAreaField
          {...common}
          value={text}
          onChange={onChange}
          maxLength={32768}
        />
      );
    case 'Picklist':
      return (
        <SelectField
          {...common}
          value={text}
          onChange={onChange}
          options={question.options.map(option => ({
            value: option,
            label: option,
          }))}
        />
      );
    case 'Multi-Select': {
      const picked = Array.isArray(value) ? (value as string[]) : [];
      return (
        <fieldset
          className="pw-apply__choices"
          aria-invalid={error ? true : undefined}
        >
          <legend>{question.label}</legend>
          <p className="pw-muted">{question.hintText ?? t('apply.pickSome')}</p>
          {question.options.map(option => (
            <CheckboxField
              key={option}
              name={`${common.name}-${option}`}
              label={option}
              checked={picked.includes(option)}
              onChange={on =>
                onChange(
                  on
                    ? [...picked, option]
                    : picked.filter(item => item !== option)
                )
              }
            />
          ))}
          {error && (
            <p className="pw-field__error" role="alert">
              {error}
            </p>
          )}
        </fieldset>
      );
    }
    case 'Date':
      return <DateField {...common} value={text} onChange={onChange} />;
    case 'Number':
      return (
        <NumberField {...common} value={text} onChange={onChange} decimals />
      );
    case 'Checkbox':
      return (
        <CheckboxField
          {...common}
          checked={value === true}
          onChange={onChange}
        />
      );
    case 'File':
      return (
        <FileField
          {...common}
          files={Array.isArray(value) ? (value as File[]) : []}
          onChange={onChange}
        />
      );
    case 'Phone':
      return (
        <TextField
          {...common}
          type="tel"
          value={text}
          onChange={onChange}
          maxLength={40}
        />
      );
    default:
      return (
        <TextField
          {...common}
          value={text}
          onChange={onChange}
          maxLength={255}
        />
      );
  }
}

/** The public Apply page at #/apply/:slug: the form's questions on one page and one blue button. */
export function ApplyScreen() {
  const { t, has } = useI18n();
  const client = usePortalClient();
  const { slug = '' } = useParams();
  usePageHelp(APPLY_HELP);
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [values, setValues] = useState<ApplyAnswers>(EMPTY_ANSWERS);
  const [problems, setProblems] = useState<Problems>({});
  const [failure, setFailure] = useState<string | null>(null);
  const [sent, setSent] = useState<Sent>({ status: 'idle' });
  const [startedAt] = useState(() => new Date());
  const topRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    let active = true;
    client.intake
      .getPublicForm({ slug })
      .then(form => active && setLoaded({ slug, form }))
      .catch(
        (error: unknown) =>
          active && setLoaded({ slug, error: t(errorKey(error)) })
      );
    return () => {
      active = false;
    };
  }, [client, slug, t]);

  if (!loaded || loaded.slug !== slug) {
    return (
      <Page title={t('apply.loading')}>
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('apply.loading')}
        </p>
      </Page>
    );
  }
  if ('error' in loaded) {
    return (
      <Page title={t('apply.unavailable')}>
        <Notice tone="danger" role="alert">
          <p>{loaded.error}</p>
        </Notice>
      </Page>
    );
  }

  const { form } = loaded;
  if (sent.status === 'sent') {
    return (
      <Page title={form.name}>
        <Notice tone="success" role="status" title={t('apply.thanks.title')}>
          <p>
            {has(sent.messageKey) ? t(sent.messageKey) : t('apply.thanks.body')}
          </p>
        </Notice>
      </Page>
    );
  }

  const set = (patch: Partial<ApplyAnswers>) =>
    setValues(current => ({ ...current, ...patch }));
  const setAnswer = (key: string, value: ApplyAnswers['answers'][string]) =>
    setValues(current => ({
      ...current,
      answers: { ...current.answers, [key]: value },
    }));
  const problem = (key: string) =>
    problems[key] ? t(problems[key]) : undefined;

  const send = async (event: FormEvent) => {
    event.preventDefault();
    setFailure(null);
    const found = findProblems(values, form.questions);
    setProblems(found);
    if (Object.keys(found).length > 0) {
      topRef.current?.focus();
      return;
    }
    setSent({ status: 'sending' });
    try {
      const submission = await submissionFrom(
        slug,
        values,
        form.questions,
        startedAt,
        form.formStamp
      );
      const result = await client.intake.submitApplication({ submission });
      setSent({ status: 'sent', messageKey: result.messageKey });
    } catch (error: unknown) {
      setSent({ status: 'idle' });
      setFailure(t(errorKey(error)));
      topRef.current?.focus();
    }
  };

  const hasProblems = Object.keys(problems).length > 0;
  return (
    <Page title={form.name} intro={t('apply.intro')} width="measure">
      <form
        className="pw-apply"
        noValidate
        onSubmit={event => void send(event)}
      >
        <div ref={topRef} tabIndex={-1} className="pw-apply__top">
          {hasProblems && (
            <Notice tone="danger" role="alert">
              <p>{t('apply.fixFirst')}</p>
            </Notice>
          )}
          {failure && (
            <Notice tone="danger" role="alert">
              <p>{failure}</p>
            </Notice>
          )}
        </div>
        <p className="pw-muted">{t('apply.requiredNote')}</p>
        <Heading level={2}>{t('apply.you')}</Heading>
        <TextField
          name="firstName"
          label={t('apply.firstName')}
          required
          value={values.firstName}
          onChange={v => set({ firstName: v })}
          error={problem('firstName')}
          maxLength={40}
          autoComplete="given-name"
        />
        <TextField
          name="lastName"
          label={t('apply.lastName')}
          required
          value={values.lastName}
          onChange={v => set({ lastName: v })}
          error={problem('lastName')}
          maxLength={80}
          autoComplete="family-name"
        />
        <TextField
          name="email"
          type="email"
          label={t('apply.email')}
          hint={t('apply.emailHint')}
          required
          value={values.email}
          onChange={v => set({ email: v })}
          error={problem('email')}
          maxLength={80}
          autoComplete="email"
        />
        <TextField
          name="phone"
          type="tel"
          label={t('apply.phone')}
          value={values.phone}
          onChange={v => set({ phone: v })}
          maxLength={40}
          autoComplete="tel"
        />
        {askedQuestions(form.questions).length > 0 && (
          <Heading level={2}>{t('apply.questions')}</Heading>
        )}
        {askedQuestions(form.questions).map(question => (
          <QuestionField
            key={questionKey(question)}
            question={question}
            value={values.answers[questionKey(question)]}
            error={problem(questionKey(question))}
            onChange={value => setAnswer(questionKey(question), value)}
          />
        ))}
        <Button
          type="submit"
          variant="go"
          icon="publish"
          label={t('apply.send')}
          busy={sent.status === 'sending'}
          busyLabel={t('apply.sending')}
        />
      </form>
    </Page>
  );
}
