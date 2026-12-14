import { useEffect, useRef, useState } from 'react';
import type {
  MyCourse,
  PortalClient,
  PortalQuizQuestion,
  QuizResult,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Heading, LinkButton, Notice, RadioCards } from '@/ui';
import { ANSWERS_MISSING_KEY, errorKey } from './myTraining';

export interface QuizPanelProps {
  client: PortalClient;
  course: MyCourse;
  /** Back to the course list; true when a quiz was sent, so the lists reload. */
  onBack: (sent: boolean) => void;
}

type Quiz =
  | { state: 'loading' }
  | { state: 'ready'; questions: PortalQuizQuestion[] }
  | { state: 'failed'; key: MessageKey };

/** One course's quiz: the questions without answers, Send, and the result. */
export function QuizPanel({ client, course, onBack }: QuizPanelProps) {
  const { t, formatDate } = useI18n();
  const [quiz, setQuiz] = useState<Quiz>({ state: 'loading' });
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [missing, setMissing] = useState(false);
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [result, setResult] = useState<QuizResult | null>(null);
  const [busy, setBusy] = useState(false);
  const [round, setRound] = useState(0);
  const [sent, setSent] = useState(false);
  const heading = useRef<HTMLHeadingElement>(null);

  useEffect(() => {
    let live = true;
    client.training.getQuiz({ enrollmentId: course.enrollmentId }).then(
      questions => live && setQuiz({ state: 'ready', questions }),
      (error: unknown) =>
        live && setQuiz({ state: 'failed', key: errorKey(error) })
    );
    return () => {
      live = false;
    };
  }, [client, course.enrollmentId, round]);

  useEffect(() => heading.current?.focus(), [round, result]);

  const tryAgain = () => {
    setAnswers({});
    setMissing(false);
    setFailure(null);
    setResult(null);
    setQuiz({ state: 'loading' });
    setRound(n => n + 1);
  };

  const send = async (questions: PortalQuizQuestion[]) => {
    const unanswered = questions.some(q => !answers[q.questionId]);
    setMissing(unanswered);
    setFailure(unanswered ? ANSWERS_MISSING_KEY : null);
    if (unanswered) return;
    setBusy(true);
    try {
      const answer = await client.training.submitQuiz({
        submission: {
          enrollmentId: course.enrollmentId,
          questionIds: questions.map(q => q.questionId),
          answerIndexes: questions.map(q => Number(answers[q.questionId])),
        },
      });
      setSent(true);
      setResult(answer);
    } catch (error: unknown) {
      setFailure(errorKey(error));
    } finally {
      setBusy(false);
    }
  };

  const back = (
    <LinkButton
      icon="back"
      label={t('myTraining.quiz.back')}
      onClick={() => onBack(sent)}
    />
  );

  let body;
  if (result) {
    body = result.passed ? (
      <Notice tone="success" role="status">
        {t('myTraining.quiz.passed', { score: result.score })}{' '}
        {result.expiresOn &&
          t('myTraining.quiz.passedUntil', {
            date: formatDate(result.expiresOn),
          })}
      </Notice>
    ) : (
      <>
        <Notice tone="warning" role="status">
          {t('myTraining.quiz.failed', { score: result.score })}
        </Notice>
        <Button
          variant="go"
          icon="retry"
          label={t('myTraining.quiz.tryAgain')}
          onClick={tryAgain}
        />
      </>
    );
  } else if (quiz.state === 'loading') {
    body = (
      <Notice tone="info" role="status">
        {t('myTraining.loading')}
      </Notice>
    );
  } else if (quiz.state === 'failed') {
    body = (
      <Notice tone="danger" role="alert">
        {t(quiz.key)}
      </Notice>
    );
  } else {
    const questions = quiz.questions;
    body = (
      <form
        className="pw-my-training__quiz"
        noValidate
        onSubmit={event => {
          event.preventDefault();
          void send(questions);
        }}
      >
        <p>{t('myTraining.quiz.hint')}</p>
        {failure && (
          <Notice tone="danger" role="alert">
            {t(failure)}
          </Notice>
        )}
        {questions.map((question, index) => (
          <RadioCards
            key={question.questionId}
            name={`answer-${question.questionId}`}
            label={t('myTraining.quiz.question', {
              number: index + 1,
              prompt: question.prompt,
            })}
            required
            value={answers[question.questionId] ?? ''}
            onChange={value =>
              setAnswers(now => ({ ...now, [question.questionId]: value }))
            }
            options={question.options.map((option, at) => ({
              value: String(at),
              label: option,
            }))}
            error={
              missing && !answers[question.questionId]
                ? t(ANSWERS_MISSING_KEY)
                : undefined
            }
          />
        ))}
        <Button
          type="submit"
          variant="go"
          icon="publish"
          label={t('myTraining.quiz.send')}
          busy={busy}
          busyLabel={t('myTraining.quiz.sending')}
        />
      </form>
    );
  }

  return (
    <section className="pw-my-training__section" aria-labelledby="pw-quiz">
      <Heading level={2} id="pw-quiz" ref={heading} tabIndex={-1}>
        {t('myTraining.quiz.title', { name: course.name })}
      </Heading>
      {body}
      {back}
    </section>
  );
}
