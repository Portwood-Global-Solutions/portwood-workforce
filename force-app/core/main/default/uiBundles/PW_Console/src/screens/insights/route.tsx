import type { ConsoleScreenRoute } from '@/console/navigation';
import { InsightsScreen } from './InsightsScreen';
import { REBUILD_WIZARD_ID, RebuildScreen } from './RebuildScreen';

/** Insights at #/insights, in the Reports menu, and Rebuild past days for admins. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'insights',
    element: <InsightsScreen />,
    menu: {
      section: 'reports',
      labelKey: 'insights.page.title',
      icon: 'list',
      order: 10,
    },
  },
  {
    path: 'insights/rebuild',
    element: <RebuildScreen />,
    wizardIds: [REBUILD_WIZARD_ID],
  },
];
