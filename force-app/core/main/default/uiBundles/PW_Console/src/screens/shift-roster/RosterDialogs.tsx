import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import type {
  ConsoleClient,
  EligibilityResult,
  PersonSummary,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  CheckboxField,
  Dialog,
  Notice,
  TextAreaField,
  TextField,
} from '@/ui';
import { errorKey, REASON_MAX, reasonKey, tally } from './roster';

/** What a dialog tells the roster when its action worked: words for the page. */
export type DialogDone = (message: string) => void;

/** Runs one service call: blocks double clicks and keeps the plain error for the dialog. */
function useAction() {
  const [busy, setBusy] = useState(false);
  const [failure, setFailure] = useState<MessageKey | null>(null);
  async function run(call: () => Promise<void>) {
    if (busy) return;
    setBusy(true);
    setFailure(null);
    try {
      await call();
    } catch (error) {
      setFailure(errorKey(error));
    } finally {
      setBusy(false);
    }
  }
  return { busy, failure, setFailure, run };
}

function ActionDialog(props: {
  title: string;
  description: string;
  failure: MessageKey | null;
  save: ReactNode;
  onClose: () => void;
  children: ReactNode;
}) {
  const { t } = useI18n();
  return (
    <Dialog
      open
      onOpenChange={open => !open && props.onClose()}
      title={props.title}
      description={props.description}
      actions={props.save}
    >
      {props.failure && (
        <Notice tone="danger" role="alert">
          <p>{t(props.failure)}</p>
        </Notice>
      )}
      {props.children}
    </Dialog>
  );
}

/** What the eligibility check said about one set of picked people. */
interface Checked {
  ask: string;
  results?: Map<string, EligibilityResult>;
  failure?: MessageKey;
}

/** Asks checkEligibility about the picked people each time the picks change. */
function useEligibility(client: ConsoleClient, shiftId: string, ask: string) {
  const [checked, setChecked] = useState<Checked | null>(null);
  useEffect(() => {
    if (!ask) return;
    let active = true;
    client.eligibility
      .checkEligibility({ contactIds: ask.split(','), shiftIds: [shiftId] })
      .then(results => {
        if (active) {
          setChecked({
            ask,
            results: new Map(results.map(r => [r.contactId, r])),
          });
        }
      })
      .catch((error: unknown) => {
        if (active) setChecked({ ask, failure: errorKey(error) });
      });
    return () => {
      active = false;
    };
  }, [client, shiftId, ask]);
  return checked?.ask === ask ? checked : null;
}

function PersonCheck(props: {
  picked: boolean;
  checking: boolean;
  check?: EligibilityResult;
}) {
  const { t } = useI18n();
  const { picked, checking, check } = props;
  if (!picked) return null;
  if (checking) {
    return <p className="pw-roster__why">{t('shiftRoster.add.checking')}</p>;
  }
  if (!check) return null;
  if (check.eligible) {
    return <p className="pw-roster__why">{t('shiftRoster.add.canCome')}</p>;
  }
  return (
    <ul className="pw-roster__why">
      {check.reasons.map(reason => (
        <li key={`${reason.code}-${reason.requirementId ?? ''}`}>
          {t(reasonKey(reason))}
        </li>
      ))}
    </ul>
  );
}

/** Search people, see who can come (checkEligibility), and add them (assignPeople). */
export function AddPeopleDialog(props: {
  client: ConsoleClient;
  shiftId: string;
  onClose: () => void;
  onDone: DialogDone;
}) {
  const { client, shiftId } = props;
  const { t } = useI18n();
  const action = useAction();
  const [text, setText] = useState('');
  const [tooShort, setTooShort] = useState(false);
  const [found, setFound] = useState<PersonSummary[] | null>(null);
  const [picked, setPicked] = useState<string[]>([]);
  const ask = picked.join(',');
  const checked = useEligibility(client, shiftId, ask);

  const search = (event: FormEvent) => {
    event.preventDefault();
    if (text.trim().length < 2) {
      setTooShort(true);
      return;
    }
    setTooShort(false);
    void action.run(async () => {
      const page = await client.people.listPeople({
        query: { text: text.trim(), pageSize: 25 },
      });
      setFound(page.people);
    });
  };

  const toggle = (contactId: string, on: boolean) =>
    setPicked(current =>
      on ? [...current, contactId] : current.filter(id => id !== contactId)
    );

  const add = () => {
    if (picked.length === 0) {
      action.setFailure('shiftRoster.add.pickSomeone');
      return;
    }
    void action.run(async () => {
      const results = await client.assignment.assignPeople({
        request: { shiftId, contactIds: picked, notify: 'Email' },
      });
      props.onDone(t('shiftRoster.add.done', tally(results)));
    });
  };

  return (
    <ActionDialog
      title={t('shiftRoster.add.title')}
      description={t('shiftRoster.add.description')}
      failure={action.failure ?? checked?.failure ?? null}
      onClose={props.onClose}
      save={
        <Button
          variant="go"
          icon="add"
          label={t('shiftRoster.add.save')}
          busy={action.busy}
          onClick={add}
        />
      }
    >
      <form onSubmit={search} className="pw-roster__bar">
        <TextField
          name="search"
          label={t('shiftRoster.add.search')}
          required
          hint={t('shiftRoster.add.searchHint')}
          error={tooShort ? t('shiftRoster.add.searchHint') : undefined}
          value={text}
          maxLength={80}
          onChange={setText}
        />
        <Button type="submit" icon="people" label={t('shiftRoster.add.find')} />
      </form>
      {found?.length === 0 && <p>{t('shiftRoster.add.noMatch')}</p>}
      {found && found.length > 0 && (
        <ul
          className="pw-roster__found"
          aria-label={t('shiftRoster.add.results')}
        >
          {found.map(person => (
            <li key={person.contactId}>
              <CheckboxField
                name={`person-${person.contactId}`}
                label={person.name}
                hint={person.email ?? undefined}
                checked={picked.includes(person.contactId)}
                onChange={value => toggle(person.contactId, value)}
              />
              <PersonCheck
                picked={picked.includes(person.contactId)}
                checking={checked === null}
                check={checked?.results?.get(person.contactId)}
              />
            </li>
          ))}
        </ul>
      )}
    </ActionDialog>
  );
}

/** Takes the picked people off the shift (cancelAssignments). */
export function CancelPeopleDialog(props: {
  client: ConsoleClient;
  assignmentIds: string[];
  onClose: () => void;
  onDone: DialogDone;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const action = useAction();
  const [reason, setReason] = useState('');
  const [email, setEmail] = useState(true);

  const cancel = () =>
    void action.run(async () => {
      const results = await props.client.assignment.cancelAssignments({
        request: {
          assignmentIds: props.assignmentIds,
          reason: reason.trim() || null,
          notify: email ? 'Email' : 'None',
        },
      });
      props.onDone(i18n.plural('shiftRoster.cancel.done', results.length));
    });

  return (
    <ActionDialog
      title={t('shiftRoster.cancel.title')}
      description={t('shiftRoster.cancel.description')}
      failure={action.failure}
      onClose={props.onClose}
      save={
        <Button
          variant="stop"
          icon="stop"
          label={t('shiftRoster.cancel.save')}
          busy={action.busy}
          onClick={cancel}
        />
      }
    >
      <TextAreaField
        name="reason"
        label={t('shiftRoster.cancel.reason')}
        hint={t('shiftRoster.cancel.reasonHint')}
        value={reason}
        maxLength={REASON_MAX}
        onChange={setReason}
      />
      <CheckboxField
        name="email"
        label={t('shiftRoster.cancel.email')}
        checked={email}
        onChange={setEmail}
      />
    </ActionDialog>
  );
}
