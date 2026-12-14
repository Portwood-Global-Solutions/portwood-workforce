import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useI18n, type MessageKey, type MessageParams } from '@/i18n';
import type { WizardAdapters } from './adapters';
import {
  buildSteps,
  REVIEW_STEP_ID,
  applyDefaults,
  draftErrorKey,
  labeledErrorKey,
  mapWizardError,
  pruneInvalidChoices,
  resolveOptions,
  validateStep,
  visibleSteps,
  type StepOptions,
} from './engine';
import type {
  Answers,
  AnswerValue,
  PublishResult,
  ValidationIssue,
  WizardDefinition,
  WizardDraft,
  WizardErrorMapper,
  WizardErrorPhase,
  WizardErrorTarget,
  WizardExit,
  WizardStep,
} from './types';

export type WizardStatus =
  'starting' | 'loading' | 'ready' | 'saving' | 'publishing' | 'published';

export interface UseWizardOptions<A extends Answers> {
  definition: WizardDefinition<A>;
  adapters: WizardAdapters;
  /** Picks up a draft where it stopped. */
  initialDraft?: WizardDraft | null;
  onExit?: (exit: WizardExit) => void;
  /**
   * Plain messages for errors from Publish or Stop, after the definition's own
   * errorKey and before the adapters' one. Unknown errors keep the generic message.
   */
  errorKey?: WizardErrorMapper<A>;
}

export interface WizardController<A extends Answers> {
  status: WizardStatus;
  answers: A;
  /** The steps that apply to the current answers (the review step is not in this list). */
  steps: WizardStep<A>[];
  /** Every step, including any the answers skip. */
  allSteps: WizardStep<A>[];
  /** Index into `steps`; equals steps.length on the review step. */
  currentIndex: number;
  currentStep: WizardStep<A> | null;
  isReview: boolean;
  options: StepOptions;
  issues: ValidationIssue[];
  /** A problem saving or publishing, in plain words. */
  failure: MessageKey | null;
  /** Values for the placeholders in `failure`, if it has any. */
  failureParams?: MessageParams;
  result: PublishResult | null;
  draftId: string | undefined;
  /** Bumps each time a step is shown, so the view knows when to move focus. */
  stepVersion: number;
  /** Bumps each time a check fails, so the view can move focus to the problem. */
  issueVersion: number;
  setAnswer: (name: string, value: AnswerValue) => void;
  next: () => Promise<void>;
  back: () => Promise<void>;
  goTo: (stepId: string) => Promise<void>;
  stop: () => Promise<void>;
}

/** The wizard engine's state: one step at a time, drafts on Stop, Publish at the end. */
export function useWizard<A extends Answers>({
  definition,
  adapters,
  initialDraft,
  onExit,
  errorKey,
}: UseWizardOptions<A>): WizardController<A> {
  const i18n = useI18n();
  const [status, setStatus] = useState<WizardStatus>('starting');
  const [allSteps, setAllSteps] = useState<WizardStep<A>[]>([]);
  const [answers, setAnswers] = useState<A>(
    () => ({ ...(initialDraft?.answers ?? {}) }) as A
  );
  const [currentId, setCurrentId] = useState<string | null>(null);
  const [options, setOptions] = useState<StepOptions>({});
  const [issues, setIssues] = useState<ValidationIssue[]>([]);
  const [failure, setFailureState] = useState<{
    key: MessageKey;
    params?: MessageParams;
  } | null>(null);
  const setFailure = useCallback(
    (key: MessageKey | null, params?: MessageParams) =>
      setFailureState(key ? { key, params } : null),
    []
  );
  const [result, setResult] = useState<PublishResult | null>(null);
  const [draftId, setDraftId] = useState<string | undefined>(
    initialDraft?.draftId
  );
  const [stepVersion, setStepVersion] = useState(0);
  const [issueVersion, setIssueVersion] = useState(0);

  // Ignore slow work (options, defaults) for a step someone already left.
  const sequence = useRef(0);
  const answersRef = useRef(answers);
  useEffect(() => {
    answersRef.current = answers;
  }, [answers]);

  const enterStep = useCallback(
    async (steps: WizardStep<A>[], stepId: string, from: A) => {
      const run = ++sequence.current;
      setIssues([]);
      setFailure(null);
      if (stepId === REVIEW_STEP_ID) {
        setCurrentId(REVIEW_STEP_ID);
        setStatus('ready');
        setStepVersion(v => v + 1);
        return;
      }
      const step = steps.find(s => s.id === stepId);
      if (!step)
        throw new Error(`Wizard ${definition.id} has no step "${stepId}".`);
      setCurrentId(stepId);
      setStatus('loading');
      try {
        const resolved = await resolveOptions(step.fields, from, i18n);
        let next = pruneInvalidChoices(step.fields, from, resolved);
        if (step.defaults)
          next = applyDefaults(
            next,
            await step.defaults({ answers: next, i18n })
          );
        if (run !== sequence.current) return;
        setOptions(resolved);
        setAnswers(next);
      } catch {
        if (run !== sequence.current) return;
        setFailure('common.error.generic');
      }
      setStatus('ready');
      setStepVersion(v => v + 1);
    },
    [definition.id, i18n, setFailure]
  );

  // Start: find the org's required fields, then show the first step (or the draft's step).
  useEffect(() => {
    let active = true;
    const start = async () => {
      let custom: Awaited<
        ReturnType<WizardAdapters['customFields']['getRequiredFields']>
      > = [];
      if (definition.customFields) {
        try {
          custom = await adapters.customFields.getRequiredFields({
            objectApiName: definition.customFields.objectApiName,
            fieldSetName: definition.customFields.fieldSetName,
          });
        } catch {
          custom = [];
        }
      }
      if (!active) return;
      const steps = buildSteps(definition, custom);
      setAllSteps(steps);
      const visible = visibleSteps(steps, answersRef.current);
      const resumeId = initialDraft?.stepId;
      const resumable =
        resumeId &&
        (resumeId === REVIEW_STEP_ID ||
          visible.some(step => step.id === resumeId))
          ? resumeId
          : null;
      const firstId = resumable ?? visible[0]?.id ?? REVIEW_STEP_ID;
      await enterStep(steps, firstId, answersRef.current);
    };
    void start();
    return () => {
      active = false;
    };
    // Start once per wizard; a new definition or draft means a new wizard on screen.
  }, [definition, adapters, initialDraft, enterStep]);

  const steps = useMemo(
    () => visibleSteps(allSteps, answers),
    [allSteps, answers]
  );
  const isReview = currentId === REVIEW_STEP_ID;
  const currentIndex = isReview
    ? steps.length
    : Math.max(
        0,
        steps.findIndex(step => step.id === currentId)
      );
  const currentStep = isReview ? null : (steps[currentIndex] ?? null);

  const setAnswer = useCallback((name: string, value: AnswerValue) => {
    setAnswers(current => ({ ...current, [name]: value }));
    setIssues(current => current.filter(issue => issue.field !== name));
  }, []);

  /**
   * Shows a failed Publish or Stop in plain words: on the step a mapper names
   * (reopened, with the message on its field), else above the buttons. With no
   * mapping, a failed Publish shows the catalog message for the service's label
   * key, or the general one; a failed Stop shows the wizard's own draft message
   * (draftErrorKey), or the general one. Every answer is kept.
   */
  const showError = useCallback(
    async (error: unknown, phase: WizardErrorPhase) => {
      const target: WizardErrorTarget<A> | null = mapWizardError<A>(
        error,
        { phase, answers: answersRef.current },
        [
          definition.errorKey,
          errorKey,
          adapters.errorKey as WizardErrorMapper<A> | undefined,
        ]
      );
      if (!target) {
        setFailure(
          phase === 'publish'
            ? (labeledErrorKey(error) ?? 'common.wizard.publishFailed')
            : draftErrorKey(definition.id)
        );
        setStatus('ready');
        return;
      }
      if (target.forgetDraft) setDraftId(undefined);
      let from = answersRef.current;
      if (target.answers) {
        from = { ...from, ...target.answers };
        answersRef.current = from;
        setAnswers(from);
      }
      const step = visibleSteps(allSteps, from).find(
        s => s.id === target.stepId
      );
      if (!step) {
        setFailure(target.key, target.params);
        setStatus('ready');
        return;
      }
      if (step.id !== currentId) await enterStep(allSteps, step.id, from);
      else setStatus('ready');
      const onField = step.fields.some(field => field.name === target.field);
      setIssues([
        {
          field: onField ? target.field : undefined,
          key: target.key,
          params: target.params,
        },
      ]);
      setIssueVersion(v => v + 1);
    },
    [
      definition.id,
      definition.errorKey,
      errorKey,
      adapters.errorKey,
      allSteps,
      currentId,
      enterStep,
      setFailure,
    ]
  );

  const publish = useCallback(async () => {
    setStatus('publishing');
    setFailure(null);
    try {
      const published = await definition.publish(answersRef.current, {
        draftId,
      });
      if (draftId) {
        await adapters.drafts.deleteDraft(draftId).catch(() => undefined);
      }
      setResult(published);
      setStatus('published');
      setStepVersion(v => v + 1);
    } catch (error: unknown) {
      await showError(error, 'publish');
    }
  }, [adapters.drafts, definition, draftId, setFailure, showError]);

  const next = useCallback(async () => {
    if (status !== 'ready') return;
    if (isReview) {
      await publish();
      return;
    }
    if (!currentStep) return;
    const found = validateStep(currentStep, answers, options, i18n);
    if (found.length > 0) {
      setIssues(found);
      setIssueVersion(v => v + 1);
      return;
    }
    const visible = visibleSteps(allSteps, answers);
    const at = visible.findIndex(step => step.id === currentStep.id);
    const following = visible[at + 1];
    await enterStep(
      allSteps,
      following ? following.id : REVIEW_STEP_ID,
      answers
    );
  }, [
    status,
    isReview,
    publish,
    currentStep,
    answers,
    options,
    i18n,
    allSteps,
    enterStep,
  ]);

  const back = useCallback(async () => {
    if (status !== 'ready') return;
    const previous = steps[currentIndex - 1];
    if (previous) await enterStep(allSteps, previous.id, answers);
  }, [status, steps, currentIndex, enterStep, allSteps, answers]);

  const goTo = useCallback(
    async (stepId: string) => {
      if (status !== 'ready') return;
      await enterStep(allSteps, stepId, answers);
    },
    [status, enterStep, allSteps, answers]
  );

  const stop = useCallback(async () => {
    if (status !== 'ready' && status !== 'loading') return;
    setStatus('saving');
    setFailure(null);
    try {
      const saved = await adapters.drafts.saveDraft({
        draftId,
        wizardId: definition.id,
        stepId: currentId ?? REVIEW_STEP_ID,
        stepNumber: currentIndex + 1,
        title:
          definition.draftTitle?.(answers, i18n) ?? i18n.t(definition.titleKey),
        answers,
      });
      setDraftId(saved.draftId);
      setStatus('ready');
      onExit?.({ reason: 'stopped', draftId: saved.draftId });
    } catch (error: unknown) {
      await showError(error, 'save');
    }
  }, [
    status,
    adapters.drafts,
    draftId,
    definition,
    currentId,
    currentIndex,
    answers,
    i18n,
    onExit,
    setFailure,
    showError,
  ]);

  return {
    status,
    answers,
    steps,
    allSteps,
    currentIndex,
    currentStep,
    isReview,
    options,
    issues,
    failure: failure?.key ?? null,
    failureParams: failure?.params,
    result,
    draftId,
    stepVersion,
    issueVersion,
    setAnswer,
    next,
    back,
    goTo,
    stop,
  };
}
