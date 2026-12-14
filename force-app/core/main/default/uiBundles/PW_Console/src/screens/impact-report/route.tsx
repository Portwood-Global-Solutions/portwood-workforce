import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { readSfdcEnv } from '@/host/sfdcEnv';
import { ImpactReportScreen } from './ImpactReportScreen';
import { IMPACT_REPORT_HELP } from './impactReport';

function ImpactReportPage() {
  return (
    <ImpactReportScreen
      client={useConsoleClient()}
      orgUrl={readSfdcEnv().orgUrl}
    />
  );
}

/** Impact report (#/impact/report), card IMP-004. */
export const route: ConsoleScreenRoute = {
  path: 'impact/report',
  help: IMPACT_REPORT_HELP,
  element: <ImpactReportPage />,
  menu: {
    section: 'reports',
    labelKey: 'impactReport.menu.title',
    icon: 'article',
    order: 20,
  },
};
