import { useCallback, useEffect, useState, type KeyboardEvent } from 'react';
import { apiErrorKey } from '@/api/ApiProvider';
import type { ConsoleClient, GroupRole, PersonSummary } from '@/api/generated';
import { useI18n, type MessageKey, type MessageParams } from '@/i18n';
import {
  Button,
  DateField,
  Notice,
  RadioCards,
  SelectField,
  Table,
  TextField,
} from '@/ui';
import type { StepContentContext } from '@/wizard';
import {
  readMembers,
  readPending,
  roleKey,
  ROLES,
  samePerson,
  writeMembers,
  type MemberDraft,
  type NewGroupAnswers,
} from './groups';

type Way = 'find' | 'new';
type Problem = { key: MessageKey; params?: MessageParams };

interface Filled {
  way: Way;
  person: PersonSummary | undefined;
  first: string;
  last: string;
  birthdate: string;
  role: GroupRole;
}

/** The person the adder's answers describe, or why they don't describe one yet. */
export function toMemberDraft(filled: Filled): MemberDraft | Problem {
  const { way, person, first, last, birthdate, role } = filled;
  if (way === 'find') {
    return person
      ? { contactId: person.contactId, name: person.name, role }
      : { key: 'groups.adder.pickSomeone' };
  }
  if (!last.trim()) return { key: 'groups.adder.needLastName' };
  if (role === 'Minor' && !birthdate)
    return { key: 'groups.adder.minorBirthdate' };
  return {
    name: [first.trim(), last.trim()].filter(Boolean).join(' '),
    firstName: first.trim(),
    lastName: last.trim(),
    ...(birthdate ? { birthdate } : {}),
    role,
  };
}

/**
 * Find a person or type someone new, pick their part, and add them. The wizard's People step
 * and the group page both use it; only the group page's Add is the blue button.
 */
export function MemberAdder(props: {
  client: ConsoleClient;
  onAdd: (member: MemberDraft) => Problem | null | Promise<Problem | null>;
  /** Hears about a person filled in but not added yet, so the wizard's Next keeps them. */
  onPending?: (member: MemberDraft | null) => void;
  /** A person to start with, such as one filled in before Back. */
  initial?: MemberDraft | null;
  go?: boolean;
  busy?: boolean;
}) {
  const { t } = useI18n();
  const start = props.initial;
  const [way, setWay] = useState<Way>(
    start && !start.contactId ? 'new' : 'find'
  );
  const [text, setText] = useState('');
  const [found, setFound] = useState<PersonSummary[] | null>(
    start?.contactId ? [{ contactId: start.contactId, name: start.name }] : null
  );
  const [pickedId, setPickedId] = useState(start?.contactId ?? '');
  const [first, setFirst] = useState(start?.firstName ?? '');
  const [last, setLast] = useState(start?.lastName ?? '');
  const [birthdate, setBirthdate] = useState(start?.birthdate ?? '');
  const [role, setRole] = useState<GroupRole>(start?.role ?? 'Member');
  const [problem, setProblem] = useState<Problem | null>(null);
  const [searching, setSearching] = useState(false);

  const search = async () => {
    if (text.trim().length < 2) {
      setProblem({ key: 'groups.adder.tooShort' });
      return;
    }
    setProblem(null);
    setSearching(true);
    try {
      const page = await props.client.people.listPeople({
        query: { text: text.trim(), pageSize: 25 },
      });
      setFound(page.people);
      setPickedId(
        page.people.length === 1 ? (page.people[0]?.contactId ?? '') : ''
      );
      if (page.people.length === 0) {
        setProblem({
          key: 'groups.adder.noMatch',
          params: { text: text.trim() },
        });
      }
    } catch (error) {
      setProblem({ key: apiErrorKey(error) });
    } finally {
      setSearching(false);
    }
  };

  // The adder sits inside the wizard's form: Enter in the search box searches, not Next.
  const onSearchKey = (event: KeyboardEvent<HTMLDivElement>) => {
    if (
      event.key === 'Enter' &&
      (event.target as HTMLElement).tagName === 'INPUT'
    ) {
      event.preventDefault();
      void search();
    }
  };

  const person = found?.find(p => p.contactId === pickedId);
  const draft = () =>
    toMemberDraft({ way, person, first, last, birthdate, role });

  const { onPending } = props;
  useEffect(() => {
    if (!onPending) return;
    const made = toMemberDraft({ way, person, first, last, birthdate, role });
    onPending('key' in made ? null : made);
  }, [onPending, way, person, first, last, birthdate, role]);

  const add = async () => {
    const made = draft();
    if ('key' in made) {
      setProblem(made);
      return;
    }
    const refused = await props.onAdd(made);
    setProblem(refused);
    if (!refused) {
      setPickedId('');
      setFirst('');
      setLast('');
      setBirthdate('');
      setRole('Member');
    }
  };

  return (
    <div className="pw-groups__adder">
      <RadioCards
        name="memberWay"
        label={t('groups.adder.way')}
        required
        value={way}
        onChange={value => {
          setWay(value as Way);
          setProblem(null);
        }}
        options={[
          { value: 'find', label: t('groups.adder.find'), icon: 'people' },
          { value: 'new', label: t('groups.adder.new'), icon: 'add' },
        ]}
      />
      {way === 'find' ? (
        <>
          <div className="pw-groups__search" onKeyDown={onSearchKey}>
            <TextField
              name="personSearch"
              type="search"
              label={t('groups.adder.search')}
              value={text}
              onChange={setText}
              maxLength={80}
            />
            <Button
              label={t('groups.adder.searchButton')}
              icon="people"
              busy={searching}
              onClick={() => void search()}
            />
          </div>
          {found && found.length > 0 && (
            <RadioCards
              name="personPick"
              label={t('groups.adder.found')}
              required
              value={pickedId}
              onChange={setPickedId}
              options={found.map(p => ({
                value: p.contactId,
                label: p.name,
                ...(p.email ? { hint: p.email } : {}),
              }))}
            />
          )}
        </>
      ) : (
        <div className="pw-groups__new">
          <TextField
            name="firstName"
            label={t('groups.adder.firstName')}
            value={first}
            onChange={setFirst}
            maxLength={40}
          />
          <TextField
            name="lastName"
            label={t('groups.adder.lastName')}
            required
            value={last}
            onChange={setLast}
            maxLength={80}
          />
          <DateField
            name="birthdate"
            label={t('groups.adder.birthdate')}
            required={role === 'Minor'}
            value={birthdate}
            onChange={setBirthdate}
          />
        </div>
      )}
      <SelectField
        name="memberRole"
        label={t('groups.adder.role')}
        required
        value={role}
        onChange={value => setRole(value as GroupRole)}
        options={ROLES.map(r => ({ value: r.value, label: t(r.key) }))}
      />
      {problem && (
        <Notice tone="danger" title={t(problem.key, problem.params)} />
      )}
      <Button
        variant={props.go ? 'go' : 'plain'}
        label={t('groups.adder.add')}
        icon="add"
        busy={props.busy}
        onClick={() => void add()}
      />
    </div>
  );
}

/** The wizard's People step: the adder, then the list it builds. */
export function MembersStep({
  client,
  context,
}: {
  client: ConsoleClient;
  context: StepContentContext<NewGroupAnswers>;
}) {
  const { t } = useI18n();
  const members = readMembers(context.answers.members);
  const pending = readPending(context.answers.pending);
  const save = (next: MemberDraft[]) =>
    context.setAnswer('members', writeMembers(next));
  const { setAnswer } = context;
  const saved = context.answers.pending ?? '';
  const onPending = useCallback(
    (member: MemberDraft | null) => {
      const value = member ? JSON.stringify(member) : '';
      if (value !== saved) setAnswer('pending', value);
    },
    [saved, setAnswer]
  );

  const onAdd = (member: MemberDraft): Problem | null => {
    if (members.some(m => samePerson(m, member))) {
      return { key: 'groups.adder.already', params: { name: member.name } };
    }
    save([...members, member]);
    return null;
  };

  return (
    <>
      <MemberAdder
        client={client}
        onAdd={onAdd}
        onPending={onPending}
        initial={pending}
      />
      <Table
        caption={t('groups.adder.caption', { count: members.length })}
        rows={members}
        rowKey={m => m.contactId ?? `${m.name}|${m.birthdate ?? ''}`}
        emptyMessage={t('groups.adder.empty')}
        columns={[
          {
            id: 'name',
            header: t('groups.group.name'),
            rowHeader: true,
            cell: m => m.name,
          },
          {
            id: 'role',
            header: t('groups.group.role'),
            cell: m => t(roleKey(m.role)),
          },
          {
            id: 'remove',
            header: t('groups.adder.remove'),
            cell: m => (
              <Button
                label={t('groups.adder.remove')}
                aria-label={t('groups.adder.removeFor', { name: m.name })}
                icon="close"
                onClick={() =>
                  save(members.filter(other => !samePerson(other, m)))
                }
              />
            ),
          },
        ]}
      />
    </>
  );
}
