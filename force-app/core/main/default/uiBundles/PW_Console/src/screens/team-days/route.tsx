import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { MakeShiftScreen } from './MakeShiftScreen';
import { PartnerReportScreen } from './PartnerReportScreen';
import { TeamDaysScreen } from './TeamDaysScreen';
import { MAKE_SHIFT_WIZARD_ID, TEAM_DAYS_HELP } from './teamDays';

function TeamDays() {
  return <TeamDaysScreen client={useConsoleClient()} />;
}

function MakeShift() {
  return <MakeShiftScreen client={useConsoleClient()} />;
}

function PartnerReport() {
  return <PartnerReportScreen client={useConsoleClient()} />;
}

/** Team days, Make shift, and the Partner report, card GRP-005. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'groups/team-days',
    help: TEAM_DAYS_HELP,
    element: <TeamDays />,
    menu: {
      section: 'events',
      labelKey: 'teamDays.menu',
      icon: 'people',
      order: 50,
    },
  },
  {
    path: 'groups/team-days/make-shift',
    help: TEAM_DAYS_HELP,
    element: <MakeShift />,
    wizardIds: [MAKE_SHIFT_WIZARD_ID],
  },
  {
    path: 'groups/partner-report',
    help: TEAM_DAYS_HELP,
    element: <PartnerReport />,
    menu: {
      section: 'reports',
      labelKey: 'teamDays.report.title',
      icon: 'chart',
      order: 50,
    },
  },
];
