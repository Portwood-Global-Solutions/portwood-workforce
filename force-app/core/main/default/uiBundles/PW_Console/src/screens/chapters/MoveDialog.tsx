import { useEffect, useState, type FormEvent } from 'react';
import type {
  ChapterView,
  ConsoleClient,
  PersonSummary,
  ProgramView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { Button, CheckboxField, Dialog, Notice, TextField } from '@/ui';
import { chaptersErrorKey } from './chapterWizard';

const PEOPLE_PAGE_SIZE = 25;

interface Outcome {
  moved: number;
  failures: { name: string; reason: MessageKey }[];
}

/**
 * Move programs or people into one chapter through Chapters.assignToChapter.
 * The service then shares them with the chapter's group, so the new chapter
 * lead sees them and the old one no longer does.
 */
export function MoveDialog({
  client,
  chapter,
  onClose,
  onMoved,
}: {
  client: ConsoleClient;
  chapter: ChapterView;
  onClose: () => void;
  onMoved: () => void;
}) {
  const { t, plural } = useI18n();
  const [programs, setPrograms] = useState<ProgramView[] | null>(null);
  const [people, setPeople] = useState<PersonSummary[] | null>(null);
  const [names, setNames] = useState<Record<string, string>>({});
  const [picked, setPicked] = useState<string[]>([]);
  const [text, setText] = useState('');
  const [searchError, setSearchError] = useState('');
  const [busy, setBusy] = useState(false);
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  const [failed, setFailed] = useState<MessageKey | null>(null);

  useEffect(() => {
    let active = true;
    client.shiftGeneration.listPrograms({}).then(
      found => {
        if (!active) return;
        setPrograms(found.filter(p => p.status !== 'Closed'));
        setNames(n => ({
          ...n,
          ...Object.fromEntries(found.map(p => [p.programId, p.name])),
        }));
      },
      error => active && setFailed(chaptersErrorKey(error))
    );
    return () => {
      active = false;
    };
  }, [client]);

  const toggle = (id: string, on: boolean) =>
    setPicked(ids => (on ? [...ids, id] : ids.filter(x => x !== id)));

  const search = async (event: FormEvent) => {
    event.preventDefault();
    if (text.trim().length < 2) {
      setSearchError(t('chapters.move.tooShort'));
      return;
    }
    setSearchError('');
    try {
      const page = await client.people.listPeople({
        query: { text: text.trim(), pageSize: PEOPLE_PAGE_SIZE },
      });
      setPeople(page.people);
      setNames(n => ({
        ...n,
        ...Object.fromEntries(page.people.map(p => [p.contactId, p.name])),
      }));
    } catch (error) {
      setFailed(chaptersErrorKey(error));
    }
  };

  const move = async () => {
    setBusy(true);
    setFailed(null);
    setOutcome(null);
    try {
      const results = await client.chapters.assignToChapter({
        request: { chapterId: chapter.chapterId, recordIds: picked },
      });
      const failures = results.flatMap(r =>
        r.success
          ? []
          : [
              {
                name: names[r.recordId ?? ''] ?? '',
                reason:
                  (r.errorKey && keyByCustomLabel[r.errorKey]) ||
                  'common.error.generic',
              },
            ]
      );
      setOutcome({ moved: results.length - failures.length, failures });
      setPicked([]);
      onMoved();
    } catch (error) {
      setFailed(chaptersErrorKey(error));
    } finally {
      setBusy(false);
    }
  };

  const box = (id: string, name: string, now?: string | null) => (
    <CheckboxField
      key={id}
      name={`move.${id}`}
      label={name}
      hint={now ? t('chapters.move.nowIn', { chapter: now }) : undefined}
      checked={picked.includes(id)}
      onChange={on => toggle(id, on)}
    />
  );

  return (
    <Dialog
      open
      onOpenChange={open => !open && onClose()}
      title={t('chapters.move.title', { name: chapter.name })}
      description={t('chapters.move.description')}
      actions={
        <Button
          variant="go"
          icon="next"
          label={t('chapters.move.go')}
          busy={busy}
          busyLabel={t('chapters.move.busy')}
          disabled={picked.length === 0}
          onClick={move}
        />
      }
    >
      <div className="pw-chapters-move">
        {failed && <Notice tone="danger" role="alert" title={t(failed)} />}
        {outcome && (
          <Notice
            tone={outcome.failures.length ? 'warning' : 'success'}
            role="status"
            title={plural('chapters.move.done', outcome.moved, {
              name: chapter.name,
            })}
          >
            {outcome.failures.length > 0 && (
              <>
                <p>{plural('chapters.move.failed', outcome.failures.length)}</p>
                <ul>
                  {outcome.failures.map((f, i) => (
                    <li key={i}>
                      {t('chapters.move.failedItem', {
                        name: f.name,
                        reason: t(f.reason),
                      })}
                    </li>
                  ))}
                </ul>
              </>
            )}
          </Notice>
        )}
        <fieldset className="pw-chapters-move__group">
          <legend>{t('chapters.move.programs')}</legend>
          {programs?.length === 0 && <p>{t('chapters.move.noPrograms')}</p>}
          {programs?.map(p => box(p.programId, p.name))}
        </fieldset>
        <fieldset className="pw-chapters-move__group">
          <legend>{t('chapters.move.people')}</legend>
          <form className="pw-chapters-move__search" onSubmit={search}>
            <TextField
              name="peopleSearch"
              label={t('chapters.move.search')}
              value={text}
              error={searchError || undefined}
              maxLength={80}
              onChange={setText}
            />
            <Button
              type="submit"
              icon="people"
              label={t('chapters.move.find')}
            />
          </form>
          {people?.length === 0 && (
            <p role="status">{t('chapters.move.noPeople')}</p>
          )}
          {people?.map(p => box(p.contactId, p.name, p.chapterName))}
        </fieldset>
        <p role="status">{plural('chapters.move.picked', picked.length)}</p>
      </div>
    </Dialog>
  );
}
