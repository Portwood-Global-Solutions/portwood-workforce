import {
  useCallback,
  useEffect,
  useRef,
  useState,
  type FormEvent,
} from 'react';
import type { ConsoleClient, PeoplePage } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, CheckboxField, Heading, TextField } from '@/ui';
import {
  describePerson,
  MAX_PEOPLE,
  messageKeyFor,
  MIN_SEARCH_LETTERS,
  pickAll,
  SEARCH_PAGE_SIZE,
  SEARCH_WAIT_MS,
  type PickedPerson,
} from './portalAccess';

interface PeoplePickerProps {
  client: ConsoleClient;
  picked: PickedPerson[];
  onChange: (picked: PickedPerson[]) => void;
  /** An error about the people picked, such as none or too many. */
  error?: string;
}

interface Search {
  text: string;
  pageNumber: number;
}

/**
 * Finds people through People.listPeople as the admin types, a page at a
 * time, and keeps the ones ticked. No Contact Id is ever typed (IDN-010).
 */
export function PeoplePicker({
  client,
  picked,
  onChange,
  error,
}: PeoplePickerProps) {
  const { t, plural } = useI18n();
  const [text, setText] = useState('');
  const [search, setSearch] = useState<Search>();
  const [answer, setAnswer] = useState<PeoplePage>();
  const [busy, setBusy] = useState(false);
  const [searchError, setSearchError] = useState<string>();
  const [tooMany, setTooMany] = useState(false);
  const latest = useRef(0);

  const runSearch = useCallback(
    (wanted: Search) => {
      const ask = ++latest.current;
      setSearch(wanted);
      setBusy(true);
      client.people
        .listPeople({
          query: {
            text: wanted.text,
            pageNumber: wanted.pageNumber,
            pageSize: SEARCH_PAGE_SIZE,
          },
        })
        .then(
          page => {
            if (ask !== latest.current) return;
            setAnswer(page);
            setSearchError(undefined);
          },
          (failure: unknown) => {
            if (ask !== latest.current) return;
            setAnswer(undefined);
            setSearchError(t(messageKeyFor(failure)));
          }
        )
        .finally(() => ask === latest.current && setBusy(false));
    },
    [client, t]
  );

  // Search as the admin types, once they stop for a moment.
  useEffect(() => {
    const wanted = text.trim();
    if (wanted.length < MIN_SEARCH_LETTERS) return undefined;
    const timer = setTimeout(
      () => runSearch({ text: wanted, pageNumber: 1 }),
      SEARCH_WAIT_MS
    );
    return () => clearTimeout(timer);
  }, [text, runSearch]);

  const searchNow = (event: FormEvent) => {
    event.preventDefault();
    const wanted = text.trim();
    if (wanted.length < MIN_SEARCH_LETTERS) {
      setSearchError(t('portalAccess.search.hint'));
      return;
    }
    runSearch({ text: wanted, pageNumber: 1 });
  };

  const change = (next: PickedPerson[]) => {
    const fits = next.length <= MAX_PEOPLE;
    setTooMany(!fits);
    if (fits) onChange(next);
  };

  const isPicked = (contactId: string) =>
    picked.some(person => person.contactId === contactId);

  const toggle = (person: PickedPerson, on: boolean) =>
    change(
      on
        ? [...picked, person]
        : picked.filter(one => one.contactId !== person.contactId)
    );

  const found = answer?.people ?? [];
  const pageNumber = answer?.pageNumber ?? 1;
  const goTo = (page: number) =>
    search && runSearch({ text: search.text, pageNumber: page });

  return (
    <fieldset className="pw-people-picker">
      <legend className="pw-people-picker__legend">
        {t('portalAccess.people.label')}
      </legend>
      <p className="pw-people-picker__hint">{t('portalAccess.people.hint')}</p>
      <form role="search" onSubmit={searchNow}>
        <TextField
          name="peopleSearch"
          label={t('portalAccess.search.label')}
          hint={t('portalAccess.search.hint')}
          error={
            searchError ??
            (tooMany ? t('portalAccess.people.tooMany') : undefined) ??
            error
          }
          maxLength={80}
          autoComplete="off"
          value={text}
          onChange={setText}
        />
      </form>
      <p role="status" className="pw-people-picker__status">
        {busy
          ? t('portalAccess.search.busy')
          : answer && found.length === 0
            ? t('portalAccess.search.none')
            : ''}
      </p>
      {found.length > 0 && (
        <>
          <ul
            className="pw-people-picker__list"
            aria-label={t('portalAccess.search.caption')}
          >
            {found.map(person => (
              <li key={person.contactId}>
                <CheckboxField
                  name={`person-${person.contactId}`}
                  label={person.name}
                  hint={describePerson(person) || undefined}
                  checked={isPicked(person.contactId)}
                  onChange={on =>
                    toggle(
                      { contactId: person.contactId, name: person.name },
                      on
                    )
                  }
                />
              </li>
            ))}
          </ul>
          <nav
            className="pw-people-picker__pager"
            aria-label={t('portalAccess.search.caption')}
          >
            <Button
              icon="back"
              label={t('portalAccess.search.previous')}
              disabled={busy || pageNumber <= 1}
              onClick={() => goTo(pageNumber - 1)}
            />
            <span>{t('portalAccess.search.page', { page: pageNumber })}</span>
            <Button
              icon="next"
              iconPosition="end"
              label={t('portalAccess.search.next')}
              disabled={busy || !answer?.hasMore}
              onClick={() => goTo(pageNumber + 1)}
            />
            <Button
              icon="add"
              label={t('portalAccess.search.pickPage')}
              onClick={() => change(pickAll(picked, found))}
            />
          </nav>
        </>
      )}
      <Heading level={2} className="pw-people-picker__picked-title">
        {plural('portalAccess.picked.title', picked.length)}
      </Heading>
      {picked.length === 0 ? (
        <p>{t('portalAccess.picked.none')}</p>
      ) : (
        <ul className="pw-people-picker__picked">
          {picked.map(person => {
            const name =
              person.name ??
              t('portalAccess.picked.fromRecord', { id: person.contactId });
            return (
              <li key={person.contactId}>
                <span>{name}</span>
                <Button
                  icon="close"
                  label={t('portalAccess.picked.remove', { name })}
                  onClick={() => toggle(person, false)}
                />
              </li>
            );
          })}
        </ul>
      )}
    </fieldset>
  );
}
