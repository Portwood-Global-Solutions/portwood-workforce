import {
  useContext,
  useEffect,
  useId,
  useMemo,
  useRef,
  type FormEvent,
  type ReactNode,
} from 'react';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Card,
  HelpLink,
  Icon,
  LinkButton,
  Notice,
  Steps,
} from '@/ui';
import { WizardAdaptersContext, type WizardAdapters } from './adapters';
import { customFieldSentences, REVIEW_STEP_ID } from './engine';
import { useWizard, type WizardController } from './useWizard';
import { WizardField } from './WizardField';
import type {
  Answers,
  StepContentContext,
  WizardDefinition,
  WizardDraft,
  WizardErrorMapper,
  WizardExit,
} from './types';

export interface WizardProps<A extends Answers> {
  definition: WizardDefinition<A>;
  /** Defaults to the adapters the app put in context. */
  adapters?: WizardAdapters;
  initialDraft?: WizardDraft | null;
  /** Called after Stop saves a draft; the page usually goes back to Home. */
  onExit?: (exit: WizardExit) => void;
  /** Plain messages for Publish and Stop errors this page knows (see useWizard). */
  errorKey?: WizardErrorMapper<A>;
}

/**
 * The shared wizard: one question per step, a blue button to go, a red Stop
 * button that saves a draft, Back as a plain link, and a review before Publish.
 */
export function Wizard<A extends Answers>({
  definition,
  adapters,
  initialDraft,
  onExit,
  errorKey,
}: WizardProps<A>) {
  const fromContext = useContext(WizardAdaptersContext);
  const resolved = adapters ?? fromContext;
  if (!resolved)
    throw new Error(
      'Wizard needs adapters, as a prop or from WizardAdaptersContext.'
    );
  const wizard = useWizard({
    definition,
    adapters: resolved,
    initialDraft,
    onExit,
    errorKey,
  });
  return (
    <div className="pw-wizard" data-pw-wizard={definition.id}>
      <WizardProgress wizard={wizard} />
      {wizard.status === 'published' ? (
        <WizardDone wizard={wizard} definition={definition} />
      ) : (
        <WizardStepForm wizard={wizard} definition={definition} />
      )}
    </div>
  );
}

function WizardProgress<A extends Answers>({
  wizard,
}: {
  wizard: WizardController<A>;
}) {
  const { t } = useI18n();
  if (wizard.status === 'starting' || wizard.status === 'published')
    return null;
  const items = [
    ...wizard.steps.map(step => ({ id: step.id, label: t(step.nameKey) })),
    { id: REVIEW_STEP_ID, label: t('common.wizard.review.name') },
  ];
  return (
    <Steps
      steps={items}
      currentIndex={wizard.currentIndex}
      className="pw-wizard__steps"
    />
  );
}

function WizardStepForm<A extends Answers>({
  wizard,
  definition,
}: {
  wizard: WizardController<A>;
  definition: WizardDefinition<A>;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const ids = useId();
  const headingRef = useRef<HTMLHeadingElement>(null);
  const formRef = useRef<HTMLFormElement>(null);
  const alertsRef = useRef<HTMLDivElement>(null);
  const { status, currentStep, isReview, issues, failure } = wizard;

  // Each new step: focus its question, so a screen reader reads it first.
  useEffect(() => {
    if (wizard.stepVersion > 0) headingRef.current?.focus();
  }, [wizard.stepVersion]);

  // A failed check: focus the first field with a problem (its error is read with
  // it). Only when a new check fails, not while someone fixes the answers.
  const handledIssues = useRef(0);
  useEffect(() => {
    if (wizard.issueVersion === handledIssues.current) return;
    handledIssues.current = wizard.issueVersion;
    const first = wizard.issues.find(issue => issue.field)?.field;
    // A field's problem is read with the field; a problem with the whole step
    // is read from the message itself.
    const target =
      (first ? fieldElement(formRef.current, first) : null) ??
      alertsRef.current ??
      headingRef.current;
    target?.focus();
  }, [wizard.issueVersion, wizard.issues]);

  const sentences = useMemo(() => {
    if (!isReview) return [];
    return [
      ...definition.review.sentences(wizard.answers, i18n),
      ...customFieldSentences(wizard.allSteps, wizard.answers, i18n),
    ];
  }, [isReview, definition.review, wizard.answers, wizard.allSteps, i18n]);

  if (status === 'starting') {
    return (
      <p className="pw-wizard__status" role="status">
        <Icon name="loading" />
        {t('common.wizard.loading')}
      </p>
    );
  }

  const questionKey = isReview
    ? 'common.wizard.review.question'
    : (currentStep?.questionKey ?? currentStep?.nameKey);
  const hintKey = isReview ? 'common.wizard.review.hint' : currentStep?.hintKey;
  const helpSlug = isReview
    ? definition.review.helpSlug
    : currentStep?.helpSlug;
  const helpStep = isReview
    ? definition.review.helpStep
    : currentStep?.helpStep;
  const headingId = `${ids}-question`;
  const hintId = `${ids}-hint`;
  const stopHintId = `${ids}-stop`;
  const fieldIssues = new Map(
    issues.filter(i => i.field).map(i => [i.field as string, i])
  );
  const stepIssues = issues.filter(i => !i.field);

  const onSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    void wizard.next();
  };

  return (
    <form
      ref={formRef}
      className="pw-wizard__card"
      noValidate
      onSubmit={onSubmit}
      aria-labelledby={headingId}
      aria-describedby={hintKey ? hintId : undefined}
      data-pw-wizard-step={isReview ? REVIEW_STEP_ID : currentStep?.id}
      data-pw-state={status}
    >
      <h2
        id={headingId}
        ref={headingRef}
        tabIndex={-1}
        className="pw-wizard__question"
        data-pw-step-heading=""
      >
        {questionKey ? t(questionKey) : null}
      </h2>
      {hintKey && (
        <p id={hintId} className="pw-wizard__hint">
          {t(hintKey)}
        </p>
      )}

      <div
        ref={alertsRef}
        role="alert"
        tabIndex={-1}
        className="pw-wizard__alerts"
      >
        {issues.length > 0 && (
          <Notice
            tone="danger"
            title={i18n.plural('common.wizard.errors.summary', issues.length)}
          >
            {stepIssues.length > 0 && (
              <ul className="pw-wizard__issues">
                {stepIssues.map(issue => (
                  <li key={issue.key}>{t(issue.key, issue.params)}</li>
                ))}
              </ul>
            )}
          </Notice>
        )}
        {failure && (
          <Notice tone="danger" title={t(failure, wizard.failureParams)} />
        )}
      </div>

      {status === 'loading' && (
        <p className="pw-wizard__status" role="status">
          <Icon name="loading" />
          {t('common.wizard.loading')}
        </p>
      )}

      {!isReview && currentStep && status !== 'loading' && (
        <div className="pw-wizard__fields">
          {currentStep.content && (
            <StepContent
              key={currentStep.id}
              render={currentStep.content}
              context={{
                answers: wizard.answers,
                setAnswer: wizard.setAnswer,
                issues,
                i18n,
              }}
            />
          )}
          {currentStep.fields.map(field => {
            const issue = fieldIssues.get(field.name);
            return (
              <WizardField
                key={field.name}
                field={field}
                value={wizard.answers[field.name]}
                answers={wizard.answers}
                options={wizard.options[field.name]}
                error={issue ? t(issue.key, issue.params) : undefined}
                onChange={value => wizard.setAnswer(field.name, value)}
              />
            );
          })}
        </div>
      )}

      {isReview && (
        <div className="pw-wizard__review">
          <ul className="pw-review">
            {sentences.map((sentence, index) => {
              const sentenceId = `${ids}-sentence-${index}`;
              return (
                <li key={sentenceId} className="pw-review__item">
                  <Icon name="check" size="sm" />
                  <span id={sentenceId} className="pw-review__text">
                    {i18n.message(sentence)}
                  </span>
                  {sentence.stepId && (
                    <LinkButton
                      icon="draft"
                      label={t('common.action.change')}
                      aria-describedby={sentenceId}
                      onClick={() =>
                        sentence.stepId && void wizard.goTo(sentence.stepId)
                      }
                    />
                  )}
                </li>
              );
            })}
          </ul>
          {definition.review.preview && (
            <Card
              title={t('common.wizard.review.preview')}
              level={3}
              className="pw-wizard__preview"
            >
              {definition.review.preview(wizard.answers, i18n)}
            </Card>
          )}
        </div>
      )}

      {helpSlug && (
        <p className="pw-wizard__help">
          <HelpLink slug={helpSlug} step={helpStep} />
        </p>
      )}

      <div className="pw-wizard__actions">
        <div className="pw-wizard__back">
          {wizard.currentIndex > 0 && (
            <LinkButton
              icon="back"
              label={t('common.action.back')}
              action="back"
              onClick={() => void wizard.back()}
            />
          )}
        </div>
        <div className="pw-wizard__main-actions">
          <Button
            variant="stop"
            icon="stop"
            label={t('common.action.stop')}
            busy={status === 'saving'}
            busyLabel={t('common.wizard.saving')}
            aria-describedby={stopHintId}
            onClick={() => void wizard.stop()}
          />
          <Button
            variant="go"
            type="submit"
            icon={isReview ? 'publish' : 'next'}
            iconPosition="end"
            label={
              isReview ? t('common.action.publish') : t('common.action.next')
            }
            busy={status === 'publishing' || status === 'loading'}
            busyLabel={
              status === 'publishing'
                ? t('common.wizard.publishing')
                : undefined
            }
          />
        </div>
      </div>
      <p id={stopHintId} className="pw-wizard__stop-hint">
        {t('common.wizard.stopHint')}
      </p>
    </form>
  );
}

/** A step's own content, as its own component so it may use hooks; keyed by step. */
function StepContent<A extends Answers>({
  render,
  context,
}: {
  render: (context: StepContentContext<A>) => ReactNode;
  context: StepContentContext<A>;
}) {
  return (
    <div className="pw-wizard__content" data-pw-step-content="">
      {render(context)}
    </div>
  );
}

function WizardDone<A extends Answers>({
  wizard,
  definition,
}: {
  wizard: WizardController<A>;
  definition: WizardDefinition<A>;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const ids = useId();
  const headingRef = useRef<HTMLHeadingElement>(null);
  const result = wizard.result;

  useEffect(() => {
    headingRef.current?.focus();
  }, []);

  if (!result) return null;
  const next = definition.whatsNext?.(result, wizard.answers) ?? [];
  return (
    <section
      className="pw-wizard__card pw-wizard__done"
      aria-labelledby={`${ids}-done`}
      data-pw-wizard-done=""
    >
      <h2
        id={`${ids}-done`}
        ref={headingRef}
        tabIndex={-1}
        className="pw-wizard__question"
      >
        <Icon name="celebrate" size="lg" />
        {t('common.wizard.published')}
      </h2>
      <p className="pw-wizard__hint">{i18n.message(result.message)}</p>
      {next.length > 0 && (
        <>
          <h3 className="pw-wizard__next-title">
            {t('common.wizard.whatsNext')}
          </h3>
          <div className="pw-wizard__next">
            {next.map(action =>
              action.to ? (
                <ButtonLink
                  key={action.id}
                  variant="go"
                  to={action.to}
                  icon={action.icon}
                  label={t(action.labelKey)}
                />
              ) : (
                <Button
                  key={action.id}
                  variant="go"
                  icon={action.icon}
                  label={t(action.labelKey)}
                  onClick={action.onSelect}
                />
              )
            )}
          </div>
        </>
      )}
      <p className="pw-wizard__home">
        <ButtonLink to="/" icon="home" label={t('common.action.goHome')} />
      </p>
    </section>
  );
}

/** The control for a field name; for a radio group, the chosen choice or the first one. */
function fieldElement(
  form: HTMLFormElement | null,
  name: string
): HTMLElement | null {
  const found = form?.elements.namedItem(name);
  if (found instanceof RadioNodeList) {
    const radios = Array.from(found).filter(
      (node): node is HTMLInputElement => node instanceof HTMLInputElement
    );
    return radios.find(radio => radio.checked) ?? radios[0] ?? null;
  }
  return found instanceof HTMLElement ? found : null;
}
