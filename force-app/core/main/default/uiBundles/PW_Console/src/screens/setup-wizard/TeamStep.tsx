import { useState } from 'react';
import type { StaffUserView } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Icon, SelectField, Table, type TableColumn } from '@/ui';
import { readSfdcEnv } from '@/host/sfdcEnv';
import { setupPageUrl } from './PortalCheck';
import type { AnswerValue, Answers } from '@/wizard';
import { GROUPS, JOB_PREFIX } from './setupAnswers';

export const TEAM_PAGE_SIZE = 25;

/** Salesforce Setup's Users page, where an admin adds staff users. */
const USERS_SETUP_PAGE = '/lightning/setup/ManageUsers/home';

/**
 * Your team: the org's staff by name, 25 a page, each with a list to pick a
 * Portwood job. A person who already has a job shows it.
 */
export function TeamStep({
  users,
  answers,
  setAnswer,
}: {
  users: StaffUserView[];
  answers: Answers;
  setAnswer: (name: string, value: AnswerValue) => void;
}) {
  const { t } = useI18n();
  const [page, setPage] = useState(0);
  const pages = Math.max(1, Math.ceil(users.length / TEAM_PAGE_SIZE));
  const shown = users.slice(page * TEAM_PAGE_SIZE, (page + 1) * TEAM_PAGE_SIZE);
  const options = [
    { value: '', label: t('setupScreen.team.none') },
    ...GROUPS.map(g => ({ value: g.value, label: t(g.key) })),
  ];
  const job = (user: StaffUserView) => {
    const picked = answers[JOB_PREFIX + user.userId];
    if (typeof picked === 'string') return picked;
    return GROUPS.find(g => user.groups.includes(g.value))?.value ?? '';
  };
  const columns: TableColumn<StaffUserView>[] = [
    {
      id: 'name',
      header: t('setupScreen.team.person'),
      cell: user => user.name,
      rowHeader: true,
    },
    {
      id: 'email',
      header: t('setupScreen.team.email'),
      cell: user => user.email,
    },
    {
      id: 'job',
      header: t('setupScreen.team.job'),
      cell: user => (
        <SelectField
          name={`${JOB_PREFIX}${user.userId}`}
          label={t('setupScreen.team.jobFor', { name: user.name })}
          labelHidden
          value={job(user)}
          options={options}
          onChange={value => setAnswer(JOB_PREFIX + user.userId, value)}
        />
      ),
    },
  ];

  return (
    <>
      <Table
        caption={t('setupScreen.team.caption', { count: users.length })}
        columns={columns}
        rows={shown}
        rowKey={user => user.userId}
        emptyMessage={t('setupScreen.team.empty')}
        emptyAction={
          <a
            className="pw-setup-portal__link"
            href={setupPageUrl(USERS_SETUP_PAGE, readSfdcEnv().orgUrl ?? '')}
            target="_blank"
            rel="noreferrer"
          >
            <Icon name="link" />
            {t('setupScreen.team.openUsers')}
          </a>
        }
      />
      {pages > 1 && (
        <nav
          className="pw-setup-pager"
          aria-label={t('setupScreen.team.pager')}
        >
          <Button
            icon="back"
            label={t('setupScreen.team.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span>{t('setupScreen.team.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('setupScreen.team.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </>
  );
}
