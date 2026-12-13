import { useEffect, useMemo, useState } from 'react';
import { useSearchParams } from 'react-router';
import type {
  ConsoleClient,
  IdentityMode,
  RecordResult,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  Notice,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type StatusTone,
  type TableColumn,
} from '@/ui';
import {
  labelKeyOf,
  messageKeyFor,
  peopleFromLink,
  PORTAL_ACCESS_HELP,
  RESULTS_PAGE_SIZE,
  sortResults,
  type PickedPerson,
} from './portalAccess';
import { PeoplePicker } from './PeoplePicker';
import './portalAccess.css';

type Busy = 'end' | 'create' | null;

interface Message {
  tone: StatusTone;
  text: string;
}

/**
 * Portal access (#/portal-access): end every portal session for the people
 * picked, and in large org mode make their portal users. People are found by
 * name or email (IDN-010); a record page can send them with ?contact=<id>.
 */
export function PortalAccessScreen({ client }: { client: ConsoleClient }) {
  const { t, plural } = useI18n();
  usePageHelp(PORTAL_ACCESS_HELP);
  const [params] = useSearchParams();
  const [people, setPeople] = useState<PickedPerson[]>(() =>
    peopleFromLink(params.getAll('contact'))
  );
  const [peopleError, setPeopleError] = useState<string>();
  const [message, setMessage] = useState<Message>();
  const [busy, setBusy] = useState<Busy>(null);
  const [results, setResults] = useState<RecordResult[]>();
  const [page, setPage] = useState(0);
  const [mode, setMode] = useState<IdentityMode>();

  useEffect(() => {
    let active = true;
    // The button hides only when the org is known to be in small org mode;
    // the service refuses anyway, and the screen shows why.
    client.setup.getSettings().then(
      settings => active && setMode(settings.identityMode),
      () => undefined
    );
    return () => {
      active = false;
    };
  }, [client]);

  const names = useMemo(
    () =>
      new Map(
        people.flatMap(person =>
          person.name ? [[person.contactId, person.name] as const] : []
        )
      ),
    [people]
  );

  const pickPeople = (next: PickedPerson[]) => {
    setPeople(next);
    setPeopleError(undefined);
  };

  const checkedPeople = (): string[] | undefined => {
    if (people.length === 0) {
      setPeopleError(t('portalAccess.people.blank'));
      return undefined;
    }
    setPeopleError(undefined);
    return people.map(person => person.contactId);
  };

  const showFailure = (error: unknown) => {
    const text = t(messageKeyFor(error));
    if (labelKeyOf(error) === 'PW_Error_Too_Many') {
      setPeopleError(text);
    } else {
      setMessage({ tone: 'danger', text });
    }
  };

  const endSessions = async () => {
    setMessage(undefined);
    const contactIds = checkedPeople();
    if (!contactIds) return;
    setBusy('end');
    try {
      const ended = await client.portalIdentity.revokeSessions({ contactIds });
      setMessage({
        tone: 'success',
        text: plural('portalAccess.end.done', ended),
      });
    } catch (error) {
      showFailure(error);
    } finally {
      setBusy(null);
    }
  };

  const createUsers = async () => {
    setMessage(undefined);
    const contactIds = checkedPeople();
    if (!contactIds) return;
    setBusy('create');
    try {
      const made = await client.portalIdentity.createPortalUsers({
        contactIds,
      });
      setResults(sortResults(made, names));
      setPage(0);
    } catch (error) {
      showFailure(error);
    } finally {
      setBusy(null);
    }
  };

  const rows = results ?? [];
  const pages = Math.max(1, Math.ceil(rows.length / RESULTS_PAGE_SIZE));
  const shown = rows.slice(
    page * RESULTS_PAGE_SIZE,
    (page + 1) * RESULTS_PAGE_SIZE
  );
  const madeCount = rows.filter(row => row.success).length;
  const columns: TableColumn<RecordResult>[] = [
    {
      id: 'person',
      header: t('portalAccess.results.person'),
      cell: row => names.get(row.recordId ?? '') ?? row.recordId ?? '',
      rowHeader: true,
    },
    {
      id: 'outcome',
      header: t('portalAccess.results.outcome'),
      cell: row =>
        row.success ? (
          <StatusBadge tone="success" label={t('portalAccess.results.made')} />
        ) : (
          <StatusBadge
            tone="danger"
            label={t('portalAccess.results.notMade')}
          />
        ),
    },
    {
      id: 'message',
      header: t('portalAccess.results.message'),
      cell: row =>
        row.success
          ? t('portalAccess.results.ready')
          : t(messageKeyFor(row.errorKey ?? '')),
    },
  ];

  return (
    <Page
      title={t('portalAccess.title')}
      intro={t('portalAccess.intro')}
      width="measure"
    >
      <div className="pw-portal-access">
        <PeoplePicker
          client={client}
          picked={people}
          onChange={pickPeople}
          error={peopleError}
        />
        <div className="pw-portal-access__actions">
          <Button
            icon="close"
            label={t('portalAccess.end.button')}
            busy={busy === 'end'}
            busyLabel={t('portalAccess.end.busy')}
            disabled={busy !== null}
            onClick={endSessions}
          />
          {mode !== 'Small' && (
            <Button
              variant="go"
              icon="invite"
              label={t('portalAccess.create.button')}
              busy={busy === 'create'}
              busyLabel={t('portalAccess.create.busy')}
              disabled={busy !== null}
              onClick={createUsers}
            />
          )}
        </div>
        {mode === 'Small' && (
          <Notice tone="info">{t('portalAccess.create.smallMode')}</Notice>
        )}
        {message && (
          <Notice
            tone={message.tone}
            role={message.tone === 'danger' ? 'alert' : 'status'}
          >
            {message.text}
          </Notice>
        )}
        {results && (
          <>
            <p role="status">
              {t('portalAccess.results.summary', {
                made: madeCount,
                notMade: rows.length - madeCount,
              })}
            </p>
            <Table
              caption={t('portalAccess.results.caption')}
              columns={columns}
              rows={shown}
              rowKey={row => row.recordId ?? ''}
              emptyMessage={t('portalAccess.results.empty')}
            />
            {pages > 1 && (
              <nav
                className="pw-portal-access__pager"
                aria-label={t('portalAccess.results.caption')}
              >
                <Button
                  icon="back"
                  label={t('portalAccess.results.previous')}
                  disabled={page === 0}
                  onClick={() => setPage(page - 1)}
                />
                <span>
                  {t('portalAccess.results.page', { page: page + 1, pages })}
                </span>
                <Button
                  icon="next"
                  iconPosition="end"
                  label={t('portalAccess.results.next')}
                  disabled={page >= pages - 1}
                  onClick={() => setPage(page + 1)}
                />
              </nav>
            )}
          </>
        )}
      </div>
    </Page>
  );
}
