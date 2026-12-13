import { useState, type FormEvent } from 'react';
import type {
  ConsoleClient,
  PersonSummary,
  RecordResult,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Dialog, Notice, TextField } from '@/ui';
import {
  errorKey,
  MAX_PICKED,
  TOO_MANY_KEY,
  VALIDATION_KEY,
} from './courseRoster';

export interface EnrollDialogProps {
  client: ConsoleClient;
  courseId: string;
  open: boolean;
  onClose: () => void;
  onEnrolled: (results: RecordResult[]) => void;
}

const FORM_ID = 'pw-course-enroll';

/** Enroll people: find them by name (People.listPeople), pick, and enroll. */
export function EnrollDialog({
  client,
  courseId,
  open,
  onClose,
  onEnrolled,
}: EnrollDialogProps) {
  const { t, plural } = useI18n();
  const [text, setText] = useState('');
  const [found, setFound] = useState<PersonSummary[] | null>(null);
  const [picked, setPicked] = useState<Map<string, PersonSummary>>(new Map());
  const [searchError, setSearchError] = useState<string | undefined>();
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [busy, setBusy] = useState(false);

  const reset = () => {
    setText('');
    setFound(null);
    setPicked(new Map());
    setSearchError(undefined);
    setFailure(null);
  };

  const close = (keepOpen: boolean) => {
    if (keepOpen || busy) return;
    reset();
    onClose();
  };

  const search = async (event: FormEvent) => {
    event.preventDefault();
    const words = text.trim();
    if (words.length < 2) {
      setSearchError(t(VALIDATION_KEY));
      return;
    }
    setSearchError(undefined);
    setFailure(null);
    try {
      const page = await client.people.listPeople({
        query: { text: words, pageSize: 25 },
      });
      setFound(page.people);
    } catch (error: unknown) {
      setFailure(errorKey(error));
    }
  };

  const toggle = (person: PersonSummary, on: boolean) =>
    setPicked(now => {
      const next = new Map(now);
      if (on) next.set(person.contactId, person);
      else next.delete(person.contactId);
      return next;
    });

  const enroll = async () => {
    if (picked.size > MAX_PICKED) {
      setFailure(TOO_MANY_KEY);
      return;
    }
    setBusy(true);
    setFailure(null);
    try {
      const results = await client.training.enrollInCourse({
        courseId,
        contactIds: [...picked.keys()],
      });
      reset();
      onEnrolled(results);
    } catch (error: unknown) {
      setFailure(errorKey(error));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open={open}
      onOpenChange={close}
      title={t('courses.enroll.title')}
      description={t('courses.enroll.hint')}
      actions={
        <Button
          variant="go"
          icon="invite"
          label={t('courses.enroll.go')}
          busy={busy}
          busyLabel={t('courses.roster.working')}
          disabled={picked.size === 0}
          onClick={() => void enroll()}
        />
      }
    >
      <div className="pw-course-roster__dialog">
        {failure && (
          <Notice tone="danger" role="alert">
            {t(failure)}
          </Notice>
        )}
        <form
          id={FORM_ID}
          className="pw-course-roster__search"
          noValidate
          onSubmit={event => void search(event)}
        >
          <TextField
            name="search"
            label={t('courses.enroll.search')}
            hint={t('courses.enroll.searchHint')}
            value={text}
            maxLength={80}
            onChange={setText}
            error={searchError}
          />
          <Button
            type="submit"
            icon="people"
            label={t('courses.enroll.find')}
          />
        </form>
        {found && found.length === 0 && (
          <p role="status">{t('courses.enroll.noneFound')}</p>
        )}
        {found && found.length > 0 && (
          <fieldset className="pw-course-roster__found">
            <legend>{t('courses.enroll.found')}</legend>
            {found.map(person => (
              <label
                key={person.contactId}
                className="pw-course-roster__person"
              >
                <input
                  type="checkbox"
                  className="pw-checkbox__input"
                  checked={picked.has(person.contactId)}
                  onChange={event => toggle(person, event.target.checked)}
                />
                {t('courses.enroll.pickPerson', { name: person.name })}
              </label>
            ))}
          </fieldset>
        )}
        <p role="status">{plural('courses.enroll.picked', picked.size)}</p>
      </div>
    </Dialog>
  );
}
