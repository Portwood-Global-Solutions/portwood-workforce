import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { IncidentsScreen } from './IncidentsScreen';
import { ReportIncidentScreen } from './ReportIncidentScreen';
import { REPORT_WIZARD_ID } from './reportWizard';

function Incidents() {
  return <IncidentsScreen client={useConsoleClient()} />;
}

function ReportIncident() {
  return <ReportIncidentScreen client={useConsoleClient()} />;
}

/** Incidents (#/incidents) and Report an incident (#/incidents/new), card INC-003. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'incidents',
    element: <Incidents />,
    menu: {
      section: 'people',
      labelKey: 'incidents.menu.list',
      icon: 'warning',
      order: 80,
    },
  },
  {
    path: 'incidents/new',
    element: <ReportIncident />,
    menu: {
      section: 'people',
      labelKey: 'incidents.menu.report',
      icon: 'add',
      order: 81,
    },
    wizardIds: [REPORT_WIZARD_ID],
  },
];
