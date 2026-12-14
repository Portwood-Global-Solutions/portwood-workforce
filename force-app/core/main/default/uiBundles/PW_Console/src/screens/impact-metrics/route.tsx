import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ImpactMetricsScreen } from './ImpactMetricsScreen';
import { IMPACT_METRICS_HELP } from './impactMetrics';

function ImpactMetrics() {
  return <ImpactMetricsScreen client={useConsoleClient()} />;
}

/** Impact metrics (#/impact/metrics), card IMP-003. */
export const route: ConsoleScreenRoute = {
  path: 'impact/metrics',
  help: IMPACT_METRICS_HELP,
  element: <ImpactMetrics />,
  menu: {
    section: 'reports',
    labelKey: 'impactMetrics.menu.list',
    icon: 'list',
    order: 30,
  },
};
