import { useState } from 'react';
import type {
  ConsoleClient,
  CourseEnrollmentView,
  RecordResult,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  DateField,
  Dialog,
  Notice,
  NumberField,
  RadioCards,
} from '@/ui';
import {
  errorKey,
  today,
  toResults,
  VALIDATION_KEY,
  type ResultAnswer,
} from './courseRoster';

export interface ResultsDialogProps {
  client: ConsoleClient;
  /** The picked people; the box is open while this is not empty. */
  people: CourseEnrollmentView[];
  onClose: () => void;
  onSaved: (results: RecordResult[]) => void;
}

const PASSED = 'passed';
const FAILED = 'failed';

/** Record results: passed or not, a score, and the day of the class, for the picked people. */
export function ResultsDialog({
  client,
  people,
  onClose,
  onSaved,
}: ResultsDialogProps) {
  const { t } = useI18n();
  const [date, setDate] = useState(today());
  const [answers, setAnswers] = useState<Map<string, ResultAnswer>>(new Map());
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [busy, setBusy] = useState(false);

  const answerOf = (id: string): ResultAnswer =>
    answers.get(id) ?? { passed: true, score: '' };
  const change = (id: string, patch: Partial<ResultAnswer>) =>
    setAnswers(now => new Map(now).set(id, { ...answerOf(id), ...patch }));

  const close = (keepOpen: boolean) => {
    if (keepOpen || busy) return;
    setAnswers(new Map());
    setFailure(null);
    onClose();
  };

  const save = async () => {
    const all = new Map(
      people.map(person => [person.enrollmentId, answerOf(person.enrollmentId)])
    );
    const results = toResults(all, date);
    if (!results) {
      setFailure(VALIDATION_KEY);
      return;
    }
    setBusy(true);
    setFailure(null);
    try {
      const saved = await client.training.recordCourseResults({ results });
      setAnswers(new Map());
      onSaved(saved);
    } catch (error: unknown) {
      setFailure(errorKey(error));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open={people.length > 0}
      onOpenChange={close}
      title={t('courses.results.title')}
      description={t('courses.results.hint')}
      actions={
        <Button
          variant="go"
          icon="check"
          label={t('courses.results.save')}
          busy={busy}
          busyLabel={t('courses.roster.working')}
          onClick={() => void save()}
        />
      }
    >
      <div className="pw-course-roster__dialog">
        {failure && (
          <Notice tone="danger" role="alert">
            {t(failure)}
          </Notice>
        )}
        <DateField
          name="completedOn"
          label={t('courses.results.date')}
          required
          value={date}
          onChange={setDate}
        />
        {people.map(person => {
          const answer = answerOf(person.enrollmentId);
          const words = { name: person.name };
          return (
            <div key={person.enrollmentId} className="pw-course-roster__result">
              <RadioCards
                name={`result-${person.enrollmentId}`}
                label={t('courses.results.result', words)}
                value={answer.passed ? PASSED : FAILED}
                onChange={value =>
                  change(person.enrollmentId, { passed: value === PASSED })
                }
                options={[
                  { value: PASSED, label: t('courses.results.passed') },
                  { value: FAILED, label: t('courses.results.failed') },
                ]}
              />
              <NumberField
                name={`score-${person.enrollmentId}`}
                label={t('courses.results.score', words)}
                value={answer.score}
                onChange={score => change(person.enrollmentId, { score })}
              />
            </div>
          );
        })}
      </div>
    </Dialog>
  );
}
