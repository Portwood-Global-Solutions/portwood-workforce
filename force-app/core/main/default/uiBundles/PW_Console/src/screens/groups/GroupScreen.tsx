import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router';
import { apiErrorKey } from '@/api/ApiProvider';
import type {
  ConsoleClient,
  GroupDetail,
  GroupMemberView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Card,
  Icon,
  Notice,
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  useToast,
  type TableColumn,
} from '@/ui';
import { MemberAdder } from './MemberAdder';
import {
  GROUPS_HELP,
  GROUPS_PAGE_SIZE,
  GROUPS_ROUTE,
  kindKey,
  roleKey,
  toMemberInput,
  type MemberDraft,
} from './groups';
import './groups.css';

type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed'; key: MessageKey }
  | { kind: 'ready'; group: GroupDetail };

/** One group (#/groups/view?group=<id>): its people, Add a person, and the leader. */
export function GroupScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const toast = useToast();
  const [params] = useSearchParams();
  const groupId = params.get('group') ?? '';
  const [loaded, setLoaded] = useState<Loaded>({ kind: 'loading' });
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(0);
  const [leaderId, setLeaderId] = useState('');
  const [busy, setBusy] = useState(false);
  const [leaderProblem, setLeaderProblem] = useState<MessageKey | null>(null);
  usePageHelp(GROUPS_HELP);

  useEffect(() => {
    let active = true;
    client.groups.getGroup({ groupId }).then(
      group => {
        if (!active) return;
        setLoaded({ kind: 'ready', group });
        const leader = group.members.find(m => m.role === 'Leader');
        setLeaderId(leader?.contactId ?? '');
      },
      error => active && setLoaded({ kind: 'failed', key: apiErrorKey(error) })
    );
    return () => {
      active = false;
    };
  }, [client, groupId, attempt]);

  const reload = () => setAttempt(n => n + 1);
  const back = (
    <ButtonLink to={GROUPS_ROUTE} icon="back" label={t('groups.group.back')} />
  );

  if (loaded.kind !== 'ready') {
    return (
      <Page
        title={t('groups.menu')}
        eyebrow={t('console.menu.section.people')}
        icon="people"
      >
        {loaded.kind === 'loading' ? (
          <p role="status" className="pw-muted">
            <Icon name="loading" size="sm" />
            {t('common.wizard.loading')}
          </p>
        ) : (
          <>
            <Notice tone="danger" title={t(loaded.key)} />
            {back}
          </>
        )}
      </Page>
    );
  }

  const { details, members } = loaded.group;
  const pages = Math.max(1, Math.ceil(members.length / GROUPS_PAGE_SIZE));
  const shown = members.slice(
    page * GROUPS_PAGE_SIZE,
    (page + 1) * GROUPS_PAGE_SIZE
  );
  const leaderName = details.leaderName;

  const add = async (member: MemberDraft) => {
    if (
      member.contactId &&
      members.some(m => m.contactId === member.contactId)
    ) {
      return {
        key: 'groups.adder.already' as MessageKey,
        params: { name: member.name },
      };
    }
    setBusy(true);
    try {
      await client.groups.addMembers({
        groupId,
        members: [toMemberInput(member)],
      });
      toast.show({
        tone: 'success',
        message: t('groups.group.add.done', { name: member.name }),
      });
      reload();
      return null;
    } catch (error) {
      return { key: apiErrorKey(error) };
    } finally {
      setBusy(false);
    }
  };

  const saveLeader = async () => {
    const leader = members.find(m => m.contactId === leaderId);
    if (!leader) return;
    setBusy(true);
    setLeaderProblem(null);
    try {
      await client.groups.saveGroup({
        draft: {
          groupId,
          name: details.name,
          kind: details.kind,
          leaderContactId: leader.contactId,
          accountId: details.accountId ?? null,
        },
      });
      toast.show({
        tone: 'success',
        message: t('groups.group.leader.done', { name: leader.name }),
      });
      reload();
    } catch (error) {
      setLeaderProblem(apiErrorKey(error));
    } finally {
      setBusy(false);
    }
  };

  const columns: TableColumn<GroupMemberView>[] = [
    {
      id: 'name',
      header: t('groups.group.name'),
      cell: m => m.name,
      rowHeader: true,
    },
    {
      id: 'role',
      header: t('groups.group.role'),
      cell: m => t(roleKey(m.role)),
    },
    {
      id: 'waiver',
      header: t('groups.group.waiver'),
      cell: m => (
        <StatusBadge
          tone={m.waiverCurrent ? 'success' : 'warning'}
          label={t(
            m.waiverCurrent
              ? 'groups.group.waiverCurrent'
              : 'groups.group.waiverMissing'
          )}
        />
      ),
    },
  ];

  return (
    <Page
      title={details.name}
      eyebrow={t(kindKey(details.kind))}
      icon="people"
      intro={t('groups.group.intro')}
      actions={back}
    >
      <Card title={t('groups.group.leader.title')} icon="people">
        <p>
          {leaderName
            ? t('groups.group.leader.current', { name: leaderName })
            : t('groups.group.leader.none')}
        </p>
        {members.length === 0 ? (
          <p className="pw-muted">{t('groups.group.leader.addFirst')}</p>
        ) : (
          <div className="pw-groups__toolbar">
            <SelectField
              name="leader"
              label={t('groups.group.leader.field')}
              required
              value={leaderId}
              onChange={setLeaderId}
              options={members
                .filter(m => m.role !== 'Minor')
                .map(m => ({ value: m.contactId, label: m.name }))}
            />
            <Button
              icon="check"
              label={t('groups.group.leader.save')}
              busy={busy}
              disabled={!leaderId}
              onClick={() => void saveLeader()}
            />
          </div>
        )}
        {leaderProblem && <Notice tone="danger" title={t(leaderProblem)} />}
      </Card>
      <Table
        caption={t('groups.group.caption', {
          count: formatNumber(members.length),
        })}
        columns={columns}
        rows={shown}
        rowKey={m => m.memberId}
        state="ready"
        emptyMessage={t('groups.group.empty')}
      />
      {pages > 1 && (
        <nav className="pw-groups__pager" aria-label={t('groups.list.pager')}>
          <Button
            icon="back"
            label={t('groups.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span>{t('groups.list.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('groups.list.next')}
            disabled={page + 1 >= pages}
            onClick={() => setPage(p => p + 1)}
          />
        </nav>
      )}
      <Card title={t('groups.group.add.title')} icon="add">
        <MemberAdder client={client} onAdd={add} go busy={busy} />
      </Card>
    </Page>
  );
}
