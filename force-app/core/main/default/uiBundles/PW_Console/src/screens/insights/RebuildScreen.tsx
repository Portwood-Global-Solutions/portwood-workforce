import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleClient } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Icon, Page, usePageHelp, useToast } from '@/ui';
import {
  useWizardAdapters,
  Wizard,
  type Answers,
  type WizardDefinition,
  type WizardDraft,
} from '@/wizard';
import { isoDay, lastWeek } from './insightsModel';

export const REBUILD_WIZARD_ID = 'insights-rebuild';
export const REBUILD_HELP = 'read-your-volunteer-numbers';

export interface RebuildAnswers extends Answers {
  start?: string;
  end?: string;
}

/** The same day five years on, as the service counts it. */
export function fiveYearsAfter(day: string): string {
  const year = Number(day.slice(0, 4));
  return `${String(year + 5).padStart(4, '0')}${day.slice(4)}`;
}

/** Rebuild past days: one question (which days), a review, then Publish queues the job. */
export function createRebuildWizard(
  client: ConsoleClient,
  today: Date
): WizardDefinition<RebuildAnswers> {
  const todayIso = isoDay(today);
  return {
    id: REBUILD_WIZARD_ID,
    titleKey: 'insights.rebuild.open',
    steps: [
      {
        id: 'range',
        nameKey: 'insights.rebuild.range.name',
        questionKey: 'insights.rebuild.range.question',
        hintKey: 'insights.rebuild.range.hint',
        helpSlug: REBUILD_HELP,
        fields: [
          {
            kind: 'date',
            name: 'start',
            labelKey: 'insights.rebuild.range.start',
            required: true,
          },
          {
            kind: 'date',
            name: 'end',
            labelKey: 'insights.rebuild.range.end',
            required: true,
          },
        ],
        defaults: () => {
          const week = lastWeek(today);
          return { start: week.startDate, end: week.endDate };
        },
        validate: answers => {
          const { start = '', end = '' } = answers;
          if (start && end && end < start) {
            return [
              { field: 'end', key: 'insights.rebuild.range.endsBeforeStart' },
            ];
          }
          if (start && end > fiveYearsAfter(start)) {
            return [{ field: 'start', key: 'insights.error.rangeTooLong' }];
          }
          if (end >= todayIso) {
            return [{ field: 'end', key: 'insights.rebuild.range.future' }];
          }
          return [];
        },
      },
    ],
    review: {
      helpSlug: REBUILD_HELP,
      sentences: (answers, i18n) => [
        {
          key: 'insights.rebuild.review.days',
          params: {
            start: i18n.formatDate(answers.start ?? ''),
            end: i18n.formatDate(answers.end ?? ''),
          },
          stepId: 'range',
        },
      ],
    },
    draftTitle: (answers, i18n) =>
      answers.start ? i18n.formatDate(answers.start) : '',
    publish: async answers => {
      const count = await client.insights.rebuildSnapshots({
        range: { startDate: answers.start ?? '', endDate: answers.end ?? '' },
      });
      return { message: { pluralKey: 'insights.rebuild.done', count } };
    },
    whatsNext: () => [
      {
        id: 'insights',
        labelKey: 'insights.page.title',
        icon: 'back',
        to: '/insights',
      },
    ],
  };
}

/** The rebuild wizard's page, at #/insights/rebuild; resumes a draft from ?draft=. */
export function RebuildScreen({ today = new Date() }: { today?: Date }) {
  const { t } = useI18n();
  const client = useConsoleClient();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  usePageHelp(REBUILD_HELP);
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const [draft, setDraft] = useState<WizardDraft | null | undefined>(
    draftId ? undefined : null
  );
  const day = today.toDateString();
  const definition = useMemo(
    () => createRebuildWizard(client, new Date(day)),
    [client, day]
  );

  useEffect(() => {
    if (!draftId) return;
    let active = true;
    adapters.drafts
      .loadDraft(draftId)
      .then(found => active && setDraft(found))
      .catch(() => active && setDraft(null));
    return () => {
      active = false;
    };
  }, [adapters.drafts, draftId]);

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('common.wizard.draftSaved') });
    navigate('/insights');
  }, [navigate, t, toast]);

  return (
    <Page title={t('insights.rebuild.open')} width="measure">
      {draft === undefined ? (
        <p role="status" className="pw-muted">
          <Icon name="loading" size="sm" />
          {t('common.wizard.loading')}
        </p>
      ) : (
        <Wizard definition={definition} initialDraft={draft} onExit={onExit} />
      )}
    </Page>
  );
}
